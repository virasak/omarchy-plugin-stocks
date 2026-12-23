"use strict"

const assert = require("assert")
const fs = require("fs")
const path = require("path")
const Model = require("./Model.js")

// Constants sanity
assert.strictEqual(Model.MAX_SYMBOLS, 15)
assert.strictEqual(Model.MAX_POINTS, 120)
assert.strictEqual(Model.MAX_RESPONSE_LENGTH, 262144)
assert.strictEqual(Model.MAX_RAW_CLOSES, 2000)
assert.strictEqual(Model.MAX_SEARCH_CANDIDATES, 50)
assert.strictEqual(Model.MAX_SEARCH_RESULTS, 6)
assert.strictEqual(Model.MAX_PINNED_IN_BAR, 4)
assert.strictEqual(Model.MIN_REFRESH_SECONDS, 30)
assert.strictEqual(Model.MAX_REFRESH_SECONDS, 3600)
assert.strictEqual(Model.DEFAULT_REFRESH_SECONDS, 60)
assert.strictEqual(Model.CLOSED_REFRESH_SECONDS, 300)
assert.deepStrictEqual(Model.VALID_RANGES, ["1d", "5d", "1mo"])
assert.deepStrictEqual(Model.VALID_BAR_MODES, ["full", "compact", "price"])
assert.deepStrictEqual(Model.PopupMode, { View: "view", Edit: "edit", Dragging: "dragging", Add: "add" })
assert.strictEqual(Object.isFrozen(Model.PopupMode), true)
assert.deepStrictEqual(Model.VALID_POPUP_MODES, ["view", "edit", "dragging", "add"])
assert.strictEqual(Model.isValidPopupMode("view"), true)
assert.strictEqual(Model.isValidPopupMode("edit"), true)
assert.strictEqual(Model.isValidPopupMode("dragging"), true)
assert.strictEqual(Model.isValidPopupMode("add"), true)
assert.strictEqual(Model.isValidPopupMode("unknown"), false)
assert.strictEqual(Model.isEditingMode(Model.PopupMode.View), false)
assert.strictEqual(Model.isEditingMode(Model.PopupMode.Edit), true)
assert.strictEqual(Model.isEditingMode(Model.PopupMode.Dragging), true)
assert.strictEqual(Model.isEditingMode(Model.PopupMode.Add), true)
assert.strictEqual(Object.isFrozen(Model.PopupEvent), true)
assert.strictEqual(Object.isFrozen(Model.POPUP_MACHINE), true)

// computeDragPosition local geometry helper
assert.deepStrictEqual(Model.computeDragPosition(1, 100, 200, 40, 3), { offsetY: 40, targetIndex: 2 })
assert.deepStrictEqual(Model.computeDragPosition(1, 100, 0, 40, 3), { offsetY: -40, targetIndex: 0 })
assert.deepStrictEqual(Model.computeDragPosition(0, 10, 25, 40, 3), { offsetY: 15, targetIndex: 0 })
assert.deepStrictEqual(Model.computeDragPosition(0, 10, 35, 40, 3), { offsetY: 25, targetIndex: 1 })
assert.deepStrictEqual(Model.computeDragPosition(0, 10, 50, 0, 3), { offsetY: 0, targetIndex: 0 })

// Popup finite state machine (POPUP_MACHINE, canDispatch, allowedEvents)
const viewInit = Model.createPopupState(Model.PopupMode.View)
assert.deepStrictEqual(viewInit, { mode: "view", context: {} })
assert.strictEqual(Model.canDispatch(viewInit, Model.PopupEvent.EnterEdit), true)
assert.strictEqual(Model.canDispatch(viewInit, Model.PopupEvent.TogglePin), true)
assert.strictEqual(Model.canDispatch(viewInit, Model.PopupEvent.OpenChart), true)
assert.strictEqual(Model.canDispatch(viewInit, Model.PopupEvent.DragStart), false)
assert.strictEqual(Model.canDispatch(viewInit, Model.PopupEvent.DragEnd), false)
assert.strictEqual(Model.canDispatch(viewInit, Model.PopupEvent.RemoveTicker), false)
assert.strictEqual(Model.canDispatch(viewInit, Model.PopupEvent.SearchQueryChange), false)
assert(Model.allowedEvents(viewInit).indexOf(Model.PopupEvent.EnterEdit) !== -1)
assert.strictEqual(Model.allowedEvents(viewInit).indexOf(Model.PopupEvent.DragStart), -1)

const rSelectView = Model.reducePopupState(viewInit, { type: Model.PopupEvent.SelectSymbol, payload: { symbol: "AAPL" } })
assert.deepStrictEqual(rSelectView.effects, [{ type: "selectSymbol", symbol: "AAPL" }])
const rPinView = Model.reducePopupState(viewInit, { type: Model.PopupEvent.TogglePin, payload: { symbol: "AAPL" } })
assert.deepStrictEqual(rPinView.effects, [{ type: "togglePin", symbol: "AAPL" }])
const rChartView = Model.reducePopupState(viewInit, { type: Model.PopupEvent.OpenChart, payload: { symbol: "AAPL" } })
assert.deepStrictEqual(rChartView.effects, [{ type: "openChart", symbol: "AAPL" }])

const editInit = Model.createPopupState(Model.PopupMode.Edit)
assert.deepStrictEqual(editInit, { mode: "edit", context: {} })
assert.strictEqual(Model.canDispatch(editInit, Model.PopupEvent.SelectSymbol), true)
assert.strictEqual(Model.canDispatch(editInit, Model.PopupEvent.StartAdd), true)
assert.strictEqual(Model.canDispatch(editInit, Model.PopupEvent.ExitEdit), true)
assert.strictEqual(Model.canDispatch(editInit, Model.PopupEvent.DragStart), true)
assert.strictEqual(Model.canDispatch(editInit, Model.PopupEvent.DragEnd), false)
assert.strictEqual(Model.canDispatch(editInit, Model.PopupEvent.TogglePin), false)
assert.strictEqual(Model.canDispatch(editInit, Model.PopupEvent.OpenChart), false)
assert.strictEqual(Model.canDispatch(editInit, Model.PopupEvent.RemoveTicker), true)

