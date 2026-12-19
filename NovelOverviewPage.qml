import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader

// 小说详情页：信息层级与漫画详情页对齐
// （封面、标题、作者 / 系列、章节数、续读、收藏、归档、目录）。
Control {
    id: page
    padding: 0

    // 收藏 / 已读完直接从 id 列表判断：列表一变，绑定就会重新求值
    readonly property bool favorite: Novel.favoriteIds.indexOf(Novel.selectedBookId) >= 0
    readonly property bool finished: Novel.finishedIds.indexOf(Novel.selectedBookId) >= 0
    readonly property int bookmarkTotal: {
        const all = Novel.bookmarks
        let n = 0
        for (let i = 0; i < all.length; ++i) {
            if (all[i].bookId === Novel.selectedBookId) ++n
        }
        return n
    }

    function progressText() {
        if (Novel.progress < 0.005) {
            return "尚未开始"
        }
        return "已读 " + Math.round(Novel.progress * 100) + "%"
    }

    contentItem: ColumnLayout {
        spacing: 0

        // ---------------- 顶栏 ----------------
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.appBarHeight

            ToolButton {
                id: detailBack
                anchors.left: parent.left
                anchors.leftMargin: Theme.spaceXs
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: Theme.iconButtonSize
                implicitHeight: Theme.iconButtonSize
                padding: 0
                onClicked: Novel.closeDetail()
                contentItem: Label {
                    anchors.fill: parent
                    text: "←"
                    font.pixelSize: Theme.fontSizeTitleLarge
                    color: Theme.onSurface
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }

            ToolButton {
                id: detailBookmarks
                anchors.right: parent.right
                anchors.rightMargin: Theme.spaceXs
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: Theme.iconButtonSize
                implicitHeight: Theme.iconButtonSize
                padding: 0
                onClicked: Novel.openBookmarks()
                contentItem: Label {
                    anchors.fill: parent
                    text: "书签"
                    font.pixelSize: Theme.fontSizeLabelSmall
                    color: Theme.onSurfaceVariant
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }

            Label {
                anchors.left: detailBack.right
                anchors.right: detailBookmarks.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Theme.spaceS
                text: "详情"
                font.pixelSize: Theme.fontSizeTitle
                font.weight: Font.Medium
                color: Theme.onSurface
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        // ---------------- 信息 + 目录 ----------------
        ListView {
            id: chapterList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: Novel.chaptersModel
            boundsBehavior: Flickable.StopAtBounds

            header: ColumnLayout {
                width: chapterList.width
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.pagePadding
                    Layout.rightMargin: Theme.pagePadding
                    Layout.topMargin: Theme.spaceS
                    spacing: Theme.spaceL

                    Rectangle {
                        Layout.preferredWidth: 112
                        Layout.preferredHeight: 168
                        radius: Theme.radiusS
                        color: Theme.surfaceContainer
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: Novel.selectedBookId !== ""
                                    ? Novel.coverUrl(Novel.selectedBookId) : ""
                            // 封面完整显示，不裁书名
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: true
                        }

                        Label {
                            visible: Novel.bookTitle === ""
                            anchors.centerIn: parent
                            text: "书"
                            font.pixelSize: Theme.fontSizeDisplay
                            color: Theme.onSurfaceVariant
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spaceXs

                        Label {
                            Layout.fillWidth: true
                            text: Novel.bookTitle !== "" ? Novel.bookTitle : "正在加载…"
                            font.pixelSize: Theme.fontSizeTitle
                            font.weight: Font.Medium
                            lineHeight: Theme.lineHeightTitle
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            color: Theme.onSurface
                        }

                        AppChip {
                            visible: Novel.bookAuthor !== ""
                            Layout.maximumWidth: parent.width
                            text: "作者 · " + Novel.bookAuthor
                            selected: false
                            onClicked: {
                                Novel.authorFilter = Novel.bookAuthor
                                Novel.closeDetail()
                            }
                        }

                        AppChip {
                            visible: Novel.bookSeries !== ""
                            Layout.maximumWidth: parent.width
                            text: "系列 · " + Novel.bookSeries
                            selected: false
                            onClicked: {
                                Novel.seriesFilter = Novel.bookSeries
                                Novel.closeDetail()
                            }
                        }

                        Label {
                            Layout.fillWidth: true
                            text: {
                                const parts = []
                                if (Novel.chapterCount > 0) parts.push(Novel.chapterCount + " 章")
                                parts.push(page.progressText())
                                if (page.bookmarkTotal > 0) parts.push(page.bookmarkTotal + " 个书签")
                                return parts.join(" · ")
                            }
                            font.pixelSize: Theme.fontSizeCaption
                            color: Theme.onSurfaceVariant
                            elide: Text.ElideRight
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.pagePadding
                    Layout.rightMargin: Theme.pagePadding
                    Layout.topMargin: Theme.spaceL
                    spacing: Theme.spaceS

                    AppButton {
                        Layout.fillWidth: true
                        text: Novel.progress > 0 ? "继续阅读" : "开始阅读"
                        enabled: Novel.chapterCount > 0
                        onClicked: Novel.startReading()
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spaceS

                        AppButton {
                            Layout.fillWidth: true
                            variant: "tonal"
                            text: page.favorite ? "★ 已收藏" : "☆ 收藏"
                            onClicked: Novel.toggleFavorite(Novel.selectedBookId)
                        }
                        AppButton {
                            Layout.fillWidth: true
                            variant: "tonal"
                            text: page.finished ? "✓ 已读完" : "标记读完"
                            onClicked: Novel.markFinished(Novel.selectedBookId, !page.finished)
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    Layout.topMargin: Theme.spaceL
                    Layout.leftMargin: Theme.pagePadding
                    Layout.rightMargin: Theme.pagePadding
                    color: Theme.outlineVariant
                }

                Label {
                    Layout.fillWidth: true
                    Layout.leftMargin: Theme.pagePadding
                    Layout.rightMargin: Theme.pagePadding
                    Layout.topMargin: Theme.spaceM
                    Layout.bottomMargin: Theme.spaceXs
                    text: Novel.chapterCount > 0 ? "目录 · " + Novel.chapterCount + " 章" : "目录"
                    font.pixelSize: Theme.fontSizeTitle
                    font.weight: Font.Medium
                    color: Theme.onSurface
                }
            }

            delegate: ItemDelegate {
                id: chapterRow
                width: chapterList.width
                height: Theme.touchTarget + Theme.spaceS
                leftPadding: Theme.pagePadding
                rightPadding: Theme.pagePadding
                highlighted: model.index === Novel.chapterIndex

                // 当前章节用次要容器色，不用 Material 默认的灰底
                background: Rectangle {
                    color: chapterRow.highlighted ? Theme.secondaryContainer : "transparent"
                }

                onClicked: Novel.openBookAt(Novel.selectedBookId, model.index, 0)

                contentItem: RowLayout {
                    spacing: Theme.spaceM

                    Label {
                        Layout.preferredWidth: Theme.spaceXxl
                        text: String(model.index + 1)
                        font.pixelSize: Theme.fontSizeCaption
                        color: Theme.onSurfaceVariant
                        horizontalAlignment: Text.AlignRight
                    }
                    Label {
                        Layout.fillWidth: true
                        text: model.title
                        font.pixelSize: Theme.fontSizeBody
                        font.weight: model.index === Novel.chapterIndex ? Font.Medium : Font.Normal
                        color: model.index === Novel.chapterIndex ? Theme.primary : Theme.onSurface
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }

            footer: ColumnLayout {
                width: chapterList.width
                spacing: Theme.spaceM

                Item { Layout.preferredHeight: Theme.spaceL }

                AppButton {
                    Layout.alignment: Qt.AlignHCenter
                    visible: page.bookmarkTotal > 0
                    variant: "tonal"
                    text: "查看本书的 " + page.bookmarkTotal + " 个书签"
                    onClicked: Novel.openBookmarks()
                }

                Item { Layout.preferredHeight: Theme.spaceXl }
            }
        }
    }
}
