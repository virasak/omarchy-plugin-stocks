# US Stocks verification map

This directory is the maintained source for verifying the user-facing behavior of `virasak.stocks` ("US Stocks"). Read this index before driving the plugin, then follow the matching feature file as the recipe.

## Baseline preconditions

- Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh doctor` and require `OK` on required repo files, tools, Omarchy UI files, Hyprland DPMS, and Yahoo Finance `/v7/finance/spark` reachability.
- Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh validate` to confirm `node test.js` and `omarchy plugin validate` both exit `0`.
- Every `drive` run uses an isolated scratch `HOME=/tmp/stocks-verify-work-<RUN_ID>/home` so `~/.local/state/omarchy/settings/stocks.json` is never touched.
- Leave the user's running Omarchy shell untouched; launch only scratch `quickshell -p /tmp/stocks-verify-work-*` instances via `verify-stocks.sh`.
- Active display DPMS is required for `PopupCard` rendering and screenshots.

## Driving conventions

- Start every recipe from default cold state unless its preconditions specify `--seed`.
- Treat every command as literal; keep scenario names and flags unchanged.
- Verify user-visible state through screenshots (`bar*.png`, `popup*.png`) together with `state.json` and the persisted `stocks.json`.
- Use `bar-look --set ...` only for quick bar-strip layout checks; use `drive` for popup, state, and live-fetch verification.
- Run `verify-stocks.sh cleanup` only if a killed or interrupted run left `/tmp/stocks-verify-work-*` behind; never remove `/tmp/stocks-verify-proof-*` proof directories.

## Proof and skip reporting

- Capture both the resulting visual state (`bar.png`, `popup.png`, or scenario-specific PNGs) and the structured state (`state.json`, `stocks.json`, `quickshell.log`).
- Assert both in-memory widget state (`state.json` `.assertions`) and persisted state (`stocks.json`) for mutations and metadata hydration.
- Include the scenario name and proof directory path with every reported result.
- Report an unreachable path (for example, DPMS off or Yahoo unreachable) with the attempted command and unmet precondition.
- Never report a skipped scenario as verified through `test.js` or `bar-look` alone.

## Feature entry contract

Each feature file starts with an H1 title and one paragraph describing the user-visible behavior. It then uses exactly four H2 sections in this order:

1. `Sub-features` lists short IDs with one line for each behavior.
2. `How to get to it (user POV)` lists every user entry point.
3. `Driving it with verify-stocks.sh` starts with `Preconditions:` and uses labeled bullets that pair each action with an exact command and observable result.
4. `Gotchas` lists traps that can waste or invalidate a verification run.

Keep entries focused on user paths, stable widget handles, required state, commands, and observable proof.

## Features

- [Bar watcher](./bar-watcher.md) covers pinned ticker display, bar modes (`full`, `compact`, `price`), tooltip text, scroll switching, and preview overrides.
- [Watchlist popup](./watchlist-popup.md) covers opening the `PopupCard`, market status header, hero card with `Sparkline`, `1D`/`5D`/`1M` range switching, and watchlist rows.
- [Metadata hydration](./metadata-hydration.md) covers cold-start name hydration from Yahoo Finance `/v7/finance/spark` and preserving user-customized names and short labels.
- [Edit and reorder](./edit-and-reorder.md) covers entering `popupMode: "edit"`, reordering rows, pinning/removing guards, and persisted order.
- [Ticker search](./ticker-search.md) covers `+ Add ticker`, inline Yahoo search, result filtering, and adding or cancelling tickers.
