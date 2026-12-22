import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BorderSurface {
  id: root

  property var activeItem: null
  property var activeQuote: null
  property bool loading: false
  property bool fetchFailed: false
  property var translations: null
  property var fmtNum: null
  property color fgColor: Commons.Color.popups.text
  property color dimColor: Util.alpha(Commons.Color.popups.text, 0.72)
  property color faintColor: Util.alpha(Commons.Color.popups.text, 0.48)
  property color upColor: "#3fb950"
  property color downColor: Commons.Color.urgent
  property string fontName: Style.font.family

  readonly property string emptyStatusText: {
    if (!root.translations) return ""
    if (root.loading) return root.translations.t("empty.loading")
    if (root.fetchFailed) return root.translations.t("empty.offline")
    return root.translations.t("empty.loading")
  }

  implicitHeight: heroInner.implicitHeight + Style.space(20)
  radius: Style.cornerRadius
  color: Style.normalFillFor(root.fgColor, Commons.Color.accent)
  borderSpec: Border.controlSpec("normal", root.fgColor, Commons.Color.accent)

  Column {
    id: heroInner
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.leftMargin: Style.space(12)
    anchors.rightMargin: Style.space(12)
    anchors.topMargin: Style.space(10)
    spacing: Style.space(8)

    RowLayout {
      width: parent.width
      spacing: Style.space(8)

      Column {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.space(2)

        PlainText {
          width: parent.width
          text: root.activeItem ? root.activeItem.shortLabel : ""
          color: root.fgColor
          font.family: root.fontName
          font.pixelSize: Style.font.heading
          font.bold: true
          elide: Text.ElideRight
        }

        PlainText {
          width: parent.width
          text: root.activeItem ? root.activeItem.name : ""
          color: root.dimColor
          font.family: root.fontName
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }

      Column {
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.space(2)

        PlainText {
          anchors.right: parent.right
          text: root.activeQuote ? ("$" + Model.formatPrice(root.activeQuote.price, root.fmtNum)) : "—"
          color: root.fgColor
          font.family: root.fontName
          font.pixelSize: Style.font.heading
          font.bold: true
        }

        PlainText {
          anchors.right: parent.right
          text: root.activeQuote
            ? (Model.formatSignedChange(root.activeQuote.change, root.fmtNum)
               + " (" + Model.formatSignedPercent(root.activeQuote.changePercent, root.fmtNum) + ")")
            : root.emptyStatusText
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
      baselineColor: Util.alpha(root.fgColor, 0.25)
    }

    Row {
      visible: root.activeQuote !== null
      spacing: Style.space(18)

      Row {
        spacing: Style.space(4)
        PlainText {
          text: root.translations ? root.translations.t("stats.high") : ""
          color: root.faintColor
          font.family: root.fontName
          font.pixelSize: Style.font.caption
        }
        PlainText {
          text: root.activeQuote ? ("$" + Model.formatPrice(root.activeQuote.high, root.fmtNum)) : ""
          color: root.dimColor
          font.family: root.fontName
          font.pixelSize: Style.font.caption
        }
      }

      Row {
        spacing: Style.space(4)
        PlainText {
          text: root.translations ? root.translations.t("stats.low") : ""
          color: root.faintColor
          font.family: root.fontName
          font.pixelSize: Style.font.caption
        }
        PlainText {
          text: root.activeQuote ? ("$" + Model.formatPrice(root.activeQuote.low, root.fmtNum)) : ""
          color: root.dimColor
          font.family: root.fontName
          font.pixelSize: Style.font.caption
        }
      }

      Row {
        spacing: Style.space(4)
        PlainText {
          text: root.translations ? root.translations.t("stats.prev") : ""
          color: root.faintColor
          font.family: root.fontName
          font.pixelSize: Style.font.caption
        }
        PlainText {
          text: root.activeQuote ? ("$" + Model.formatPrice(root.activeQuote.previousClose, root.fmtNum)) : ""
          color: root.dimColor
          font.family: root.fontName
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