const addInit = Model.createPopupState(Model.PopupMode.Add)
assert.deepStrictEqual(addInit, {
  mode: "add",
  context: { searchResults: [], searchSelectedIndex: 0, pendingSearchQuery: "", activeSearchQuery: "" }
})
assert.strictEqual(Model.canDispatch(addInit, Model.PopupEvent.SearchQueryChange), true)
assert.strictEqual(Model.canDispatch(addInit, Model.PopupEvent.StopAdd), true)
assert.strictEqual(Model.canDispatch(addInit, Model.PopupEvent.SearchSelect), false, "SearchSelect disabled with empty results")
assert.strictEqual(Model.canDispatch(addInit, Model.PopupEvent.CommitTicker), true)
assert.strictEqual(Model.canDispatch(addInit, Model.PopupEvent.EnterEdit), false)

// View -> Edit transition
const rEnter = Model.reducePopupState(viewInit, { type: Model.PopupEvent.EnterEdit })
assert.strictEqual(rEnter.state.mode, Model.PopupMode.Edit)
assert.deepStrictEqual(rEnter.effects, [])

// Drag events ignored in View mode
const rDragInView = Model.reducePopupState(viewInit, { type: Model.PopupEvent.DragStart })
assert.strictEqual(rDragInView.state.mode, Model.PopupMode.View)

// Edit -> DragStart -> Dragging -> DragEnd / DragCancel / Escape / ClosePopup
const rDragStart = Model.reducePopupState(rEnter.state, { type: Model.PopupEvent.DragStart })
assert.strictEqual(rDragStart.state.mode, Model.PopupMode.Dragging)
assert.deepStrictEqual(rDragStart.state.context, {})
assert.strictEqual(Model.canDispatch(rDragStart.state, Model.PopupEvent.DragEnd), true)
assert.strictEqual(Model.canDispatch(rDragStart.state, Model.PopupEvent.DragCancel), true)
assert.strictEqual(Model.canDispatch(rDragStart.state, Model.PopupEvent.Escape), true)
assert.strictEqual(Model.canDispatch(rDragStart.state, Model.PopupEvent.ClosePopup), true)
assert.strictEqual(Model.canDispatch(rDragStart.state, Model.PopupEvent.SelectSymbol), false)
assert.strictEqual(Model.canDispatch(rDragStart.state, Model.PopupEvent.StartAdd), false)
assert.strictEqual(Model.canDispatch(rDragStart.state, Model.PopupEvent.ExitEdit), false)
assert.strictEqual(Model.canDispatch(rDragStart.state, Model.PopupEvent.RemoveTicker), false)

const rDragEnd = Model.reducePopupState(rDragStart.state, { type: Model.PopupEvent.DragEnd, payload: { from: 1, to: 2 } })
assert.strictEqual(rDragEnd.state.mode, Model.PopupMode.Edit)
assert.deepStrictEqual(rDragEnd.effects, [{ type: "resetDrag" }, { type: "moveTicker", from: 1, to: 2 }])

const rDragEndNoop = Model.reducePopupState(rDragStart.state, { type: Model.PopupEvent.DragEnd, payload: { from: 1, to: 1 } })
assert.strictEqual(rDragEndNoop.state.mode, Model.PopupMode.Edit)
assert.deepStrictEqual(rDragEndNoop.effects, [{ type: "resetDrag" }])

const rDragCancel = Model.reducePopupState(rDragStart.state, { type: Model.PopupEvent.DragCancel })
assert.strictEqual(rDragCancel.state.mode, Model.PopupMode.Edit)
assert.deepStrictEqual(rDragCancel.effects, [{ type: "resetDrag" }])

const rDragEsc = Model.reducePopupState(rDragStart.state, { type: Model.PopupEvent.Escape })
assert.strictEqual(rDragEsc.state.mode, Model.PopupMode.Edit)
assert.deepStrictEqual(rDragEsc.effects, [{ type: "resetDrag" }])

const rDragClose = Model.reducePopupState(rDragStart.state, { type: Model.PopupEvent.ClosePopup })
assert.strictEqual(rDragClose.state.mode, Model.PopupMode.View)
assert.deepStrictEqual(rDragClose.effects, [{ type: "resetDrag" }, { type: "closePopup" }])

// RemoveTicker in Edit mode emits removeTicker effect
const rRemoved = Model.reducePopupState(rEnter.state, { type: Model.PopupEvent.RemoveTicker, payload: { symbol: "MSFT" } })
assert.strictEqual(rRemoved.state.mode, Model.PopupMode.Edit)
assert.deepStrictEqual(rRemoved.effects, [{ type: "removeTicker", symbol: "MSFT" }])

// StartAdd + search query lifecycle + stale result rejection + selection clamping
const rAdd = Model.reducePopupState(rEnter.state, { type: Model.PopupEvent.StartAdd })
assert.strictEqual(rAdd.state.mode, Model.PopupMode.Add)
assert.deepStrictEqual(rAdd.effects, [{ type: "focusSearchInput" }])

const rQuery = Model.reducePopupState(rAdd.state, { type: Model.PopupEvent.SearchQueryChange, payload: { query: "  AMZN " } })
assert.strictEqual(rQuery.state.context.pendingSearchQuery, "AMZN")
assert.deepStrictEqual(rQuery.effects, [{ type: "restartSearchDebounce" }])

const rStarted = Model.reducePopupState(rQuery.state, { type: Model.PopupEvent.SearchStarted, payload: { query: "AMZN" } })
assert.strictEqual(rStarted.state.context.activeSearchQuery, "AMZN")

