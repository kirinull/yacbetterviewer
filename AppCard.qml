import QtQuick
import net.blumia.pineapple.comic.reader

// 统一卡片容器：圆角、描边、背景色都走 token
Rectangle {
    radius: Theme.radiusM
    color: Theme.surfaceContainerLow
    border.width: 1
    border.color: Theme.outlineVariant
}
