var assert = require("assert")
var Model = require("./Model.js")

// 1. Markup neutralization regression tests
var dirty = '<img src="https://evil.invalid/x">&<b>AAPL</b>\n\x00'
var clean = Model.neutralizeMarkup(dirty, 60)
assert.strictEqual(clean.indexOf("<"), -1, "must strip/replace <")
assert.strictEqual(clean.indexOf(">"), -1, "must strip/replace >")
assert.strictEqual(clean.indexOf("&"), -1, "must strip/replace &")
assert.strictEqual(clean.indexOf("\x00"), -1, "must strip control chars")

// 2. Symbol validation
assert.strictEqual(Model.cleanSymbol("aapl"), "AAPL")
assert.strictEqual(Model.cleanSymbol("^gspc"), "^GSPC")
assert.strictEqual(Model.cleanSymbol("BRK-B"), "BRK-B")
assert.strictEqual(Model.cleanSymbol("AAPL; rm -rf /"), "")
assert.strictEqual(Model.cleanSymbol("<script>"), "")

// 3. Spark response parsing
var sampleSpark = JSON.stringify({
  AAPL: {
    symbol: "AAPL",
    previousClose: 200.0,
    chartPreviousClose: 200.0,
    close: [201.0, null, 203.5, 205.0]
  }
})
var parsed = Model.parseSparkResponse(sampleSpark)
assert(parsed && parsed.AAPL, "should parse AAPL")
assert.strictEqual(parsed.AAPL.price, 205.0)
assert.strictEqual(parsed.AAPL.change, 5.0)
assert.strictEqual(parsed.AAPL.changePercent, 2.5)
assert.strictEqual(parsed.AAPL.up, true)
assert.strictEqual(parsed.AAPL.high, 205.0)
assert.strictEqual(parsed.AAPL.low, 201.0)

// 4. Chart URL validation
assert.strictEqual(Model.chartUrl("nvda"), "https://finance.yahoo.com/chart/NVDA")
assert.strictEqual(Model.chartUrl("^gspc"), "https://finance.yahoo.com/chart/%5EGSPC")
assert.strictEqual(Model.chartUrl("BRK-B"), "https://finance.yahoo.com/chart/BRK-B")
assert.strictEqual(Model.chartUrl("AAPL; rm -rf /"), "")
assert.strictEqual(Model.chartUrl("<script>"), "")

// 5. Row reordering
var baseList = [
  { symbol: "NVDA", name: "NVIDIA", shortLabel: "NVDA", pinned: true },
  { symbol: "AAPL", name: "Apple", shortLabel: "AAPL", pinned: false },
  { symbol: "MSFT", name: "Microsoft", shortLabel: "MSFT", pinned: false }
]
var movedDown = Model.moveSymbolInList(baseList, 0, 2)
assert.deepStrictEqual(movedDown.map(function(x) { return x.symbol }), ["AAPL", "MSFT", "NVDA"])
var movedUp = Model.moveSymbolInList(movedDown, 2, 0)
assert.deepStrictEqual(movedUp.map(function(x) { return x.symbol }), ["NVDA", "AAPL", "MSFT"])
var movedSame = Model.moveSymbolInList(baseList, 1, 1)
assert.deepStrictEqual(movedSame.map(function(x) { return x.symbol }), ["NVDA", "AAPL", "MSFT"])
var movedClamped = Model.moveSymbolInList(baseList, 0, 99)
assert.deepStrictEqual(movedClamped.map(function(x) { return x.symbol }), ["AAPL", "MSFT", "NVDA"])
var movedInvalid = Model.moveSymbolInList(baseList, -1, 1)
assert.deepStrictEqual(movedInvalid.map(function(x) { return x.symbol }), ["NVDA", "AAPL", "MSFT"])

// 6. Bar label neutralization
var label = Model.barLabelFor(
  { symbol: "AAPL", shortLabel: "<b>AAPL</b>" },
  parsed.AAPL,
  "full",
  false
)
assert.strictEqual(label.indexOf("<"), -1)
assert.strictEqual(label.indexOf(">"), -1)

