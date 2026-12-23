"use strict"

const MAX_SYMBOLS = 15
const MAX_POINTS = 120
const MAX_RESPONSE_LENGTH = 262144
const MAX_RAW_CLOSES = 2000
const MAX_SEARCH_CANDIDATES = 50
const MAX_SEARCH_RESULTS = 6
const MAX_PINNED_IN_BAR = 4
const MIN_REFRESH_SECONDS = 30
const MAX_REFRESH_SECONDS = 3600
const DEFAULT_REFRESH_SECONDS = 60
const CLOSED_REFRESH_SECONDS = 300
const VALID_RANGES = ["1d", "5d", "1mo"]
const VALID_BAR_MODES = ["full", "compact", "price"]
const PopupMode = Object.freeze({
  View: "view",
  Edit: "edit",
  Add: "add"
})
const VALID_POPUP_MODES = [PopupMode.View, PopupMode.Edit, PopupMode.Add]
const PopupEvent = Object.freeze({
  EnterEdit: "ENTER_EDIT",
  ExitEdit: "EXIT_EDIT",
  ClosePopup: "CLOSE_POPUP",
  Escape: "ESCAPE",
  StartAdd: "START_ADD",
  StopAdd: "STOP_ADD",
  SelectSymbol: "SELECT_SYMBOL",
  TogglePin: "TOGGLE_PIN",
  OpenChart: "OPEN_CHART",
  DragStart: "DRAG_START",
  DragMove: "DRAG_MOVE",
  DragEnd: "DRAG_END",
  DragCancel: "DRAG_CANCEL",
  SearchQueryChange: "SEARCH_QUERY_CHANGE",
  SearchStarted: "SEARCH_STARTED",
  SearchResultsLoaded: "SEARCH_RESULTS_LOADED",
  SearchSelect: "SEARCH_SELECT",
  CommitTicker: "COMMIT_TICKER",
  RemoveTicker: "REMOVE_TICKER"
})
const SPARK_HOSTS = ["query1.finance.yahoo.com", "query2.finance.yahoo.com"]

const DEFAULT_WATCHLIST = [
  { symbol: "NVDA", pinned: true },
  { symbol: "ANT", pinned: true },
  { symbol: "^GSPC", pinned: false },
  { symbol: "^IXIC", pinned: false },
  { symbol: "AAPL", pinned: false },
  { symbol: "MSFT", pinned: false },
  { symbol: "GOOGL", pinned: false },
  { symbol: "TSLA", pinned: false }
]

// Neutralize HTML/rich-text markup characters before passing strings to shared
// components (such as tooltips or buttons) whose internal Text may use AutoText.
function neutralizeMarkup(value, maxLen) {
  const limit = (typeof maxLen === "number" && maxLen > 0) ? maxLen : 120
  let s = String(value === undefined || value === null ? "" : value)
  s = s.replace(/[\u0000-\u001f\u007f]/g, " ")
  s = s.replace(/</g, "‹").replace(/>/g, "›").replace(/&/g, "＋")
  s = s.replace(/\s+/g, " ").replace(/^\s+|\s+$/g, "")
  if (s.length > limit) s = s.slice(0, limit)
  return s
}

function cleanSymbol(raw) {
  const s = String(raw || "").replace(/^\s+|\s+$/g, "").toUpperCase()
  if (!/^\^?[A-Z0-9._=-]{1,12}$/.test(s)) return ""
  return s
}

function cleanCurrency(raw) {
  const c = String(raw || "").replace(/^\s+|\s+$/g, "").toUpperCase()
  return /^[A-Z]{3,5}$/.test(c) ? c : ""
}

function shortLabelFor(symbol, customShort) {
  const sym = cleanSymbol(symbol)
  if (!sym) return ""
  if (customShort) {
    const cleanCustom = neutralizeMarkup(customShort, 10)
    if (cleanCustom) return cleanCustom
  }
  return neutralizeMarkup(sym.replace(/^\^/, ""), 10)
}

function nameFor(symbol, customName) {
  const sym = cleanSymbol(symbol)
  if (!sym) return ""
  if (customName) {
    const cleanCustom = neutralizeMarkup(customName, 40)
    if (cleanCustom) return cleanCustom
  }
  return sym
}

function isList(val) {
  return !!val && typeof val === "object" && typeof val.length === "number"
}

function isValidRange(range) {
  return VALID_RANGES.indexOf(range) !== -1
}

function isValidBarMode(mode) {
  return VALID_BAR_MODES.indexOf(mode) !== -1
}

function isValidPopupMode(mode) {
  return VALID_POPUP_MODES.indexOf(mode) !== -1
}

function isEditingMode(mode) {
  return mode === PopupMode.Edit || mode === PopupMode.Add
}

function isDragging(popupState) {
  return !!(popupState
    && popupState.mode === PopupMode.Edit
    && popupState.context
    && popupState.context.dragFromIndex >= 0)
}

function hasSearchResults(popupState) {
  return !!(popupState
    && popupState.context
    && isList(popupState.context.searchResults)
    && popupState.context.searchResults.length > 0)
}

