# US Stocks (`virasak.stocks`)

An Omarchy shell bar plugin that monitors US stocks, ETFs, and indices with live prices, percent changes, and intraday/multi-day sparklines.

## Features

- **Top Bar Watcher**: Pin one or more symbols (defaults to `NVDA` and `ANT`) directly to the Omarchy status bar.
- **Interactive Watchlist Popup**:
  - Live US market session indicator (`MARKET OPEN`, `PRE-MARKET`, `AFTER HOURS`, `MARKET CLOSED`).
  - Hero card with high, low, previous close, and smooth Canvas sparkline.
  - Timeframe selector (`1D`, `5D`, `1M`).
  - Inline ticker/company search powered by Yahoo Finance.
  - Pin (`󰐃`) or remove (`✕`) any symbol in the watchlist.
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
omarchy bar put virasak.stocks --after omarchy.weather
```

## Testing & Validation

```bash
node test.js
omarchy plugin validate .
omarchy agent look plugin .
```
