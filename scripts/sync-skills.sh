#!/usr/bin/env bash
#
# scripts/sync-skills.sh
# Synchronizes the central agent skills repository with origin/main and
# ensures all harnesses (T3 Code, Claude, Cursor, Codex, OpenCode, Gemini/Antigravity)
# discover both top-level and grouped skills.
#
# Harnesses only discover skills one level deep (<dir>/<name>/SKILL.md), but the
# repository groups some skills (pstack/, frontend/). Most harnesses read a flat
# symlink index at $SKILLS_INDEX; Antigravity uses config/skills.json manifests
# pointing directly at the repository's skill parent directories so reads never
# traverse symlinks out of $GEMINI_HOME/config/.
#

set -euo pipefail

SKILLS_REPO="${SKILLS_REPO:-$HOME/code/skills}"
SKILLS_INDEX="${SKILLS_INDEX:-$HOME/.local/share/skills-index}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_FILE="$SCRIPT_DIR/$(basename "${BASH_SOURCE[0]}")"

VERBOSE=false
SKIP_GIT=false

log() {
  if [ "$VERBOSE" = true ]; then
    echo "[skills-sync] $*"
  fi
}

log_err() {
  echo "[skills-sync] ERROR: $*" >&2
}

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Options:
  --install     Install systemd user service & timer for background auto-sync and link CLI to ~/.local/bin/skills-sync
  --status      Display sync status and harness symlink verification
  --skip-git    Skip git fetch/merge and only verify harness symlinks
  --verbose, -v Enable verbose output
  --help, -h    Show this help message
EOF
}

ensure_symlink() {
  local target="$1"
  local link="$2"

  local link_parent
  link_parent="$(dirname "$link")"
  if [ ! -d "$link_parent" ]; then
    mkdir -p "$link_parent"
  fi

  if [ -L "$link" ]; then
    local current_target
    current_target="$(readlink "$link")"
    if [ "$current_target" != "$target" ]; then
      log "Updating symlink: $link -> $target (was $current_target)"
      ln -sfn "$target" "$link"
    fi
  elif [ -e "$link" ]; then
    log_err "$link exists and is not a symlink. Skipping to avoid data loss."
  else
    log "Creating symlink: $link -> $target"
    ln -s "$target" "$link"
  fi
}

# Removes $link only if it is a symlink pointing to one of the given targets.
remove_managed_symlink() {
  local link="$1"
  shift
  if [ ! -L "$link" ]; then
    return 0
  fi

  local current_target expected
  current_target="$(readlink "$link")"
  for expected in "$@"; do
    if [ "$current_target" = "$expected" ]; then
      log "Removing legacy symlink: $link -> $current_target"
      rm -f "$link"
      return 0
    fi
  done
}

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '%s' "$s"
}

# Prints each unique parent directory that directly contains skill folders
# (e.g. $SKILLS_REPO, $SKILLS_REPO/frontend, $SKILLS_REPO/pstack).
list_skill_parent_dirs() {
  local skill_dirs="$1"
  local dir
  while IFS= read -r dir; do
    [ -n "$dir" ] || continue
    dirname "$dir"
  done <<< "$skill_dirs" | sort -u
}

render_antigravity_manifest() {
  local parent_dirs="$1"
  local first=true
  local dir escaped

  printf '{\n  "entries": [\n'
  while IFS= read -r dir; do
    [ -n "$dir" ] || continue
    escaped="$(json_escape "$dir")"
    if [ "$first" = true ]; then
      first=false
    else
      printf ',\n'
    fi
    printf '    { "path": "%s" }' "$escaped"
  done <<< "$parent_dirs"
  printf '\n  ]\n}\n'
}