function buildPopupMachine() {
  const resetSearchEffects = [{ type: "stopSearchDebounce" }, { type: "clearSearchInput" }]

  function viewState() {
    return { mode: PopupMode.View, context: {} }
  }
  function editState() {
    return {
      mode: PopupMode.Edit,
      context: { dragFromIndex: -1, dragTargetIndex: -1, dragStartY: 0, dragOffsetY: 0 }
    }
  }
  function addState() {
    return {
      mode: PopupMode.Add,
      context: { searchResults: [], searchSelectedIndex: 0, pendingSearchQuery: "", activeSearchQuery: "" }
    }
  }

  function handleDragStart(state, payload, fromAdd) {
    const idx = Math.floor(Number(payload.index))
    const startY = Number(payload.startY)
    if (!isFinite(idx) || idx < 0 || !isFinite(startY)) return { state: state, effects: [] }
    return {
      state: {
        mode: PopupMode.Edit,
        context: { dragFromIndex: idx, dragTargetIndex: idx, dragStartY: startY, dragOffsetY: 0 }
      },
      effects: fromAdd ? resetSearchEffects.slice() : []
    }
  }

  const viewOn = {}
  viewOn[PopupEvent.SelectSymbol] = {
    reduce: function(state, payload) {
      return { state: state, effects: payload.symbol ? [{ type: "selectSymbol", symbol: payload.symbol }] : [] }
    }
  }
  viewOn[PopupEvent.TogglePin] = {
    reduce: function(state, payload) {
      return { state: state, effects: payload.symbol ? [{ type: "togglePin", symbol: payload.symbol }] : [] }
    }
  }
  viewOn[PopupEvent.OpenChart] = {
    reduce: function(state, payload) {
      return { state: state, effects: payload.symbol ? [{ type: "openChart", symbol: payload.symbol }] : [] }
    }
  }
  viewOn[PopupEvent.EnterEdit] = {
    reduce: function() { return { state: editState(), effects: [] } }
  }
  viewOn[PopupEvent.ClosePopup] = {
    reduce: function() { return { state: viewState(), effects: [{ type: "closePopup" }] } }
  }
  viewOn[PopupEvent.Escape] = {
    reduce: function() { return { state: viewState(), effects: [{ type: "closePopup" }] } }
  }

  const editOn = {}
  editOn[PopupEvent.SelectSymbol] = {
    guard: function(state) { return !isDragging(state) },
    reduce: function(state, payload) {
      return { state: state, effects: payload.symbol ? [{ type: "selectSymbol", symbol: payload.symbol }] : [] }
    }
  }
  editOn[PopupEvent.ExitEdit] = {
    reduce: function() { return { state: viewState(), effects: [] } }
  }
  editOn[PopupEvent.StartAdd] = {
    reduce: function() { return { state: addState(), effects: [{ type: "focusSearchInput" }] } }
  }
  editOn[PopupEvent.DragStart] = {
    reduce: function(state, payload) { return handleDragStart(state, payload, false) }
  }
  editOn[PopupEvent.DragMove] = {
    guard: isDragging,
    reduce: function(state, payload) {
      const ctx = state.context
      const idx = Math.floor(Number(payload.index))
      if (ctx.dragFromIndex !== idx || idx < 0) return { state: state, effects: [] }
      const currentY = Number(payload.currentY)
      const rowPitch = Number(payload.rowPitch)
      const itemCount = Math.floor(Number(payload.itemCount))
      if (!isFinite(currentY) || !isFinite(rowPitch) || rowPitch <= 0 || !isFinite(itemCount) || itemCount <= 1) {
        return { state: state, effects: [] }
      }
      const dy = currentY - ctx.dragStartY
      const minDy = -idx * rowPitch
      const maxDy = (itemCount - 1 - idx) * rowPitch
      const offsetY = Math.max(minDy, Math.min(maxDy, dy))
      const rawTarget = Math.round(idx + offsetY / rowPitch)
      const targetIdx = Math.max(0, Math.min(itemCount - 1, rawTarget))
      return {
        state: {
          mode: PopupMode.Edit,
          context: {
            dragFromIndex: ctx.dragFromIndex,
            dragTargetIndex: targetIdx,
            dragStartY: ctx.dragStartY,
            dragOffsetY: offsetY
          }
        },
        effects: []
      }
    }
  }
  editOn[PopupEvent.DragEnd] = {
    guard: isDragging,
    reduce: function(state) {
      const from = state.context.dragFromIndex
      const to = state.context.dragTargetIndex
      const effects = (from >= 0 && to >= 0 && from !== to)
        ? [{ type: "moveTicker", from: from, to: to }]
        : []
      return { state: editState(), effects: effects }
    }
  }
  editOn[PopupEvent.DragCancel] = {
    guard: isDragging,
    reduce: function() { return { state: editState(), effects: [] } }
  }
  editOn[PopupEvent.RemoveTicker] = {
    reduce: function(state, payload) {
      return {
        state: editState(),
        effects: payload.symbol ? [{ type: "removeTicker", symbol: payload.symbol }] : []
      }
    }
  }
  editOn[PopupEvent.ClosePopup] = {
    reduce: function() { return { state: viewState(), effects: [{ type: "closePopup" }] } }
  }
  editOn[PopupEvent.Escape] = {
    reduce: function() { return { state: viewState(), effects: [] } }
  }

  const addOn = {}
  addOn[PopupEvent.SelectSymbol] = {
    reduce: function(state, payload) {
      return { state: state, effects: payload.symbol ? [{ type: "selectSymbol", symbol: payload.symbol }] : [] }
    }
  }
  addOn[PopupEvent.StopAdd] = {
    reduce: function() { return { state: editState(), effects: resetSearchEffects.slice() } }
  }
  addOn[PopupEvent.SearchQueryChange] = {
    reduce: function(state, payload) {
      const ctx = state.context
      const trimmed = String(payload.query || "").trim()
      if (trimmed.length < 1) {
        return {
          state: {
            mode: PopupMode.Add,
            context: {
              searchResults: [],
              searchSelectedIndex: 0,
              pendingSearchQuery: "",
              activeSearchQuery: ctx.activeSearchQuery || ""
            }
          },
          effects: [{ type: "stopSearchDebounce" }]
        }
      }
      return {
        state: {
          mode: PopupMode.Add,
          context: {
            searchResults: ctx.searchResults || [],
            searchSelectedIndex: ctx.searchSelectedIndex || 0,
            pendingSearchQuery: trimmed,
            activeSearchQuery: ctx.activeSearchQuery || ""
          }
        },
        effects: [{ type: "restartSearchDebounce" }]
      }
    }
  }
  addOn[PopupEvent.SearchStarted] = {
    reduce: function(state, payload) {
      const ctx = state.context
      return {
        state: {
          mode: PopupMode.Add,
          context: {
            searchResults: ctx.searchResults || [],
            searchSelectedIndex: ctx.searchSelectedIndex || 0,
            pendingSearchQuery: ctx.pendingSearchQuery || "",
            activeSearchQuery: String(payload.query || "").trim()
          }
        },
        effects: []
      }
    }
  }
  addOn[PopupEvent.SearchResultsLoaded] = {
    reduce: function(state, payload) {
      const ctx = state.context
      const query = String(payload.query || "").trim()
      if (!query || ctx.pendingSearchQuery !== query || ctx.activeSearchQuery !== query) {
        return { state: state, effects: [] }
      }
      const results = isList(payload.results) ? Array.prototype.slice.call(payload.results) : []
      return {
        state: {
          mode: PopupMode.Add,
          context: {
            searchResults: results,
            searchSelectedIndex: 0,
            pendingSearchQuery: ctx.pendingSearchQuery,
            activeSearchQuery: ctx.activeSearchQuery
          }
        },
        effects: []
      }
    }
  }
  addOn[PopupEvent.SearchSelect] = {
    guard: hasSearchResults,
    reduce: function(state, payload) {
      const ctx = state.context
      const results = ctx.searchResults
      const idx = Math.floor(Number(payload.index))
      if (!isFinite(idx)) return { state: state, effects: [] }
      const clamped = Math.max(0, Math.min(results.length - 1, idx))
      return {
        state: {
          mode: PopupMode.Add,
          context: {
            searchResults: results,
            searchSelectedIndex: clamped,
            pendingSearchQuery: ctx.pendingSearchQuery || "",
            activeSearchQuery: ctx.activeSearchQuery || ""
          }
        },
        effects: []
      }
    }
  }
  addOn[PopupEvent.CommitTicker] = {
    reduce: function(state, payload) {
      const sym = cleanSymbol(payload.symbol)
      if (!sym) return { state: state, effects: [] }
      return {
        state: editState(),
        effects: resetSearchEffects.concat([{
          type: "addTicker",
          symbol: sym,
          name: String(payload.name || "")
        }])
      }
    }
  }
  addOn[PopupEvent.DragStart] = {
    reduce: function(state, payload) { return handleDragStart(state, payload, true) }
  }
  addOn[PopupEvent.RemoveTicker] = {
    reduce: function(state, payload) {
      return { state: state, effects: payload.symbol ? [{ type: "removeTicker", symbol: payload.symbol }] : [] }
    }
  }
  addOn[PopupEvent.ClosePopup] = {
    reduce: function() {
      return { state: viewState(), effects: resetSearchEffects.concat([{ type: "closePopup" }]) }
    }
  }
  addOn[PopupEvent.Escape] = {
    reduce: function() { return { state: editState(), effects: resetSearchEffects.slice() } }
  }

  const machine = {}
  machine[PopupMode.View] = Object.freeze({ initialContext: viewState, on: Object.freeze(viewOn) })
  machine[PopupMode.Edit] = Object.freeze({ initialContext: editState, on: Object.freeze(editOn) })
  machine[PopupMode.Add] = Object.freeze({ initialContext: addState, on: Object.freeze(addOn) })
  return Object.freeze(machine)
}