// Stale query ignored
const rStale = Model.reducePopupState(rStarted.state, {
  type: Model.PopupEvent.SearchResultsLoaded,
  payload: { query: "OLD", results: [{ symbol: "OLD" }] }
})
assert.strictEqual(rStale.state.context.searchResults.length, 0)

const rLoaded = Model.reducePopupState(rStarted.state, {
  type: Model.PopupEvent.SearchResultsLoaded,
  payload: { query: "AMZN", results: [{ symbol: "AMZN" }, { symbol: "AMZU" }] }
})
assert.strictEqual(rLoaded.state.context.searchResults.length, 2)
assert.strictEqual(rLoaded.state.context.searchSelectedIndex, 0)
assert.strictEqual(Model.canDispatch(rLoaded.state, Model.PopupEvent.SearchSelect), true, "SearchSelect enabled once results exist")

const rSelHigh = Model.reducePopupState(rLoaded.state, { type: Model.PopupEvent.SearchSelect, payload: { index: 99 } })
assert.strictEqual(rSelHigh.state.context.searchSelectedIndex, 1)
const rSelLow = Model.reducePopupState(rLoaded.state, { type: Model.PopupEvent.SearchSelect, payload: { index: -5 } })
assert.strictEqual(rSelLow.state.context.searchSelectedIndex, 0)

// Empty query clears results and stops debounce
const rClearQuery = Model.reducePopupState(rLoaded.state, { type: Model.PopupEvent.SearchQueryChange, payload: { query: "   " } })
assert.strictEqual(rClearQuery.state.context.searchResults.length, 0)
assert.strictEqual(rClearQuery.state.context.pendingSearchQuery, "")
assert.deepStrictEqual(rClearQuery.effects, [{ type: "stopSearchDebounce" }])
assert.strictEqual(Model.canDispatch(rClearQuery.state, Model.PopupEvent.SearchSelect), false)

// DragStart from Add transitions to Dragging and cleans search effects
const rDragFromAdd = Model.reducePopupState(rLoaded.state, { type: Model.PopupEvent.DragStart })
assert.strictEqual(rDragFromAdd.state.mode, Model.PopupMode.Dragging)
assert.deepStrictEqual(rDragFromAdd.state.context, {})
assert.deepStrictEqual(rDragFromAdd.effects, [{ type: "stopSearchDebounce" }, { type: "clearSearchInput" }])

// Escape cascade: Add -> Edit -> View -> ClosePopup
const rEscAdd = Model.reducePopupState(rLoaded.state, { type: Model.PopupEvent.Escape })
assert.strictEqual(rEscAdd.state.mode, Model.PopupMode.Edit)
assert.deepStrictEqual(rEscAdd.effects, [{ type: "stopSearchDebounce" }, { type: "clearSearchInput" }])
assert.strictEqual(rEscAdd.state.context.searchResults, undefined, "search context must be discarded on transition")

const rEscEdit = Model.reducePopupState(rEscAdd.state, { type: Model.PopupEvent.Escape })
assert.strictEqual(rEscEdit.state.mode, Model.PopupMode.View)
assert.deepStrictEqual(rEscEdit.effects, [])

const rEscView = Model.reducePopupState(rEscEdit.state, { type: Model.PopupEvent.Escape })
assert.strictEqual(rEscView.state.mode, Model.PopupMode.View)
assert.deepStrictEqual(rEscView.effects, [{ type: "closePopup" }])

// ClosePopup from Add cleans search and closes popup
const rCloseAdd = Model.reducePopupState(rLoaded.state, { type: Model.PopupEvent.ClosePopup })
assert.strictEqual(rCloseAdd.state.mode, Model.PopupMode.View)
assert.deepStrictEqual(rCloseAdd.effects, [
  { type: "stopSearchDebounce" },
  { type: "clearSearchInput" },
  { type: "closePopup" }
])

// CommitTicker validates symbol and transitions Add -> Edit with addTicker effect
const rBadCommit = Model.reducePopupState(rLoaded.state, { type: Model.PopupEvent.CommitTicker, payload: { symbol: "bad;!", name: "X" } })
assert.strictEqual(rBadCommit.state.mode, Model.PopupMode.Add)
assert.deepStrictEqual(rBadCommit.effects, [])

const rGoodCommit = Model.reducePopupState(rLoaded.state, { type: Model.PopupEvent.CommitTicker, payload: { symbol: "amzn", name: "Amazon" } })
assert.strictEqual(rGoodCommit.state.mode, Model.PopupMode.Edit)
assert.deepStrictEqual(rGoodCommit.effects, [
  { type: "stopSearchDebounce" },
  { type: "clearSearchInput" },
  { type: "addTicker", symbol: "AMZN", name: "Amazon" }
])
assert.deepStrictEqual(Model.SPARK_HOSTS, ["query1.finance.yahoo.com", "query2.finance.yahoo.com"])
assert(Array.isArray(Model.DEFAULT_SYMBOLS) && Model.DEFAULT_SYMBOLS.length > 0)

const copiedDefaults = Model.copyDefaultSymbols()
assert.strictEqual(copiedDefaults.length, Model.DEFAULT_SYMBOLS.length)
assert.notStrictEqual(copiedDefaults, Model.DEFAULT_SYMBOLS)
assert.notStrictEqual(copiedDefaults[0], Model.DEFAULT_SYMBOLS[0])

