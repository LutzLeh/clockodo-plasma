// SPDX-License-Identifier: MPL-2.0
import QtQuick
import QtQuick.Controls as Controls
import qs.Commons as Commons
import qs.Ui as Ui

Controls.ComboBox {
    id: root

    textRole: "name"
    valueRole: "id"
    implicitHeight: Math.max(Commons.Style.space(44), label.font.pixelSize + Commons.Style.space(22))
    hoverEnabled: true
    opacity: enabled ? 1 : 0.5
    Accessible.name: model && model.length ? model[0].name : ""

    contentItem: Text {
        id: label

        leftPadding: Commons.Style.space(root.mirrored ? 26 : 12)
        rightPadding: Commons.Style.space(root.mirrored ? 12 : 26)
        text: root.displayText
        textFormat: Text.PlainText
        color: Commons.Color.foreground
        font.family: Commons.Style.font.family
        font.pixelSize: Math.max(Commons.Style.font.subtitle, Commons.Style.space(14))
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }

    indicator: Text {
        x: root.mirrored ? Commons.Style.space(12) : root.width - width - Commons.Style.space(12)
        y: Math.round((root.height - height) / 2)
        text: root.popup.visible ? "▴" : "▾"
        color: Commons.Color.accent
        font.pixelSize: Commons.Style.font.heading
        textFormat: Text.PlainText
    }

    background: Ui.BorderSurface {
        color: Commons.Style.controlFill(root.visualFocus, root.hovered, Commons.Color.foreground, Commons.Color.accent)
        borderSpec: Commons.Border.controlSpec(root.visualFocus ? "focus" : root.hovered ? "hover-cursor" : "normal", Commons.Color.foreground, Commons.Color.accent)
        radius: Commons.Style.cornerRadius
    }

    delegate: Controls.ItemDelegate {
        id: option
        required property int index
        required property var modelData

        width: root.width
        implicitHeight: Commons.Style.space(40)
        leftPadding: Commons.Style.space(12)
        rightPadding: leftPadding
        highlighted: index === root.highlightedIndex

        contentItem: Text {
            text: modelData.name
            textFormat: Text.PlainText
            color: Commons.Color.foreground
            font: label.font
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }

        background: Rectangle {
            radius: Commons.Style.cornerRadius
            color: option.highlighted || option.hovered ? Commons.Style.hoverFillFor(Commons.Color.foreground, Commons.Color.accent) : "transparent"
        }

    }

    popup: Controls.Popup {
        y: root.height + Commons.Style.space(4)
        width: root.width
        padding: 1
        height: Math.min(list.contentHeight + 2, Commons.Style.space(240))
        topMargin: Commons.Style.space(8)
        bottomMargin: topMargin
        popupType: Controls.Popup.Item

        contentItem: ListView {
            id: list

            clip: true
            model: root.delegateModel
            currentIndex: root.highlightedIndex

            Controls.ScrollIndicator.vertical: Controls.ScrollIndicator {
            }

        }

        background: Rectangle {
            color: Commons.Color.popups.background
            border.color: Commons.Color.popups.border
            radius: Commons.Style.cornerRadius
        }

    }

}
