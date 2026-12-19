import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader

Control {
    id: page
    padding: 0

    // 阅读外观设置，持久化
    Settings {
        id: prefs
        category: "novelReader"
        property int fontSize: 17
        property real lineSpacing: 1.7
        property int themeMode: 0        // 0 纸色 / 1 白色 / 2 夜间
    }

    readonly property int themeMode: prefs.themeMode
    readonly property color paperBg: themeMode === 0 ? "#F6EFE1"
                                   : themeMode === 1 ? "#FFFFFF"
                                   : "#14100F"
    readonly property color paperFg: themeMode === 0 ? "#3A2E24"
                                   : themeMode === 1 ? "#1F1A1B"
                                   : "#D9D0C5"
    readonly property color paperSub: themeMode === 0 ? "#8A7761"
                                    : themeMode === 1 ? "#6B6264"
                                    : "#8F8478"
    readonly property color barBg: themeMode === 0 ? "#F1E7D5"
                                 : themeMode === 1 ? "#FFFFFF"
                                 : "#1C1716"

    readonly property real contentWidth: Math.min(list.width - Theme.pagePadding * 2, 640)
    readonly property real contentX: Math.max(Theme.pagePadding, (list.width - contentWidth) / 2)

    // 本书书签；直接读 bookmarks 属性，增删 / 同步后弹层内会刷新
    readonly property var currentBookmarks: {
        const all = Novel.bookmarks
        const id = Novel.bookId
        const out = []
        for (let i = 0; i < all.length; ++i) {
            if (all[i].bookId === id) out.push(all[i])
        }
        return out
    }

    onVisibleChanged: {
        if (visible) {
            Qt.inputMethod.hide()
        } else {
            reportProgress()
        }
    }

    Connections {
        target: Novel
        function onBlocksChanged() {
            if (page.visible && list.count > 0) {
                saveTimer.restart()
            }
        }
    }

    function currentBlock() {
        if (list.count === 0) return 0
        const i = list.indexAt(1, list.contentY + 1)
        return i >= 0 ? i : 0
    }

    function addBookmark() {
        Novel.addBookmarkHere(Novel.chapterIndex, currentBlock(), noteField.text)
        noteField.text = ""
        page.reportProgress()
    }

    function reportProgress() {
        if (Novel.view !== "reader" || list.count === 0) return
        const i = list.indexAt(1, list.contentY + 1)
        if (i >= 0) {
            Novel.saveProgress(Novel.chapterIndex, i, Math.max(0, Math.round(list.contentY)))
        }
    }

    contentItem: ColumnLayout {
        spacing: 0

        // ---------------- 顶栏 ----------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.appBarHeight
            color: page.paperBg

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.spaceXs
                anchors.rightMargin: Theme.spaceS
                spacing: Theme.spaceXs

                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    onClicked: {
                        page.reportProgress()
                        Novel.closeBook()
                    }
                    contentItem: Text {
                        anchors.centerIn: parent
                        text: "←"
                        font.pixelSize: Theme.fontSizeTitleLarge
                        color: page.paperFg
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Label {
                        Layout.fillWidth: true
                        text: Novel.chapterTitle !== "" ? Novel.chapterTitle : Novel.bookTitle
                        font.pixelSize: Theme.fontSizeTitle
                        font.weight: Font.Medium
                        color: page.paperFg
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                    Label {
                        Layout.fillWidth: true
                        text: {
                            const parts = []
                            // 章节进度放前面：书名很长时先保证进度可见
                            if (Novel.chapterCount > 0) parts.push(`第 ${Novel.chapterIndex + 1} / ${Novel.chapterCount} 章`)
                            if (Novel.bookTitle !== "") parts.push(Novel.bookTitle)
                            return parts.join(" · ")
                        }
                        font.pixelSize: Theme.fontSizeCaption
                        color: page.paperSub
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }

                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    text: "书签"
                    font.pixelSize: Theme.fontSizeLabelSmall
                    Material.foreground: page.paperFg
                    onClicked: bookmarkPopup.open()
                }
                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    text: "目录"
                    font.pixelSize: Theme.fontSizeLabelSmall
                    Material.foreground: page.paperFg
                    onClicked: chapterDrawer.open()
                }
                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    text: "Aa"
                    font.pixelSize: Theme.fontSizeTitle
                    Material.foreground: page.paperFg
                    onClicked: settingsPopup.open()
                }
            }
        }

        // 进度细线
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.outlineVariant

            Rectangle {
                width: parent.width * Math.max(0.0, Math.min(1.0, Novel.progress))
                height: parent.height
                color: Theme.primary
            }
        }

        // ---------------- 正文 ----------------
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: list
                anchors.fill: parent
                anchors.topMargin: Theme.spaceM
                clip: true
                model: Novel.blocks
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: 4000
                spacing: 0

                delegate: Item {
                    id: blockItem
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    height: modelData.type === "img"
                            ? (blockImage.height + Theme.spaceL)
                            : (blockText.height + lineGap)

                    readonly property real lineGap: modelData.type === "h"
                                                    ? Theme.spaceL : Theme.spaceM

                    Text {
                        id: blockText
                        visible: modelData.type !== "img"
                        x: page.contentX
                        width: page.contentWidth
                        topPadding: modelData.type === "h" ? Theme.spaceS : 0
                        text: {
                            const t = modelData.text !== undefined ? modelData.text : ""
                            // 正文段落首行缩进两格，标题与图片不缩
                            return (modelData.type === "p" && t.length > 0) ? "　　" + t : t
                        }
                        textFormat: Text.PlainText
                        font.pixelSize: modelData.type === "h"
                                        ? prefs.fontSize + 4 : prefs.fontSize
                        font.weight: modelData.type === "h" ? Font.Medium : Font.Normal
                        lineHeightMode: Text.FixedHeight
                        lineHeight: prefs.fontSize * prefs.lineSpacing
                        wrapMode: Text.Wrap
                        color: page.paperFg
                    }

                    Image {
                        id: blockImage
                        visible: modelData.type === "img"
                        x: page.contentX
                        y: Theme.spaceS
                        width: page.contentWidth
                        height: status === Image.Ready
                                ? width * implicitHeight / Math.max(1, implicitWidth)
                                : 200
                        source: modelData.type === "img" ? modelData.url : ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        cache: true
                    }
                }

                footer: ColumnLayout {
                    width: page.width
                    spacing: Theme.spaceL

                    Item { Layout.preferredHeight: Theme.spaceXl }

                    Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: Novel.chapterIndex >= 0
                              ? `第 ${Novel.chapterIndex + 1} / ${Novel.chapterCount} 章 · ${Math.round(Novel.progress * 100)}%`
                              : ""
                        font.pixelSize: Theme.fontSizeCaption
                        color: page.paperSub
                    }

                    Item { Layout.preferredHeight: Theme.spaceXl }
                }

                onContentYChanged: {
                    if (restoring) return
                    if (contentY >= 0) saveTimer.restart()
                }

                onCountChanged: {
                    restoring = false
                    restoreTimer.tries = 0
                    restoreTimer.restart()
                }

                property bool restoring: false
            }

            Timer {
                id: saveTimer
                interval: 700
                onTriggered: page.reportProgress()
            }

            Timer {
                id: restoreTimer
                interval: 120
                repeat: true
                property int tries: 0
                onTriggered: {
                    tries++
                    if (Novel.blocks.length === 0) {
                        if (tries >= 25) stop()
                        return
                    }
                    if (Novel.resumeBlock > 0 && Novel.chapterIndex === Novel.resumeChapter) {
                        list.restoring = true
                        list.positionViewAtIndex(Math.min(Novel.resumeBlock, list.count - 1),
                                                 ListView.Beginning)
                        list.restoring = false
                    }
                    stop()
                }
            }

            // 加载中
            ColumnLayout {
                anchors.centerIn: parent
                spacing: Theme.spaceM
                visible: Novel.chapterLoading && Novel.blocks.length === 0

                BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    running: parent.visible
                }
                Label {
                    text: "正在加载章节…"
                    font.pixelSize: Theme.fontSizeBody
                    color: page.paperSub
                }
            }

            // 空章节（纯插图页或空页）
            Label {
                anchors.centerIn: parent
                visible: !Novel.chapterLoading && Novel.blocks.length === 0
                         && Novel.state !== Novel.Error
                text: "本章没有文字内容"
                font.pixelSize: Theme.fontSizeBody
                color: page.paperSub
            }

            // 错误
            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(page.width - Theme.pagePadding * 4, 420)
                spacing: Theme.spaceM
                visible: Novel.state === Novel.Error && Novel.blocks.length === 0

                Label {
                    Layout.fillWidth: true
                    text: Novel.errorMessage
                    color: page.paperSub
                    font.pixelSize: Theme.fontSizeLabelSmall
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                }
                AppButton {
                    Layout.alignment: Qt.AlignHCenter
                    text: "重试"
                    onClicked: Novel.openChapter(Novel.chapterIndex)
                }
            }
        }

        // ---------------- 底栏 ----------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.pageBarHeight
            color: page.barBg

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.spaceS
                anchors.rightMargin: Theme.spaceS
                spacing: 0

                AppButton {
                    variant: "text"
                    text: "‹ 上一章"
                    enabled: Novel.chapterIndex > 0
                    onClicked: Novel.prevChapter()
                }

                Item { Layout.fillWidth: true }

                AppButton {
                    variant: "text"
                    text: "目录"
                    onClicked: chapterDrawer.open()
                }

                Item { Layout.fillWidth: true }

                AppButton {
                    variant: "text"
                    text: "下一章 ›"
                    enabled: Novel.chapterIndex < Novel.chapterCount - 1
                    onClicked: Novel.nextChapter()
                }
            }
        }
    }

    // ---------------- 目录抽屉 ----------------
    Drawer {
        id: chapterDrawer
        width: Math.min(Theme.drawerWidth, page.width * 0.86)
        height: page.height
        modal: true
        background: Rectangle {
            color: Theme.surfaceContainerLow
            topRightRadius: Theme.radiusL
            bottomRightRadius: Theme.radiusL
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.appBarHeight

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.pagePadding
                    anchors.rightMargin: Theme.spaceS

                    Label {
                        Layout.fillWidth: true
                        text: `目录 · ${Novel.chapterCount} 章`
                        font.pixelSize: Theme.fontSizeTitleLarge
                        font.weight: Font.Medium
                        color: Theme.onSurface
                        elide: Text.ElideRight
                    }
                }
            }

            ListView {
                id: chapterList
                clip: true
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: Novel.chaptersModel

                delegate: ItemDelegate {
                    width: chapterList.width
                    height: Theme.listItemHeight
                    leftPadding: Theme.pagePadding
                    rightPadding: Theme.pagePadding
                    highlighted: model.index === Novel.chapterIndex
                    onClicked: {
                        Novel.openChapter(model.index)
                        chapterDrawer.close()
                    }

                    contentItem: Label {
                        text: model.title
                        font.pixelSize: Theme.fontSizeBody
                        color: model.index === Novel.chapterIndex ? Theme.primary : Theme.onSurface
                        font.weight: model.index === Novel.chapterIndex ? Font.Medium : Font.Normal
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }

    // ---------------- 阅读设置 ----------------
    Popup {
        id: settingsPopup
        width: Math.min(320, page.width - Theme.pagePadding * 2)
        x: Math.round((page.width - width) / 2)
        y: Math.round((page.height - height) / 2)
        modal: true
        dim: true
        closePolicy: Popup.CloseOnPressOutside | Popup.CloseOnEscape

        background: Rectangle {
            radius: Theme.radiusM
            color: Theme.surfaceContainerLow
            border.width: 1
            border.color: Theme.outlineVariant
        }

        contentItem: ColumnLayout {
            spacing: Theme.spaceM

            Label {
                text: "阅读设置"
                font.pixelSize: Theme.fontSizeTitle
                font.weight: Font.Medium
                color: Theme.onSurface
            }

            Label {
                text: "字号"
                font.pixelSize: Theme.fontSizeLabelSmall
                color: Theme.onSurfaceVariant
            }
            RowLayout {
                spacing: Theme.spaceS
                Repeater {
                    model: [15, 17, 19, 21]
                    AppChip {
                        text: String(modelData)
                        selected: prefs.fontSize === modelData
                        onClicked: prefs.fontSize = modelData
                    }
                }
                Item { Layout.fillWidth: true }
            }

            Label {
                text: "行距"
                font.pixelSize: Theme.fontSizeLabelSmall
                color: Theme.onSurfaceVariant
            }
            RowLayout {
                spacing: Theme.spaceS
                Repeater {
                    model: [1.5, 1.7, 1.9]
                    AppChip {
                        text: modelData.toFixed(1)
                        selected: Math.abs(prefs.lineSpacing - modelData) < 0.01
                        onClicked: prefs.lineSpacing = modelData
                    }
                }
                Item { Layout.fillWidth: true }
            }

            Label {
                text: "背景"
                font.pixelSize: Theme.fontSizeLabelSmall
                color: Theme.onSurfaceVariant
            }
            RowLayout {
                spacing: Theme.spaceS
                Repeater {
                    model: ["纸色", "白色", "夜间"]
                    AppChip {
                        text: modelData
                        selected: prefs.themeMode === index
                        onClicked: prefs.themeMode = index
                    }
                }
                Item { Layout.fillWidth: true }
            }

            AppButton {
                Layout.fillWidth: true
                Layout.topMargin: Theme.spaceXs
                text: "完成"
                onClicked: settingsPopup.close()
            }
        }
    }

    // ---------------- 书签 ----------------
    Popup {
        id: bookmarkPopup
        width: Math.min(360, page.width - Theme.pagePadding * 2)
        // 高度跟内容走：书签少时不留一大片空白，多了在列表内部滚动
        height: Math.min(bookmarkBody.implicitHeight + Theme.spaceL * 2, page.height * 0.8)
        x: Math.round((page.width - width) / 2)
        y: Math.round((page.height - height) / 2)
        modal: true
        dim: true
        closePolicy: Popup.CloseOnPressOutside | Popup.CloseOnEscape

        background: Rectangle {
            radius: Theme.radiusM
            color: Theme.surfaceContainerLow
            border.width: 1
            border.color: Theme.outlineVariant
        }

        contentItem: ColumnLayout {
            id: bookmarkBody
            spacing: Theme.spaceM

            Label {
                Layout.fillWidth: true
                text: "书签"
                font.pixelSize: Theme.fontSizeTitle
                font.weight: Font.Medium
                color: Theme.onSurface
            }

            Label {
                Layout.fillWidth: true
                text: Novel.chapterTitle !== ""
                      ? "当前位置：第 " + (Novel.chapterIndex + 1) + " 章 · " + Novel.chapterTitle
                      : ""
                font.pixelSize: Theme.fontSizeCaption
                color: Theme.onSurfaceVariant
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            AppTextField {
                id: noteField
                Layout.fillWidth: true
                placeholderText: "备注（可选）"
            }

            AppButton {
                Layout.fillWidth: true
                text: "在当前位置添加书签"
                enabled: Novel.chapterIndex >= 0
                onClicked: page.addBookmark()
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.outlineVariant
            }

            Label {
                Layout.fillWidth: true
                text: page.currentBookmarks.length > 0
                      ? "本书书签 · " + page.currentBookmarks.length + " 个"
                      : "本书还没有书签"
                font.pixelSize: Theme.fontSizeLabelSmall
                color: Theme.onSurfaceVariant
            }

            ListView {
                id: bookmarkList
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight, Theme.listItemHeight * 4)
                clip: true
                model: page.currentBookmarks
                boundsBehavior: Flickable.StopAtBounds

                delegate: ItemDelegate {
                    id: bookmarkRow
                    required property var modelData
                    width: bookmarkList.width
                    height: Math.max(Theme.listItemHeight, bookmarkColumn.implicitHeight + Theme.spaceM)
                    leftPadding: Theme.spaceS
                    rightPadding: 0

                    onClicked: {
                        bookmarkPopup.close()
                        Novel.openBookmark(modelData.bookId, modelData.id)
                    }

                    contentItem: RowLayout {
                        spacing: Theme.spaceS

                        ColumnLayout {
                            id: bookmarkColumn
                            Layout.fillWidth: true
                            spacing: 2

                            Label {
                                Layout.fillWidth: true
                                text: "第 " + (modelData.chapter + 1) + " 章"
                                      + (modelData.chapterTitle !== "" ? " · " + modelData.chapterTitle : "")
                                font.pixelSize: Theme.fontSizeLabelSmall
                                color: Theme.onSurface
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                            Label {
                                Layout.fillWidth: true
                                text: (modelData.note !== undefined && modelData.note !== "")
                                      ? modelData.note
                                      : (modelData.snippet !== undefined ? modelData.snippet : "")
                                font.pixelSize: Theme.fontSizeCaption
                                color: Theme.onSurfaceVariant
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        ToolButton {
                            implicitWidth: Theme.touchTarget
                            implicitHeight: Theme.touchTarget
                            padding: 0
                            onClicked: Novel.removeBookmark(bookmarkRow.modelData.bookId,
                                                             bookmarkRow.modelData.id)
                            contentItem: Text {
                                anchors.centerIn: parent
                                text: "×"
                                font.pixelSize: Theme.fontSizeBody
                                color: Theme.onSurfaceVariant
                            }
                        }
                    }
                }
            }
        }
    }
}
