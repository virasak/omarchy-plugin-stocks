# Metadata hydration

Because `Model.js` stores no hardcoded company names or short labels, new or default symbols start with raw symbol text and hydrate sanitized display names from Yahoo Finance `/v7/finance/spark` metadata without overwriting user-customized labels.

## Sub-features

- `meta-cold-hydrate` populates `item.name` from fetched `longName` or `shortName` when the stored name is empty or matches `symbol` or `shortLabel`.
- `meta-custom-preserve` leaves custom `name` and `shortLabel` values untouched during subsequent fetches.
- `meta-sanitize` neutralizes markup (`<`, `>`, `&`), strips control characters, and truncates names to 40 characters before display or persistence.
- `meta-persist` writes hydrated symbols back to `stocks.json` only when at least one name changed, making subsequent merges idempotent.

## How to get to it (user POV)

- Start the plugin with no existing `stocks.json` and wait for the initial quote fetch to complete.
- Edit `stocks.json` directly with a custom `name` or `shortLabel`, restart or let the plugin reload, and inspect the popup and hero card.

## Driving it with verify-stocks.sh

Preconditions:

- `verify-stocks.sh doctor` passes with active Hyprland DPMS and reachable Yahoo Finance `/v7/finance/spark`.
- Real user `~/.local/state/omarchy/settings/stocks.json` is isolated automatically by `drive`.

- **Run unit hydration checks.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh validate`. `node test.js` verifies generic `shortLabelFor`/`nameFor`, v7 metadata extraction, markup sanitization, custom preservation, and idempotency.
- **Verify cold-start hydration.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh drive cold-start`. `state.json` reports `hydratedNVDA: true` and `stocks.json` in the proof directory contains a fetched name for `NVDA` (not `"NVDA"`). `popup.png` renders the hydrated name in the hero card and watchlist row.
- **Verify custom label preservation.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh drive custom-preserve`. `state.json` reports `customNamePreserved: true`, `customShortLabelPreserved: true`, and `defaultHydratedNVDA: true`. Proof `stocks.json` keeps `^IXIC` as `"name": "Nasdaq"` and `"shortLabel": "NDX"` while hydrating `NVDA`.
- **Test a custom seed file.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh drive custom-preserve --seed /path/to/stocks.json`. The seed file is copied only into the scratch `HOME` and inspected via proof `state.json` and `stocks.json`.

## Gotchas

- `mergeSymbolMetadata` only updates `name` when `!item.name || item.name === item.symbol || item.name === item.shortLabel`; once a name is set to a custom value (or already hydrated), fetches never overwrite it.
- If a custom seed for `custom-preserve` does not have exactly 2 symbols, `verify-stocks.sh` waits on the `w.symbols.length !== 2` guard and times out. Use `cold-start --seed <file>` for differently sized watchlists.
- `saveProc` writes `stocks.json` asynchronously via `bash`; `drive` waits multiple settle ticks after fetch completion before copying `stocks.json` into the proof directory.
- `query1.finance.yahoo.com` falls back to `query2.finance.yahoo.com` on error or empty parse; verify `quickshell.log` if quotes or names stay unhydrated.