// Markup neutralization across text helpers
const dirty = '<img src="https://evil.invalid/x">&<b>AAPL</b>\n\x00'
const clean = Model.neutralizeMarkup(dirty, 60)
assert.strictEqual(clean.indexOf("<"), -1, "must strip/replace <")
assert.strictEqual(clean.indexOf(">"), -1, "must strip/replace >")
assert.strictEqual(clean.indexOf("&"), -1, "must strip/replace &")
assert.strictEqual(clean.indexOf("\x00"), -1, "must strip control chars")
assert.strictEqual(Model.neutralizeMarkup("a".repeat(200), 10).length, 10)
assert.strictEqual(Model.neutralizeMarkup(null, 20), "")
assert.strictEqual(Model.neutralizeMarkup(undefined, 20), "")

assert.strictEqual(Model.nameFor("AAPL", "<script>alert(1)</script>").indexOf("<"), -1)
assert.strictEqual(Model.shortLabelFor("AAPL", "<b>A</b>&").indexOf("<"), -1)
assert.strictEqual(Model.shortLabelFor("AAPL", "<b>A</b>&").indexOf("&"), -1)

const tip = Model.tooltipTextFor(
  { symbol: "AAPL", name: '<img src="x">&Apple' },
  "US Stocks",
  "%1 · hint"
)
assert.strictEqual(tip.indexOf("<"), -1)
assert.strictEqual(tip.indexOf(">"), -1)
assert.strictEqual(tip.indexOf("&"), -1)
assert(tip.indexOf("· hint") !== -1)

const dedupTip = Model.tooltipTextFor(
  { symbol: "NVDA", name: "NVDA" },
  "US Stocks",
  "%1 · hint"
)
assert.strictEqual(dedupTip, "NVDA · hint")

const fallbackTip = Model.tooltipTextFor(null, "US Stocks", "%1 · hint")
assert.strictEqual(fallbackTip, "US Stocks · hint")

// Symbol and currency validation
assert.strictEqual(Model.cleanSymbol("aapl"), "AAPL")
assert.strictEqual(Model.cleanSymbol("  ^gspc "), "^GSPC")
assert.strictEqual(Model.cleanSymbol("BRK-B"), "BRK-B")
assert.strictEqual(Model.cleanSymbol("BTC=F"), "BTC=F")
assert.strictEqual(Model.cleanSymbol("AAPL; rm -rf /"), "")
assert.strictEqual(Model.cleanSymbol("<script>"), "")
assert.strictEqual(Model.cleanSymbol("TOOLONGSYMBOLNAME"), "")
assert.strictEqual(Model.cleanSymbol(""), "")
assert.strictEqual(Model.shortLabelFor("^GSPC", ""), "GSPC")
assert.strictEqual(Model.shortLabelFor("^NEWIDX", ""), "NEWIDX")
assert.strictEqual(Model.nameFor("^GSPC", ""), "^GSPC")
assert.strictEqual(Model.nameFor("ZZZ", ""), "ZZZ")
assert.strictEqual(Model.nameFor("invalid!", "Bad"), "")
assert.strictEqual(Model.shortLabelFor("invalid!", "Bad"), "")
assert.strictEqual(Model.cleanCurrency("usd"), "USD")
assert.strictEqual(Model.cleanCurrency("US$!"), "")
assert.strictEqual(Model.cleanCurrency("AB"), "")

// Range, barMode, and refreshSeconds helpers
assert.strictEqual(Model.isValidRange("1d"), true)
assert.strictEqual(Model.isValidRange("5d"), true)
assert.strictEqual(Model.isValidRange("1mo"), true)
assert.strictEqual(Model.isValidRange("1y"), false)

assert.strictEqual(Model.isValidBarMode("full"), true)
assert.strictEqual(Model.isValidBarMode("compact"), true)
assert.strictEqual(Model.isValidBarMode("price"), true)
assert.strictEqual(Model.isValidBarMode("mini"), false)

assert.strictEqual(Model.nextBarMode("full"), "compact")
assert.strictEqual(Model.nextBarMode("compact"), "price")
assert.strictEqual(Model.nextBarMode("price"), "full")
assert.strictEqual(Model.nextBarMode("unknown"), "full")

assert.strictEqual(Model.clampRefreshSeconds(10), 30)
assert.strictEqual(Model.clampRefreshSeconds(60), 60)
assert.strictEqual(Model.clampRefreshSeconds(9999), 3600)
assert.strictEqual(Model.clampRefreshSeconds("bad"), 60)
assert.strictEqual(Model.clampRefreshSeconds(0), 60)
assert.strictEqual(Model.clampRefreshSeconds(-5), 60)
assert.strictEqual(Model.clampRefreshSeconds(45.9), 45)

// State file parsing & serialization round-trip
const defaultState = Model.parseStateFile("")
assert.strictEqual(defaultState.activeSymbol, Model.DEFAULT_SYMBOLS[0].symbol)
assert.strictEqual(defaultState.range, "1d")
assert.strictEqual(defaultState.barMode, "full")
assert.strictEqual(defaultState.symbols.length, Model.DEFAULT_SYMBOLS.length)

assert.strictEqual(Model.parseStateFile("not json").range, "1d")
assert.strictEqual(Model.parseStateFile(" ".repeat(Model.MAX_RESPONSE_LENGTH + 1)).barMode, "full")

const customRaw = JSON.stringify({
  symbols: [
    "msft",
    { symbol: "NVDA", name: "<b>NVIDIA</b>", shortLabel: "NV", pinned: true },
    { symbol: "NVDA", name: "Duplicate" },
    { symbol: "bad;sym" }
  ],
  activeSymbol: "NOPE",
  range: "invalid",
  barMode: "invalid"
})
const customState = Model.parseStateFile(customRaw)
assert.deepStrictEqual(customState.symbols.map(function(s) { return s.symbol }), ["MSFT", "NVDA"])
assert.strictEqual(customState.symbols[1].name.indexOf("<"), -1)
assert.strictEqual(customState.symbols[1].pinned, true)
assert.strictEqual(customState.activeSymbol, "MSFT")
assert.strictEqual(customState.range, "1d")
assert.strictEqual(customState.barMode, "full")

