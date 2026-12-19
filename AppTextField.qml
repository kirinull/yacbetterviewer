import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import net.blumia.pineapple.comic.reader

// 统一输入框：Material 3 描边样式，高度 / 字号 / 内边距走 token
TextField {
    implicitHeight: Theme.fieldHeight
    font.pixelSize: Theme.fontSizeBodyLarge
    leftPadding: Theme.spaceL
    rightPadding: Theme.spaceL
    topPadding: Theme.spaceM
    bottomPadding: Theme.spaceM
    Material.containerStyle: Material.Outlined
    Material.foreground: Theme.onSurface
}
