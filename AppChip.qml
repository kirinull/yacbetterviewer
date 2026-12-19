import QtQuick
import QtQuick.Controls
import net.blumia.pineapple.comic.reader

// 统一 Chip：高度 32、圆角 8、字号 LabelSmall。
// selected 时用次要容器色，未选中时描边。
// 用 AbstractButton 而不是裸 Item + TapHandler：这样控件有真正的可访问节点
// （屏幕阅读器和自动化工具能拿到边界与点击动作），也带 pressed 状态。
AbstractButton {
    id: root
    property bool selected: false

    implicitHeight: Theme.chipHeight
    implicitWidth: Math.ceil(contentItem.implicitWidth) + Theme.spaceL * 2
    padding: 0

    background: Rectangle {
        radius: Theme.radiusS
        color: root.selected ? Theme.secondaryContainer : "transparent"
        border.width: root.selected ? 0 : 1
        border.color: Theme.outline
    }

    // 状态层：按下时 8% 的 onSurface，符合 Material 的触控反馈
    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusS
        color: Theme.onSurface
        opacity: root.down ? 0.08 : 0.0
        Behavior on opacity { NumberAnimation { duration: Theme.durationShort } }
    }

    contentItem: Text {
        id: label
        text: root.text
        font.pixelSize: Theme.fontSizeLabelSmall
        font.weight: Font.Medium
        color: root.selected ? Theme.onSecondaryContainer : Theme.onSurfaceVariant
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        maximumLineCount: 1
    }
}