const roundTripJson = Model.serializeState({
  symbols: [{ symbol: "AAPL", name: "Apple", shortLabel: "AAPL", pinned: true }],
  activeSymbol: "AAPL",
  range: "5d",
  barMode: "compact"
})
const roundTripParsed = Model.parseStateFile(roundTripJson)
assert.strictEqual(roundTripParsed.activeSymbol, "AAPL")
assert.strictEqual(roundTripParsed.range, "5d")
assert.strictEqual(roundTripParsed.barMode, "compact")
assert.strictEqual(roundTripParsed.symbols[0].pinned, true)

// MAX_SYMBOLS cap
const many = []
for (let i = 0; i < 25; i++) many.push("T" + i)
assert.strictEqual(Model.normalizeSymbolList(many).length, Model.MAX_SYMBOLS)

// Watchlist mutations
const baseList = [
  { symbol: "NVDA", name: "NVIDIA", shortLabel: "NVDA", pinned: true },
  { symbol: "AAPL", name: "Apple", shortLabel: "AAPL", pinned: false },
  { symbol: "MSFT", name: "Microsoft", shortLabel: "MSFT", pinned: false }
]
const added = Model.addSymbolToList(baseList, "amd", "<b>AMD</b>")
assert.strictEqual(added.length, 4)
assert.strictEqual(added[3].symbol, "AMD")
assert.strictEqual(added[3].name.indexOf("<"), -1)
assert.strictEqual(Model.addSymbolToList(baseList, "AAPL", "Apple").length, 3)
assert.strictEqual(Model.addSymbolToList(baseList, "bad;!", "X").length, 3)

const fullList = Model.normalizeSymbolList(many)
assert.strictEqual(Model.addSymbolToList(fullList, "EXTRA", "Extra").length, Model.MAX_SYMBOLS)

const toggled = Model.togglePinInList(baseList, "AAPL")
assert.strictEqual(toggled[1].pinned, true)
assert.strictEqual(Model.togglePinInList(toggled, "AAPL")[1].pinned, false)

const movedDown = Model.moveSymbolInList(baseList, 0, 2)
assert.deepStrictEqual(movedDown.map(function(x) { return x.symbol }), ["AAPL", "MSFT", "NVDA"])
const movedUp = Model.moveSymbolInList(movedDown, 2, 0)
assert.deepStrictEqual(movedUp.map(function(x) { return x.symbol }), ["NVDA", "AAPL", "MSFT"])
assert.deepStrictEqual(Model.moveSymbolInList(baseList, 1, 1).map(function(x) { return x.symbol }), ["NVDA", "AAPL", "MSFT"])
assert.deepStrictEqual(Model.moveSymbolInList(baseList, 0, 99).map(function(x) { return x.symbol }), ["AAPL", "MSFT", "NVDA"])
assert.deepStrictEqual(Model.moveSymbolInList(baseList, -1, 1).map(function(x) { return x.symbol }), ["NVDA", "AAPL", "MSFT"])

assert.strictEqual(Model.dragRowShift(0, -1, 2, 40), 0)
assert.strictEqual(Model.dragRowShift(0, 0, 2, 40), 0)
assert.strictEqual(Model.dragRowShift(1, 0, 2, 40), -40)
assert.strictEqual(Model.dragRowShift(2, 0, 2, 40), -40)
assert.strictEqual(Model.dragRowShift(0, 2, 0, 40), 40)
assert.strictEqual(Model.dragRowShift(1, 2, 0, 40), 40)
assert.strictEqual(Model.dragRowShift(3, 0, 2, 40), 0)

const removed = Model.removeSymbolFromList(baseList, "AAPL")
assert.deepStrictEqual(removed.map(function(x) { return x.symbol }), ["NVDA", "MSFT"])
assert.strictEqual(Model.removeSymbolFromList([baseList[0]], "NVDA").length, 1)

assert.strictEqual(Model.resolveActiveSymbol(baseList, "AAPL"), "AAPL")
assert.strictEqual(Model.resolveActiveSymbol(baseList, "MISSING"), "NVDA")
assert.strictEqual(Model.cycleActiveSymbol(baseList, "NVDA", 1), "AAPL")
assert.strictEqual(Model.cycleActiveSymbol(baseList, "NVDA", -1), "MSFT")
assert.strictEqual(Model.cycleActiveSymbol(baseList, "MSFT", 1), "NVDA")
assert.strictEqual(Model.cycleActiveSymbol([baseList[0]], "NVDA", 1), "NVDA")
assert.strictEqual(Model.cycleActiveSymbol(baseList, "AAPL", 0), "AAPL")

// filterFinitePoints
assert.deepStrictEqual(Model.filterFinitePoints([1, NaN, null, Infinity, -Infinity, 2.5, "3"]), [1, 0, 2.5, 3])
assert.deepStrictEqual(Model.filterFinitePoints(null), [])

// URL builders
assert.strictEqual(
  Model.sparkUrl([{ symbol: "^GSPC" }, { symbol: "AAPL" }], "1d", "evil.invalid"),
  "https://query1.finance.yahoo.com/v7/finance/spark?symbols=%5EGSPC,AAPL&range=1d&interval=5m"
)
assert.strictEqual(
  Model.sparkUrl([{ symbol: "NVDA" }], "5d", "query2.finance.yahoo.com"),
  "https://query2.finance.yahoo.com/v7/finance/spark?symbols=NVDA&range=5d&interval=15m"
)
assert.strictEqual(
  Model.sparkUrl([{ symbol: "NVDA" }], "1mo", "query1.finance.yahoo.com"),
  "https://query1.finance.yahoo.com/v7/finance/spark?symbols=NVDA&range=1mo&interval=1d"
)
assert.strictEqual(Model.SOURCE_URL, "https://finance.yahoo.com")
assert.strictEqual(Model.chartUrl("AAPL"), Model.SOURCE_URL + "/chart/AAPL")
assert.strictEqual(Model.chartUrl("nvda"), "https://finance.yahoo.com/chart/NVDA")
assert.strictEqual(Model.chartUrl("^gspc"), "https://finance.yahoo.com/chart/%5EGSPC")
assert.strictEqual(Model.chartUrl("BRK-B"), "https://finance.yahoo.com/chart/BRK-B")
assert.strictEqual(Model.chartUrl("AAPL; rm -rf /"), "")
assert.strictEqual(Model.chartUrl("<script>"), "")
assert.strictEqual(Model.searchUrl("   "), "")
assert.strictEqual(
  Model.searchUrl("nvda"),
  "https://query2.finance.yahoo.com/v1/finance/search?q=nvda&quotesCount=6&newsCount=0"
)

