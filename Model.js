var MAX_SYMBOLS = 15
var MAX_POINTS = 120
var MAX_RESPONSE_LENGTH = 262144

var DEFAULT_WATCHLIST = [
  { symbol: "NVDA", pinned: true },
  { symbol: "ANT", pinned: true },
  { symbol: "^GSPC", pinned: false },
  { symbol: "^IXIC", pinned: false },
  { symbol: "AAPL", pinned: false },
  { symbol: "MSFT", pinned: false },
  { symbol: "GOOGL", pinned: false },
  { symbol: "TSLA", pinned: false }
]

// Neutralize any HTML/rich-text markup characters before passing strings to
// shared components (such as tooltips or buttons) whose internal Text may
// default to AutoText.
function neutralizeMarkup(value, maxLen) {
  var limit = (typeof maxLen === "number" && maxLen > 0) ? maxLen : 120
  var s = String(value === undefined || value === null ? "" : value)
  s = s.replace(/[\u0000-\u001f\u007f]/g, " ")
  s = s.replace(/</g, "‹").replace(/>/g, "›").replace(/&/g, "＋")
  s = s.replace(/\s+/g, " ").replace(/^\s+|\s+$/g, "")
  if (s.length > limit) s = s.slice(0, limit)
  return s
}

function cleanSymbol(raw) {
  var s = String(raw || "").replace(/^\s+|\s+$/g, "").toUpperCase()
  if (!/^\^?[A-Z0-9._=-]{1,12}$/.test(s)) return ""
  return s
}

function cleanCurrency(raw) {
  var c = String(raw || "").replace(/^\s+|\s+$/g, "").toUpperCase()
  return /^[A-Z]{3,5}$/.test(c) ? c : ""
}

function shortLabelFor(symbol, customShort) {
  var sym = cleanSymbol(symbol)
  if (!sym) return ""
  if (customShort) {
    var cleanCustom = neutralizeMarkup(customShort, 10)
    if (cleanCustom) return cleanCustom
  }
  return neutralizeMarkup(sym.replace(/^\^/, ""), 10)
}

function nameFor(symbol, customName) {
  var sym = cleanSymbol(symbol)
  if (!sym) return ""
  if (customName) {
    var cleanCustom = neutralizeMarkup(customName, 40)
    if (cleanCustom) return cleanCustom
  }
  return sym
}

function isList(val) {
  return !!val && typeof val === "object" && typeof val.length === "number"
}

