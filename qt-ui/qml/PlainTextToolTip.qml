import QtQuick
import QtQuick.Controls

ToolTip {
    id: tip

    padding: 9
    contentItem: Text {
        text: tip.text
        textFormat: Text.PlainText
        font: tip.font
        wrapMode: Text.Wrap
        color: MaterialTheme.menuColors.ink
    }
    background: PopupPane { radius: 8 }
}
