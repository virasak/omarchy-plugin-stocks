import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Column {
  id: root

  property var popupState: Model.createPopupState(Model.PopupMode.View)
  readonly property string mode: popupState ? popupState.mode : Model.PopupMode.View
  readonly property var searchResults: mode === Model.PopupMode.Add && popupState.context ? popupState.context.searchResults : []
  readonly property int searchSelectedIndex: mode === Model.PopupMode.Add && popupState.context ? popupState.context.searchSelectedIndex : 0
  property var translations: null
  property color fgColor: Commons.Color.popups.text
  property color dimColor: Util.alpha(Commons.Color.popups.text, 0.72)
  property color faintColor: Util.alpha(Commons.Color.popups.text, 0.48)
  property string fontName: Style.font.family

  signal dispatched(string type, var payload)
  signal tickerCommitted(string symbol, string name)

  function focusInput() {
    Qt.callLater(function() {
      searchField.text = ""
      searchField.forceActiveFocus()
    })
  }

  function clearInput() {
    searchField.text = ""
  }

  function commitCurrentInput() {
    if (root.searchResults.length > 0 && root.searchSelectedIndex >= 0 && root.searchSelectedIndex < root.searchResults.length) {
      const pick = root.searchResults[root.searchSelectedIndex]
      root.tickerCommitted(pick.symbol, pick.name)
      return
    }
    const typed = Model.cleanSymbol(searchField.text)
    if (typed) {
      root.tickerCommitted(typed, "")
    }
  }

  spacing: Style.space(6)

  Button {
    width: parent.width
    height: Style.spacing.controlHeight
    visible: root.mode === Model.PopupMode.View
    text: root.translations ? root.translations.t("edit.enter") : ""
    fontSize: Style.font.bodySmall
    foreground: root.fgColor
    fontFamily: root.fontName
    bordered: true
    onClicked: root.dispatched(Model.PopupEvent.EnterEdit, null)
  }

  Row {
    width: parent.width
    spacing: Style.space(6)
    visible: root.mode === Model.PopupMode.Edit

    Button {
      width: Math.floor((parent.width - parent.spacing) / 2)
      height: Style.spacing.controlHeight
      text: root.translations ? root.translations.t("search.add") : ""
      fontSize: Style.font.bodySmall
      foreground: root.fgColor
      fontFamily: root.fontName
      bordered: true
      onClicked: root.dispatched(Model.PopupEvent.StartAdd, null)
    }

    Button {
      width: parent.width - parent.spacing - Math.floor((parent.width - parent.spacing) / 2)
      height: Style.spacing.controlHeight
      text: root.translations ? root.translations.t("edit.done") : ""
      fontSize: Style.font.bodySmall
      foreground: root.fgColor
      fontFamily: root.fontName
      bordered: true
      onClicked: root.dispatched(Model.PopupEvent.ExitEdit, null)
    }
  }

  TextField {
    id: searchField
    visible: root.mode === Model.PopupMode.Add
    width: parent.width
    trailingPadding: cancelAddBtn.width + Style.space(8)
    placeholderText: root.translations ? root.translations.t("search.placeholder") : ""
    foreground: root.fgColor
    font.family: root.fontName

    onTextChanged: {
      if (root.mode === Model.PopupMode.Add) root.dispatched(Model.PopupEvent.SearchQueryChange, { query: text })
    }

    Keys.onEscapePressed: root.dispatched(Model.PopupEvent.StopAdd, null)
    Keys.onReturnPressed: root.commitCurrentInput()
    Keys.onEnterPressed: root.commitCurrentInput()
    Keys.onDownPressed: root.dispatched(Model.PopupEvent.SearchSelect, { index: root.searchSelectedIndex + 1 })
    Keys.onUpPressed: root.dispatched(Model.PopupEvent.SearchSelect, { index: root.searchSelectedIndex - 1 })

    PanelActionButton {
      id: cancelAddBtn
      anchors.right: parent.right
      anchors.rightMargin: Style.space(4)
      anchors.verticalCenter: parent.verticalCenter
      iconText: "✕"
      fontSize: Style.font.bodySmall
      tooltipText: root.translations ? root.translations.t("search.cancel") : ""
      foreground: root.dimColor
      hoverColor: root.fgColor
      fontFamily: root.fontName
      onClicked: root.dispatched(Model.PopupEvent.StopAdd, null)
    }
  }

  Column {
    visible: root.mode === Model.PopupMode.Add && root.searchResults.length > 0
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

        Behavior on color { ColorAnimation { duration: Style.duration(60) } }

        HoverHandler {
          id: resHover
          cursorShape: Qt.PointingHandCursor
          onHoveredChanged: if (hovered) root.dispatched(Model.PopupEvent.SearchSelect, { index: resultRow.index })
        }

        TapHandler {
          onTapped: root.tickerCommitted(resultRow.modelData.symbol, resultRow.modelData.name)
        }

        RowLayout {
          anchors.fill: parent
          anchors.leftMargin: Style.space(8)
          anchors.rightMargin: Style.space(8)
          spacing: Style.space(8)

          PlainText {
            Layout.alignment: Qt.AlignVCenter
            text: resultRow.modelData.symbol
            color: root.fgColor
            font.family: root.fontName
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }

          PlainText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.alignment: Qt.AlignVCenter
            text: resultRow.modelData.name
            color: root.dimColor
            font.family: root.fontName
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }

          PlainText {
            Layout.alignment: Qt.AlignVCenter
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
