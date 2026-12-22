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

## Removal

```bash
omarchy plugin remove virasak.stocks
```

To also remove saved watchlist settings:

```bash
rm -f ~/.local/state/omarchy/settings/stocks.json
```

## External Dependencies & Network Access

- `curl` (used to fetch quotes and ticker search results with timeouts and response-size limits)
- A Nerd Font (e.g. `JetBrainsMono Nerd Font`) for bar and action icons
- **Network endpoints**:
  - `https://query1.finance.yahoo.com/v7/finance/spark` (fallback: `query2.finance.yahoo.com`) — returns quotes, sparklines, and symbol metadata in one request; refreshed every 60 seconds during US pre-market, regular, and after-hours sessions, and every 5 minutes when closed
  - `https://query2.finance.yahoo.com/v1/finance/search` — queried only when typing in the add-ticker search box
  - Clicking a row's chart button opens `https://finance.yahoo.com/chart/<ticker>` in your default browser
- Local state is stored in `~/.local/state/omarchy/settings/stocks.json` and does not overwrite Omarchy configuration files.

## Testing & Validation

```bash
node test.js
omarchy plugin validate .
omarchy agent look plugin .
```

## License

Licensed under the [MIT License](LICENSE).