const POPUP_MACHINE = buildPopupMachine()

function createPopupState(mode) {
  const key = isValidPopupMode(mode) ? mode : PopupMode.View
  return POPUP_MACHINE[key].initialContext()
}

function canDispatch(popupState, eventType) {
  const state = (popupState && isValidPopupMode(popupState.mode))
    ? popupState
    : createPopupState(PopupMode.View)
  const def = POPUP_MACHINE[state.mode]
  if (!def || !def.on || !Object.prototype.hasOwnProperty.call(def.on, eventType)) return false
  const transition = def.on[eventType]
  if (typeof transition.guard === "function") return !!transition.guard(state)
  return true
}

function allowedEvents(popupState) {
  const state = (popupState && isValidPopupMode(popupState.mode))
    ? popupState
    : createPopupState(PopupMode.View)
  const def = POPUP_MACHINE[state.mode]
  if (!def || !def.on) return []
  const keys = Object.keys(def.on)
  const out = []
  for (let i = 0; i < keys.length; i++) {
    if (canDispatch(state, keys[i])) out.push(keys[i])
  }
  return out
}

function reducePopupState(currentState, event) {
  const state = (currentState && isValidPopupMode(currentState.mode))
    ? currentState
    : createPopupState(PopupMode.View)
  if (!event || typeof event !== "object") return { state: state, effects: [] }
  if (!canDispatch(state, event.type)) return { state: state, effects: [] }
  const payload = (event.payload && typeof event.payload === "object") ? event.payload : {}
  return POPUP_MACHINE[state.mode].on[event.type].reduce(state, payload)
}

