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

console.log("All Model.js regression tests passed.")
