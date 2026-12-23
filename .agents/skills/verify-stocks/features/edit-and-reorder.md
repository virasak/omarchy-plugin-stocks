# Edit and reorder

Edit mode replaces row pin checkboxes and chart links with drag handles and remove buttons, exposes `+ Add ticker` and `Done` controls, and persists symbol order changes to `stocks.json`.

## Sub-features

- `edit-toggle` switches the popup between normal view (`Edit` button) and edit view (`+ Add ticker` and `Done` buttons).
- `edit-reorder` swaps or moves watchlist entries via `moveTicker(fromIndex, toIndex)` (triggered by dragging the `󰇝` handle) and persists the new order.
- `edit-remove` removes a symbol in edit mode while refusing to delete the last remaining ticker and reassigning `activeSymbol` if the active row is removed.
- `edit-exit` exits edit mode (and cancels any active drag or add input) via `Done` or closing the popup.

## How to get to it (user POV)

- Open the watchlist popup and click `Edit`.
- Drag a row's left handle (`󰇝`) up or down to reorder the watchlist.
- Click a row's right remove button (`✕`) to delete it from the watchlist.
- Click `Done` to return to normal view, or click outside the popup to close and exit edit mode.

## Driving it with verify-stocks.sh

Preconditions:

- `verify-stocks.sh doctor` passes with active Hyprland DPMS and reachable Yahoo Finance `/v7/finance/spark`.
- Watchlist has at least 2 symbols (default watchlist has 8).

- **Validate reorder logic.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh validate`. `node test.js` verifies `moveSymbolInList` moving down, moving up, same index, out-of-range clamping, and negative index rejection.
- **Enter edit mode and reorder rows.** Run `.agents/skills/verify-stocks/scripts/verify-stocks.sh drive edit-reorder`. `state.json` reports `popupMode: "edit"`, `inEditMode: true`, `popupCardFound: true`, and `reorderedFirstTwo: true`. Proof directory contains `popup-edit.png` (before move, showing drag handles and `✕` buttons), `popup.png` (after swap), and `bar.png`.
- **Confirm persisted order.** Inspect `stocks.json` in the `edit-reorder` proof directory. Its first two `symbols` entries match the swapped order recorded in `state.json`.

## Gotchas

- `drive edit-reorder` invokes `widget.moveTicker(0, 1)` directly rather than synthesizing pointer drag events across the Wayland `PopupWindow`. Drag-offset animation (`dragFromIndex`/`dragTargetIndex`) is not exercised by this scenario.
- `removeTicker` is a no-op when `symbols.length <= 1`, and the remove button becomes disabled.
- Calling `moveTicker` saves state asynchronously via `saveProc`; the scenario waits 3 settle ticks before grabbing final proof and copying `stocks.json`.
