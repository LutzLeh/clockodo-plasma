// SPDX-License-Identifier: MPL-2.0
import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui

Ui.TextField {
    implicitHeight: Math.max(Commons.Style.space(44), font.pixelSize + topPadding + bottomPadding + 2)
    font.pixelSize: Math.max(Commons.Style.font.subtitle, Commons.Style.space(14))
    horizontalPadding: Commons.Style.space(12)
    verticalPadding: Commons.Style.space(9)
    selectByMouse: true
}