function nextBarMode(mode) {
  const idx = VALID_BAR_MODES.indexOf(mode)
  if (idx === -1) return VALID_BAR_MODES[0]
  return VALID_BAR_MODES[(idx + 1) % VALID_BAR_MODES.length]
}

function clampRefreshSeconds(value) {
  const n = Math.floor(Number(value))
  if (!isFinite(n) || n <= 0) return DEFAULT_REFRESH_SECONDS
  if (n < MIN_REFRESH_SECONDS) return MIN_REFRESH_SECONDS
  if (n > MAX_REFRESH_SECONDS) return MAX_REFRESH_SECONDS
  return n
}

function copyDefaultSymbols() {
  const out = []
  for (let i = 0; i < DEFAULT_WATCHLIST.length; i++) {
    const d = DEFAULT_WATCHLIST[i]
    const sym = cleanSymbol(d && d.symbol)
    if (!sym) continue
    out.push({
      symbol: sym,
      name: nameFor(sym, ""),
      shortLabel: shortLabelFor(sym, ""),
      pinned: d.pinned === true
    })
  }
  return out
}

const DEFAULT_SYMBOLS = copyDefaultSymbols()

function normalizeSymbolList(list) {
  if (!isList(list) || list.length === 0) return copyDefaultSymbols()
  const out = []
  const seen = {}
  for (let i = 0; i < list.length && out.length < MAX_SYMBOLS; i++) {
    const item = list[i]
    let sym = ""
    let name = ""
    let shortLabel = ""
    let pinned = false
    if (typeof item === "string") {
      sym = cleanSymbol(item)
    } else if (item && typeof item === "object") {
      sym = cleanSymbol(item.symbol)
      name = item.name || ""
      shortLabel = item.shortLabel || ""
      pinned = item.pinned === true
    }
    if (!sym || seen[sym]) continue
    seen[sym] = true
    out.push({
      symbol: sym,
      name: nameFor(sym, name),
      shortLabel: shortLabelFor(sym, shortLabel),
      pinned: pinned
    })
  }
  return out.length > 0 ? out : copyDefaultSymbols()
}

function mergeSymbolMetadata(list, quotes) {
  const current = normalizeSymbolList(list)
  if (!quotes || typeof quotes !== "object") {
    return { symbols: current, changed: false }
  }
  let changed = false
  const out = []
  for (let i = 0; i < current.length; i++) {
    const item = current[i]
    const quote = quotes[item.symbol]
    let nextName = item.name
    if (quote && typeof quote === "object" && quote.name) {
      const fetchedName = neutralizeMarkup(quote.name, 40)
      if (fetchedName && fetchedName !== item.name && (!item.name || item.name === item.symbol || item.name === item.shortLabel)) {
        nextName = fetchedName
        changed = true
      }
    }
    out.push({
      symbol: item.symbol,
      name: nextName,
      shortLabel: item.shortLabel,
      pinned: item.pinned
    })
  }
  return { symbols: changed ? out : current, changed: changed }
}

function resolveActiveSymbol(symbols, activeSymbol) {
  const normalized = normalizeSymbolList(symbols)
  const clean = cleanSymbol(activeSymbol)
  for (let i = 0; i < normalized.length; i++) {
    if (normalized[i].symbol === clean) return clean
  }
  return normalized[0].symbol
}

