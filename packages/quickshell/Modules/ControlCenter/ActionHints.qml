import QtQuick
import qs.Common

Text {
    required property var item
    required property string fallback
    height: 24
    text: item?.hint || fallback
    textFormat: Text.PlainText
    elide: Text.ElideRight
    font.family: Theme.fontFamily
    font.pixelSize: 12
    color: Theme.muted
}
