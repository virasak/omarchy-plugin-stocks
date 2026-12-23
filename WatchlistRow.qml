import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Rectangle {
  id: root

  required property var modelData
  required property int index

  property var rowQuote: null
  property bool isCurrent: false
  property var popupState: Model.createPopupState()
  property int itemCount: 1
  property real rowPitch: Style.space(40)
  property Item watchlistContainer: null
  property var translations: null
  property var fmtNum: null
  property color fgColor: Commons.Color.popups.text
  property color dimColor: Util.alpha(Commons.Color.popups.text, 0.72)
  property color faintColor: Util.alpha(Commons.Color.popups.text, 0.48)
  property color upColor: "#3fb950"
  property color downColor: Commons.Color.urgent
  property string fontName: Style.font.family

  signal dispatched(string type, var payload)

  readonly property bool removable: itemCount > 1
  readonly property int dragFromIndex: (popupState && popupState.context && typeof popupState.context.dragFromIndex === "number")
    ? popupState.context.dragFromIndex
    : -1
  readonly property int dragTargetIndex: (popupState && popupState.context && typeof popupState.context.dragTargetIndex === "number")
    ? popupState.context.dragTargetIndex
    : -1
  readonly property real dragOffsetY: (popupState && popupState.context && typeof popupState.context.dragOffsetY === "number")
    ? popupState.context.dragOffsetY
    : 0

  readonly property bool canSelect: Model.canDispatch(root.popupState, Model.PopupEvent.SelectSymbol)
  readonly property bool canTogglePin: Model.canDispatch(root.popupState, Model.PopupEvent.TogglePin)
  readonly property bool canOpenChart: Model.canDispatch(root.popupState, Model.PopupEvent.OpenChart)
  readonly property bool canDragStart: Model.canDispatch(root.popupState, Model.PopupEvent.DragStart)
  readonly property bool canDragMove: Model.canDispatch(root.popupState, Model.PopupEvent.DragMove)
  readonly property bool canRemove: Model.canDispatch(root.popupState, Model.PopupEvent.RemoveTicker)

  readonly property bool isUp: !rowQuote || rowQuote.up
  readonly property bool isDragging: dragFromIndex === index
  readonly property real shiftY: Model.dragRowShift(index, dragFromIndex, dragTargetIndex, rowPitch)
  readonly property string displayLabel: modelData ? (modelData.shortLabel || modelData.symbol) : ""
  readonly property color accentTone: isUp ? upColor : downColor

  width: parent ? parent.width : 0
  height: Style.space(36)
  z: isDragging ? 10 : 0
  radius: Style.cornerRadius
  color: (isCurrent || isDragging)
    ? Style.selectedFillFor(root.fgColor, Commons.Color.accent)
    : (rowHover.hovered && !root.canDragMove ? Style.hoverFillFor(root.fgColor, Commons.Color.accent) : "transparent")
  border.width: (isCurrent || isDragging) ? 1 : 0
  border.color: isDragging ? Commons.Color.accent : Style.selectedBorderFor(root.fgColor, Commons.Color.accent)

  Behavior on color { ColorAnimation { duration: Style.duration(60) } }

  transform: Translate {
    y: root.isDragging ? root.dragOffsetY : root.shiftY
    Behavior on y {
      enabled: !root.isDragging && root.canDragMove
      NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
    }
  }

  HoverHandler {
    id: rowHover
    cursorShape: root.canDragMove ? Qt.ClosedHandCursor : Qt.PointingHandCursor
  }

  TapHandler {
    enabled: root.canSelect
    onTapped: root.dispatched(Model.PopupEvent.SelectSymbol, { symbol: root.modelData.symbol })
  }

  RowLayout {
    anchors.fill: parent
    anchors.leftMargin: Style.space(8)
    anchors.rightMargin: Style.space(8)
    spacing: Style.space(5)

    Item {
      id: leadingSlot
      Layout.preferredWidth: Style.space(20)
      Layout.fillHeight: true

      Rectangle {
        id: pinCheck
        visible: root.canTogglePin
        anchors.centerIn: parent
        width: Style.space(16)
        height: Style.space(16)
        radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(4)) : 0
        color: root.modelData.pinned
          ? Style.selectedFillFor(root.fgColor, Commons.Color.accent)
          : (pinMouse.containsMouse ? Style.hoverFillFor(root.fgColor, Commons.Color.accent) : "transparent")
        border.width: 1
        border.color: root.modelData.pinned
          ? Commons.Color.accent
          : (pinMouse.containsMouse ? root.fgColor : root.faintColor)

        PlainText {
          anchors.centerIn: parent
          visible: root.modelData.pinned
          text: "✓"
          color: root.fgColor
          font.family: root.fontName
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        MouseArea {
          id: pinMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: function(mouse) {
            mouse.accepted = true
            root.dispatched(Model.PopupEvent.TogglePin, { symbol: root.modelData.symbol })
          }
        }

        PanelToolTip {
          visible: pinMouse.containsMouse && !root.canDragMove
          text: root.translations
            ? Model.neutralizeMarkup(
                root.translations.t(root.modelData.pinned ? "action.unpin" : "action.pin").arg(root.displayLabel),
                60
              )
            : ""
          fontFamily: root.fontName
        }
      }

      Item {
        id: dragHandle
        visible: root.canDragStart
        anchors.fill: parent

        PlainText {
          anchors.centerIn: parent
          text: "󰇝"
          color: !dragMouse.enabled
            ? root.faintColor
            : (root.isDragging || dragMouse.containsMouse ? root.fgColor : root.dimColor)
          font.family: root.fontName
          font.pixelSize: Style.font.body
        }

        MouseArea {
          id: dragMouse
          anchors.fill: parent
          hoverEnabled: true
          preventStealing: true
          enabled: root.canDragStart && root.removable
          cursorShape: !enabled ? Qt.ArrowCursor : (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor)

          onPressed: function(mouse) {
            mouse.accepted = true
            const target = root.watchlistContainer || root.parent
            const startY = target ? dragHandle.mapToItem(target, 0, mouse.y).y : mouse.y
            root.dispatched(Model.PopupEvent.DragStart, { index: root.index, startY: startY })
          }

          onPositionChanged: function(mouse) {
            if (!root.isDragging) return
            const target = root.watchlistContainer || root.parent
            const currentY = target ? dragHandle.mapToItem(target, 0, mouse.y).y : mouse.y
            root.dispatched(Model.PopupEvent.DragMove, {
              index: root.index,
              currentY: currentY,
              rowPitch: root.rowPitch,
              itemCount: root.itemCount
            })
          }

          onReleased: root.dispatched(Model.PopupEvent.DragEnd, null)
          onCanceled: root.dispatched(Model.PopupEvent.DragCancel, null)
        }

        PanelToolTip {
          visible: dragMouse.containsMouse && !root.canDragMove && dragMouse.enabled
          text: root.translations ? root.translations.t("action.reorder") : ""
          fontFamily: root.fontName
        }
      }
    }

    Column {
      Layout.preferredWidth: Style.space(70)
      Layout.alignment: Qt.AlignVCenter
      spacing: Style.space(1)

      PlainText {
        width: parent.width
        text: root.displayLabel
        color: root.fgColor
        font.family: root.fontName
        font.pixelSize: Style.font.bodySmall
        font.bold: true
        elide: Text.ElideRight
      }

      PlainText {
        width: parent.width
        text: root.modelData.name
        color: root.dimColor
        font.family: root.fontName
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }
    }

    Sparkline {
      Layout.preferredWidth: Style.space(44)
      Layout.preferredHeight: Style.space(20)
      Layout.alignment: Qt.AlignVCenter
      visible: root.rowQuote !== null && root.rowQuote.points.length >= 2
      points: root.rowQuote ? root.rowQuote.points : []
      previousClose: root.rowQuote ? root.rowQuote.previousClose : 0
      lineColor: root.accentTone
      showFill: false
      showBaseline: false
      lineWidth: 1.4
    }

    Item {
      Layout.fillWidth: true
    }

    PlainText {
      Layout.alignment: Qt.AlignVCenter
      text: root.rowQuote ? ("$" + Model.formatPrice(root.rowQuote.price, root.fmtNum)) : "—"
      color: root.fgColor
      font.family: root.fontName
      font.pixelSize: Style.font.bodySmall
    }

    Rectangle {
      Layout.alignment: Qt.AlignVCenter
      Layout.preferredWidth: pctText.implicitWidth + Style.space(10)
      Layout.preferredHeight: Style.space(20)
      radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(4)) : 0
      color: root.rowQuote ? Util.alpha(root.accentTone, 0.18) : "transparent"

      PlainText {
        id: pctText
        anchors.centerIn: parent
        text: root.rowQuote ? Model.formatSignedPercent(root.rowQuote.changePercent, root.fmtNum) : ""
        color: root.accentTone
        font.family: root.fontName
        font.pixelSize: Style.font.caption
        font.bold: true
      }
    }

    PanelActionButton {
      visible: root.canOpenChart
      Layout.alignment: Qt.AlignVCenter
      iconText: "󰏌"
      fontSize: Style.font.caption
      tooltipText: root.translations
        ? Model.neutralizeMarkup(root.translations.t("action.chart").arg(root.displayLabel), 60)
        : ""
      foreground: root.dimColor
      hoverColor: root.fgColor
      fontFamily: root.fontName
      onClicked: root.dispatched(Model.PopupEvent.OpenChart, { symbol: root.modelData.symbol })
    }

    PanelActionButton {
      visible: root.canRemove
      enabled: root.canRemove && root.removable
      Layout.alignment: Qt.AlignVCenter
      iconText: "✕"
      fontSize: Style.font.caption
      tooltipText: root.translations
        ? Model.neutralizeMarkup(root.translations.t("action.remove").arg(root.displayLabel), 40)
        : ""
      foreground: root.dimColor
      hoverColor: root.downColor
      fontFamily: root.fontName
      onClicked: root.dispatched(Model.PopupEvent.RemoveTicker, { symbol: root.modelData.symbol })
    }
  }
}
