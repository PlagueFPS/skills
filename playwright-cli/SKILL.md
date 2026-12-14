---
name: playwright-cli
description: Drive a real browser (Chromium, WebKit/Safari engine, or Firefox) from the terminal with `playwright-cli` to verify UI changes, interactive states, mobile layouts, and WebKit quirks. Use when testing a running web app, inspecting button/loading/error states, or checking Safari/mobile rendering.
---

# Browser Testing with `playwright-cli`

Use `playwright-cli` to verify UI behavior and visual states in a real browser without bloating context.

## When to use `playwright-cli`

- Verifying interactive UI: clicks, forms, modals, keyboard navigation, hover/focus/active states, and error/loading states.
- Checking **WebKit (Safari engine)** or **mobile emulation** (`--browser=webkit`, `--device`, `--mobile`).
- Inspecting runtime console errors, failed network requests, computed styles, or layout issues.
- Capturing screenshots, videos, or traces to confirm a fix.

## When NOT to use `playwright-cli`

- **Repo has a dedicated verification or screenshot skill** (e.g. `ui-screenshots`) — use that instead.
- **Shared browser session is needed** — if the task requires reusing the user's already-logged-in tab, completing 2FA/CAPTCHAs, or co-browsing live, use the harness's shared preview browser (e.g. `preview_*`) or ask the user.
- **Permanent regression coverage** — prefer adding a test to the project's `@playwright/test` suite instead of relying only on one-off CLI checks.
- **Non-UI changes** — skip browser testing when unit, type, or build checks already cover the change.

## Core workflow

Always use a named session (`-s=<name>`) when running multiple browsers/viewports or to avoid colliding with another session, and close it when finished.

```bash
playwright-cli -s=app open http://localhost:5173
playwright-cli -s=app snapshot                 # inspect interactive refs (e.g. e12)
playwright-cli -s=app click e12
playwright-cli -s=app screenshot /tmp/after.png
playwright-cli -s=app console error            # check for runtime errors
playwright-cli -s=app close
```

After taking a screenshot, read the image file directly to visually verify layout, spacing, and states rather than assuming from DOM text alone.

## Testing specific targets & states

- **WebKit (Safari engine) + mobile:**
  ```bash
  playwright-cli -s=ios open http://localhost:5173 --browser=webkit --device="iPhone 15"
  # or generic mobile (iPhone 17 on WebKit, Pixel 10 on Chromium):
  playwright-cli -s=ios open http://localhost:5173 --browser=webkit --mobile
  ```
  *Note: Linux/WSL WebKit catches most Safari CSS/JS/layout bugs, but does not emulate iOS browser chrome (`dvh` address-bar resize, iOS keyboard, safe-area insets, or native touch momentum). Flag those as unverified on real iOS hardware when relevant.*

- **Button feedback (hover, focus, active):**
  Use `hover <ref>`, `press Tab`, or `mousedown` before `screenshot` to confirm visual feedback states.

- **Loading & error states:**
  Hold or stub network requests with `route <pattern>` (or `run-code`) so transient spinners/skeletons stay on screen long enough to screenshot and inspect, then `unroute`.

- **Animations & transitions:**
  Capture motion with `video-start /tmp/flow.webm` → perform actions → `video-stop`, or verify reduced motion via `set-reduced-motion reduce`.

- **Themes & media:**
  Use `set-color-scheme dark` / `light`, `set-contrast more`, and `resize <w> <h>` to test responsive and theme variants.

## Hygiene

- Save temporary screenshots, videos, and traces to `/tmp` (not the repo working tree) unless the user asked to keep them.
- Always run `playwright-cli -s=<name> close` (or `close-all`) before finishing so background browser sessions don't linger.
- Run `playwright-cli --help` or `playwright-cli <command> --help` if unsure of a flag.