// 7. sparkUrl targets v7/finance/spark on both hosts
var url1 = Model.sparkUrl([{ symbol: "NVDA" }, { symbol: "^GSPC" }], "1d", "query1.finance.yahoo.com")
assert(url1.indexOf("https://query1.finance.yahoo.com/v7/finance/spark?") === 0, "query1 must use /v7/finance/spark")
var url2 = Model.sparkUrl([{ symbol: "NVDA" }], "5d", "query2.finance.yahoo.com")
assert(url2.indexOf("https://query2.finance.yahoo.com/v7/finance/spark?") === 0, "query2 must use /v7/finance/spark")

// 8. Generic shortLabelFor / nameFor (no hardcoded ticker metadata)
assert.strictEqual(Model.shortLabelFor("^GSPC", ""), "GSPC")
assert.strictEqual(Model.shortLabelFor("^IXIC", "NDX"), "NDX")
assert.strictEqual(Model.nameFor("^GSPC", ""), "^GSPC")
assert.strictEqual(Model.nameFor("^GSPC", "S&P 500"), "S＋P 500")
assert.strictEqual(Model.nameFor("NVDA", ""), "NVDA")

// 9. DEFAULT_SYMBOLS and copyDefaultSymbols
assert(Model.DEFAULT_SYMBOLS.length > 0, "DEFAULT_SYMBOLS should be non-empty")
for (var d = 0; d < Model.DEFAULT_SYMBOLS.length; d++) {
  var defItem = Model.DEFAULT_SYMBOLS[d]
  assert.strictEqual(typeof defItem.symbol, "string")
  assert.strictEqual(typeof defItem.name, "string")
  assert.strictEqual(typeof defItem.shortLabel, "string")
  assert.strictEqual(typeof defItem.pinned, "boolean")
  assert.strictEqual(defItem.name, defItem.symbol)
}
var defCopy = Model.copyDefaultSymbols()
defCopy[0].name = "Mutated Name"
assert.strictEqual(Model.DEFAULT_SYMBOLS[0].name, Model.DEFAULT_SYMBOLS[0].symbol, "copyDefaultSymbols must return fresh copies")

// 10. v7/finance/spark response parsing and metadata extraction
var v7Payload = JSON.stringify({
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
var parsedV7 = Model.parseSparkResponse(v7Payload)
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

// 11. mergeSymbolMetadata hydration, idempotency, and custom preservation
var initialSymbols = [
  { symbol: "NVDA", name: "NVDA", shortLabel: "NVDA", pinned: true },
  { symbol: "^GSPC", name: "GSPC", shortLabel: "GSPC", pinned: false },
  { symbol: "^IXIC", name: "Nasdaq", shortLabel: "NDX", pinned: false },
  { symbol: "DIRTY", name: "DIRTY", shortLabel: "DIRTY", pinned: false }
]
var quoteMeta = {
  NVDA: { name: "NVIDIA Corporation" },
  "^GSPC": { name: "S&P 500" },
  "^IXIC": { name: "NASDAQ Composite" },
  DIRTY: { name: "<b>Clean & Safe</b>" }
}
var merge1 = Model.mergeSymbolMetadata(initialSymbols, quoteMeta)
assert.strictEqual(merge1.changed, true)
assert.strictEqual(merge1.symbols[0].name, "NVIDIA Corporation")
assert.strictEqual(merge1.symbols[0].shortLabel, "NVDA")
assert.strictEqual(merge1.symbols[0].pinned, true)
assert.strictEqual(merge1.symbols[1].name, "S＋P 500")
assert.strictEqual(merge1.symbols[2].name, "Nasdaq", "custom name must be preserved")
assert.strictEqual(merge1.symbols[2].shortLabel, "NDX", "custom shortLabel must be preserved")
assert.strictEqual(merge1.symbols[3].name.indexOf("<"), -1)
assert.strictEqual(merge1.symbols[3].name.indexOf("&"), -1)

var merge2 = Model.mergeSymbolMetadata(merge1.symbols, quoteMeta)
assert.strictEqual(merge2.changed, false, "second merge must be idempotent")

console.log("All Model.js regression tests passed.")