function cycleActiveSymbol(symbols, activeSymbol, delta) {
  const normalized = normalizeSymbolList(symbols)
  if (normalized.length === 0) return ""
  const step = Math.trunc(Number(delta))
  if (normalized.length === 1 || !isFinite(step) || step === 0) {
    return resolveActiveSymbol(normalized, activeSymbol)
  }
  const current = resolveActiveSymbol(normalized, activeSymbol)
  let idx = 0
  for (let i = 0; i < normalized.length; i++) {
    if (normalized[i].symbol === current) {
      idx = i
      break
    }
  }
  const len = normalized.length
  const nextIdx = (((idx + step) % len) + len) % len
  return normalized[nextIdx].symbol
}

function parseStateFile(raw) {
  const defaultSymbols = copyDefaultSymbols()
  const fallback = {
    symbols: defaultSymbols,
    activeSymbol: defaultSymbols.length > 0 ? defaultSymbols[0].symbol : "",
    range: "1d",
    barMode: "full"
  }
  try {
    const text = String(raw || "")
    if (!text || text.length > MAX_RESPONSE_LENGTH) return fallback
    const data = JSON.parse(text)
    if (!data || typeof data !== "object") return fallback
    const symbols = normalizeSymbolList(data.symbols)
    const activeSymbol = resolveActiveSymbol(symbols, data.activeSymbol)
    const range = isValidRange(data.range) ? data.range : "1d"
    const barMode = isValidBarMode(data.barMode) ? data.barMode : "full"
    return {
      symbols: symbols,
      activeSymbol: activeSymbol,
      range: range,
      barMode: barMode
    }
  } catch (e) {
    return fallback
  }
}

function serializeState(state) {
  const src = (state && typeof state === "object") ? state : {}
  const symbols = normalizeSymbolList(src.symbols)
  const activeSymbol = resolveActiveSymbol(symbols, src.activeSymbol)
  const range = isValidRange(src.range) ? src.range : "1d"
  const barMode = isValidBarMode(src.barMode) ? src.barMode : "full"
  return JSON.stringify({
    symbols: symbols,
    activeSymbol: activeSymbol,
    range: range,
    barMode: barMode
  }, null, 2)
}

function addSymbolToList(list, symbol, name) {
  const sym = cleanSymbol(symbol)
  if (!sym) return normalizeSymbolList(list)
  const current = normalizeSymbolList(list)
  for (let i = 0; i < current.length; i++) {
    if (current[i].symbol === sym) return current
  }
  if (current.length >= MAX_SYMBOLS) return current
  return current.concat([{
    symbol: sym,
    name: nameFor(sym, name),
    shortLabel: shortLabelFor(sym, ""),
    pinned: false
  }])
}

function togglePinInList(list, symbol) {
  const sym = cleanSymbol(symbol)
  const current = normalizeSymbolList(list)
  const out = []
  for (let i = 0; i < current.length; i++) {
    const item = current[i]
    out.push({
      symbol: item.symbol,
      name: item.name,
      shortLabel: item.shortLabel,
      pinned: item.symbol === sym ? !item.pinned : item.pinned
    })
  }
  return out
}

function moveSymbolInList(list, fromIndex, toIndex) {
  const current = normalizeSymbolList(list)
  const from = Math.floor(Number(fromIndex))
  let to = Math.floor(Number(toIndex))
  if (!isFinite(from) || !isFinite(to)) return current
  if (from < 0 || from >= current.length) return current
  if (to < 0) to = 0
  if (to >= current.length) to = current.length - 1
  if (from === to) return current
  const next = current.slice()
  const item = next.splice(from, 1)[0]
  next.splice(to, 0, item)
  return next
}

function dragRowShift(index, dragFromIndex, dragTargetIndex, rowPitch) {
  if (dragFromIndex < 0 || dragTargetIndex < 0 || index === dragFromIndex) return 0
  if (dragFromIndex < dragTargetIndex) {
    return (index > dragFromIndex && index <= dragTargetIndex) ? -rowPitch : 0
  }
  if (dragFromIndex > dragTargetIndex) {
    return (index >= dragTargetIndex && index < dragFromIndex) ? rowPitch : 0
  }
  return 0
}

function removeSymbolFromList(list, symbol) {
  const sym = cleanSymbol(symbol)
  const current = normalizeSymbolList(list)
  if (current.length <= 1) return current
  const filtered = []
  for (let i = 0; i < current.length; i++) {
    if (current[i].symbol !== sym) filtered.push(current[i])
  }
  return filtered.length > 0 ? filtered : current
}

function sparkUrl(symbols, range, host) {
  const normalized = normalizeSymbolList(symbols)
  const clean = []
  for (let i = 0; i < normalized.length; i++) {
    clean.push(encodeURIComponent(normalized[i].symbol))
  }
  const r = isValidRange(range) ? range : "1d"
  const interval = r === "1d" ? "5m" : (r === "5d" ? "15m" : "1d")
  const apiHost = SPARK_HOSTS.indexOf(host) !== -1 ? host : SPARK_HOSTS[0]
  return "https://" + apiHost + "/v7/finance/spark?symbols="
    + clean.join(",")
    + "&range=" + r
    + "&interval=" + interval
}

