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
  property var popupState: Model.createPopupState(Model.PopupMode.View)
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

  signal selected(string symbol)
  signal pinToggled(string symbol)
  signal chartRequested(string symbol)
  signal removeRequested(string symbol)
  signal dispatched(string type, var payload)

  readonly property bool editing: popupState ? Model.isEditingMode(popupState.mode) : false
  readonly property bool removable: itemCount > 1
  readonly property int dragFromIndex: popupState && popupState.mode === Model.PopupMode.Edit && popupState.context ? popupState.context.dragFromIndex : -1
  readonly property int dragTargetIndex: popupState && popupState.mode === Model.PopupMode.Edit && popupState.context ? popupState.context.dragTargetIndex : -1
  readonly property real dragOffsetY: popupState && popupState.mode === Model.PopupMode.Edit && popupState.context ? popupState.context.dragOffsetY : 0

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
    : (rowHover.hovered && root.dragFromIndex < 0 ? Style.hoverFillFor(root.fgColor, Commons.Color.accent) : "transparent")
  border.width: (isCurrent || isDragging) ? 1 : 0
  border.color: isDragging ? Commons.Color.accent : Style.selectedBorderFor(root.fgColor, Commons.Color.accent)

  Behavior on color { ColorAnimation { duration: Style.duration(60) } }

  transform: Translate {
    y: root.isDragging ? root.dragOffsetY : root.shiftY
    Behavior on y {
      enabled: !root.isDragging && root.dragFromIndex >= 0
      NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
    }
  }

  HoverHandler {
    id: rowHover
    cursorShape: root.dragFromIndex >= 0 ? Qt.ClosedHandCursor : Qt.PointingHandCursor
  }

  TapHandler {
    enabled: root.dragFromIndex < 0
    onTapped: root.selected(root.modelData.symbol)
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
        visible: !root.editing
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
            root.pinToggled(root.modelData.symbol)
          }
        }

        PanelToolTip {
          visible: pinMouse.containsMouse && root.dragFromIndex < 0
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
        visible: root.editing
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
          enabled: root.editing && root.removable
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
          visible: dragMouse.containsMouse && root.dragFromIndex < 0 && dragMouse.enabled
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
      visible: !root.editing
      Layout.alignment: Qt.AlignVCenter
      iconText: "󰏌"
      fontSize: Style.font.caption
      tooltipText: root.translations
        ? Model.neutralizeMarkup(root.translations.t("action.chart").arg(root.displayLabel), 60)
        : ""
      foreground: root.dimColor
      hoverColor: root.fgColor
      fontFamily: root.fontName
      onClicked: root.chartRequested(root.modelData.symbol)
    }

    PanelActionButton {
      visible: root.editing
      enabled: root.removable
      Layout.alignment: Qt.AlignVCenter
      iconText: "✕"
      fontSize: Style.font.caption
      tooltipText: root.translations
        ? Model.neutralizeMarkup(root.translations.t("action.remove").arg(root.displayLabel), 40)
        : ""
      foreground: root.dimColor
      hoverColor: root.downColor
      fontFamily: root.fontName
      onClicked: root.removeRequested(root.modelData.symbol)
    }
  }
}
