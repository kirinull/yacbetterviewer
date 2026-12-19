import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader
import net.blumia.pineapple.comic.reader.comicitem

Control {
    id: page
    anchors.fill: parent
    padding: 0

    property bool startReading: AppController.selectedComicOpened

    // 必须显式依赖 selectedComicId，否则切到下一本时这里不会重算，
    // pageCount 会继续用旧书的页数。
    property var curComicIndex: {
        const _dep = AppController.selectedComicId
        return AppController.currentComicModelIndex()
    }

    readonly property int comicPageCount: dataByRole(ComicItem.PageCountRole)

    // 本地进度优先，其次服务端
    readonly property int resumePage: {
        const _rev = AppController.progressRevision   // 进度变了要重算这个绑定
        const local = AppController.savedProgress(AppController.selectedComicId)
        if (local > 0) return local + 1
        return dataByRole(ComicItem.CurrentPageRole)
    }

    function dataByRole(role) {
        return AppController.comicsModel.data(curComicIndex, role)
    }

    contentItem: ColumnLayout {
        spacing: 0

        // 顶部应用栏：返回 + 标题
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.appBarHeight

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.spaceXs
                anchors.rightMargin: Theme.pagePadding
                spacing: Theme.spaceXs

                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    onClicked: AppController.selectedComicId = ""

                    contentItem: Text {
                        anchors.centerIn: parent
                        text: "←"
                        font.pixelSize: Theme.fontSizeTitleLarge
                        color: Theme.onSurface
                    }
                }

                Label {
                    Layout.fillWidth: true
                    text: "详情"
                    font.pixelSize: Theme.fontSizeTitleLarge
                    font.weight: Font.Medium
                    color: Theme.onSurface
                    elide: Text.ElideRight
                }
            }
        }

        Flickable {
            id: viewport
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: detail.height + Theme.pagePadding * 2
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: detail
                width: Math.min(viewport.width - Theme.pagePadding * 2, Theme.maxContentWidth)
                x: (viewport.width - width) / 2
                y: Theme.pagePadding
                spacing: Theme.spaceM

                Image {
                    id: heroCover
                    Layout.fillWidth: true
                    // 按封面自身的宽高比算高度：横版不再在 2:3 的框里上下留一大片空白
                    readonly property real coverAspect: (implicitWidth > 0 && implicitHeight > 0)
                                                      ? implicitHeight / implicitWidth
                                                      : Theme.coverRatio
                    Layout.preferredHeight: Math.min(width * coverAspect, page.height * 0.55)
                    source: AppController.coverImageSource(dataByRole(ComicItem.HashRole))
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }

                Label {
                    Layout.fillWidth: true
                    Layout.topMargin: Theme.spaceXs
                    text: dataByRole(Qt.DisplayRole)
                    font.pixelSize: Theme.fontSizeTitleLarge
                    font.weight: Font.Medium
                    lineHeight: Theme.lineHeightTitle
                    wrapMode: Text.Wrap
                    color: Theme.onSurface
                }

                // 社团 / 作者：都可点击筛选
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spaceS
                    visible: AppController.currentCircle !== "" || AppController.currentAuthor !== ""

                    AppChip {
                        Layout.maximumWidth: detail.width
                        visible: AppController.currentCircle !== ""
                        text: "社团 · " + AppController.currentCircle
                        onClicked: {
                            const circle = AppController.currentCircle
                            // 延后到本事件处理完再切页：filterByCircle 会把详情页销毁，
                            // 在自己的事件处理里同步销毁它容易造成崩溃。
                            Qt.callLater(function() { AppController.filterByCircle(circle) })
                        }
                    }

                    AppChip {
                        Layout.maximumWidth: detail.width
                        visible: AppController.currentAuthor !== ""
                        text: "作者 · " + AppController.currentAuthor
                        onClicked: {
                            const author = AppController.currentAuthor
                            Qt.callLater(function() { AppController.filterByAuthor(author) })
                        }
                    }
                }

                Label {
                    Layout.fillWidth: true
                    text: page.comicPageCountText
                          + (page.resumePage > 0
                             ? `　·　第 ${page.resumePage} 页续读`
                             : "　·　还没开始读")
                    font.pixelSize: Theme.fontSizeBody
                    lineHeight: Theme.lineHeightBody
                    color: Theme.onSurfaceVariant
                    wrapMode: Text.WordWrap
                }

                Label {
                    Layout.fillWidth: true
                    text: "添加于 " + new Date(Number(`${dataByRole(ComicItem.AddedTimeRole)}000`)).toLocaleString(Qt.locale())
                    font.pixelSize: Theme.fontSizeLabelSmall
                    lineHeight: Theme.lineHeightBody
                    color: Theme.onSurfaceVariant
                    opacity: 0.85
                    wrapMode: Text.WordWrap
                    visible: dataByRole(ComicItem.AddedTimeRole) > 0
                }

                AppButton {
                    Layout.fillWidth: true
                    Layout.topMargin: Theme.spaceS
                    text: page.resumePage > 1 ? "继续阅读" : "开始阅读"
                    enabled: page.comicPageCount > 0
                    onClicked: AppController.openComic()
                }

                AppButton {
                    Layout.fillWidth: true
                    variant: "text"
                    text: {
                        const _dep = AppController.favoriteCount
                        return AppController.isFavorite(AppController.selectedComicId)
                               ? "★ 已收藏（点击取消）"
                               : "☆ 加入收藏"
                    }
                    onClicked: AppController.toggleFavorite(AppController.selectedComicId)
                }

                AppButton {
                    Layout.fillWidth: true
                    variant: "text"
                    visible: {
                        const _dep = AppController.finishedCount
                        return !AppController.isFinished(AppController.selectedComicId)
                    }
                    text: "已看完，归档"
                    onClicked: {
                        const id = AppController.selectedComicId
                        AppController.selectedComicId = ""
                        AppController.markFinished(id, true)
                    }
                }

                AppButton {
                    Layout.fillWidth: true
                    variant: "text"
                    visible: {
                        const _dep = AppController.finishedCount
                        return AppController.isFinished(AppController.selectedComicId)
                    }
                    text: "移出已看过"
                    onClicked: {
                        const id = AppController.selectedComicId
                        AppController.selectedComicId = ""
                        AppController.markFinished(id, false)
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.spaceXl
                }
            }
        }
    }

    // 元数据行（"N 页"）
    readonly property string comicPageCountText: comicPageCount > 0 ? `${comicPageCount} 页` : ""

    ComicViewer {
        parent: Overlay.overlay
        visible: page.startReading
        pageCount: page.comicPageCount
        comicId: AppController.selectedComicId
    }
}
