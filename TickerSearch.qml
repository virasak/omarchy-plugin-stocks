import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Column {
  id: root

  property var popupState: Model.createPopupState()
  property var translations: null
  property color fgColor: Commons.Color.popups.text
  property color dimColor: Util.alpha(Commons.Color.popups.text, 0.72)
  property color faintColor: Util.alpha(Commons.Color.popups.text, 0.48)
  property string fontName: Style.font.family

  readonly property var searchResults: (popupState && popupState.context && popupState.context.searchResults)
    ? popupState.context.searchResults
    : []
  readonly property int searchSelectedIndex: (popupState && popupState.context && typeof popupState.context.searchSelectedIndex === "number")
    ? popupState.context.searchSelectedIndex
    : 0
  readonly property bool canEnterEdit: Model.canDispatch(root.popupState, Model.PopupEvent.EnterEdit)
  readonly property bool canStartAdd: Model.canDispatch(root.popupState, Model.PopupEvent.StartAdd)
  readonly property bool canExitEdit: Model.canDispatch(root.popupState, Model.PopupEvent.ExitEdit)
  readonly property bool canDragEnd: Model.canDispatch(root.popupState, Model.PopupEvent.DragEnd)
  readonly property bool canQuerySearch: Model.canDispatch(root.popupState, Model.PopupEvent.SearchQueryChange)
  readonly property bool canStopAdd: Model.canDispatch(root.popupState, Model.PopupEvent.StopAdd)
  readonly property bool canSelectResult: Model.canDispatch(root.popupState, Model.PopupEvent.SearchSelect)

  signal dispatched(string type, var payload)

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
    if (!Model.canDispatch(root.popupState, Model.PopupEvent.CommitTicker)) return
    if (root.searchResults.length > 0 && root.searchSelectedIndex >= 0 && root.searchSelectedIndex < root.searchResults.length) {
      const pick = root.searchResults[root.searchSelectedIndex]
      root.dispatched(Model.PopupEvent.CommitTicker, { symbol: pick.symbol, name: pick.name })
      return
    }
    const typed = Model.cleanSymbol(searchField.text)
    if (typed) {
      root.dispatched(Model.PopupEvent.CommitTicker, { symbol: typed, name: "" })
    }
  }

  spacing: Style.space(6)

  Button {
    width: parent.width
    height: Style.spacing.controlHeight
    visible: root.canEnterEdit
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
    visible: root.canStartAdd || root.canExitEdit || root.canDragEnd

    Button {
      width: Math.floor((parent.width - parent.spacing) / 2)
      height: Style.spacing.controlHeight
      visible: root.canStartAdd || root.canDragEnd
      enabled: root.canStartAdd
      opacity: enabled ? 1.0 : 0.45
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
      visible: root.canExitEdit || root.canDragEnd
      enabled: root.canExitEdit
      opacity: enabled ? 1.0 : 0.45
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
    visible: root.canQuerySearch
    width: parent.width
    trailingPadding: cancelAddBtn.width + Style.space(8)
    placeholderText: root.translations ? root.translations.t("search.placeholder") : ""
    foreground: root.fgColor
    font.family: root.fontName

    onTextChanged: {
      if (root.canQuerySearch) {
        root.dispatched(Model.PopupEvent.SearchQueryChange, { query: text })
      }
    }

    Keys.onEscapePressed: root.dispatched(Model.PopupEvent.StopAdd, null)
    Keys.onReturnPressed: root.commitCurrentInput()
    Keys.onEnterPressed: root.commitCurrentInput()
    Keys.onDownPressed: {
      if (root.canSelectResult) {
        root.dispatched(Model.PopupEvent.SearchSelect, { index: root.searchSelectedIndex + 1 })
      }
    }
    Keys.onUpPressed: {
      if (root.canSelectResult) {
        root.dispatched(Model.PopupEvent.SearchSelect, { index: root.searchSelectedIndex - 1 })
      }
    }

    PanelActionButton {
      id: cancelAddBtn
      visible: root.canStopAdd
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
    visible: root.canSelectResult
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
          onHoveredChanged: {
            if (hovered && root.canSelectResult) {
              root.dispatched(Model.PopupEvent.SearchSelect, { index: resultRow.index })
            }
          }
        }

        TapHandler {
          onTapped: root.dispatched(Model.PopupEvent.CommitTicker, {
            symbol: resultRow.modelData.symbol,
            name: resultRow.modelData.name
          })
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
