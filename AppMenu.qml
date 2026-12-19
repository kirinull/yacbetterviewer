import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader

// 统一弹出菜单：行高 48、字号 Body、左侧勾选、分组分隔线。
// Qt Quick Controls 的 Menu 在 Material 风格下仍然用默认委托，
// 行高和勾选框会明显偏离 Material 规范，所以这里自绘一层。
Popup {
    id: menu

    // 每一项：{ text, value, checked, separator }
    property var entries: []
    signal activated(var value)

    width: Math.min(300, (parent ? parent.width : 360) - Theme.pagePadding * 2)
    padding: Theme.spaceS
    modal: true
    dim: false
    closePolicy: Popup.CloseOnPressOutside | Popup.CloseOnEscape

    background: Rectangle {
        radius: Theme.radiusM
        color: Theme.surfaceContainerLow
        border.width: 1
        border.color: Theme.outlineVariant
    }

    contentItem: ListView {
        id: list
        implicitHeight: Math.min(contentHeight, Math.round((menu.parent ? menu.parent.height : 640) * 0.7))
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: menu.entries

        delegate: Item {
            id: row
            required property var modelData
            width: ListView.view.width
            height: modelData.separator ? 9 : Theme.listItemHeight - Theme.spaceL

            Rectangle {
                visible: modelData.separator === true
                anchors.verticalCenter: parent.verticalCenter
                x: Theme.spaceM
                width: parent.width - Theme.spaceM * 2
                height: 1
                color: Theme.outlineVariant
            }

            ItemDelegate {
                visible: modelData.separator !== true
                anchors.fill: parent
                onClicked: {
                    menu.activated(modelData.value)
                    menu.close()
                }

                contentItem: RowLayout {
                    spacing: Theme.spaceS

                    Label {
                        visible: modelData.checked === true
                        text: "✓"
                        font.pixelSize: Theme.fontSizeTitle
                        color: Theme.primary
                        Layout.preferredWidth: Theme.spaceL
                    }
                    Label {
                        Layout.fillWidth: true
                        text: modelData.text !== undefined ? modelData.text : ""
                        font.pixelSize: Theme.fontSizeBody
                        color: Theme.onSurface
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
