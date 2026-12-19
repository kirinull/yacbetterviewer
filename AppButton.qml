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
    Material.elevation: Theme.elevationNone

    readonly property color containerColor: variant === "filled" ? Theme.primary
                                        : variant === "tonal" ? Theme.secondaryContainer
                                        : "transparent"
    readonly property color labelColor: variant === "filled" ? Theme.onPrimary
                                    : variant === "tonal" ? Theme.onSecondaryContainer
                                    : Theme.primary

    background: Rectangle {
        radius: Theme.buttonHeight / 2
        color: control.containerColor
        border.width: control.variant === "text" ? 0 : 0
        border.color: Theme.outline
    }

    // 状态层：按下 8%，禁用 38%，与 Theme 里其它组件一致
    Rectangle {
        anchors.fill: parent
        radius: Theme.buttonHeight / 2
        color: control.variant === "filled" ? Theme.onPrimary : Theme.primary
        opacity: !control.enabled ? 0.0 : (control.down ? 0.12 : 0.0)
        Behavior on opacity { NumberAnimation { duration: Theme.durationShort } }
    }

    contentItem: Text {
        text: control.text
        font: control.font
        color: control.labelColor
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        opacity: control.enabled ? 1.0 : 0.38
    }
}
