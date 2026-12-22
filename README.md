# US Stocks (`virasak.stocks`)

An Omarchy shell bar plugin that monitors US stocks, ETFs, and indices with live prices, percent changes, and intraday/multi-day sparklines.

![Bar Widget](screenshots/bar.png)

| Watchlist Popup | Edit Mode |
| --- | --- |
| ![Watchlist Popup](screenshots/popup.png) | ![Edit Mode](screenshots/edit-mode.png) |

## Features

- **Top Bar Watcher**: Pin one or more symbols directly to the Omarchy status bar (defaults to the `center` section).
- **Interactive Watchlist Popup**:
  - Live US market session indicator (`MARKET OPEN`, `PRE-MARKET`, `AFTER HOURS`, `MARKET CLOSED`).
  - Hero card with high, low, previous close, and smooth Canvas sparkline.
  - Timeframe selector (`1D`, `5D`, `1M`).
  - Clickable Yahoo Finance chart link (`󰏌`) in each row.
  - Checkbox to pin/unpin symbols on the top bar.
  - **Edit Mode**: Click **Edit** to drag-reorder rows (`󰇝`), remove symbols (`✕`), or add new tickers via Yahoo Finance search.
- **Bar Mouse Actions**:
  - **Left-click**: Toggle watchlist popup.
  - **Middle-click**: Cycle bar display mode (`full`, `compact`, `price`).
  - **Right-click**: Refresh quotes immediately.
  - **Scroll wheel**: Cycle active symbol.

## Installation

```bash
omarchy plugin add https://github.com/virasak/omarchy-plugin-stocks --enable --yes
```

Or manually clone into `~/.config/omarchy/plugins/virasak.stocks`:

```bash
git clone https://github.com/virasak/omarchy-plugin-stocks ~/.config/omarchy/plugins/virasak.stocks
omarchy-shell shell rescanPlugins
omarchy bar put virasak.stocks --after omarchy.clock
```

## Testing & Validation

```bash
node test.js
omarchy plugin validate .
omarchy agent look plugin .
```