// Spark response parsing (flat v8 shape)
const sampleSpark = JSON.stringify({
  AAPL: {
    symbol: "AAPL",
    previousClose: 200.0,
    chartPreviousClose: 200.0,
    close: [201.0, null, -5, "bad", 203.5, 205.0]
  }
})
const parsed = Model.parseSparkResponse(sampleSpark)
assert(parsed && parsed.AAPL, "should parse AAPL")
assert.strictEqual(parsed.AAPL.price, 205.0)
assert.strictEqual(parsed.AAPL.change, 5.0)
assert.strictEqual(parsed.AAPL.changePercent, 2.5)
assert.strictEqual(parsed.AAPL.up, true)
assert.strictEqual(parsed.AAPL.high, 205.0)
assert.strictEqual(parsed.AAPL.low, 201.0)
assert.deepStrictEqual(parsed.AAPL.points, [201.0, 203.5, 205.0])

// Spark response parsing (nested v7 shape + metadata hydration)
const v7Payload = JSON.stringify({
  spark: {
    result: [
      {
        symbol: "NVDA",
        response: [
          {
            meta: {
              symbol: "NVDA",
              longName: "NVIDIA Corporation",
              shortName: "NVIDIA Corp",
              currency: "usd",
              exchangeName: "NMS",
              instrumentType: "EQUITY",
              chartPreviousClose: 100.0,
              previousClose: 99.0,
              regularMarketPrice: 110.0
            },
            indicators: {
              quote: [
                { close: [101.0, null, 105.0, 110.0] }
              ]
            }
          }
        ]
      },
      {
        symbol: "SPY",
        response: [
          {
            meta: {
              symbol: "SPY",
              shortName: "State Street SPDR S&P 500 ETF Trust",
              currency: "USD",
              fullExchangeName: "NYSEArca",
              instrumentType: "ETF",
              previousClose: 500.0,
              regularMarketPrice: 505.0
            },
            indicators: {
              quote: [
                { close: [] }
              ]
            }
          }
        ]
      },
      {
        symbol: "DIRTY",
        response: [
          {
            meta: {
              symbol: "DIRTY",
              longName: '<img src="x"> & Very Long Company Name That Exceeds Forty Chars\x00',
              currency: "US$!",
              exchangeName: "<b>EX</b>",
              instrumentType: "EQUITY",
              chartPreviousClose: 10.0,
              regularMarketPrice: 11.0
            },
            indicators: {
              quote: [
                { close: [11.0] }
              ]
            }
          }
        ]
      }
    ]
  }
})
const parsedV7 = Model.parseSparkResponse(v7Payload)
assert(parsedV7 && parsedV7.NVDA, "should parse v7 NVDA")
assert.strictEqual(parsedV7.NVDA.price, 110.0)
assert.strictEqual(parsedV7.NVDA.change, 10.0)
assert.strictEqual(parsedV7.NVDA.changePercent, 10.0)
assert.strictEqual(parsedV7.NVDA.high, 110.0)
assert.strictEqual(parsedV7.NVDA.low, 101.0)
assert.deepStrictEqual(parsedV7.NVDA.points, [101.0, 105.0, 110.0])
assert.strictEqual(parsedV7.NVDA.name, "NVIDIA Corporation")
assert.strictEqual(parsedV7.NVDA.currency, "USD")
assert.strictEqual(parsedV7.NVDA.exchange, "NMS")
assert.strictEqual(parsedV7.NVDA.instrumentType, "EQUITY")

assert(parsedV7.SPY, "should parse v7 SPY via regularMarketPrice fallback")
assert.strictEqual(parsedV7.SPY.price, 505.0)
assert.strictEqual(parsedV7.SPY.high, 505.0)
assert.strictEqual(parsedV7.SPY.low, 505.0)
assert.strictEqual(parsedV7.SPY.change, 5.0)
assert.strictEqual(parsedV7.SPY.name, "State Street SPDR S＋P 500 ETF Trust")
assert.strictEqual(parsedV7.SPY.exchange, "NYSEArca")
assert.strictEqual(parsedV7.SPY.instrumentType, "ETF")

assert(parsedV7.DIRTY, "should parse v7 DIRTY")
assert.strictEqual(parsedV7.DIRTY.name.indexOf("<"), -1)
assert.strictEqual(parsedV7.DIRTY.name.indexOf(">"), -1)
assert.strictEqual(parsedV7.DIRTY.name.indexOf("&"), -1)
assert.strictEqual(parsedV7.DIRTY.name.indexOf("\x00"), -1)
assert(parsedV7.DIRTY.name.length <= 40, "fetched name must truncate to 40 chars")
assert.strictEqual(parsedV7.DIRTY.currency, "", "invalid currency must be rejected")
assert.strictEqual(parsedV7.DIRTY.exchange.indexOf("<"), -1)

