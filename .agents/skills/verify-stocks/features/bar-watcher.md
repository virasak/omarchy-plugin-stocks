# Bar watcher

The bar watcher displays pinned US stocks and indices in the Omarchy top bar (or a compact icon on vertical bars), lets the user cycle display formats and active symbols, and exposes a neutralized hover tooltip.

## Sub-features

- `bar-pinned` displays up to 4 pinned symbols separated by spaces, falling back to the active symbol when none are pinned.
- `bar-mode-cycle` cycles `barMode` through `full` (`arrow label $price (pct)`), `compact` (`arrow label pct`), and `price` (`arrow label $price`).
- `bar-scroll` cycles `activeSymbol` forward and backward across the watchlist on wheel scroll.
- `bar-tooltip` shows the active symbol name, symbol, and action hint with markup characters neutralized.
- `bar-preview` renders synthetic quotes when `demoSymbol`, `demoPrice`, or `demoChangePercent` are passed via `bar-look --set`.

## How to get to it (user POV)

- Read the pinned ticker readout in the Omarchy top bar.
- Hover over the widget button to view the tooltip (`<name> (<symbol>) · Click for watchlist · Scroll to switch · Right-click to refresh`).
- Middle-click the bar button to cycle `barMode` (`full` -> `compact` -> `price` -> `full`).
- Scroll the mouse wheel over the bar button to switch `activeSymbol`.
- Right-click the bar button to trigger an immediate quote refresh.

## Driving it with verify-stocks.sh

Preconditions:

- `verify-stocks.sh doctor` passes with active Hyprland DPMS and reachable Yahoo Finance `/v7/finance/spark`.
- No custom `stocks.json` is seeded unless testing a custom pinned set.

- **Validate formatting logic.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh validate`. `node test.js` passes bar label neutralization checks and `omarchy plugin validate` exits `0`.
- **Cycle bar modes.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh drive bar-modes`. `state.json` reports `initialFull`, `cycledCompact`, `cycledPrice`, and `cycledBackFull` all `true`. Proof directory contains `bar-full.png`, `bar-compact.png`, `bar-price.png`, and `bar.png` showing distinct widths and labels.
- **Inspect cold-start bar readout.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh drive cold-start`. `bar.png` renders live pinned tickers (`NVDA`, `ANT`) and `state.json` records non-empty `barText` and `tooltipString`.
- **Preview synthetic quote.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh bar-look --set demoSymbol=AAPL --set demoPrice=215.4 --set demoChangePercent=1.8 --out /tmp/stocks-bar-demo.png`. The 2x screenshot renders `AAPL $215.40 (+1.80%)` with no QML warnings or zero implicit size errors.

## Gotchas

- `bar-look` wraps `omarchy agent look plugin`, which does not fetch with a full `PluginBarApi` popup host; use `drive` to verify live `PopupCard` behavior.
- When `demoSymbol` or `demoPrice` is set, `barText` shows only the demo active item instead of pinned symbols, and metadata hydration skips `saveState()`.
- `barMode` persists to `stocks.json` on every cycle; `drive bar-modes` finishes back on `full`.
- On vertical bars (`bar.vertical === true`), `barText` collapses to the single glyph `󰞱`.
