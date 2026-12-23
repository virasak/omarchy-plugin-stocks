# Ticker search

Inside edit mode, `+ Add ticker` opens an inline search field backed by Yahoo Finance `/v1/finance/search`, filters results to supported quote types not already in the watchlist, and lets the user add a ticker or cancel.

## Sub-features

- `search-open` shows the `TextField` with placeholder `Add ticker or company (e.g. AMZN, SPY)...` and focuses it after clearing any previous query.
- `search-query` debounces typing by `280ms` and queries `query2.finance.yahoo.com/v1/finance/search`.
- `search-filter` keeps up to 6 `EQUITY`, `ETF`, or `INDEX` matches not already present in `symbols`, neutralizing markup in name and exchange strings.
- `search-commit` adds the selected match (click or Return/Enter) or a typed valid ticker, refreshes quotes, and closes search mode.
- `search-cancel` clears results and returns to the `+ Add ticker` / `Done` row via Escape or `✕`.

## How to get to it (user POV)

- Open the watchlist popup, click `Edit`, and click `+ Add ticker`.
- Type a symbol or company name (for example `AMZN` or `SPY`) and wait for matching rows to appear.
- Use Up/Down arrow keys and Enter, or click a result row, to add the ticker.
- Press Escape or click the trailing `✕` button to cancel adding.

## Driving it with verify-stocks.sh

Preconditions:

- `verify-stocks.sh doctor` passes with active Hyprland DPMS and reachable Yahoo Finance endpoints.
- Default watchlist does not already contain `AMZN`.

- **Open search and fetch results.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh drive ticker-search`. `state.json` reports `popupMode: "add"`, `inAddMode: true`, `searchFieldFound: true`, `searchResultsPresent: true`, `searchResultsCount > 0`, and non-empty `searchResultSymbols`. Proof directory contains `popup.png` displaying the inline search field and matching dropdown rows, plus `bar.png`.
- **Inspect search payload errors if empty.** Check `quickshell.log` in the proof directory if `searchResultsCount` is `0` or the run times out.

## Gotchas

- `startAdding()` clears `searchField.text` inside `Qt.callLater(...)`; `drive ticker-search` waits a tick after `startAdding()` before writing `"AMZN"` and calling `runSearch()`.
- `searchProc` targets `query2.finance.yahoo.com/v1/finance/search` directly with no `query1` fallback; transient `query2` throttling or offline state causes `ticker-search` to time out waiting for `searchResults.length > 0`.
- `parseSearchResults` skips symbols already in the watchlist; if testing with `--seed` containing `AMZN`, `AMZN` itself will be filtered out of `searchResults`.
- The search `TextField` is located by walking `popup.contentItem[0]` for an item with both `placeholderText` and `text` properties.
