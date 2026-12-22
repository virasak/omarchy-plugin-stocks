---
name: verify-stocks
description: Verify the virasak.stocks Omarchy shell bar widget, PopupCard watchlist, and Model.js logic using isolated Quickshell runs, regression tests, and proof artifacts.
---

# verify-stocks

Project-local verification harness for `virasak.stocks` ("US Stocks"), an Omarchy `bar-widget` plugin (`BarWidget.qml`, `PopupCard`, `Sparkline.qml`, `Model.js`).

Read [features/README.md](./features/README.md) before driving scenarios so each run covers the right entry points, assertions, and gotchas.

## Launch

Run everything through `.agents/skills/verify-stocks/scripts/verify-stocks.sh`. Every `drive` run creates a fresh scratch directory under `/tmp/stocks-verify-work-<RUN_ID>` with:

- Isolated `HOME=/tmp/stocks-verify-work-<RUN_ID>/home` so `Quickshell.env("HOME") + "/.local/state/omarchy/settings/stocks.json"` never touches the real user state.
- Symlinked `.config/omarchy` and `.local/share` inside the scratch `HOME` (never inside the repo) so live theme colors and fonts render accurately.
- A generated Quickshell `shell.qml` host instantiating a real `PluginBarApi` and loading `BarWidget.qml` in a floating, unfocused Hyprland window (`hl.dsp.exec_cmd`).

## Doctor

Check repo files, git branch/commit, required tools, Omarchy UI files, Hyprland DPMS status, and read-only Yahoo Finance `/v7/finance/spark` reachability:

```bash
.agents/skills/verify-stocks/scripts/verify-stocks.sh doctor
```

`doctor` exits non-zero if any required check fails.

## Drive

Run unit checks and plugin validation first:

```bash
.agents/skills/verify-stocks/scripts/verify-stocks.sh validate
```

Quick bar-strip screenshot (supports preview `--set` overrides on `demoSymbol`, `demoPrice`, `demoChangePercent`):

```bash
.agents/skills/verify-stocks/scripts/verify-stocks.sh bar-look
.agents/skills/verify-stocks/scripts/verify-stocks.sh bar-look --set demoSymbol=AAPL --set demoPrice=215.4 --set demoChangePercent=1.8 --out /tmp/stocks-bar.png
```

Run an isolated live Quickshell scenario:

```bash
.agents/skills/verify-stocks/scripts/verify-stocks.sh drive <scenario> [--proof-dir <dir>] [--seed <stocks.json>]
```

Supported scenarios:

- `cold-start` — default watchlist fetch, metadata hydration, `bar.png`, and `popup.png`.
- `bar-modes` — cycles `barMode` across `full`, `compact`, `price`, and back to `full`, capturing `bar-full.png`, `bar-compact.png`, `bar-price.png`, and `bar.png`.
- `popup-ranges` — opens `PopupCard`, switches `range` across `1d`, `5d`, and `1mo`, capturing `popup-1d.png`, `popup-5d.png`, `popup-1mo.png`, and `bar.png`.
- `edit-reorder` — opens `PopupCard`, enters `editMode`, calls `moveTicker(0, 1)`, asserts swap, and captures `popup-edit.png`, `popup.png`, and `bar.png`.
- `ticker-search` — opens `PopupCard`, enters `editMode`, calls `startAdding()`, fills the search `TextField` with `AMZN`, calls `runSearch()`, asserts non-empty `searchResults`, and captures `popup.png` and `bar.png`.
- `custom-preserve` — seeds custom `^IXIC` (`name: "Nasdaq"`, `shortLabel: "NDX"`) alongside bare `NVDA`, asserts custom labels stay intact while `NVDA` hydrates, and captures `bar.png` and `popup.png`.

## Evidence

Each `drive` run writes proof artifacts to `/tmp/stocks-verify-proof-<scenario>-<RUN_ID>` (or `--proof-dir`):

- `bar.png`, `popup.png`, and scenario-specific captures (e.g. `bar-full.png`, `popup-5d.png`, `popup-edit.png`).
- `state.json` — widget snapshot (`scenario`, `stateFilePath`, `quotesCount`, `symbols`, `activeSymbol`, `range`, `barMode`, `barText`, `tooltipString`, `popupOpen`, `editMode`, `addingSymbol`, `searchResultsCount`, `searchResultSymbols`, `fetchFailed`, `assertions`, `notes`).
- `stocks.json` — persisted isolated state copied from the scratch `HOME`.
- `quickshell.log` — full Quickshell stdout/stderr from the run.

`drive` exits non-zero on timeout, missing `VERIFY_DONE`, any `VERIFY_ERROR`, any `WARN|ERROR` matching the repo root, or any `false` entry in `state.json` `.assertions`. It also notes if the host user's `~/.local/state/omarchy/settings/stocks.json` SHA-256 changed during the run.

## Cleanup

Remove leftover scratch work directories and stop only `quickshell -p /tmp/stocks-verify-work-*` processes:

```bash
.agents/skills/verify-stocks/scripts/verify-stocks.sh cleanup
```

Proof directories under `/tmp/stocks-verify-proof-*` are never deleted by `cleanup` or the `EXIT` trap. Never run `killall quickshell` or kill processes outside `/tmp/stocks-verify-work-*`.

## Helpers

- `scripts/verify-stocks.sh` — single CLI entry point (`doctor`, `validate`, `bar-look`, `drive`, `cleanup`).
- `features/` — user-facing verification map and per-feature recipes.