# Configures an Antigravity root ($HOME/.gemini or a T3 Code provider dir) to
# discover skills via config/skills.json instead of symlinking config/skills.
# Antigravity's hardcoded protection boundary blocks read_file on paths under
# $GEMINI_HOME/config/ whose symlink targets resolve outside config/skills/.
sync_antigravity_root() {
  local root_dir="$1"
  local manifest_content="$2"
  local config_dir="$root_dir/config"
  local manifest_path="$config_dir/skills.json"

  mkdir -p "$config_dir"

  # Remove legacy managed symlinks that would shadow skills.json and trigger
  # the $GEMINI_HOME/config/ protection boundary check on read_file.
  remove_managed_symlink "$config_dir/skills" \
    "$SKILLS_INDEX" \
    "$SKILLS_REPO" \
    "$HOME/.gemini/config/skills"
  remove_managed_symlink "$root_dir/antigravity-cli/skills" \
    "$SKILLS_REPO/pstack" \
    "$HOME/.gemini/antigravity-cli/skills"

  if [ -L "$manifest_path" ]; then
    log "Replacing symlinked manifest with regular file: $manifest_path"
    rm -f "$manifest_path"
  elif [ -d "$manifest_path" ]; then
    log_err "$manifest_path exists and is a directory. Skipping to avoid data loss."
    return 1
  fi

  local current_content=""
  if [ -f "$manifest_path" ]; then
    current_content="$(cat "$manifest_path")"
  fi

  if [ ! -f "$manifest_path" ] || [ "$current_content" != "$manifest_content" ]; then
    log "Writing Antigravity skills manifest: $manifest_path"
    local tmp_file
    tmp_file="$(mktemp "${manifest_path}.tmp.XXXXXX")"
    if printf '%s\n' "$manifest_content" > "$tmp_file"; then
      mv "$tmp_file" "$manifest_path"
    else
      rm -f "$tmp_file"
      return 1
    fi
  fi
}

# Prints the directory of every skill: top-level <name>/SKILL.md and grouped
# <group>/<name>/SKILL.md. Symlinked directories are not followed, hidden
# directories are skipped, and a skill's own subdirectories are never treated
# as skills.
list_skill_dirs() {
  find "$SKILLS_REPO" -mindepth 1 -maxdepth 3 \
    \( -type d \( -name '.*' -o -path "$SKILLS_REPO/scripts" -o -path "$SKILLS_REPO/synced" \) -prune \) \
    -o \( -type f -name SKILL.md -print \) |
    while IFS= read -r skill_md; do
      local dir parent
      dir="$(dirname "$skill_md")"
      parent="$(dirname "$dir")"
      if [ "$dir" = "$SKILLS_REPO" ]; then
        continue
      fi
      if [ "$parent" != "$SKILLS_REPO" ] && [ -f "$parent/SKILL.md" ]; then
        continue
      fi
      echo "$dir"
    done | sort
}

