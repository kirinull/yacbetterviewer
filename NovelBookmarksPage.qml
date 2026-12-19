import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader

// 书签页：所有书的书签集中在此，点一条直接跳到原文位置。
Control {
    id: page
    padding: 0

    function removeOne(item) {
        Novel.removeBookmark(item.bookId, item.id)
    }

    contentItem: ColumnLayout {
        spacing: 0

        // ---------------- 顶栏 ----------------
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.appBarHeight

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.spaceXs
                anchors.rightMargin: Theme.spaceXs
                spacing: 0

                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    onClicked: Novel.closeBookmarks()
                    contentItem: Text {
                        anchors.centerIn: parent
                        text: "←"
                        font.pixelSize: Theme.fontSizeTitleLarge
                        color: Theme.onSurface
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Label {
                        Layout.fillWidth: true
                        text: "书签"
                        font.pixelSize: Theme.fontSizeTitleLarge
                        font.weight: Font.Medium
                        color: Theme.onSurface
                    }
                    Label {
                        Layout.fillWidth: true
                        text: Novel.bookmarkCount + " 个书签"
                        font.pixelSize: Theme.fontSizeLabelSmall
                        color: Theme.onSurfaceVariant
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.outlineVariant
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: Novel.bookmarks
            boundsBehavior: Flickable.StopAtBounds

            delegate: ItemDelegate {
                id: row
                required property var modelData
                required property int index
                width: list.width
                height: contentColumn.implicitHeight + Theme.spaceL * 2
                leftPadding: Theme.pagePadding
                rightPadding: Theme.spaceS

                onClicked: Novel.openBookmark(modelData.bookId, modelData.id)

                contentItem: RowLayout {
                    spacing: Theme.spaceS

                    ColumnLayout {
                        id: contentColumn
                        Layout.fillWidth: true
                        spacing: Theme.spaceXs

                        Label {
                            Layout.fillWidth: true
                            text: modelData.bookTitle !== undefined && modelData.bookTitle !== ""
                                  ? modelData.bookTitle : modelData.bookId
                            font.pixelSize: Theme.fontSizeBody
                            font.weight: Font.Medium
                            color: Theme.onSurface
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Label {
                            Layout.fillWidth: true
                            text: {
                                const ch = (modelData.chapter !== undefined ? modelData.chapter : 0) + 1
                                const title = modelData.chapterTitle !== undefined ? modelData.chapterTitle : ""
                                return title !== "" ? "第 " + ch + " 章 · " + title : "第 " + ch + " 章"
                            }
                            font.pixelSize: Theme.fontSizeLabelSmall
                            color: Theme.primary
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Label {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: (modelData.note !== undefined && modelData.note !== "")
                                  ? modelData.note
                                  : (modelData.snippet !== undefined ? modelData.snippet : "")
                            font.pixelSize: Theme.fontSizeCaption
                            lineHeight: Theme.lineHeightBody
                            color: Theme.onSurfaceVariant
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Label {
                            Layout.fillWidth: true
                            text: modelData.created !== undefined
                                  ? Qt.formatDateTime(new Date(modelData.created), "yyyy-MM-dd HH:mm") : ""
                            font.pixelSize: Theme.fontSizeCaption
                            color: Theme.onSurfaceVariant
                        }
                    }

                    ToolButton {
                        implicitWidth: Theme.touchTarget
                        implicitHeight: Theme.touchTarget
                        padding: 0
                        onClicked: page.removeOne(row.modelData)
                        contentItem: Text {
                            anchors.centerIn: parent
                            text: "×"
                            font.pixelSize: Theme.fontSizeBody
                            color: Theme.onSurfaceVariant
                        }
                    }
                }
            }

            Label {
                anchors.centerIn: parent
                visible: list.count === 0
                text: "还没有书签。阅读时点顶栏「书签」即可记录当前位置。"
                width: Math.min(page.width - Theme.pagePadding * 4, 420)
                font.pixelSize: Theme.fontSizeBody
                color: Theme.onSurfaceVariant
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }
}
