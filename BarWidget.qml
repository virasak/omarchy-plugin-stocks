import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "virasak.stocks"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool popupOpen: false
  property var symbols: Model.copyDefaultSymbols()
  property string activeSymbol: Model.DEFAULT_SYMBOLS.length > 0 ? Model.DEFAULT_SYMBOLS[0].symbol : ""
  property string range: "1d"
  property string barMode: "full"
  property var quotes: ({})
  property bool loading: false
  property bool refreshQueued: false
  property bool fetchFailed: false
  property real lastFetchMs: 0
  property bool _ignoreNextReload: false
  property int _sparkHostIndex: 0
  property int _retryCount: 0

  // Preview overrides for `omarchy agent look plugin --set ...`
  property string demoSymbol: ""
  property real demoPrice: NaN
  property real demoChangePercent: NaN

  // Search / Add Ticker / Edit Mode state
  property bool editMode: false
  property bool addingSymbol: false
  property int dragFromIndex: -1
  property int dragTargetIndex: -1
  property real dragStartY: 0
  property real dragOffsetY: 0
  property var searchResults: []
  property int searchSelectedIndex: 0
  property string pendingSearchQuery: ""
  property string activeSearchQuery: ""

  readonly property string stateFilePath: Quickshell.env("HOME") + "/.local/state/omarchy/settings/stocks.json"
  readonly property string userAgent: "Mozilla/5.0"

  readonly property color fgColor: root.bar ? root.bar.foreground : Commons.Color.popups.text
  readonly property color dimColor: Qt.darker(fgColor, 1.45)
  readonly property color faintColor: Qt.darker(fgColor, 1.9)
  readonly property color upColor: "#3fb950"
  readonly property color downColor: Commons.Color.urgent
  readonly property string fontName: root.bar ? root.bar.fontFamily : Style.font.family

  property string marketState: Model.usMarketStatus(Date.now())

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  function close() {
    cancelDrag()
    if (addingSymbol) stopAdding()
    editMode = false
    popupOpen = false
  }

  function exitEditMode() {
    cancelDrag()
    if (addingSymbol) stopAdding()
    editMode = false
  }

  function cancelDrag() {
    dragFromIndex = -1
    dragTargetIndex = -1
    dragStartY = 0
    dragOffsetY = 0
  }

  function fmtNum(val, decimals) {
    return Commons.I18n.formatNumber(val, decimals)
  }

  readonly property var activeItem: {
    if (demoSymbol !== "") {
      var cleanDemo = Model.cleanSymbol(demoSymbol) || (Model.DEFAULT_SYMBOLS.length > 0 ? Model.DEFAULT_SYMBOLS[0].symbol : "")
      return {
        symbol: cleanDemo,
        name: Model.nameFor(cleanDemo, ""),
        shortLabel: Model.shortLabelFor(cleanDemo, "")
      }
    }
    for (var i = 0; i < symbols.length; i++) {
      if (symbols[i].symbol === activeSymbol) return symbols[i]
    }
    return symbols.length > 0 ? symbols[0] : (Model.DEFAULT_SYMBOLS.length > 0 ? Model.DEFAULT_SYMBOLS[0] : { symbol: "", name: "", shortLabel: "", pinned: false })
  }

  readonly property var activeQuote: {
    if (!isNaN(demoPrice)) {
      var pct = isNaN(demoChangePercent) ? 1.25 : demoChangePercent
      var prev = demoPrice / (1 + pct / 100)
      return {
        symbol: activeItem.symbol,
        price: demoPrice,
        previousClose: prev,
        change: demoPrice - prev,
        changePercent: pct,
        high: demoPrice * 1.01,
        low: demoPrice * 0.99,
        points: [prev, prev * 1.002, demoPrice * 0.998, demoPrice],
        up: pct >= 0
      }
    }
    return quotes[activeItem.symbol] || null
  }

  readonly property string barText: {
    var vertical = root.bar ? root.bar.vertical : false
    if (demoSymbol !== "" || !isNaN(demoPrice)) {
      return Model.barLabelFor(activeItem, activeQuote, barMode, vertical, fmtNum)
    }
    return Model.barLabelForPinned(symbols, activeItem, quotes, barMode, vertical, fmtNum)
  }

  readonly property string statusLabel: {
    if (marketState === "open") return strings.t("market.open")
    if (marketState === "pre") return strings.t("market.pre")
    if (marketState === "after") return strings.t("market.after")
    return strings.t("market.closed")
  }

  readonly property string tooltipString: {
    var base = activeItem
      ? (activeItem.name && activeItem.name !== activeItem.symbol
          ? (activeItem.name + " (" + activeItem.symbol + ")")
          : activeItem.symbol)
      : strings.t("title")
    var safeBase = Model.neutralizeMarkup(base, 60)
    return Model.neutralizeMarkup(strings.t("tooltip.hint").arg(safeBase), 140)
  }

  FileView {
    id: stateFile
    path: root.stateFilePath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      if (root._ignoreNextReload) {
        root._ignoreNextReload = false
        return
      }
      var parsed = Model.parseStateFile(text())
      root.symbols = parsed.symbols
      root.activeSymbol = parsed.activeSymbol
      root.range = parsed.range
      root.barMode = parsed.barMode
      Qt.callLater(root.refresh)
    }
    onLoadFailed: {
      Qt.callLater(root.refresh)
    }
  }

  function saveState() {
    var payload = JSON.stringify({
      symbols: root.symbols,
      activeSymbol: root.activeSymbol,
      range: root.range,
      barMode: root.barMode
    }, null, 2)
    root._ignoreNextReload = true
    saveProc.payload = payload
    if (!saveProc.running) saveProc.running = true
  }

  Process {
    id: saveProc
    property string payload: ""
    command: [
      "bash", "-c",
      "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\"",
      "bash", root.stateFilePath, saveProc.payload
    ]
  }

  function selectSymbol(sym) {
    var clean = Model.cleanSymbol(sym)
    if (!clean || clean === root.activeSymbol) return
    root.activeSymbol = clean
    saveState()
  }

  function cycleSymbol(delta) {
    if (symbols.length <= 1) return
    var idx = 0
    for (var i = 0; i < symbols.length; i++) {
      if (symbols[i].symbol === activeSymbol) {
        idx = i
        break
      }
    }
    var nextIdx = (idx + delta + symbols.length) % symbols.length
    root.activeSymbol = symbols[nextIdx].symbol
    saveState()
  }

  function cycleBarMode() {
    if (barMode === "full") barMode = "compact"
    else if (barMode === "compact") barMode = "price"
    else barMode = "full"
    saveState()
  }

  function setRange(nextRange) {
    if (nextRange !== "1d" && nextRange !== "5d" && nextRange !== "1mo") return
    if (root.range === nextRange) return
    root.range = nextRange
    saveState()
    refresh()
  }

  function addTicker(sym, name) {
    var clean = Model.cleanSymbol(sym)
    if (!clean) return
    root.symbols = Model.addSymbolToList(root.symbols, clean, name || "")
    root.activeSymbol = clean
    stopAdding()
    saveState()
    refresh()
  }

  function togglePin(sym) {
    var clean = Model.cleanSymbol(sym)
    if (!clean) return
    root.symbols = Model.togglePinInList(root.symbols, clean)
    saveState()
  }

  function openChart(sym) {
    var url = Model.chartUrl(sym)
    if (!url) return
    Qt.openUrlExternally(url)
  }

  function moveTicker(fromIndex, toIndex) {
    if (fromIndex === toIndex || fromIndex < 0 || toIndex < 0) return
    root.symbols = Model.moveSymbolInList(root.symbols, fromIndex, toIndex)
    saveState()
  }

  function removeTicker(sym) {
    if (root.symbols.length <= 1) return
    cancelDrag()
    var next = Model.removeSymbolFromList(root.symbols, sym)
    root.symbols = next
    var stillHasActive = false
    for (var i = 0; i < next.length; i++) {
      if (next[i].symbol === root.activeSymbol) {
        stillHasActive = true
        break
      }
    }
    if (!stillHasActive && next.length > 0) {
      root.activeSymbol = next[0].symbol
    }
    saveState()
  }

  function startAdding() {
    addingSymbol = true
    searchResults = []
    searchSelectedIndex = 0
    Qt.callLater(function() {
      searchField.text = ""
      searchField.forceActiveFocus()
    })
  }

  function stopAdding() {
    addingSymbol = false
    searchResults = []
    searchSelectedIndex = 0
    searchDebounce.stop()
    searchField.text = ""
  }

  function commitSearchInput() {
    if (searchResults.length > 0 && searchSelectedIndex >= 0 && searchSelectedIndex < searchResults.length) {
      var pick = searchResults[searchSelectedIndex]
      addTicker(pick.symbol, pick.name)
      return
    }
    var typed = Model.cleanSymbol(searchField.text)
    if (typed) {
      addTicker(typed, "")
    }
  }

  function refresh() {
    marketState = Model.usMarketStatus(Date.now())
    if (sparkProc.running) {
      refreshQueued = true
      return
    }
    _sparkHostIndex = 0
    _startSparkFetch()
  }

  function _startSparkFetch() {
    var host = _sparkHostIndex === 1 ? "query2.finance.yahoo.com" : "query1.finance.yahoo.com"
    var url = Model.sparkUrl(root.symbols, root.range, host)
    sparkProc.lastExitCode = 0
    sparkProc.command = [
      "curl", "-fsS", "--max-time", "8", "--max-filesize", "262144",
      "-A", root.userAgent, url
    ]
    loading = true
    sparkProc.running = true
  }

  Timer {
    id: retryTimer
    interval: 10000
    repeat: false
    onTriggered: {
      root._retryCount += 1
      root.refresh()
    }
  }

  Process {
    id: sparkProc
    property int lastExitCode: 0
    onRunningChanged: {
      if (!running && root.refreshQueued) {
        root.refreshQueued = false
        Qt.callLater(root.refresh)
      }
    }
    onExited: function(code) {
      lastExitCode = code
      if (code !== 0) {
        console.warn("virasak.stocks: spark fetch failed (" + code + ") host=" + root._sparkHostIndex + " " + sparkStderr.text.trim())
        if (root._sparkHostIndex === 0) {
          root._sparkHostIndex = 1
          Qt.callLater(root._startSparkFetch)
          return
        }
        root.loading = false
        if (Object.keys(root.quotes).length === 0) {
          root.fetchFailed = true
          if (root._retryCount < 3 && !retryTimer.running) retryTimer.start()
        }
      }
    }
    stderr: StdioCollector {
      id: sparkStderr
      waitForEnd: true
    }
    stdout: StdioCollector {
      id: sparkStdout
      waitForEnd: true
      onStreamFinished: {
        if (sparkProc.lastExitCode !== 0) return
        var parsed = Model.parseSparkResponse(sparkStdout.text)
        if (parsed) {
          var merged = {}
          for (var existing in root.quotes) merged[existing] = root.quotes[existing]
          for (var k in parsed) merged[k] = parsed[k]
          root.quotes = merged
          var metaMerge = Model.mergeSymbolMetadata(root.symbols, parsed)
          if (metaMerge.changed) {
            root.symbols = metaMerge.symbols
            if (root.demoSymbol === "" && isNaN(root.demoPrice)) root.saveState()
          }
          root.fetchFailed = false
          root.loading = false
          root.lastFetchMs = Date.now()
          root._retryCount = 0
          retryTimer.stop()
        } else if (root._sparkHostIndex === 0) {
          root._sparkHostIndex = 1
          Qt.callLater(root._startSparkFetch)
        } else {
          root.loading = false
          if (Object.keys(root.quotes).length === 0) {
            root.fetchFailed = true
            if (root._retryCount < 3 && !retryTimer.running) retryTimer.start()
          }
        }
      }
    }
  }

  Timer {
    id: searchDebounce
    interval: 280
    onTriggered: root.runSearch()
  }

  function runSearch() {
    var q = String(searchField.text || "").trim()
    if (q.length < 1) {
      searchResults = []
      return
    }
    pendingSearchQuery = q
    if (!searchProc.running) startSearchProc()
  }

  function startSearchProc() {
    activeSearchQuery = pendingSearchQuery
    var url = Model.searchUrl(activeSearchQuery)
    if (!url) return
    searchProc.command = [
      "curl", "-fsS", "--max-time", "6", "--max-filesize", "131072",
      "-A", root.userAgent, url
    ]
    searchProc.running = true
  }

  Process {
    id: searchProc
    onRunningChanged: {
      if (!running && root.pendingSearchQuery !== root.activeSearchQuery && root.addingSymbol) {
        Qt.callLater(root.startSearchProc)
      }
    }
    stdout: StdioCollector {
      id: searchStdout
      waitForEnd: true
      onStreamFinished: {
        if (!root.addingSymbol) return
        root.searchResults = Model.parseSearchResults(searchStdout.text, root.symbols)
        root.searchSelectedIndex = 0
      }
    }
  }

  // Refresh every 60s during active US trading sessions, every 5m when closed
  Timer {
    interval: root.marketState === "closed" ? 300000 : 60000
    running: true
    repeat: true
    onTriggered: root.refresh()
  }

  Component.onCompleted: {
    Qt.callLater(root.refresh)
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barText
    tooltipText: root.popupOpen ? "" : root.tooltipString
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.refresh()
      } else if (mouseButton === Qt.MiddleButton) {
        root.cycleBarMode()
      } else {
        root.popupOpen = !root.popupOpen
        if (root.popupOpen && (Object.keys(root.quotes).length === 0 || Date.now() - root.lastFetchMs > 15000)) {
          root.refresh()
        }
      }
    }
    onWheelMoved: function(delta) {
      root.cycleSymbol(delta > 0 ? -1 : 1)
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(376))
    contentHeight: popup.fittedContentHeight(mainColumn.implicitHeight, Style.space(620))

    Column {
      id: mainColumn
      width: parent.width
      spacing: Style.space(12)

      // ---- Header: Title + Market Status + Range selector + Refresh
      Item {
        width: parent.width
        height: Math.max(headerLeft.implicitHeight, headerRight.implicitHeight)

        Column {
          id: headerLeft
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          Text {
            textFormat: Text.PlainText
            text: strings.t("title")
            color: root.fgColor
            font.family: root.fontName
            font.pixelSize: Style.font.subtitle
            font.bold: true
          }

          Row {
            spacing: Style.space(6)

            Rectangle {
              width: Style.space(6)
              height: Style.space(6)
              radius: width / 2
              anchors.verticalCenter: parent.verticalCenter
              color: root.marketState === "open"
                ? root.upColor
                : (root.marketState === "pre" || root.marketState === "after" ? Commons.Color.warning : root.faintColor)
            }

            Text {
              textFormat: Text.PlainText
              text: root.statusLabel
              color: root.dimColor
              font.family: root.fontName
              font.pixelSize: Style.font.caption
              font.letterSpacing: 0.6
            }
          }
        }

        Row {
          id: headerRight
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(4)

          Repeater {
            model: [
              { id: "1d", label: strings.t("range.1d") },
              { id: "5d", label: strings.t("range.5d") },
              { id: "1mo", label: strings.t("range.1mo") }
            ]

            Rectangle {
              required property var modelData
              readonly property bool selected: root.range === modelData.id
              width: rangeLabel.implicitWidth + Style.space(12)
              height: Style.space(22)
              radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
              color: selected
                ? Style.selectedFillFor(root.fgColor, Commons.Color.accent)
                : (rangeHover.hovered ? Style.hoverFillFor(root.fgColor, Commons.Color.accent) : "transparent")
              border.width: selected ? 1 : 0
              border.color: Style.selectedBorderFor(root.fgColor, Commons.Color.accent)

              Text {
                id: rangeLabel
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: parent.modelData.label
                color: parent.selected ? root.fgColor : root.dimColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
                font.bold: parent.selected
              }

              HoverHandler {
                id: rangeHover
                cursorShape: Qt.PointingHandCursor
              }
              TapHandler {
                onTapped: root.setRange(parent.modelData.id)
              }
            }
          }

          PanelActionButton {
            iconText: "󰑐"
            tooltipText: strings.t("action.refresh")
            foreground: root.dimColor
            hoverColor: root.fgColor
            fontFamily: root.fontName
            onClicked: root.refresh()
          }
        }
      }

      // ---- Selected Stock Hero Card + Intraday Sparkline
      BorderSurface {
        width: parent.width
        implicitHeight: heroInner.implicitHeight + Style.space(20)
        radius: Style.cornerRadius
        color: Style.normalFillFor(root.fgColor, Commons.Color.accent)
        borderSpec: Border.controlSpec("normal", root.fgColor, Commons.Color.accent)

        Column {
          id: heroInner
          x: Style.space(12)
          y: Style.space(10)
          width: parent.width - Style.space(24)
          spacing: Style.space(8)

          Item {
            width: parent.width
            height: Math.max(heroTitleCol.implicitHeight, heroPriceCol.implicitHeight)

            Column {
              id: heroTitleCol
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)
              width: parent.width - heroPriceCol.implicitWidth - Style.space(8)

              Text {
                textFormat: Text.PlainText
                text: root.activeItem ? root.activeItem.shortLabel : ""
                color: root.fgColor
                font.family: root.fontName
                font.pixelSize: Style.font.heading
                font.bold: true
                elide: Text.ElideRight
                width: parent.width
              }

              Text {
                textFormat: Text.PlainText
                text: root.activeItem ? root.activeItem.name : ""
                color: root.dimColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
                width: parent.width
              }
            }

            Column {
              id: heroPriceCol
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)

              Text {
                anchors.right: parent.right
                textFormat: Text.PlainText
                text: root.activeQuote ? ("$" + Model.formatPrice(root.activeQuote.price, root.fmtNum)) : "—"
                color: root.fgColor
                font.family: root.fontName
                font.pixelSize: Style.font.heading
                font.bold: true
              }

              Text {
                anchors.right: parent.right
                textFormat: Text.PlainText
                text: root.activeQuote
                  ? (Model.formatSignedChange(root.activeQuote.change, root.fmtNum)
                     + " (" + Model.formatSignedPercent(root.activeQuote.changePercent, root.fmtNum) + ")")
                  : (root.loading ? strings.t("empty.loading") : strings.t("empty.offline"))
                color: root.activeQuote ? (root.activeQuote.up ? root.upColor : root.downColor) : root.dimColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }
          }

          Sparkline {
            width: parent.width
            height: Style.space(58)
            visible: root.activeQuote !== null && root.activeQuote.points.length >= 2
            points: root.activeQuote ? root.activeQuote.points : []
            previousClose: root.activeQuote ? root.activeQuote.previousClose : 0
            lineColor: root.activeQuote && !root.activeQuote.up ? root.downColor : root.upColor
            baselineColor: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.25)
          }

          Row {
            visible: root.activeQuote !== null
            spacing: Style.space(18)

            Row {
              spacing: Style.space(4)
              Text {
                textFormat: Text.PlainText
                text: strings.t("stats.high")
                color: root.faintColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
              }
              Text {
                textFormat: Text.PlainText
                text: root.activeQuote ? ("$" + Model.formatPrice(root.activeQuote.high, root.fmtNum)) : ""
                color: root.dimColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
              }
            }

            Row {
              spacing: Style.space(4)
              Text {
                textFormat: Text.PlainText
                text: strings.t("stats.low")
                color: root.faintColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
              }
              Text {
                textFormat: Text.PlainText
                text: root.activeQuote ? ("$" + Model.formatPrice(root.activeQuote.low, root.fmtNum)) : ""
                color: root.dimColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
              }
            }

            Row {
              spacing: Style.space(4)
              Text {
                textFormat: Text.PlainText
                text: strings.t("stats.prev")
                color: root.faintColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
              }
              Text {
                textFormat: Text.PlainText
                text: root.activeQuote ? ("$" + Model.formatPrice(root.activeQuote.previousClose, root.fmtNum)) : ""
                color: root.dimColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
              }
            }
          }
        }
      }

      // ---- Watchlist Rows
      Column {
        id: watchlistCol
        width: parent.width
        spacing: Style.space(4)

        readonly property real rowPitch: Style.space(36) + spacing

        Repeater {
          model: root.symbols

          Rectangle {
            id: rowItem
            required property var modelData
            required property int index

            readonly property var rowQuote: root.quotes[modelData.symbol] || null
            readonly property bool isCurrent: modelData.symbol === root.activeSymbol
            readonly property bool isUp: !rowQuote || rowQuote.up
            readonly property bool isDragging: root.dragFromIndex === index
            readonly property real shiftY: {
              if (root.dragFromIndex < 0 || root.dragTargetIndex < 0 || isDragging) return 0
              if (root.dragFromIndex < root.dragTargetIndex) {
                return (index > root.dragFromIndex && index <= root.dragTargetIndex) ? -watchlistCol.rowPitch : 0
              }
              if (root.dragFromIndex > root.dragTargetIndex) {
                return (index >= root.dragTargetIndex && index < root.dragFromIndex) ? watchlistCol.rowPitch : 0
              }
              return 0
            }

            width: parent.width
            height: Style.space(36)
            z: isDragging ? 10 : 0
            radius: Style.cornerRadius
            color: (isCurrent || isDragging)
              ? Style.selectedFillFor(root.fgColor, Commons.Color.accent)
              : (rowHover.hovered && root.dragFromIndex < 0 ? Style.hoverFillFor(root.fgColor, Commons.Color.accent) : "transparent")
            border.width: (isCurrent || isDragging) ? 1 : 0
            border.color: isDragging ? Commons.Color.accent : Style.selectedBorderFor(root.fgColor, Commons.Color.accent)

            transform: Translate {
              y: rowItem.isDragging ? root.dragOffsetY : rowItem.shiftY
              Behavior on y {
                enabled: !rowItem.isDragging && root.dragFromIndex >= 0
                NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
              }
            }

            HoverHandler {
              id: rowHover
              cursorShape: root.dragFromIndex >= 0 ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            }

            TapHandler {
              enabled: root.dragFromIndex < 0
              onTapped: root.selectSymbol(rowItem.modelData.symbol)
            }

            // Left: Toolbar pin checkbox (normal mode)
            Rectangle {
              id: pinCheck
              visible: !root.editMode
              anchors.left: parent.left
              anchors.leftMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(16)
              height: Style.space(16)
              radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(4)) : 0
              color: rowItem.modelData.pinned
                ? Style.selectedFillFor(root.fgColor, Commons.Color.accent)
                : (pinHover.hovered ? Style.hoverFillFor(root.fgColor, Commons.Color.accent) : "transparent")
              border.width: 1
              border.color: rowItem.modelData.pinned
                ? Commons.Color.accent
                : (pinHover.hovered ? root.fgColor : root.faintColor)

              Text {
                anchors.centerIn: parent
                visible: rowItem.modelData.pinned
                textFormat: Text.PlainText
                text: "✓"
                color: root.fgColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              HoverHandler {
                id: pinHover
                cursorShape: Qt.PointingHandCursor
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: function(mouse) {
                  mouse.accepted = true
                  root.togglePin(rowItem.modelData.symbol)
                }
              }
            }

            // Left: Drag handle (edit mode)
            Item {
              id: dragHandle
              visible: root.editMode
              anchors.left: parent.left
              anchors.leftMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(20)
              height: parent.height

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "󰇝"
                color: !dragMouse.enabled
                  ? root.faintColor
                  : (rowItem.isDragging || dragMouse.containsMouse ? root.fgColor : root.dimColor)
                font.family: root.fontName
                font.pixelSize: Style.font.body
              }

              MouseArea {
                id: dragMouse
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                enabled: root.editMode && root.symbols.length > 1
                cursorShape: !enabled ? Qt.ArrowCursor : (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor)

                onPressed: function(mouse) {
                  mouse.accepted = true
                  root.dragFromIndex = rowItem.index
                  root.dragTargetIndex = rowItem.index
                  root.dragStartY = dragHandle.mapToItem(watchlistCol, 0, mouse.y).y
                  root.dragOffsetY = 0
                }

                onPositionChanged: function(mouse) {
                  if (!rowItem.isDragging) return
                  var currentY = dragHandle.mapToItem(watchlistCol, 0, mouse.y).y
                  var dy = currentY - root.dragStartY
                  var minDy = -rowItem.index * watchlistCol.rowPitch
                  var maxDy = (root.symbols.length - 1 - rowItem.index) * watchlistCol.rowPitch
                  root.dragOffsetY = Math.max(minDy, Math.min(maxDy, dy))
                  var target = Math.round(rowItem.index + root.dragOffsetY / watchlistCol.rowPitch)
                  root.dragTargetIndex = Math.max(0, Math.min(root.symbols.length - 1, target))
                }

                onReleased: {
                  var from = root.dragFromIndex
                  var to = root.dragTargetIndex
                  root.cancelDrag()
                  if (from >= 0 && to >= 0 && from !== to) {
                    root.moveTicker(from, to)
                  }
                }

                onCanceled: {
                  root.cancelDrag()
                }
              }

              PanelToolTip {
                visible: dragMouse.containsMouse && root.dragFromIndex < 0 && dragMouse.enabled
                text: strings.t("action.reorder")
                fontFamily: root.fontName
              }
            }

            // Symbol + Name
            Column {
              id: symCol
              anchors.left: pinCheck.right
              anchors.leftMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(82)
              spacing: Style.space(1)

              Text {
                textFormat: Text.PlainText
                text: rowItem.modelData.shortLabel || rowItem.modelData.symbol
                color: root.fgColor
                font.family: root.fontName
                font.pixelSize: Style.font.bodySmall
                font.bold: true
                elide: Text.ElideRight
                width: parent.width
              }

              Text {
                textFormat: Text.PlainText
                text: rowItem.modelData.name
                color: root.dimColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
                width: parent.width
              }
            }

            // Middle: Mini Sparkline
            Sparkline {
              anchors.left: symCol.right
              anchors.leftMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(52)
              height: Style.space(20)
              visible: rowItem.rowQuote !== null && rowItem.rowQuote.points.length >= 2
              points: rowItem.rowQuote ? rowItem.rowQuote.points : []
              previousClose: rowItem.rowQuote ? rowItem.rowQuote.previousClose : 0
              lineColor: rowItem.isUp ? root.upColor : root.downColor
              showFill: false
              showBaseline: false
              lineWidth: 1.4
            }

            // Right: Price + % Badge + Chart / Remove button
            Row {
              anchors.right: parent.right
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(5)

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: rowItem.rowQuote ? ("$" + Model.formatPrice(rowItem.rowQuote.price, root.fmtNum)) : "—"
                color: root.fgColor
                font.family: root.fontName
                font.pixelSize: Style.font.bodySmall
              }

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: pctText.implicitWidth + Style.space(10)
                height: Style.space(20)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(4)) : 0
                color: rowItem.rowQuote
                  ? Qt.rgba(
                      (rowItem.isUp ? root.upColor : root.downColor).r,
                      (rowItem.isUp ? root.upColor : root.downColor).g,
                      (rowItem.isUp ? root.upColor : root.downColor).b,
                      0.18
                    )
                  : "transparent"

                Text {
                  id: pctText
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: rowItem.rowQuote
                    ? Model.formatSignedPercent(rowItem.rowQuote.changePercent, root.fmtNum)
                    : ""
                  color: rowItem.isUp ? root.upColor : root.downColor
                  font.family: root.fontName
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
              }

              PanelActionButton {
                visible: !root.editMode
                anchors.verticalCenter: parent.verticalCenter
                iconText: "󰏌"
                fontSize: Style.font.caption
                tooltipText: Model.neutralizeMarkup(strings.t("action.chart").arg(rowItem.modelData.shortLabel || rowItem.modelData.symbol), 60)
                foreground: root.dimColor
                hoverColor: root.fgColor
                fontFamily: root.fontName
                onClicked: root.openChart(rowItem.modelData.symbol)
              }

              PanelActionButton {
                visible: root.editMode
                enabled: root.symbols.length > 1
                anchors.verticalCenter: parent.verticalCenter
                iconText: "✕"
                fontSize: Style.font.caption
                tooltipText: Model.neutralizeMarkup(strings.t("action.remove").arg(rowItem.modelData.shortLabel), 40)
                foreground: root.dimColor
                hoverColor: root.downColor
                fontFamily: root.fontName
                onClicked: root.removeTicker(rowItem.modelData.symbol)
              }
            }
          }
        }
      }

      // ---- Edit Mode / Add Symbol Button / Inline Search
      Column {
        width: parent.width
        spacing: Style.space(6)

        Button {
          width: parent.width
          height: Style.spacing.controlHeight
          visible: !root.editMode
          text: strings.t("edit.enter")
          fontSize: Style.font.bodySmall
          foreground: root.fgColor
          fontFamily: root.fontName
          bordered: true
          onClicked: root.editMode = true
        }

        Row {
          width: parent.width
          spacing: Style.space(6)
          visible: root.editMode && !root.addingSymbol

          Button {
            width: Math.floor((parent.width - parent.spacing) / 2)
            height: Style.spacing.controlHeight
            text: strings.t("search.add")
            fontSize: Style.font.bodySmall
            foreground: root.fgColor
            fontFamily: root.fontName
            bordered: true
            onClicked: root.startAdding()
          }

          Button {
            width: parent.width - parent.spacing - Math.floor((parent.width - parent.spacing) / 2)
            height: Style.spacing.controlHeight
            text: strings.t("edit.done")
            fontSize: Style.font.bodySmall
            foreground: root.fgColor
            fontFamily: root.fontName
            bordered: true
            onClicked: root.exitEditMode()
          }
        }

        TextField {
          id: searchField
          visible: root.addingSymbol
          width: parent.width
          trailingPadding: cancelAddBtn.width + Style.space(8)
          placeholderText: strings.t("search.placeholder")
          foreground: root.fgColor
          font.family: root.fontName

          onTextChanged: {
            if (root.addingSymbol) searchDebounce.restart()
          }

          Keys.onEscapePressed: root.stopAdding()
          Keys.onReturnPressed: root.commitSearchInput()
          Keys.onEnterPressed: root.commitSearchInput()
          Keys.onDownPressed: {
            if (root.searchSelectedIndex < root.searchResults.length - 1) root.searchSelectedIndex++
          }
          Keys.onUpPressed: {
            if (root.searchSelectedIndex > 0) root.searchSelectedIndex--
          }

          PanelActionButton {
            id: cancelAddBtn
            anchors.right: parent.right
            anchors.rightMargin: Style.space(4)
            anchors.verticalCenter: parent.verticalCenter
            iconText: "✕"
            fontSize: Style.font.bodySmall
            tooltipText: strings.t("search.cancel")
            foreground: root.dimColor
            hoverColor: root.fgColor
            fontFamily: root.fontName
            onClicked: root.stopAdding()
          }
        }

        Column {
          visible: root.addingSymbol && root.searchResults.length > 0
          width: parent.width
          spacing: Style.space(2)

          Repeater {
            model: root.searchResults

            Rectangle {
              id: resultRow
              required property var modelData
              required property int index

              width: parent.width
              height: Style.space(28)
              radius: Style.cornerRadius
              color: (index === root.searchSelectedIndex || resHover.hovered)
                ? Style.hoverFillFor(root.fgColor, Commons.Color.accent)
                : "transparent"

              HoverHandler {
                id: resHover
                cursorShape: Qt.PointingHandCursor
                onHoveredChanged: if (hovered) root.searchSelectedIndex = resultRow.index
              }

              TapHandler {
                onTapped: root.addTicker(resultRow.modelData.symbol, resultRow.modelData.name)
              }

              Row {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(8)
                anchors.right: exchText.left
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(8)

                Text {
                  textFormat: Text.PlainText
                  text: resultRow.modelData.symbol
                  color: root.fgColor
                  font.family: root.fontName
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                }

                Text {
                  textFormat: Text.PlainText
                  text: resultRow.modelData.name
                  color: root.dimColor
                  font.family: root.fontName
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                  width: Math.max(Style.space(60), parent.width - Style.space(60))
                }
              }

              Text {
                id: exchText
                anchors.right: parent.right
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: resultRow.modelData.exchange
                color: root.faintColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
              }
            }
          }
        }
      }
    }
  }
}
