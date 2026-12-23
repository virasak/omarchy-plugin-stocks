# Watchlist popup

Clicking the bar widget opens a `PopupCard` showing the US market session status, range selector (`1D`, `5D`, `1M`), a hero card with intraday `Sparkline` and `HIGH`/`LOW`/`PREV` stats, and clickable watchlist rows with pin checkboxes and chart buttons.

## Sub-features

- `popup-header` displays `US Stocks`, live market status (`MARKET OPEN`, `PRE-MARKET`, `AFTER HOURS`, `MARKET CLOSED`), range pills (`1D`, `5D`, `1M`), and refresh button.
- `popup-hero` displays the active symbol's `shortLabel`, hydrated `name`, price, signed change/percent, `Sparkline`, and `HIGH`/`LOW`/`PREV` values.
- `popup-ranges` switches `range` between `1d` (`5m`), `5d` (`15m`), and `1mo` (`1d`), persists to `stocks.json`, and refetches quotes and sparkline points.
- `popup-rows` lists each watchlist symbol with pin toggle checkbox, name, mini `Sparkline`, price, percent badge, and external Yahoo Finance chart button.
- `popup-source` displays a subtle clickable Yahoo Finance credit link in the popup footer that opens `https://finance.yahoo.com`.

## How to get to it (user POV)

- Left-click the bar widget to toggle the watchlist popup open or closed.
- Click `1D`, `5D`, or `1M` in the popup header to change the chart and change-percent timeframe.
- Click the refresh button (`󰑐`) in the popup header to refetch quotes immediately.
- Click a watchlist row to select it as `activeSymbol` in the hero card.
- Click a row's checkbox to pin or unpin it from the top bar.
- Click a row's chart button (`󰏌`) to open Yahoo Finance in the browser.
- Click the `Data by Yahoo Finance` link at the bottom of the popup to open `https://finance.yahoo.com`.

## Driving it with verify-stocks.sh

Preconditions:

- `verify-stocks.sh doctor` passes with active Hyprland DPMS and reachable Yahoo Finance `/v7/finance/spark`.
- Default state starts with `range: "1d"`.

- **Switch ranges live.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh drive popup-ranges`. `state.json` records `initialQuotesLoaded`, `range5dLoaded`, and `range1moLoaded` all `true`, with `range: "1mo"`. Proof directory contains `popup-1d.png`, `popup-5d.png`, `popup-1mo.png`, and `bar.png`.
- **Confirm range persistence.** Inspect `stocks.json` inside the `popup-ranges` proof directory. `"range"` equals `"1mo"`.
- **Verify cold-start popup layout.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh drive cold-start`. `popup.png` displays the styled `PopupCard` border, header, hero card with `Sparkline`, stats row, and watchlist rows.

## Gotchas

- `PopupCard` aliases `contentItem` to `contentHolder.children` (a list, not an `Item`); `verify-stocks.sh` grabs `contentItem[0].parent.parent` (the styled `BorderSurface` card) to include background, border, and padding.
- `PopupCard` uses a `180ms` open animation and `HyprlandFocusGrab` in `click` mode; clicking elsewhere on the desktop while `drive` runs can dismiss the popup before `grabPopup` runs (recorded in `state.json` `.notes`).
- Offscreen rendering cannot load `PopupCard`; `drive` refuses to run when Hyprland DPMS is off.
- `Sparkline` is a QML `Canvas`, so `popup-ranges` waits extra timer ticks after `lastFetchMs` advances so the redrawn line appears in the PNG.
