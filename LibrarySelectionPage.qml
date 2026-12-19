import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader
import net.blumia.pineapple.comic.reader.libraryitem

Control {
    id: page
    padding: 0

    contentItem: ColumnLayout {
        spacing: 0

        // 顶部应用栏
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.appBarHeight

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.pagePadding
                anchors.rightMargin: Theme.pagePadding
                spacing: Theme.spaceM

                Label {
                    Layout.fillWidth: true
                    text: "漫画库"
                    font.pixelSize: Theme.fontSizeTitleLarge
                    font.weight: Font.Medium
                    color: Theme.onSurface
                    elide: Text.ElideRight
                }
            }
        }

        ListView {
            id: listView
            clip: true
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: DelegateModel {
                model: AppController.librariesModel
                delegate: ItemDelegate {
                    id: libraryItem
                    width: listView.width
                    height: Theme.listItemHeight
                    leftPadding: Theme.pagePadding
                    rightPadding: Theme.pagePadding
                    onClicked: function() {
                        AppController.selectedLibraryId = model.libraryId
                    }

                    contentItem: RowLayout {
                        spacing: Theme.spaceM

                        Rectangle {
                            width: Theme.avatarSize
                            height: Theme.avatarSize
                            radius: width / 2
                            color: Theme.primaryContainer

                            Text {
                                anchors.centerIn: parent
                                text: (model.display && model.display.length > 0)
                                      ? model.display.substring(0, 1) : "?"
                                font.pixelSize: Theme.fontSizeTitle
                                font.weight: Font.Medium
                                color: Theme.onPrimaryContainer
                            }
                        }

                        Label {
                            Layout.fillWidth: true
                            text: model.display
                            font.pixelSize: Theme.fontSizeBodyLarge
                            color: Theme.onSurface
                            elide: Text.ElideRight
                        }

                        Label {
                            text: "›"
                            font.pixelSize: Theme.fontSizeTitleLarge
                            color: Theme.onSurfaceVariant
                        }
                    }
                }
            }
        }

        // 小说书架入口：独立服务，不经过 YACReader
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Theme.outlineVariant
        }

        ItemDelegate {
            Layout.fillWidth: true
            height: Theme.listItemHeight
            leftPadding: Theme.pagePadding
            rightPadding: Theme.pagePadding
            onClicked: Novel.openShelf()

            contentItem: RowLayout {
                spacing: Theme.spaceM

                Rectangle {
                    width: Theme.avatarSize
                    height: Theme.avatarSize
                    radius: Theme.radiusS
                    color: Theme.secondaryContainer

                    Label {
                        anchors.centerIn: parent
                        text: "书"
                        font.pixelSize: Theme.fontSizeTitle
                        font.weight: Font.Medium
                        color: Theme.onSecondaryContainer
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Label {
                        Layout.fillWidth: true
                        text: "小说书架"
                        font.pixelSize: Theme.fontSizeBodyLarge
                        color: Theme.onSurface
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "EPUB / TXT · 独立服务"
                        font.pixelSize: Theme.fontSizeCaption
                        color: Theme.onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }

                Label {
                    text: "›"
                    font.pixelSize: Theme.fontSizeTitleLarge
                    color: Theme.onSurfaceVariant
                }
            }
        }

        // StackLayout 会提前创建页面，onCompleted 时可能还没连上服务器，
        // 那次请求必然失败且不会重试。改为每次页面可见时确认已加载。
        function ensureLibraries() {
            if (AppController.connectionState === AppController.Connected) {
                AppController.updateLibraries()
            }
        }

        Component.onCompleted: ensureLibraries()
        onVisibleChanged: {
            if (visible) {
                ensureLibraries()
            }
        }
    }

    Connections {
        target: AppController
        function onLibrariesLoaded(count) {
            // 只有一个库时自动进入，省一次点击
            if (count === 1) {
                const model = AppController.librariesModel
                const idx = model.index(0, 0)
                AppController.selectedLibraryId = model.data(idx, LibraryItem.IdRole)
            }
        }
    }
}