// mergeSymbolMetadata hydration, idempotency, and custom preservation
const initialSymbols = [
  { symbol: "NVDA", name: "NVDA", shortLabel: "NVDA", pinned: true },
  { symbol: "^GSPC", name: "GSPC", shortLabel: "GSPC", pinned: false },
  { symbol: "^IXIC", name: "Nasdaq", shortLabel: "NDX", pinned: false },
  { symbol: "DIRTY", name: "DIRTY", shortLabel: "DIRTY", pinned: false }
]
const quoteMeta = {
  NVDA: { name: "NVIDIA Corporation" },
  "^GSPC": { name: "S&P 500" },
  "^IXIC": { name: "NASDAQ Composite" },
  DIRTY: { name: "<b>Clean & Safe</b>" }
}
const merge1 = Model.mergeSymbolMetadata(initialSymbols, quoteMeta)
assert.strictEqual(merge1.changed, true)
assert.strictEqual(merge1.symbols[0].name, "NVIDIA Corporation")
assert.strictEqual(merge1.symbols[0].shortLabel, "NVDA")
assert.strictEqual(merge1.symbols[0].pinned, true)
assert.strictEqual(merge1.symbols[1].name, "S＋P 500")
assert.strictEqual(merge1.symbols[2].name, "Nasdaq", "custom name must be preserved")
assert.strictEqual(merge1.symbols[2].shortLabel, "NDX", "custom shortLabel must be preserved")
assert.strictEqual(merge1.symbols[3].name.indexOf("<"), -1)
assert.strictEqual(merge1.symbols[3].name.indexOf("&"), -1)

const merge2 = Model.mergeSymbolMetadata(merge1.symbols, quoteMeta)
assert.strictEqual(merge2.changed, false, "second merge must be idempotent")

// Fallback previousClose chain
const prevFallback = Model.parseSparkResponse(JSON.stringify({
  MSFT: { previousClose: 100, close: [102, 105] },
  NVDA: { close: [50, 55] }
}))
assert.strictEqual(prevFallback.MSFT.previousClose, 100)
assert.strictEqual(prevFallback.NVDA.previousClose, 50)

// Downsampling > MAX_POINTS and MAX_RAW_CLOSES cap
const longCloses = []
for (let i = 1; i <= 2500; i++) longCloses.push(i)
const downsampled = Model.parseSparkResponse(JSON.stringify({ SPY: { close: longCloses } }))
assert.strictEqual(downsampled.SPY.points.length, Model.MAX_POINTS)
assert.strictEqual(downsampled.SPY.price, Model.MAX_RAW_CLOSES)

// Oversized / empty / malformed spark responses
assert.strictEqual(Model.parseSparkResponse(""), null)
assert.strictEqual(Model.parseSparkResponse("{"), null)
assert.strictEqual(Model.parseSparkResponse("{}"), null)
assert.strictEqual(Model.parseSparkResponse(" ".repeat(Model.MAX_RESPONSE_LENGTH + 1)), null)

// Search response parsing (prefers longname over shortname)
const rawSearchQuotes = [
  { symbol: "NVDA", shortname: "NVIDIA", longname: "NVIDIA Corporation", quoteType: "EQUITY", exchDisp: "NASDAQ" },
  { symbol: "AAPL", shortname: "Apple", longname: "<b>Apple</b>&Co", quoteType: "EQUITY", exchDisp: "<i>NSQ</i>" },
  { symbol: "BTC-USD", shortname: "Bitcoin", quoteType: "CRYPTOCURRENCY", exchDisp: "CCC" }
]
for (let i = 0; i < 60; i++) {
  rawSearchQuotes.push({ symbol: "Q" + i, shortname: "Co " + i, quoteType: "EQUITY", exchDisp: "NYSE" })
}
const searchRes = Model.parseSearchResults(JSON.stringify({ quotes: rawSearchQuotes }), [{ symbol: "NVDA" }])
assert.strictEqual(searchRes.length, Model.MAX_SEARCH_RESULTS)
assert.strictEqual(searchRes[0].symbol, "AAPL")
assert.strictEqual(searchRes[0].name.indexOf("<"), -1)
assert.strictEqual(searchRes[0].name.indexOf("&"), -1)
assert.strictEqual(searchRes[0].exchange.indexOf("<"), -1)
assert.deepStrictEqual(Model.parseSearchResults("bad", []), [])
assert.deepStrictEqual(Model.parseSearchResults(" ".repeat(Model.MAX_RESPONSE_LENGTH + 1), []), [])

// US market status & DST
assert.strictEqual(Model.isUsDst(new Date("2026-01-15T12:00:00Z")), false)
assert.strictEqual(Model.isUsDst(new Date("2026-07-15T12:00:00Z")), true)
assert.strictEqual(Model.isUsDst(new Date("2026-03-08T06:59:59Z")), false)
assert.strictEqual(Model.isUsDst(new Date("2026-03-08T07:00:00Z")), true)
assert.strictEqual(Model.isUsDst(new Date("2026-11-01T05:59:59Z")), true)
assert.strictEqual(Model.isUsDst(new Date("2026-11-01T06:00:00Z")), false)

// Wednesday 2026-07-15 (EDT, UTC-4)
assert.strictEqual(Model.usMarketStatus(Date.UTC(2026, 6, 15, 7, 30)), "closed")
assert.strictEqual(Model.usMarketStatus(Date.UTC(2026, 6, 15, 8, 0)), "pre")
assert.strictEqual(Model.usMarketStatus(Date.UTC(2026, 6, 15, 13, 30)), "open")
assert.strictEqual(Model.usMarketStatus(Date.UTC(2026, 6, 15, 20, 0)), "after")
assert.strictEqual(Model.usMarketStatus(Date.UTC(2026, 6, 16, 0, 0)), "closed")
// Saturday
assert.strictEqual(Model.usMarketStatus(Date.UTC(2026, 6, 18, 15, 0)), "closed")

