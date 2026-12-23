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
  property string _lastSavedPayload: ""
  property var _writtenPayloads: []
  property bool _saveQueued: false
  property int _sparkHostIndex: 0
  property int _retryCount: 0
  property int _wheelAccumulator: 0

  // Preview overrides for `omarchy agent look plugin --set ...`
  property string demoSymbol: ""
  property real demoPrice: NaN
  property real demoChangePercent: NaN

  property var popupState: Model.createPopupState()
  readonly property string popupMode: popupState.mode
  readonly property var popupContext: popupState.context
  readonly property var searchResults: (popupContext && popupContext.searchResults) ? popupContext.searchResults : []

  readonly property bool autoRefreshEnabled: root.setting("autoRefresh", true) !== false
  readonly property int activeRefreshMs: Model.clampRefreshSeconds(
    root.setting("refreshSeconds", Model.DEFAULT_REFRESH_SECONDS)
  ) * 1000
  readonly property bool isDemoMode: demoSymbol !== "" || !isNaN(demoPrice)

  readonly property string stateFilePath: Quickshell.env("HOME") + "/.local/state/omarchy/settings/stocks.json"
  readonly property string userAgent: "Mozilla/5.0"
  readonly property string sourceUrl: Model.SOURCE_URL

  readonly property color fgColor: root.bar ? root.bar.foreground : Commons.Color.popups.text
  readonly property bool darkPopupSurface: Util.luminance(Commons.Color.popups.background) < 0.5
  readonly property color dimColor: Util.alpha(fgColor, 0.72)
  readonly property color faintColor: Util.alpha(fgColor, 0.48)
  readonly property color upColor: darkPopupSurface ? "#3fb950" : "#1a7f37"
  readonly property color downColor: Commons.Color.urgent
  readonly property string fontName: root.bar ? root.bar.fontFamily : Style.font.family

  property string marketState: Model.usMarketStatus(Date.now())

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  function dispatchPopup(type, payload) {
    const result = Model.reducePopupState(root.popupState, { type: type, payload: payload })
    root.popupState = result.state
    for (let i = 0; i < result.effects.length; i++) {
      const eff = result.effects[i]
      if (eff.type === "closePopup") popupOpen = false
      else if (eff.type === "selectSymbol") selectSymbol(eff.symbol)
      else if (eff.type === "togglePin") togglePin(eff.symbol)
      else if (eff.type === "openChart") openChart(eff.symbol)
      else if (eff.type === "addTicker") addTicker(eff.symbol, eff.name)
      else if (eff.type === "removeTicker") removeTicker(eff.symbol)
      else if (eff.type === "moveTicker") moveTicker(eff.from, eff.to)
      else if (eff.type === "resetDrag") watchlistCol.resetDrag()
      else if (eff.type === "focusSearchInput") tickerSearch.focusInput()
      else if (eff.type === "clearSearchInput") tickerSearch.clearInput()
      else if (eff.type === "stopSearchDebounce") searchDebounce.stop()
      else if (eff.type === "restartSearchDebounce") searchDebounce.restart()
    }
  }

  function close() {
    dispatchPopup(Model.PopupEvent.ClosePopup, null)
  }

  function enterEditMode() {
    dispatchPopup(Model.PopupEvent.EnterEdit, null)
  }

  function exitEditMode() {
    dispatchPopup(Model.PopupEvent.ExitEdit, null)
  }

  function fmtNum(val, decimals) {
    return Commons.I18n.formatNumber(val, decimals)
  }

  readonly property var activeItem: {
    if (demoSymbol !== "") {
      const cleanDemo = Model.cleanSymbol(demoSymbol) || (Model.DEFAULT_SYMBOLS.length > 0 ? Model.DEFAULT_SYMBOLS[0].symbol : "")
      return {
        symbol: cleanDemo,
        name: Model.nameFor(cleanDemo, ""),
        shortLabel: Model.shortLabelFor(cleanDemo, "")
      }
    }
    for (let i = 0; i < symbols.length; i++) {
      if (symbols[i].symbol === activeSymbol) return symbols[i]
    }
    return symbols.length > 0 ? symbols[0] : (Model.DEFAULT_SYMBOLS.length > 0 ? Model.DEFAULT_SYMBOLS[0] : { symbol: "", name: "", shortLabel: "", pinned: false })
  }

  readonly property var activeQuote: {
    if (!isNaN(demoPrice)) {
      const pct = isNaN(demoChangePercent) ? 1.25 : demoChangePercent
      const prev = demoPrice / (1 + pct / 100)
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
    if (root.isDemoMode) {
      return Model.barLabelFor(activeItem, activeQuote, barMode, root.vertical, fmtNum)
    }
    return Model.barLabelForPinned(symbols, activeItem, quotes, barMode, root.vertical, fmtNum)
  }

  readonly property string statusLabel: {
    if (marketState === "open") return strings.t("market.open")
    if (marketState === "pre") return strings.t("market.pre")
    if (marketState === "after") return strings.t("market.after")
    return strings.t("market.closed")
  }

  readonly property string tooltipString: Model.tooltipTextFor(
    activeItem,
    strings.t("title"),
    strings.t("tooltip.hint")
  )

  FileView {
    id: stateFile
    path: root.stateFilePath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      if (root.isDemoMode || saveProc.running || root._saveQueued) return
      const raw = text()
      const trimmed = raw.trim()
      if (trimmed !== "" && (trimmed === root._lastSavedPayload.trim() || root._writtenPayloads.indexOf(trimmed) !== -1)) {
        return
      }
      const parsed = Model.parseStateFile(raw)
      root.symbols = parsed.symbols
      root.activeSymbol = parsed.activeSymbol
      root.range = parsed.range
      root.barMode = parsed.barMode
      Qt.callLater(function() { if (!root.isDemoMode) root.refresh(true) })
    }
    onLoadFailed: {
      Qt.callLater(function() { if (!root.isDemoMode) root.refresh(false) })
    }
  }

  function _startSaveProc() {
    const payload = root._lastSavedPayload
    const trimmed = payload.trim()
    if (trimmed !== "") {
      root._writtenPayloads = root._writtenPayloads.concat([trimmed]).slice(-6)
    }
    saveProc.command = [
      "bash", "-c",
      "mkdir -p \"$(dirname \"$1\")\" && tmp=\"$1.tmp.$$\" && printf '%s\\n' \"$2\" > \"$tmp\" && mv -f \"$tmp\" \"$1\"",
      "bash", root.stateFilePath, payload
    ]
    saveProc.running = true
  }

  function saveState() {
    const payload = Model.serializeState({
      symbols: root.symbols,
      activeSymbol: root.activeSymbol,
      range: root.range,
      barMode: root.barMode
    })
    root._lastSavedPayload = payload
    if (saveProc.running) {
      root._saveQueued = true
    } else {
      _startSaveProc()
    }
  }

  Process {
    id: saveProc
    onRunningChanged: {
      if (!running && root._saveQueued) {
        root._saveQueued = false
        Qt.callLater(root._startSaveProc)
      }
    }
  }

  function selectSymbol(sym) {
    const clean = Model.cleanSymbol(sym)
    if (!clean || clean === root.activeSymbol) return
    root.activeSymbol = clean
    saveState()
  }

  function cycleSymbol(delta) {
    const nextSym = Model.cycleActiveSymbol(root.symbols, root.activeSymbol, delta)
    if (!nextSym || nextSym === root.activeSymbol) return
    root.activeSymbol = nextSym
    saveState()
  }

  function cycleBarMode() {
    root.barMode = Model.nextBarMode(root.barMode)
    saveState()
  }

  function setRange(nextRange) {
    if (!Model.isValidRange(nextRange) || root.range === nextRange) return
    root.range = nextRange
    saveState()
    refresh(true)
  }

  function addTicker(sym, name) {
    const clean = Model.cleanSymbol(sym)
    if (!clean) return
    root.symbols = Model.addSymbolToList(root.symbols, clean, name || "")
    root.activeSymbol = clean
    saveState()
    refresh(true)
  }

  function togglePin(sym) {
    const clean = Model.cleanSymbol(sym)
    if (!clean) return
    root.symbols = Model.togglePinInList(root.symbols, clean)
    saveState()
  }

  function openChart(sym) {
    const url = Model.chartUrl(sym)
    if (!url) return
    Qt.openUrlExternally(url)
  }

  function openSource() {
    Qt.openUrlExternally(Model.SOURCE_URL)
  }

  function moveTicker(fromIndex, toIndex) {
    if (fromIndex === toIndex || fromIndex < 0 || toIndex < 0) return
    root.symbols = Model.moveSymbolInList(root.symbols, fromIndex, toIndex)
    saveState()
  }

  function removeTicker(sym) {
    if (root.symbols.length <= 1) return
    const next = Model.removeSymbolFromList(root.symbols, sym)
    root.symbols = next
    root.activeSymbol = Model.resolveActiveSymbol(next, root.activeSymbol)
    saveState()
  }

  function startAdding() {
    if (Model.canDispatch(root.popupState, Model.PopupEvent.EnterEdit)) {
      dispatchPopup(Model.PopupEvent.EnterEdit, null)
    }
    dispatchPopup(Model.PopupEvent.StartAdd, null)
  }

  function stopAdding() {
    dispatchPopup(Model.PopupEvent.StopAdd, null)
  }

  function refresh(resetRetries) {
    marketState = Model.usMarketStatus(Date.now())
    if (resetRetries === true) {
      _retryCount = 0
      retryTimer.stop()
    }
    if (sparkProc.running) {
      refreshQueued = true
      return
    }
    _sparkHostIndex = 0
    _startSparkFetch()
  }

  function _startSparkFetch() {
    const host = Model.SPARK_HOSTS[root._sparkHostIndex] || Model.SPARK_HOSTS[0]
    const url = Model.sparkUrl(root.symbols, root.range, host)
    sparkProc.command = [
      "curl", "-fsS", "--proto", "=https", "--proto-redir", "=https",
      "--connect-timeout", "4", "--max-time", "8",
      "--max-filesize", String(Model.MAX_RESPONSE_LENGTH),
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
      root.refresh(false)
    }
  }

  Process {
    id: sparkProc
    onRunningChanged: {
      if (!running && root.refreshQueued) {
        root.refreshQueued = false
        Qt.callLater(function() { root.refresh(false) })
      }
    }
    onExited: function(code) {
      if (code !== 0) {
        console.warn("virasak.stocks: spark fetch failed (" + code + ") host=" + root._sparkHostIndex + " " + sparkStderr.text.trim())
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
        const parsed = Model.parseSparkResponse(sparkStdout.text)
        if (parsed) {
          const merged = {}
          for (const existing in root.quotes) merged[existing] = root.quotes[existing]
          for (const k in parsed) merged[k] = parsed[k]
          root.quotes = merged
          const metaMerge = Model.mergeSymbolMetadata(root.symbols, parsed)
          if (metaMerge.changed) {
            root.symbols = metaMerge.symbols
            if (!root.isDemoMode) root.saveState()
          }
          root.fetchFailed = false
          root.loading = false
          root.lastFetchMs = Date.now()
          root._retryCount = 0
          retryTimer.stop()
        } else if (root._sparkHostIndex + 1 < Model.SPARK_HOSTS.length) {
          root._sparkHostIndex += 1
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
    if (!Model.canDispatch(root.popupState, Model.PopupEvent.SearchStarted)) return
    const q = String(root.popupContext.pendingSearchQuery || "").trim()
    if (q.length < 1) {
      dispatchPopup(Model.PopupEvent.SearchQueryChange, { query: "" })
      return
    }
    if (!searchProc.running) startSearchProc()
  }

  function startSearchProc() {
    if (!Model.canDispatch(root.popupState, Model.PopupEvent.SearchStarted)) return
    const query = String(root.popupContext.pendingSearchQuery || "").trim()
    const url = Model.searchUrl(query)
    if (!url) return
    searchProc.requestQuery = query
    dispatchPopup(Model.PopupEvent.SearchStarted, { query: query })
    searchProc.command = [
      "curl", "-fsS", "--proto", "=https", "--proto-redir", "=https",
      "--connect-timeout", "4", "--max-time", "6",
      "--max-filesize", "131072",
      "-A", root.userAgent, url
    ]
    searchProc.running = true
  }

  Process {
    id: searchProc
    property string requestQuery: ""
    onRunningChanged: {
      if (!running && Model.canDispatch(root.popupState, Model.PopupEvent.SearchStarted)) {
        const pending = String(root.popupContext.pendingSearchQuery || "").trim()
        if (pending !== "" && pending !== root.popupContext.activeSearchQuery) {
          Qt.callLater(root.startSearchProc)
        }
      }
    }
    onExited: function(code) {
      if (code !== 0) {
        console.warn("virasak.stocks: search fetch failed (" + code + ") " + searchStderr.text.trim())
      }
    }
    stderr: StdioCollector {
      id: searchStderr
      waitForEnd: true
    }
    stdout: StdioCollector {
      id: searchStdout
      waitForEnd: true
      onStreamFinished: {
        root.dispatchPopup(Model.PopupEvent.SearchResultsLoaded, {
          query: searchProc.requestQuery,
          results: Model.parseSearchResults(searchStdout.text, root.symbols)
        })
      }
    }
  }

  Timer {
    id: refreshTimer
    interval: root.marketState === "closed" ? Model.CLOSED_REFRESH_SECONDS * 1000 : root.activeRefreshMs
    running: root.autoRefreshEnabled && !root.isDemoMode && (!root.bar || !root.bar.sessionLocked)
    repeat: true
    onTriggered: root.refresh(false)
  }

  Component.onCompleted: {
    Qt.callLater(function() {
      if (!root.isDemoMode) root.refresh(false)
    })
  }

  Component.onDestruction: {
    refreshTimer.stop()
    retryTimer.stop()
    searchDebounce.stop()
    sparkProc.running = false
    searchProc.running = false
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barText
    tooltipText: root.popupOpen ? "" : root.tooltipString
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.refresh(true)
      } else if (mouseButton === Qt.MiddleButton) {
        root.cycleBarMode()
      } else {
        root.popupOpen = !root.popupOpen
        if (root.popupOpen && (Object.keys(root.quotes).length === 0 || Date.now() - root.lastFetchMs > 15000)) {
          root.refresh(true)
        }
      }
    }
    onWheelMoved: function(delta) {
      const res = Util.wheelSteps(root._wheelAccumulator, delta)
      root._wheelAccumulator = res.remainder
      if (res.steps !== 0) root.cycleSymbol(-res.steps)
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen && root.bar !== null
    contentWidth: popup.fittedContentWidth(Style.space(376))
    contentHeight: popup.fittedContentHeight(mainColumn.implicitHeight, Style.space(660))

    Column {
      id: mainColumn
      width: parent.width
      spacing: Style.space(12)
      focus: root.popupOpen && !Model.canDispatch(root.popupState, Model.PopupEvent.SearchQueryChange)

      Keys.onEscapePressed: root.dispatchPopup(Model.PopupEvent.Escape, null)

      Item {
        width: parent.width
        height: Math.max(headerLeft.implicitHeight, headerRight.implicitHeight)

        Column {
          id: headerLeft
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          PlainText {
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

            PlainText {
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

            BorderSurface {
              required property var modelData
              readonly property bool selected: root.range === modelData.id
              width: rangeLabel.implicitWidth + Style.space(12)
              height: Style.space(22)
              radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(6)) : 0
              color: selected
                ? Style.selectedFillFor(root.fgColor, Commons.Color.accent)
                : (rangeHover.hovered ? Style.hoverFillFor(root.fgColor, Commons.Color.accent) : "transparent")
              borderSpec: selected
                ? Border.flat(Style.selectedBorderFor(root.fgColor, Commons.Color.accent), 1)
                : Border.none()

              Behavior on color { ColorAnimation { duration: Style.duration(60) } }

              PlainText {
                id: rangeLabel
                anchors.centerIn: parent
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
            onClicked: root.refresh(true)
          }
        }
      }

      HeroCard {
        width: parent.width
        activeItem: root.activeItem
        activeQuote: root.activeQuote
        loading: root.loading
        fetchFailed: root.fetchFailed
        translations: strings
        fmtNum: root.fmtNum
        fgColor: root.fgColor
        dimColor: root.dimColor
        faintColor: root.faintColor
        upColor: root.upColor
        downColor: root.downColor
        fontName: root.fontName
      }

      Flickable {
        id: watchlistFlick
        width: parent.width
        readonly property int maxVisibleRows: Model.canDispatch(root.popupState, Model.PopupEvent.SearchQueryChange) ? 3 : 8
        height: Math.min(watchlistCol.implicitHeight, Style.space(36) * maxVisibleRows + Style.space(4) * (maxVisibleRows - 1))
        contentWidth: width
        contentHeight: watchlistCol.implicitHeight
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: watchlistCol
          width: parent.width
          spacing: Style.space(4)

          readonly property real rowPitch: Style.space(36) + spacing
          property int dragFromIndex: -1
          property int dragTargetIndex: -1
          property real dragStartY: 0
          property real dragOffsetY: 0

          function beginDrag(idx, startY) {
            dragFromIndex = idx
            dragTargetIndex = idx
            dragStartY = startY
            dragOffsetY = 0
          }

          function updateDrag(idx, currentY) {
            if (dragFromIndex !== idx || idx < 0) return
            const pos = Model.computeDragPosition(idx, dragStartY, currentY, rowPitch, root.symbols.length)
            dragOffsetY = pos.offsetY
            dragTargetIndex = pos.targetIndex
          }

          function resetDrag() {
            dragFromIndex = -1
            dragTargetIndex = -1
            dragStartY = 0
            dragOffsetY = 0
          }

          Repeater {
            model: root.symbols

            WatchlistRow {
              width: watchlistCol.width
              rowQuote: root.quotes[modelData.symbol] || null
              isCurrent: modelData.symbol === root.activeSymbol
              popupState: root.popupState
              dragFromIndex: watchlistCol.dragFromIndex
              dragTargetIndex: watchlistCol.dragTargetIndex
              dragOffsetY: watchlistCol.dragOffsetY
              itemCount: root.symbols.length
              rowPitch: watchlistCol.rowPitch
              watchlistContainer: watchlistCol
              translations: strings
              fmtNum: root.fmtNum
              fgColor: root.fgColor
              dimColor: root.dimColor
              faintColor: root.faintColor
              upColor: root.upColor
              downColor: root.downColor
              fontName: root.fontName

              onDragPositionChanged: function(idx, currentY) { watchlistCol.updateDrag(idx, currentY) }
              onDispatched: function(type, payload) {
                if (type === Model.PopupEvent.DragStart && payload) {
                  watchlistCol.beginDrag(payload.index, payload.startY)
                  root.dispatchPopup(type, null)
                  return
                }
                if (type === Model.PopupEvent.DragEnd) {
                  root.dispatchPopup(type, {
                    from: watchlistCol.dragFromIndex,
                    to: watchlistCol.dragTargetIndex
                  })
                  return
                }
                root.dispatchPopup(type, payload)
              }
            }
          }
        }

        WheelScroll {
          flickable: watchlistFlick
          enabled: !Model.canDispatch(root.popupState, Model.PopupEvent.DragEnd) && watchlistFlick.contentHeight > watchlistFlick.height
        }
      }

      Column {
        width: parent.width
        spacing: Style.space(8)

        TickerSearch {
          id: tickerSearch
          width: parent.width
          popupState: root.popupState
          translations: strings
          fgColor: root.fgColor
          dimColor: root.dimColor
          faintColor: root.faintColor
          fontName: root.fontName

          onDispatched: function(type, payload) { root.dispatchPopup(type, payload) }
        }

        Item {
          id: sourceFooter
          width: parent.width
          height: sourceLink.height

          Item {
            id: sourceLink
            objectName: "sourceLink"
            anchors.horizontalCenter: parent.horizontalCenter
            width: sourceRow.implicitWidth + Style.space(8)
            height: Math.max(Style.space(18), sourceRow.implicitHeight + Style.space(4))

            Row {
              id: sourceRow
              anchors.centerIn: parent
              spacing: Style.space(4)

              PlainText {
                text: strings.t("source.credit")
                color: sourceMouse.containsMouse ? root.fgColor : root.faintColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
                font.underline: sourceMouse.containsMouse
                anchors.verticalCenter: parent.verticalCenter

                Behavior on color { ColorAnimation { duration: Style.duration(60) } }
              }

              PlainText {
                text: "󰏌"
                color: sourceMouse.containsMouse ? root.fgColor : root.faintColor
                font.family: root.fontName
                font.pixelSize: Style.font.caption
                anchors.verticalCenter: parent.verticalCenter

                Behavior on color { ColorAnimation { duration: Style.duration(60) } }
              }
            }

            MouseArea {
              id: sourceMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.openSource()
            }

            PanelToolTip {
              visible: sourceMouse.containsMouse
              text: strings.t("action.source")
              fontFamily: root.fontName
            }
          }
        }
      }
    }
  }
}