build_skill_index() {
  local skill_dirs="$1"
  log "Building skill index at $SKILLS_INDEX..."

  mkdir -p "$SKILLS_INDEX"

  local -A wanted=()
  local dir name
  while IFS= read -r dir; do
    name="$(basename "$dir")"
    if [ -n "${wanted[$name]:-}" ]; then
      log_err "Duplicate skill name '$name': ${wanted[$name]} and $dir. Keeping the first."
      continue
    fi
    wanted[$name]="$dir"
    ensure_symlink "$dir" "$SKILLS_INDEX/$name"
  done <<< "$skill_dirs"

  # Remove links to skills that were deleted or renamed. Real files and
  # directories (e.g. harness-managed .system/) are left alone.
  local link
  for link in "$SKILLS_INDEX"/* "$SKILLS_INDEX"/.[!.]*; do
    if [ -L "$link" ] && [ -z "${wanted[$(basename "$link")]:-}" ]; then
      log "Removing stale skill link: $link"
      rm -f "$link"
    fi
  done
}

verify_and_link_harnesses() {
  # Scan before touching the index or manifests: a failed or empty scan must not
  # prune working links or overwrite valid manifests.
  local skill_dirs
  if [ ! -d "$SKILLS_REPO" ] || ! skill_dirs="$(list_skill_dirs)"; then
    log_err "Could not scan $SKILLS_REPO for skills. Leaving the index and manifests unchanged."
    return 1
  fi
  if [ -z "$skill_dirs" ]; then
    log_err "No skills found in $SKILLS_REPO. Leaving the index and manifests unchanged."
    return 1
  fi

  build_skill_index "$skill_dirs"

  local parent_dirs manifest_content
  parent_dirs="$(list_skill_parent_dirs "$skill_dirs")"
  manifest_content="$(render_antigravity_manifest "$parent_dirs")"

  log "Verifying harness symlinks..."

  # Standard agent discovery paths
  ensure_symlink "$SKILLS_INDEX" "$HOME/.agents/skills"
  ensure_symlink "$SKILLS_INDEX" "$HOME/.claude/skills"
  ensure_symlink "$SKILLS_INDEX" "$HOME/.cursor/skills"
  ensure_symlink "$SKILLS_INDEX" "$HOME/.codex/skills"
  ensure_symlink "$SKILLS_INDEX" "$HOME/.config/opencode/skills"
  ensure_symlink "$SKILLS_REPO" "$HOME/skills"

  # Standalone Antigravity (CLI, App, IDE)
  sync_antigravity_root "$HOME/.gemini" "$manifest_content"

  # T3 Code Antigravity providers
  if [ -d "$HOME/.t3/userdata/providers/antigravity" ]; then
    for provider_dir in "$HOME/.t3/userdata/providers/antigravity"/*; do
      if [ -d "$provider_dir" ]; then
        sync_antigravity_root "$provider_dir" "$manifest_content"
      fi
    done
  fi
}

sync_git_repo() {
  if [ ! -d "$SKILLS_REPO/.git" ]; then
    log_err "Skills repository not found at $SKILLS_REPO"
    return 1
  fi

  # Check if remote origin is configured
  if ! git -C "$SKILLS_REPO" remote get-url origin >/dev/null 2>&1; then
    log "No remote 'origin' configured for $SKILLS_REPO"
    return 0
  fi

  # Attempt git fetch with timeout
  log "Fetching updates from origin..."
  if ! git -C "$SKILLS_REPO" fetch origin main --quiet 2>/dev/null; then
    log "Could not fetch from origin (offline or credentials unavailable). Skipping git update."
    return 0
  fi

  # Only fast-forward if we are currently on branch 'main'
  local current_branch
  current_branch="$(git -C "$SKILLS_REPO" branch --show-current 2>/dev/null || echo "")"

  if [ "$current_branch" = "main" ]; then
    local local_sha upstream_sha
    local_sha="$(git -C "$SKILLS_REPO" rev-parse HEAD)"
    upstream_sha="$(git -C "$SKILLS_REPO" rev-parse origin/main)"

    if [ "$local_sha" != "$upstream_sha" ]; then
      log "Updates detected. Fast-forwarding main ($local_sha -> $upstream_sha)..."
      local merge_output
      if merge_output="$(git -C "$SKILLS_REPO" merge --ff-only origin/main 2>&1)"; then
        echo "[skills-sync] Successfully fast-forwarded skills repository to origin/main."
      else
        # If untracked files block the merge, check if they are identical to origin/main
        local resolved_all=false
        local untracked_files=()
        while IFS= read -r line; do
          if [[ "$line" =~ ^[[:space:]]+(.*)$ ]]; then
            untracked_files+=("${BASH_REMATCH[1]}")
          fi
        done < <(echo "$merge_output" | sed -n '/untracked working tree files would be overwritten by merge:/,/Please move or remove/p' | grep '^[[:space:]]' || true)

        if [ ${#untracked_files[@]} -gt 0 ]; then
          resolved_all=true
          for f in "${untracked_files[@]}"; do
            local file_path="$SKILLS_REPO/$f"
            if [ -f "$file_path" ] && git -C "$SKILLS_REPO" cat-file -e "origin/main:$f" 2>/dev/null; then
              local local_hash upstream_hash
              local_hash="$(git -C "$SKILLS_REPO" hash-object "$file_path")"
              upstream_hash="$(git -C "$SKILLS_REPO" rev-parse "origin/main:$f")"
              if [ "$local_hash" = "$upstream_hash" ]; then
                log "Removing identical untracked file before merge: $f"
                rm -f "$file_path"
              else
                resolved_all=false
                break
              fi
            else
              resolved_all=false
              break
            fi
          done

          if [ "$resolved_all" = true ]; then
            if merge_output="$(git -C "$SKILLS_REPO" merge --ff-only origin/main 2>&1)"; then
              echo "[skills-sync] Successfully fast-forwarded skills repository to origin/main."
              return 0
            fi
          fi
        fi

        log_err "Could not fast-forward main (uncommitted changes or diverge). Manual resolution needed."
        while IFS= read -r line; do
          log_err "  $line"
        done <<< "$merge_output"
      fi
    else
      log "Repository is already up to date with origin/main."
    fi
  else
    log "Repository on branch '$current_branch' (not main). Skipping automatic fast-forward."
  fi
}

install_systemd_timer() {
  echo "Installing skills-sync to ~/.local/bin/skills-sync..."
  mkdir -p "$HOME/.local/bin"

  # Ensure canonical repository has scripts/sync-skills.sh
  mkdir -p "$SKILLS_REPO/scripts"
  if [ "$SCRIPT_FILE" != "$SKILLS_REPO/scripts/sync-skills.sh" ]; then
    cp "$SCRIPT_FILE" "$SKILLS_REPO/scripts/sync-skills.sh"
  fi
  chmod +x "$SKILLS_REPO/scripts/sync-skills.sh"

  ln -sfn "$SKILLS_REPO/scripts/sync-skills.sh" "$HOME/.local/bin/skills-sync"

  echo "Configuring systemd user service and timer..."
  local systemd_dir="$HOME/.config/systemd/user"
  mkdir -p "$systemd_dir"

  cat > "$systemd_dir/skills-sync.service" <<EOF
[Unit]
Description=Sync Central Skills Repository with Origin
After=network-online.target

[Service]
Type=oneshot
ExecStart=$HOME/.local/bin/skills-sync
EOF

  cat > "$systemd_dir/skills-sync.timer" <<EOF
[Unit]
Description=Run skills-sync periodically every 2 minutes

[Timer]
OnBootSec=1min
OnUnitActiveSec=2min
AccuracySec=10s

[Install]
WantedBy=timers.target
EOF

  systemctl --user daemon-reload
  systemctl --user enable --now skills-sync.timer
  echo "✓ skills-sync.timer enabled and running every 2 minutes."

  # Also install git post-merge hook in code/skills
  if [ -d "$SKILLS_REPO/.git/hooks" ]; then
    cat > "$SKILLS_REPO/.git/hooks/post-merge" << 'HOOK_EOF'
#!/usr/bin/env bash
if command -v skills-sync >/dev/null 2>&1; then
  skills-sync --skip-git
fi
HOOK_EOF
    chmod +x "$SKILLS_REPO/.git/hooks/post-merge"
    echo "✓ Git post-merge hook configured in $SKILLS_REPO."
  fi
}

show_status() {
  echo "=== Skills Repository Status ==="
  echo "Path: $SKILLS_REPO"
  if [ -d "$SKILLS_REPO/.git" ]; then
    local branch
    branch="$(git -C "$SKILLS_REPO" branch --show-current 2>/dev/null || echo "detached")"
    echo "Branch: $branch"
    echo "Latest commit: $(git -C "$SKILLS_REPO" log -1 --oneline 2>/dev/null || echo "none")"
    local diff_count
    diff_count="$(git -C "$SKILLS_REPO" rev-list --count HEAD..origin/main 2>/dev/null || echo "0")"
    echo "Commits behind origin/main: $diff_count"
  else
    echo "Not a git repository."
  fi

  echo ""
  echo "=== Skill Index ($SKILLS_INDEX) ==="
  local skill_dirs=""
  if [ ! -d "$SKILLS_REPO" ] || ! skill_dirs="$(list_skill_dirs)" || [ -z "$skill_dirs" ]; then
    echo "  ✗ Could not scan $SKILLS_REPO for skills; index status unknown."
    skill_dirs=""
  fi
  local -A expected=()
  local dir name link found=0 problems=0
  if [ -n "$skill_dirs" ]; then
    while IFS= read -r dir; do
      [ -n "$dir" ] || continue
      name="$(basename "$dir")"
      [ -z "${expected[$name]:-}" ] || continue
      expected[$name]="$dir"
      found=$((found + 1))
      link="$SKILLS_INDEX/$name"
      if [ ! -L "$link" ]; then
        problems=$((problems + 1))
        echo "  ✗ $name (not indexed)"
      elif [ "$(readlink "$link")" != "$dir" ]; then
        problems=$((problems + 1))
        echo "  ✗ $name -> $(readlink "$link") (expected $dir)"
      fi
    done <<< "$skill_dirs"
    for link in "$SKILLS_INDEX"/* "$SKILLS_INDEX"/.[!.]*; do
      if [ -L "$link" ] && [ -z "${expected[$(basename "$link")]:-}" ]; then
        problems=$((problems + 1))
        echo "  ✗ $(basename "$link") -> $(readlink "$link") (stale)"
      fi
    done
    echo "  Skills in repository: $found, index problems: $problems"
    if [ "$problems" != 0 ]; then
      echo "  Run $(basename "$0") --skip-git to rebuild the index."
    fi
  fi

  echo ""
  echo "=== Harness Symlink Status ==="
  local paths=(
    "$HOME/.agents/skills"
    "$HOME/.claude/skills"
    "$HOME/.cursor/skills"
    "$HOME/.codex/skills"
    "$HOME/.config/opencode/skills"
  )

  for p in "${paths[@]}"; do
    if [ -L "$p" ]; then
      echo "  ✓ $p -> $(readlink "$p")"
    elif [ -e "$p" ]; then
      echo "  ! $p (regular directory/file, not symlink)"
    else
      echo "  ✗ $p (missing)"
    fi
  done

  echo ""
  echo "=== Antigravity Manifest Status ==="
  local expected_manifest=""
  if [ -n "$skill_dirs" ]; then
    local parent_dirs
    parent_dirs="$(list_skill_parent_dirs "$skill_dirs")"
    expected_manifest="$(render_antigravity_manifest "$parent_dirs")"
  fi

  local agy_roots=("$HOME/.gemini")
  if [ -d "$HOME/.t3/userdata/providers/antigravity" ]; then
    for provider_dir in "$HOME/.t3/userdata/providers/antigravity"/*; do
      if [ -d "$provider_dir" ]; then
        agy_roots+=("$provider_dir")
      fi
    done
  fi

  local agy_root manifest_path legacy_link
  for agy_root in "${agy_roots[@]}"; do
    manifest_path="$agy_root/config/skills.json"
    if [ -L "$manifest_path" ]; then
      echo "  ! $manifest_path (symlink; run $(basename "$0") --skip-git to write regular file)"
    elif [ ! -f "$manifest_path" ]; then
      echo "  ✗ $manifest_path (missing)"
    elif [ -z "$expected_manifest" ]; then
      echo "  ? $manifest_path (exists; scan failed so contents not verified)"
    elif [ "$(cat "$manifest_path")" != "$expected_manifest" ]; then
      echo "  ! $manifest_path (out of date; run $(basename "$0") --skip-git to update)"
    else
      echo "  ✓ $manifest_path"
    fi

    legacy_link="$agy_root/config/skills"
    if [ -L "$legacy_link" ]; then
      echo "  ! $legacy_link -> $(readlink "$legacy_link") (symlink shadows skills.json and triggers boundary error)"
    fi
  done

  echo ""
  echo "=== Background Timer Status ==="
  if systemctl --user is-active skills-sync.timer >/dev/null 2>&1; then
    echo "  ✓ skills-sync.timer is active and enabled"
  else
    echo "  ✗ skills-sync.timer is inactive (run $(basename "$0") --install to enable)"
  fi
}

main() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --install)
        install_systemd_timer
        exit 0
        ;;
      --status)
        show_status
        exit 0
        ;;
      --skip-git)
        SKIP_GIT=true
        shift
        ;;
      -v|--verbose)
        VERBOSE=true
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        log_err "Unknown option: $1"
        usage
        exit 1
        ;;
    esac
  done

  if [ "$SKIP_GIT" = false ]; then
    sync_git_repo
  fi
  verify_and_link_harnesses
}

main "$@"