function chartUrl(symbol) {
  const sym = cleanSymbol(symbol)
  if (!sym) return ""
  return "https://finance.yahoo.com/chart/" + encodeURIComponent(sym)
}

function searchUrl(query) {
  const q = String(query || "").replace(/^\s+|\s+$/g, "").slice(0, 40)
  if (!q) return ""
  return "https://query2.finance.yahoo.com/v1/finance/search?q="
    + encodeURIComponent(q)
    + "&quotesCount=" + MAX_SEARCH_RESULTS
    + "&newsCount=0"
}

function filterFinitePoints(points) {
  if (!isList(points) || points.length === 0) return []
  const out = []
  for (let i = 0; i < points.length; i++) {
    const v = Number(points[i])
    if (isFinite(v)) out.push(v)
  }
  return out
}

function downsamplePoints(arr, maxCount) {
  if (!isList(arr) || arr.length === 0) return []
  const limit = maxCount || MAX_POINTS
  if (arr.length <= limit) return arr
  const out = []
  const step = (arr.length - 1) / (limit - 1)
  for (let i = 0; i < limit; i++) {
    const idx = Math.min(arr.length - 1, Math.round(i * step))
    out.push(arr[idx])
  }
  return out
}

function buildQuoteEntry(sym, rawCloses, chartPrev, prevClose, fallbackPrice, meta) {
  const closes = isList(rawCloses) ? rawCloses : []
  const closeLimit = Math.min(closes.length, MAX_RAW_CLOSES)
  const validCloses = []
  let high = -Infinity
  let low = Infinity
  for (let j = 0; j < closeLimit; j++) {
    const v = Number(closes[j])
    if (isFinite(v) && v > 0) {
      validCloses.push(v)
      if (v > high) high = v
      if (v < low) low = v
    }
  }
  if (validCloses.length === 0) {
    const fb = Number(fallbackPrice)
    if (isFinite(fb) && fb > 0) {
      validCloses.push(fb)
      high = fb
      low = fb
    } else {
      return null
    }
  }

  const price = validCloses[validCloses.length - 1]
  let prev = Number(chartPrev)
  if (!isFinite(prev) || prev <= 0) prev = Number(prevClose)
  if (!isFinite(prev) || prev <= 0) prev = validCloses[0]

  const change = price - prev
  const changePercent = prev > 0 ? (change / prev) * 100 : 0
  const m = (meta && typeof meta === "object") ? meta : {}

  return {
    symbol: sym,
    price: price,
    previousClose: prev,
    change: change,
    changePercent: changePercent,
    high: isFinite(high) ? high : price,
    low: isFinite(low) ? low : price,
    points: downsamplePoints(validCloses, MAX_POINTS),
    up: change >= 0,
    name: neutralizeMarkup(m.longName || m.shortName || "", 40),
    currency: cleanCurrency(m.currency),
    exchange: neutralizeMarkup(m.exchangeName || m.fullExchangeName || "", 20),
    instrumentType: neutralizeMarkup(m.instrumentType || "", 20)
  }
}

function parseSparkResponse(raw) {
  try {
    const text = String(raw || "").replace(/^\s+|\s+$/g, "")
    if (!text || text.length > MAX_RESPONSE_LENGTH) return null
    const data = JSON.parse(text)
    if (!data || typeof data !== "object") return null

    const out = {}
    let count = 0
    if (data.spark && isList(data.spark.result)) {
      const results = data.spark.result
      const maxScan = Math.min(results.length, MAX_SYMBOLS * 2)
      for (let i = 0; i < maxScan && count < MAX_SYMBOLS; i++) {
        const item = results[i]
        if (!item || typeof item !== "object") continue
        const resp = isList(item.response) && item.response.length > 0 ? item.response[0] : null
        const meta = resp && resp.meta && typeof resp.meta === "object" ? resp.meta : {}
        const sym = cleanSymbol(item.symbol || meta.symbol)
        if (!sym) continue
        const rawCloses = (resp && resp.indicators && isList(resp.indicators.quote)
          && resp.indicators.quote.length > 0 && resp.indicators.quote[0]
          && isList(resp.indicators.quote[0].close))
          ? resp.indicators.quote[0].close
          : []
        const q = buildQuoteEntry(sym, rawCloses, meta.chartPreviousClose, meta.previousClose, meta.regularMarketPrice, meta)
        if (q) {
          if (!out[sym]) count++
          out[sym] = q
        }
      }
      return count > 0 ? out : null
    }

    const keys = Object.keys(data)
    const maxFlatScan = Math.min(keys.length, MAX_SYMBOLS * 2)
    for (let k = 0; k < maxFlatScan && count < MAX_SYMBOLS; k++) {
      const flatSym = cleanSymbol(keys[k])
      const entry = data[keys[k]]
      if (!flatSym || !entry || typeof entry !== "object") continue
      const flatQ = buildQuoteEntry(flatSym, entry.close, entry.chartPreviousClose, entry.previousClose, entry.fulldayPrice, entry)
      if (flatQ) {
        if (!out[flatSym]) count++
        out[flatSym] = flatQ
      }
    }
    return count > 0 ? out : null
  } catch (e) {
    return null
  }
}