// Formatting
assert.strictEqual(Model.formatPrice(1234.5), "1234.50")
assert.strictEqual(Model.formatPrice(NaN), "—")
assert.strictEqual(Model.formatPrice(10.5, function(n, d) { return n.toFixed(d).replace(".", ",") }), "10,50")
assert.strictEqual(Model.formatSignedPercent(2.5), "+2.50%")
assert.strictEqual(Model.formatSignedPercent(-1.25), "−1.25%")
assert.strictEqual(Model.formatSignedPercent(0), "0.00%")
assert.strictEqual(Model.formatSignedPercent(Infinity), "—")
assert.strictEqual(Model.formatSignedChange(5), "+$5.00")
assert.strictEqual(Model.formatSignedChange(-3.2), "−$3.20")
assert.strictEqual(Model.formatSignedChange(NaN), "—")

// Bar label formatting & neutralization
const label = Model.barLabelFor({ symbol: "AAPL", shortLabel: "<b>AAPL</b>" }, parsed.AAPL, "full", false)
assert.strictEqual(label.indexOf("<"), -1)
assert.strictEqual(label.indexOf(">"), -1)
assert(label.indexOf("$205.00") !== -1)
assert.strictEqual(Model.barLabelFor({ symbol: "AAPL", shortLabel: "AAPL" }, parsed.AAPL, "full", true), "󰞱")
assert(Model.barLabelFor({ symbol: "AAPL", shortLabel: "AAPL" }, parsed.AAPL, "compact", false).indexOf("$") === -1)
assert(Model.barLabelFor({ symbol: "AAPL", shortLabel: "AAPL" }, parsed.AAPL, "price", false).indexOf("%") === -1)

const sixPinned = [
  { symbol: "S1", shortLabel: "S1", pinned: true },
  { symbol: "S2", shortLabel: "S2", pinned: true },
  { symbol: "S3", shortLabel: "S3", pinned: true },
  { symbol: "S4", shortLabel: "S4", pinned: true },
  { symbol: "S5", shortLabel: "S5", pinned: true }
]
const pinnedBar = Model.barLabelForPinned(sixPinned, sixPinned[0], {}, "full", false)
assert(pinnedBar.indexOf("S4") !== -1)
assert.strictEqual(pinnedBar.indexOf("S5"), -1, "must cap pinned bar symbols at MAX_PINNED_IN_BAR")
assert(Model.barLabelForPinned([{ symbol: "S1", shortLabel: "S1", pinned: false }], { symbol: "S1", shortLabel: "S1" }, {}, "full", false).indexOf("S1") !== -1)

// Static plugin standards & safety checks
const rootDir = __dirname
const qmlFiles = fs.readdirSync(rootDir).filter(function(f) { return f.endsWith(".qml") })
assert(qmlFiles.length >= 6, "expected refactored QML files")

const allUsedI18nKeys = new Set()

for (let i = 0; i < qmlFiles.length; i++) {
  const file = qmlFiles[i]
  const src = fs.readFileSync(path.join(rootDir, file), "utf8")

  if (file !== "PlainText.qml") {
    assert(!/\bText\s*\{/.test(src), file + " must use PlainText instead of raw Text")
  }
  assert(!/\bduration\s*:\s*\d+/.test(src), file + " must wrap animation durations with Style.duration()")
  assert(!/http:\/\//.test(src), file + " must not contain insecure http:// URLs")
  assert(!/Qt\.darker\(/.test(src), file + " must use luminance-safe Util.alpha() instead of Qt.darker()")
  if (file === "TickerSearch.qml" || file === "WatchlistRow.qml") {
    assert(!/\bPopupMode\b/.test(src), file + " must gate UI via Model.canDispatch(), not PopupMode")
  }

  const lines = src.split("\n")
  for (let l = 0; l < lines.length; l++) {
    const line = lines[l]
    if (line.indexOf("tooltipText:") !== -1 && line.indexOf(".arg(") !== -1) {
      assert(line.indexOf("Model.neutralizeMarkup(") !== -1, file + ":" + (l + 1) + " dynamic tooltipText must use Model.neutralizeMarkup()")
    }
  }

  const keyRegex = /\b(?:strings|translations)\.tn?\(\s*([^,\)]+)/g
  let match
  while ((match = keyRegex.exec(src)) !== null) {
    const argExpr = match[1]
    const literals = argExpr.match(/"([^"]+)"/g) || []
    for (let k = 0; k < literals.length; k++) {
      allUsedI18nKeys.add(literals[k].slice(1, -1))
    }
  }
}

assert(!/http:\/\//.test(fs.readFileSync(path.join(rootDir, "Model.js"), "utf8")), "Model.js must not contain insecure http:// URLs")

const enCatalog = JSON.parse(fs.readFileSync(path.join(rootDir, "i18n", "en.json"), "utf8"))
const catalogKeys = new Set(Object.keys(enCatalog))

for (const used of allUsedI18nKeys) {
  assert(catalogKeys.has(used), "missing i18n/en.json key: " + used)
}
for (const defined of catalogKeys) {
  assert(allUsedI18nKeys.has(defined), "unused i18n/en.json key: " + defined)
}

const manifest = JSON.parse(fs.readFileSync(path.join(rootDir, "manifest.json"), "utf8"))
assert.strictEqual(manifest.schemaVersion, 1)
assert.strictEqual(typeof manifest.license, "string")
assert(manifest.license.length > 0)
assert(manifest.barWidget && typeof manifest.barWidget.defaults === "object")
assert(Array.isArray(manifest.barWidget.schema) && manifest.barWidget.schema.length > 0)
for (const epKey in manifest.entryPoints) {
  const ep = manifest.entryPoints[epKey]
  assert(!path.isAbsolute(ep) && ep.indexOf("..") === -1)
  assert(fs.existsSync(path.join(rootDir, ep)), "missing entryPoint file: " + ep)
}

console.log("All Model.js, i18n, manifest, and QML safety checks passed.")
