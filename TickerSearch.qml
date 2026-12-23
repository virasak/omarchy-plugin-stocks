import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Column {
  id: root

  property string mode: Model.PopupMode.View
  property var searchResults: []
  property int searchSelectedIndex: 0
  property var translations: null
  property color fgColor: Commons.Color.popups.text
  property color dimColor: Util.alpha(Commons.Color.popups.text, 0.72)
  property color faintColor: Util.alpha(Commons.Color.popups.text, 0.48)
  property string fontName: Style.font.family

  signal editRequested()
  signal doneRequested()
  signal addingStarted()
  signal addingStopped()
  signal queryChanged(string query)
  signal selectionChanged(int index)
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
    onClicked: root.editRequested()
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
      onClicked: root.addingStarted()
    }

    Button {
      width: parent.width - parent.spacing - Math.floor((parent.width - parent.spacing) / 2)
      height: Style.spacing.controlHeight
      text: root.translations ? root.translations.t("edit.done") : ""
      fontSize: Style.font.bodySmall
      foreground: root.fgColor
      fontFamily: root.fontName
      bordered: true
      onClicked: root.doneRequested()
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
      if (root.mode === Model.PopupMode.Add) root.queryChanged(text)
    }

    Keys.onEscapePressed: root.addingStopped()
    Keys.onReturnPressed: root.commitCurrentInput()
    Keys.onEnterPressed: root.commitCurrentInput()
    Keys.onDownPressed: {
      if (root.searchSelectedIndex < root.searchResults.length - 1) {
        root.selectionChanged(root.searchSelectedIndex + 1)
      }
    }
    Keys.onUpPressed: {
      if (root.searchSelectedIndex > 0) {
        root.selectionChanged(root.searchSelectedIndex - 1)
      }
    }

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
      onClicked: root.addingStopped()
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
          onHoveredChanged: if (hovered) root.selectionChanged(resultRow.index)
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