function parseSearchResults(raw, existingSymbols) {
  try {
    const text = String(raw || "").replace(/^\s+|\s+$/g, "")
    if (!text || text.length > MAX_RESPONSE_LENGTH) return []
    const data = JSON.parse(text)
    if (!data || !isList(data.quotes)) return []

    const existingMap = {}
    if (isList(existingSymbols)) {
      for (let k = 0; k < existingSymbols.length; k++) {
        const es = existingSymbols[k]
        const symKey = typeof es === "string" ? cleanSymbol(es) : (es && es.symbol ? cleanSymbol(es.symbol) : "")
        if (symKey) existingMap[symKey] = true
      }
    }

    const out = []
    const scanLimit = Math.min(data.quotes.length, MAX_SEARCH_CANDIDATES)
    for (let i = 0; i < scanLimit && out.length < MAX_SEARCH_RESULTS; i++) {
      const q = data.quotes[i]
      if (!q || typeof q !== "object") continue
      const sym = cleanSymbol(q.symbol)
      if (!sym || existingMap[sym]) continue
      const qType = String(q.quoteType || "").toUpperCase()
      if (qType && qType !== "EQUITY" && qType !== "ETF" && qType !== "INDEX") continue
      const name = neutralizeMarkup(q.longname || q.shortname || sym, 40)
      const exch = neutralizeMarkup(q.exchDisp || q.exchange || "", 20)
      out.push({
        symbol: sym,
        name: name,
        exchange: exch,
        quoteType: qType
      })
    }
    return out
  } catch (e) {
    return []
  }
}

// Compute US market session state from UTC epoch milliseconds.
// US Eastern Time is UTC-4 during EDT (2nd Sunday in March to 1st Sunday in Nov)
// and UTC-5 during EST.
function isUsDst(utcDate) {
  const year = utcDate.getUTCFullYear()
  const month = utcDate.getUTCMonth()
  if (month < 2 || month > 10) return false
  if (month > 2 && month < 10) return true

  const mar1Day = new Date(Date.UTC(year, 2, 1)).getUTCDay()
  const secondSundayMar = 8 + ((7 - mar1Day) % 7)
  if (month === 2) {
    const dstStart = Date.UTC(year, 2, secondSundayMar, 7, 0, 0)
    return utcDate.getTime() >= dstStart
  }

  const nov1Day = new Date(Date.UTC(year, 10, 1)).getUTCDay()
  const firstSundayNov = 1 + ((7 - nov1Day) % 7)
  const dstEnd = Date.UTC(year, 10, firstSundayNov, 6, 0, 0)
  return utcDate.getTime() < dstEnd
}

function usMarketStatus(nowMs) {
  const ms = (typeof nowMs === "number" && isFinite(nowMs)) ? nowMs : Date.now()
  const utc = new Date(ms)
  const offsetHours = isUsDst(utc) ? -4 : -5
  const et = new Date(ms + offsetHours * 3600000)
  const day = et.getUTCDay()
  if (day === 0 || day === 6) return "closed"

  const minutes = et.getUTCHours() * 60 + et.getUTCMinutes()
  // Pre-market 04:00-09:30, Regular 09:30-16:00, After-hours 16:00-20:00 ET
  if (minutes >= 570 && minutes < 960) return "open"
  if (minutes >= 240 && minutes < 570) return "pre"
  if (minutes >= 960 && minutes < 1200) return "after"
  return "closed"
}

function formatPrice(value, fmt) {
  const n = Number(value)
  if (!isFinite(n)) return "—"
  const decimals = 2
  if (typeof fmt === "function") return fmt(n, decimals)
  return n.toFixed(decimals)
}

function formatSignedPercent(value, fmt) {
  const n = Number(value)
  if (!isFinite(n)) return "—"
  const sign = n > 0 ? "+" : (n < 0 ? "−" : "")
  const absVal = Math.abs(n)
  const formatted = typeof fmt === "function" ? fmt(absVal, 2) : absVal.toFixed(2)
  return sign + formatted + "%"
}

function formatSignedChange(value, fmt) {
  const n = Number(value)
  if (!isFinite(n)) return "—"
  const sign = n > 0 ? "+" : (n < 0 ? "−" : "")
  const absVal = Math.abs(n)
  const formatted = typeof fmt === "function" ? fmt(absVal, 2) : absVal.toFixed(2)
  return sign + "$" + formatted
}

function formatOneTickerForBar(symbolItem, quote, barMode, fmt) {
  if (!symbolItem) return ""
  const label = neutralizeMarkup(symbolItem.shortLabel || symbolItem.symbol, 10)
  if (!quote || !isFinite(quote.price)) {
    return "󰞱 " + label
  }
  const arrow = quote.up ? "󰔵" : "󰔳"
  const pct = formatSignedPercent(quote.changePercent, fmt)
  const price = formatPrice(quote.price, fmt)
  if (barMode === "compact") {
    return arrow + " " + label + " " + pct
  }
  if (barMode === "price") {
    return arrow + " " + label + " $" + price
  }
  return arrow + " " + label + " $" + price + " (" + pct + ")"
}

