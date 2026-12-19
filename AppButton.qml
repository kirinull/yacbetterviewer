import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import net.blumia.pineapple.comic.reader

// 统一按钮：高度、内边距、字号、字重全部来自 Theme。
// variant: filled（主操作） / tonal（次操作） / text（弱操作）
Button {
    id: control
    property string variant: "filled"

    implicitHeight: Theme.buttonHeight
    leftPadding: Theme.spaceXl
    rightPadding: Theme.spaceXl
    topPadding: 0
    bottomPadding: 0
    font.pixelSize: Theme.fontSizeLabel
    font.weight: Font.Medium
    highlighted: variant === "filled"
    flat: variant !== "filled"
    Material.elevation: Theme.elevationNone

    contentItem: Text {
        text: control.text
        font: control.font
        color: control.variant === "filled" ? "#FFFFFF" : Theme.primary
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        opacity: control.enabled ? 1.0 : 0.38
    }
}
