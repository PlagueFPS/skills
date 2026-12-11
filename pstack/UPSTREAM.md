# Upstream snapshot

Source: https://github.com/cursor/plugins/tree/aa9d1dfec8a1e0a24e6cd71fb4f85d8ce66e75cb/pstack/skills

Synced through `aa9d1dfec8a1e0a24e6cd71fb4f85d8ce66e75cb` on 2026-12-11, including PRs #1389 and #1422. The previous sync was `4d5593ed7f5d978ab643800443aad3d8c131d289`.

Local adapters use T3 delegation, thread history, scheduling, PR watches, secrets, and inline rendering. Model roles remain in project `pstack-models.md` or global `~/.agents/pstack-models.md`. Native T3 PR watches and worktree tools replace upstream's watch-pr scripts and Cursor transcript auditor; upstream deleted the plan checker, so no scripts are bundled from that tool directory. Local agent briefs and T3-specific references are retained, and `poteto-mode/worker.md` is passed to delegates the same way upstream passes it to Cursor subagents. Origin, `/loop`, `cursor-team-kit`, and Cursor's Task tool are not copied. Upstream's Cursor model slugs (Fable, Opus, Gemini) are not copied; `setup-pstack` maps their role defaults and effort levels (capped at xhigh) onto whatever `orchestrator_capabilities` reports.
