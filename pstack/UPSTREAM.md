# Upstream snapshot

Source: https://github.com/cursor/plugins/tree/4d5593ed7f5d978ab643800443aad3d8c131d289/pstack/skills

Synced through `4d5593ed7f5d978ab643800443aad3d8c131d289` on 2026-11-29, including PRs #1324, #1326, and #1366. The previous sync was `7a583913eb1b8d1a0ee76753d1a2cf072e7b54f9`.

Local adapters use T3 delegation, thread history, scheduling, PR watches, secrets, and inline rendering. Model roles remain in project `pstack-models.md` or global `~/.agents/pstack-models.md`. Native T3 PR watches and worktree tools replace upstream's watch-pr scripts and Cursor transcript auditor; upstream deleted the plan checker, so no scripts are bundled from that tool directory. Local agent briefs and T3-specific references are retained, and `poteto-mode/worker.md` is passed to delegates the same way upstream passes it to Cursor subagents. Origin, `/loop`, `cursor-team-kit`, and Cursor's Task tool are not copied. Upstream's Cursor model slugs (Fable, Opus, Gemini) are not copied; `setup-pstack` maps their role defaults and effort levels (capped at xhigh) onto whatever `orchestrator_capabilities` reports.
