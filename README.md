# Central Agent Skills Repository

This repository holds central skills loaded dynamically across all AI coding assistants and models, including **T3 Code**, **Antigravity (Gemini)**, **Claude Code**, **Cursor**, **Codex**, and **OpenCode**.

## Directory Layout

Each skill has its own subdirectory containing a `SKILL.md` file:

```text
skills/
├── effect/
│   ├── SKILL.md
│   └── references/
├── effect-service-design/
│   ├── SKILL.md
│   ├── LICENSE
│   ├── agents/
│   └── references/
├── frontend/
│   ├── frontend-design/
│   │   ├── SKILL.md
│   │   └── LICENSE.txt
│   ├── animate/
│   ├── animation-performance/
│   └── <frontend-skill>/
└── <new-skill>/
    └── SKILL.md
```

The `effect-service-design/` skill comes from [dmmulroy/skills at commit 8603380](https://github.com/dmmulroy/skills/tree/8603380821fee6a77c82639f364ce8fe4f5a92be/effect-service-design).
It includes the audit reference, agent metadata, and [upstream MIT license](effect-service-design/LICENSE).

The `frontend/frontend-design/` skill comes from [anthropics/skills at commit ca45fc4](https://github.com/anthropics/skills/tree/ca45fc496a3436251f191354091d557da31c15b5/skills/frontend-design).
It includes the unchanged skill instructions and [upstream Apache 2.0 license](frontend/frontend-design/LICENSE.txt).

The other 18 skills in `frontend/` come from [emilkowalski/skills at commit 715c180](https://github.com/emilkowalski/skills/tree/715c1807e08c497cfd1dc4feb450a2a3300ef2a9/skills). They include their supporting files and [upstream MIT license](frontend/LICENSE). They were installed with `npx skills@latest add emilkowalski/skills --skill '*' --agent codex --copy -y` and copied into `frontend/`, with local corrections to the Swift callback guidance and TypeScript stagger example. `frontend/fix-layout-shift/` was added from [emilkowalski/skills at commit f2a50de](https://github.com/emilkowalski/skills/tree/f2a50de0df80919bea4a498af1c7d2b38bce5ebf/skills/fix-layout-shift).

Frontend skills live directly in `frontend/`, alongside the separately sourced `frontend-design` skill.

## Adding a New Skill

1. Create a directory for your skill:
   ```bash
   mkdir -p <skill-name>
   ```
2. Create `<skill-name>/SKILL.md` with YAML frontmatter:
   ```markdown
   ---
   name: <skill-name>
   description: One-sentence description of what this skill does.
   user-invocable: true
   ---

   Instructions and context for the agent when this skill is invoked...
   ```
3. Commit and push:
   ```bash
   git add <skill-name>
   git commit -m "feat: add <skill-name> skill"
   git push
   ```

## Automatic Sync

To ensure new skills are automatically pulled and made immediately available across all AI harnesses (T3 Code, Claude Code, Cursor, Codex, OpenCode, Gemini):

1. **Install the background sync timer & CLI link:**
   ```bash
   ./scripts/sync-skills.sh --install
   ```
   This does the following:
   - Symlinks `skills-sync` into `~/.local/bin/skills-sync`
   - Installs a systemd user timer (`skills-sync.timer`) that checks `origin/main` every 2 minutes and fast-forwards `main` in `~/code/skills`
   - Configures a git `post-merge` hook so local merges automatically rebuild the skill index and verify harness symlinks

2. **Check status anytime:**
   ```bash
   skills-sync --status
   ```

3. **Manual sync:**
   ```bash
   skills-sync
   ```

## Global Provider Links

Harnesses only discover skills one level deep, but this repository groups some skills (`pstack/`, `frontend/`). Each sync rebuilds a flat index at `~/.local/share/skills-index` with one symlink per skill, top-level or grouped, and removes links to deleted skills. Group skills freely; no top-level symlinks are needed. Skill names must be unique across groups.

The index is symlinked to the following discovery paths:
- **Claude Code:** `~/.claude/skills`
- **Cursor:** `~/.cursor/skills`
- **OpenAI Codex:** `~/.codex/skills`
- **OpenCode:** `~/.config/opencode/skills`
- **Standard Agent Skills:** `~/.agents/skills`
- **Convenience Link:** `~/skills` -> `~/code/skills` (the repository itself)

**T3 Code / Antigravity** enforces a system protection boundary on `$GEMINI_HOME/config/` that blocks `read_file` whenever a symlink under `config/skills` resolves outside `config/skills/`. Instead of symlinking `config/skills`, each sync writes a native Antigravity discovery manifest listing the repository's skill parent directories (`~/code/skills`, `~/code/skills/frontend`, `~/code/skills/pstack`, and any future groups) directly to:
- `~/.gemini/config/skills.json`
- `~/.t3/userdata/providers/antigravity/*/config/skills.json`
