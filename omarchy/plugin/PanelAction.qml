// SPDX-License-Identifier: MPL-2.0
import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui

Ui.Button {
    property bool primary: false
    property bool recording: false

    focusable: true
    selected: primary
    bordered: true
    opacity: enabled ? 1 : 0.48
    accent: recording ? Commons.Color.urgent : Commons.Color.accent
    foreground: recording ? Commons.Color.urgent : Commons.Color.foreground
    fontSize: Math.max(Commons.Style.font.subtitle, Commons.Style.space(14))
    horizontalPadding: Commons.Style.space(14)
    verticalPadding: Commons.Style.space(9)
    implicitHeight: Math.max(Commons.Style.space(42), fontSize + 2 * verticalPadding)
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: {
        if (enabled) {
            clicked();
        }
    }
}
