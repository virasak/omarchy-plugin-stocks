# US Stocks (`virasak.stocks`)

An Omarchy shell bar plugin that monitors US stocks, ETFs, and indices with live prices, percent changes, and intraday or multi-day sparklines.

![Bar Widget](screenshots/bar.png)

| Watchlist Popup | Edit Mode |
| --- | --- |
| ![Watchlist Popup](screenshots/popup.png) | ![Edit Mode](screenshots/edit-mode.png) |

## Features

- **Top Bar Watcher** pins one or more symbols directly to the Omarchy status bar (defaults to the `center` section).
- **Interactive Watchlist Popup** shows live US market session state (`MARKET OPEN`, `PRE-MARKET`, `AFTER HOURS`, `MARKET CLOSED`), a hero card with high/low/previous close and Canvas sparkline, `1D`/`5D`/`1M` timeframe chips, Yahoo Finance chart links (`󰏌`), pin checkboxes, a scrollable watchlist, and a clickable Yahoo Finance source credit link in the footer.
- **Edit Mode** lets you drag-reorder rows (`󰇝`), remove symbols (`✕`), or add tickers via Yahoo Finance search.
- **Bar Mouse Actions** support left-click to toggle the popup, middle-click to cycle bar display mode (`full`, `compact`, `price`), right-click to refresh quotes, and scroll wheel to cycle the active symbol.

## Installation

```bash
omarchy plugin add https://github.com/virasak/omarchy-plugin-stocks --enable --yes
```

Or clone manually into `~/.config/omarchy/plugins/virasak.stocks`:

```bash
git clone https://github.com/virasak/omarchy-plugin-stocks ~/.config/omarchy/plugins/virasak.stocks
omarchy-shell shell rescanPlugins
omarchy bar put virasak.stocks --after omarchy.clock
```

## Configuration

The plugin exposes two settings in `~/.config/omarchy/shell.json` under its bar layout entry.

```json
{
  "id": "virasak.stocks",
  "autoRefresh": true,
  "refreshSeconds": 60
}
```

- `autoRefresh` (`boolean`, default `true`) controls periodic background refreshes. Set to `false` to fetch only when you click or trigger a manual refresh.
- `refreshSeconds` (`number`, default `60`, clamped to `30`–`3600`) sets the polling interval during US pre-market, regular, and after-hours sessions. When the market is closed, the plugin polls every 5 minutes.

## Removal

```bash
omarchy plugin remove virasak.stocks
```

To also remove saved watchlist state:

```bash
rm -f ~/.local/state/omarchy/settings/stocks.json
```

## External Dependencies & Network Access

- `curl` fetches quotes and search results over HTTPS with `--proto '=https'`, `--proto-redir '=https'`, connect/max timeouts, and response-size limits.
- A Nerd Font (for example `JetBrainsMono Nerd Font`) renders bar and action icons.
- **Network endpoints** queried by the plugin:
  - `https://query1.finance.yahoo.com/v7/finance/spark` (fallback `query2.finance.yahoo.com`) returns quotes, sparklines, and symbol metadata in one request
  - `https://query2.finance.yahoo.com/v1/finance/search` (only while typing in the add-ticker search box)
  - `https://finance.yahoo.com/chart/<ticker>` (opened in your default browser when clicking a row's chart button)
  - `https://finance.yahoo.com` (opened in your default browser when clicking the popup footer credit link)
- Local watchlist state is stored atomically in `~/.local/state/omarchy/settings/stocks.json` and does not overwrite Omarchy configuration files.

## Testing & Validation

```bash
./scripts/check.sh
```

You can also run individual checks:

```bash
node test.js
omarchy plugin validate .
omarchy agent look plugin .
```

## License

Licensed under the [MIT License](LICENSE).