function copyDefaultSymbols() {
  var out = []
  for (var i = 0; i < DEFAULT_WATCHLIST.length; i++) {
    var d = DEFAULT_WATCHLIST[i]
    var sym = cleanSymbol(d && d.symbol)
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

var DEFAULT_SYMBOLS = copyDefaultSymbols()

function normalizeSymbolList(list) {
  if (!isList(list) || list.length === 0) return copyDefaultSymbols()
  var out = []
  var seen = {}
  for (var i = 0; i < list.length && out.length < MAX_SYMBOLS; i++) {
    var item = list[i]
    var sym = ""
    var name = ""
    var shortLabel = ""
    var pinned = false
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
  var current = normalizeSymbolList(list)
  if (!quotes || typeof quotes !== "object") {
    return { symbols: current, changed: false }
  }
  var changed = false
  var out = []
  for (var i = 0; i < current.length; i++) {
    var item = current[i]
    var quote = quotes[item.symbol]
    var nextName = item.name
    if (quote && typeof quote === "object" && quote.name) {
      var fetchedName = neutralizeMarkup(quote.name, 40)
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

function parseStateFile(raw) {
  var defaultSymbols = copyDefaultSymbols()
  var fallback = {
    symbols: defaultSymbols,
    activeSymbol: defaultSymbols.length > 0 ? defaultSymbols[0].symbol : "",
    range: "1d",
    barMode: "full"
  }
  try {
    var text = String(raw || "")
    if (!text || text.length > MAX_RESPONSE_LENGTH) return fallback
    var data = JSON.parse(text)
    if (!data || typeof data !== "object") return fallback
    var symbols = normalizeSymbolList(data.symbols)
    var active = cleanSymbol(data.activeSymbol)
    var hasActive = false
    for (var i = 0; i < symbols.length; i++) {
      if (symbols[i].symbol === active) {
        hasActive = true
        break
      }
    }
    if (!hasActive && symbols.length > 0) active = symbols[0].symbol
    var range = (data.range === "5d" || data.range === "1mo") ? data.range : "1d"
    var barMode = (data.barMode === "compact" || data.barMode === "price") ? data.barMode : "full"
    return {
      symbols: symbols,
      activeSymbol: active,
      range: range,
      barMode: barMode
    }
  } catch (e) {
    return fallback
  }
}

function addSymbolToList(list, symbol, name) {
  var sym = cleanSymbol(symbol)
  if (!sym) return normalizeSymbolList(list)
  var current = normalizeSymbolList(list)
  for (var i = 0; i < current.length; i++) {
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
  var sym = cleanSymbol(symbol)
  var current = normalizeSymbolList(list)
  var out = []
  for (var i = 0; i < current.length; i++) {
    var item = current[i]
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
  var current = normalizeSymbolList(list)
  var from = Math.floor(Number(fromIndex))
  var to = Math.floor(Number(toIndex))
  if (!isFinite(from) || !isFinite(to)) return current
  if (from < 0 || from >= current.length) return current
  if (to < 0) to = 0
  if (to >= current.length) to = current.length - 1
  if (from === to) return current
  var next = current.slice()
  var item = next.splice(from, 1)[0]
  next.splice(to, 0, item)
  return next
}

function removeSymbolFromList(list, symbol) {
  var sym = cleanSymbol(symbol)
  var current = normalizeSymbolList(list)
  if (current.length <= 1) return current
  var filtered = []
  for (var i = 0; i < current.length; i++) {
    if (current[i].symbol !== sym) filtered.push(current[i])
  }
  return filtered.length > 0 ? filtered : current
}

function sparkUrl(symbols, range, host) {
  var normalized = normalizeSymbolList(symbols)
  var clean = []
  for (var i = 0; i < normalized.length; i++) {
    clean.push(encodeURIComponent(normalized[i].symbol))
  }
  var r = (range === "5d" || range === "1mo") ? range : "1d"
  var interval = r === "1d" ? "5m" : (r === "5d" ? "15m" : "1d")
  var apiHost = (host === "query2.finance.yahoo.com") ? host : "query1.finance.yahoo.com"
  return "https://" + apiHost + "/v7/finance/spark?symbols="
    + clean.join(",")
    + "&range=" + r
    + "&interval=" + interval
}

function chartUrl(symbol) {
  var sym = cleanSymbol(symbol)
  if (!sym) return ""
  return "https://finance.yahoo.com/chart/" + encodeURIComponent(sym)
}

function searchUrl(query) {
  var q = String(query || "").replace(/^\s+|\s+$/g, "").slice(0, 40)
  if (!q) return ""
  return "https://query2.finance.yahoo.com/v1/finance/search?q="
    + encodeURIComponent(q)
    + "&quotesCount=6&newsCount=0"
}

function downsamplePoints(arr, maxCount) {
  if (!isList(arr) || arr.length === 0) return []
  var limit = maxCount || MAX_POINTS
  if (arr.length <= limit) return arr
  var out = []
  var step = (arr.length - 1) / (limit - 1)
  for (var i = 0; i < limit; i++) {
    var idx = Math.min(arr.length - 1, Math.round(i * step))
    out.push(arr[idx])
  }
  return out
}

function buildQuoteEntry(sym, rawCloses, chartPrev, prevClose, fallbackPrice, meta) {
  var closes = isList(rawCloses) ? rawCloses : []
  var validCloses = []
  var high = -Infinity
  var low = Infinity
  for (var j = 0; j < closes.length; j++) {
    var v = Number(closes[j])
    if (isFinite(v) && v > 0) {
      validCloses.push(v)
      if (v > high) high = v
      if (v < low) low = v
    }
  }
  if (validCloses.length === 0) {
    var fb = Number(fallbackPrice)
    if (isFinite(fb) && fb > 0) {
      validCloses.push(fb)
      high = fb
      low = fb
    } else {
      return null
    }
  }

  var price = validCloses[validCloses.length - 1]
  var prev = Number(chartPrev)
  if (!isFinite(prev) || prev <= 0) prev = Number(prevClose)
  if (!isFinite(prev) || prev <= 0) prev = validCloses[0]

  var change = price - prev
  var changePercent = prev > 0 ? (change / prev) * 100 : 0
  var m = (meta && typeof meta === "object") ? meta : {}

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
    var text = String(raw || "").replace(/^\s+|\s+$/g, "")
    if (!text || text.length > MAX_RESPONSE_LENGTH) return null
    var data = JSON.parse(text)
    if (!data || typeof data !== "object") return null

    var out = {}
    var count = 0
    if (data.spark && isList(data.spark.result)) {
      var results = data.spark.result
      for (var i = 0; i < results.length && count < MAX_SYMBOLS; i++) {
        var item = results[i]
        if (!item || typeof item !== "object") continue
        var resp = isList(item.response) && item.response.length > 0 ? item.response[0] : null
        var meta = resp && resp.meta && typeof resp.meta === "object" ? resp.meta : {}
        var sym = cleanSymbol(item.symbol || meta.symbol)
        if (!sym) continue
        var rawCloses = (resp && resp.indicators && isList(resp.indicators.quote)
          && resp.indicators.quote.length > 0 && resp.indicators.quote[0]
          && isList(resp.indicators.quote[0].close))
          ? resp.indicators.quote[0].close
          : []
        var q = buildQuoteEntry(sym, rawCloses, meta.chartPreviousClose, meta.previousClose, meta.regularMarketPrice, meta)
        if (q) {
          if (!out[sym]) count++
          out[sym] = q
        }
      }
      return count > 0 ? out : null
    }

    var keys = Object.keys(data)
    for (var k = 0; k < keys.length && count < MAX_SYMBOLS; k++) {
      var flatSym = cleanSymbol(keys[k])
      var entry = data[keys[k]]
      if (!flatSym || !entry || typeof entry !== "object") continue
      var flatQ = buildQuoteEntry(flatSym, entry.close, entry.chartPreviousClose, entry.previousClose, entry.fulldayPrice, entry)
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
    var text = String(raw || "").replace(/^\s+|\s+$/g, "")
    if (!text || text.length > MAX_RESPONSE_LENGTH) return []
    var data = JSON.parse(text)
    if (!data || !isList(data.quotes)) return []

    var existingMap = {}
    if (isList(existingSymbols)) {
      for (var k = 0; k < existingSymbols.length; k++) {
        var es = existingSymbols[k]
        var symKey = typeof es === "string" ? es : (es && es.symbol ? es.symbol : "")
        if (symKey) existingMap[symKey] = true
      }
    }

    var out = []
    for (var i = 0; i < data.quotes.length && out.length < 6; i++) {
      var q = data.quotes[i]
      if (!q || typeof q !== "object") continue
      var sym = cleanSymbol(q.symbol)
      if (!sym || existingMap[sym]) continue
      var qType = String(q.quoteType || "").toUpperCase()
      if (qType && qType !== "EQUITY" && qType !== "ETF" && qType !== "INDEX") continue
      var name = neutralizeMarkup(q.longname || q.shortname || sym, 40)
      var exch = neutralizeMarkup(q.exchDisp || q.exchange || "", 20)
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
  var year = utcDate.getUTCFullYear()
  var month = utcDate.getUTCMonth() // 0 = Jan, 2 = Mar, 10 = Nov
  if (month < 2 || month > 10) return false
  if (month > 2 && month < 10) return true

  // Second Sunday in March at 07:00 UTC (2:00 AM EST)
  var mar1Day = new Date(Date.UTC(year, 2, 1)).getUTCDay()
  var secondSundayMar = 8 + ((7 - mar1Day) % 7)
  if (month === 2) {
    var dstStart = Date.UTC(year, 2, secondSundayMar, 7, 0, 0)
    return utcDate.getTime() >= dstStart
  }

  // First Sunday in November at 06:00 UTC (2:00 AM EDT)
  var nov1Day = new Date(Date.UTC(year, 10, 1)).getUTCDay()
  var firstSundayNov = 1 + ((7 - nov1Day) % 7)
  var dstEnd = Date.UTC(year, 10, firstSundayNov, 6, 0, 0)
  return utcDate.getTime() < dstEnd
}

function usMarketStatus(nowMs) {
  var ms = (typeof nowMs === "number" && isFinite(nowMs)) ? nowMs : Date.now()
  var utc = new Date(ms)
  var offsetHours = isUsDst(utc) ? -4 : -5
  var et = new Date(ms + offsetHours * 3600000)
  var day = et.getUTCDay() // 0 = Sun, 6 = Sat
  if (day === 0 || day === 6) return "closed"

  var minutes = et.getUTCHours() * 60 + et.getUTCMinutes()
  // Pre-market: 04:00 (240) to 09:30 (570)
  // Regular market: 09:30 (570) to 16:00 (960)
  // After hours: 16:00 (960) to 20:00 (1200)
  if (minutes >= 570 && minutes < 960) return "open"
  if (minutes >= 240 && minutes < 570) return "pre"
  if (minutes >= 960 && minutes < 1200) return "after"
  return "closed"
}

function formatPrice(value, fmt) {
  var n = Number(value)
  if (!isFinite(n)) return "—"
  var decimals = n >= 1000 ? 2 : 2
  if (typeof fmt === "function") return fmt(n, decimals)
  return n.toFixed(decimals)
}

function formatSignedPercent(value, fmt) {
  var n = Number(value)
  if (!isFinite(n)) return "—"
  var sign = n > 0 ? "+" : (n < 0 ? "−" : "")
  var absVal = Math.abs(n)
  var formatted = typeof fmt === "function" ? fmt(absVal, 2) : absVal.toFixed(2)
  return sign + formatted + "%"
}

function formatSignedChange(value, fmt) {
  var n = Number(value)
  if (!isFinite(n)) return "—"
  var sign = n > 0 ? "+" : (n < 0 ? "−" : "")
  var absVal = Math.abs(n)
  var formatted = typeof fmt === "function" ? fmt(absVal, 2) : absVal.toFixed(2)
  return sign + "$" + formatted
}

function formatOneTickerForBar(symbolItem, quote, barMode, fmt) {
  if (!symbolItem) return ""
  var label = neutralizeMarkup(symbolItem.shortLabel || symbolItem.symbol, 10)
  if (!quote || !isFinite(quote.price)) {
    return "󰞱 " + label
  }
  var arrow = quote.up ? "󰔵" : "󰔳"
  var pct = formatSignedPercent(quote.changePercent, fmt)
  var price = formatPrice(quote.price, fmt)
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
  var pinned = []
  if (isList(symbols)) {
    for (var p = 0; p < symbols.length; p++) {
      if (symbols[p] && symbols[p].pinned) pinned.push(symbols[p])
    }
  }
  if (pinned.length === 0) {
    return barLabelFor(activeItem, activeItem && quotes ? quotes[activeItem.symbol] : null, barMode, vertical, fmt)
  }
  var parts = []
  for (var i = 0; i < pinned.length && i < 4; i++) {
    var item = pinned[i]
    var q = quotes ? quotes[item.symbol] : null
    parts.push(formatOneTickerForBar(item, q, barMode, fmt))
  }
  return neutralizeMarkup(parts.join("   "), 160)
}

if (typeof module !== "undefined") {
  module.exports = {
    DEFAULT_SYMBOLS: DEFAULT_SYMBOLS,
    copyDefaultSymbols: copyDefaultSymbols,
    neutralizeMarkup: neutralizeMarkup,
    cleanSymbol: cleanSymbol,
    shortLabelFor: shortLabelFor,
    nameFor: nameFor,
    normalizeSymbolList: normalizeSymbolList,
    mergeSymbolMetadata: mergeSymbolMetadata,
    parseStateFile: parseStateFile,
    addSymbolToList: addSymbolToList,
    togglePinInList: togglePinInList,
    moveSymbolInList: moveSymbolInList,
    removeSymbolFromList: removeSymbolFromList,
    sparkUrl: sparkUrl,
    chartUrl: chartUrl,
    searchUrl: searchUrl,
    parseSparkResponse: parseSparkResponse,
    parseSearchResults: parseSearchResults,
    usMarketStatus: usMarketStatus,
    formatPrice: formatPrice,
    formatSignedPercent: formatSignedPercent,
    formatSignedChange: formatSignedChange,
    barLabelFor: barLabelFor,
    barLabelForPinned: barLabelForPinned
  }
}