function barLabelFor(symbolItem, quote, barMode, vertical, fmt) {
  if (vertical) return "󰞱"
  if (!symbolItem) return "󰞱"
  return neutralizeMarkup(formatOneTickerForBar(symbolItem, quote, barMode, fmt), 80)
}

function barLabelForPinned(symbols, activeItem, quotes, barMode, vertical, fmt) {
  if (vertical) return "󰞱"
  const pinned = []
  if (isList(symbols)) {
    for (let p = 0; p < symbols.length; p++) {
      if (symbols[p] && symbols[p].pinned) pinned.push(symbols[p])
    }
  }
  if (pinned.length === 0) {
    return barLabelFor(activeItem, activeItem && quotes ? quotes[activeItem.symbol] : null, barMode, vertical, fmt)
  }
  const parts = []
  for (let i = 0; i < pinned.length && i < MAX_PINNED_IN_BAR; i++) {
    const item = pinned[i]
    const q = quotes ? quotes[item.symbol] : null
    parts.push(formatOneTickerForBar(item, q, barMode, fmt))
  }
  return neutralizeMarkup(parts.join("   "), 160)
}

function tooltipTextFor(activeItem, titleFallback, hintTemplate) {
  const base = activeItem
    ? (activeItem.name && activeItem.name !== activeItem.symbol
        ? (activeItem.name + " (" + activeItem.symbol + ")")
        : activeItem.symbol)
    : String(titleFallback || "")
  const safeBase = neutralizeMarkup(base, 60)
  const template = String(hintTemplate || "%1")
  return neutralizeMarkup(template.replace("%1", safeBase), 140)
}

if (typeof module !== "undefined") {
  module.exports = {
    MAX_SYMBOLS: MAX_SYMBOLS,
    MAX_POINTS: MAX_POINTS,
    MAX_RESPONSE_LENGTH: MAX_RESPONSE_LENGTH,
    MAX_RAW_CLOSES: MAX_RAW_CLOSES,
    MAX_SEARCH_CANDIDATES: MAX_SEARCH_CANDIDATES,
    MAX_SEARCH_RESULTS: MAX_SEARCH_RESULTS,
    MAX_PINNED_IN_BAR: MAX_PINNED_IN_BAR,
    MIN_REFRESH_SECONDS: MIN_REFRESH_SECONDS,
    MAX_REFRESH_SECONDS: MAX_REFRESH_SECONDS,
    DEFAULT_REFRESH_SECONDS: DEFAULT_REFRESH_SECONDS,
    CLOSED_REFRESH_SECONDS: CLOSED_REFRESH_SECONDS,
    VALID_RANGES: VALID_RANGES,
    VALID_BAR_MODES: VALID_BAR_MODES,
    PopupMode: PopupMode,
    VALID_POPUP_MODES: VALID_POPUP_MODES,
    PopupEvent: PopupEvent,
    POPUP_MACHINE: POPUP_MACHINE,
    SPARK_HOSTS: SPARK_HOSTS,
    DEFAULT_SYMBOLS: DEFAULT_SYMBOLS,
    copyDefaultSymbols: copyDefaultSymbols,
    neutralizeMarkup: neutralizeMarkup,
    cleanSymbol: cleanSymbol,
    cleanCurrency: cleanCurrency,
    shortLabelFor: shortLabelFor,
    nameFor: nameFor,
    isValidRange: isValidRange,
    isValidBarMode: isValidBarMode,
    isValidPopupMode: isValidPopupMode,
    isEditingMode: isEditingMode,
    createPopupState: createPopupState,
    isDragging: isDragging,
    canDispatch: canDispatch,
    allowedEvents: allowedEvents,
    reducePopupState: reducePopupState,
    nextBarMode: nextBarMode,
    clampRefreshSeconds: clampRefreshSeconds,
    normalizeSymbolList: normalizeSymbolList,
    mergeSymbolMetadata: mergeSymbolMetadata,
    resolveActiveSymbol: resolveActiveSymbol,
    cycleActiveSymbol: cycleActiveSymbol,
    parseStateFile: parseStateFile,
    serializeState: serializeState,
    addSymbolToList: addSymbolToList,
    togglePinInList: togglePinInList,
    moveSymbolInList: moveSymbolInList,
    dragRowShift: dragRowShift,
    removeSymbolFromList: removeSymbolFromList,
    sparkUrl: sparkUrl,
    chartUrl: chartUrl,
    searchUrl: searchUrl,
    filterFinitePoints: filterFinitePoints,
    parseSparkResponse: parseSparkResponse,
    parseSearchResults: parseSearchResults,
    usMarketStatus: usMarketStatus,
    isUsDst: isUsDst,
    formatPrice: formatPrice,
    formatSignedPercent: formatSignedPercent,
    formatSignedChange: formatSignedChange,
    barLabelFor: barLabelFor,
    barLabelForPinned: barLabelForPinned,
    tooltipTextFor: tooltipTextFor
  }
}
