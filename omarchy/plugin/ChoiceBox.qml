// SPDX-License-Identifier: MPL-2.0
import QtQuick
import QtQuick.Controls as Controls
import qs.Commons as Commons

Controls.ComboBox {
    id: root
    textRole: "name"
    valueRole: "id"
    Accessible.name: model && model.length ? model[0].name : ""
    contentItem: Text {
        leftPadding: 8
        rightPadding: root.indicator ? root.indicator.width + 10 : 10
        text: root.displayText
        textFormat: Text.PlainText
        color: Commons.Color.foreground
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    delegate: Controls.ItemDelegate {
        required property int index
        required property var modelData
        width: root.width
        highlighted: index === root.highlightedIndex
        contentItem: Text {
            text: modelData.name
            textFormat: Text.PlainText
            color: Commons.Color.foreground
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }
    }
}
