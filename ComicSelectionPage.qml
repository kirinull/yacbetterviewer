import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader

Item {
    id: root

    // ---------------- 浏览历史面板 ----------------
    Drawer {
        id: historyDrawer
        width: Math.min(Theme.drawerWidth, parent.width * 0.9)
        height: parent.height
        edge: Qt.LeftEdge
        modal: true
        background: Rectangle {
            color: Theme.surfaceContainerLow
            topRightRadius: Theme.radiusL
            bottomRightRadius: Theme.radiusL
        }

        property var hist: []
        onOpened: hist = AppController.historyList()

        Connections {
            target: AppController
            function onHistoryChanged() {
                if (historyDrawer.opened) {
                    historyDrawer.hist = AppController.historyList()
                }
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.pagePadding
                Layout.rightMargin: Theme.spaceS
                Layout.preferredHeight: Theme.appBarHeight
                spacing: Theme.spaceS

                Label {
                    Layout.fillWidth: true
                    text: "浏览历史"
                    font.pixelSize: Theme.fontSizeTitleLarge
                    font.weight: Font.Medium
                    color: Theme.onSurface
                }
                ToolButton {
                    text: "清空"
                    font.pixelSize: Theme.fontSizeLabel
                    Material.foreground: enabled ? Theme.primary : Theme.onSurfaceVariant
                    enabled: historyDrawer.hist.length > 0
                    onClicked: AppController.clearHistory()
                }
            }

            Label {
                visible: historyDrawer.hist.length === 0
                text: "还没有浏览记录"
                Layout.fillWidth: true
                Layout.topMargin: Theme.spaceXl
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.fontSizeBody
                color: Theme.onSurfaceVariant
            }

            ListView {
                id: historyList
                clip: true
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: historyDrawer.hist
                delegate: ItemDelegate {
                    width: historyList.width
                    leftPadding: Theme.pagePadding
                    rightPadding: Theme.pagePadding
                    topPadding: Theme.spaceM
                    bottomPadding: Theme.spaceM
                    onClicked: function() {
                        AppController.openComicFromHistory(modelData.comicId)
                        historyDrawer.close()
                    }

                    contentItem: ColumnLayout {
                        spacing: Theme.spaceXs
                        Label {
                            Layout.fillWidth: true
                            text: modelData.title
                            elide: Text.ElideRight
                            maximumLineCount: 2
                            wrapMode: Text.WordWrap
                            font.pixelSize: Theme.fontSizeBody
                            lineHeight: Theme.lineHeightBody
                            color: Theme.onSurface
                        }
                        Label {
                            Layout.fillWidth: true
                            text: modelData.currentPage > 0
                                  ? `读到 ${modelData.currentPage}/${modelData.pageCount}`
                                  : `${modelData.pageCount} 页`
                            font.pixelSize: Theme.fontSizeLabelSmall
                            color: Theme.onSurfaceVariant
                        }
                    }
                }
            }
        }
    }

    // ---------------- 主内容 ----------------
    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // 顶部应用栏
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.appBarHeight

            ToolButton {
                id: backToLibraries
                anchors.left: parent.left
                anchors.leftMargin: Theme.spaceXs
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: Theme.iconButtonSize
                implicitHeight: Theme.iconButtonSize
                padding: 0
                onClicked: AppController.selectedLibraryId = -1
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
                id: historyButton
                anchors.right: parent.right
                anchors.rightMargin: Theme.spaceXs
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: Theme.iconButtonSize
                implicitHeight: Theme.iconButtonSize
                padding: 0
                onClicked: historyDrawer.open()

                // 手绘时钟。图形层固定 20x20 并整体居中：
                // contentItem 会被按钮拉成 48x48，指针直接按 parent 坐标画会跑到圆外面。
                contentItem: Item {
                    Item {
                        anchors.centerIn: parent
                        width: 20
                        height: 20

                        Rectangle {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            radius: 8
                            color: "transparent"
                            border.width: 2
                            border.color: Theme.onSurface
                        }
                        Rectangle {
                            x: 9
                            y: 4
                            width: 2
                            height: 6
                            color: Theme.onSurface
                        }
                        Rectangle {
                            x: 10
                            y: 9
                            width: 4
                            height: 2
                            color: Theme.onSurface
                        }
                    }
                }
            }

            ColumnLayout {
                anchors.left: backToLibraries.right
                anchors.leftMargin: Theme.spaceXs
                anchors.right: historyButton.left
                anchors.rightMargin: Theme.spaceXs
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0

                Label {
                    Layout.fillWidth: true
                    text: "漫画"
                    font.pixelSize: Theme.fontSizeTitleLarge
                    font.weight: Font.Medium
                    color: Theme.onSurface
                    elide: Text.ElideRight
                }
                Label {
                    Layout.fillWidth: true
                    text: AppController.currentFolderName + " · "
                          + AppController.filteredCount + " / " + AppController.totalComicCount
                    font.pixelSize: Theme.fontSizeLabelSmall
                    color: Theme.onSurfaceVariant
                    elide: Text.ElideRight
                }
            }
        }

        // 搜索 + 筛选入口
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Theme.pagePadding
            Layout.rightMargin: Theme.pagePadding
            Layout.topMargin: Theme.spaceXs
            Layout.bottomMargin: Theme.spaceS
            spacing: Theme.spaceS

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.touchTarget
                radius: Theme.touchTarget / 2
                color: Theme.surfaceContainerHigh

                AppTextField {
                    id: searchField
                    anchors.fill: parent
                    anchors.leftMargin: Theme.spaceL
                    anchors.rightMargin: Theme.spaceL
                    background: null
                    placeholderText: "搜索标题"
                    // 防抖：每敲一个字符就 setFilter 会触发一次全量重建
                    onTextChanged: filterDebounce.restart()

                    Timer {
                        id: filterDebounce
                        interval: 180
                        onTriggered: AppController.setFilter(searchField.text)
                    }
                }
            }

            AbstractButton {
                id: filterEntry
                Layout.preferredWidth: 64
                Layout.preferredHeight: Theme.touchTarget
                padding: 0
                background: Rectangle {
                    radius: Theme.touchTarget / 2
                    color: Theme.surfaceContainerHigh
                }
                onClicked: folderSheet.open()

                contentItem: Label {
                    anchors.fill: parent
                    text: "筛选"
                    font.pixelSize: Theme.fontSizeLabelSmall
                    font.weight: (AppController.authorFilter !== "" || AppController.showFinished
                                  || AppController.showFavorites) ? Font.Medium : Font.Normal
                    color: (AppController.authorFilter !== "" || AppController.showFinished
                            || AppController.showFavorites) ? Theme.primary : Theme.onSurfaceVariant
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        // 视图与筛选 chips
        Flickable {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.chipHeight
            Layout.minimumHeight: Theme.chipHeight
            Layout.leftMargin: Theme.pagePadding
            Layout.rightMargin: Theme.pagePadding
            Layout.bottomMargin: Theme.spaceS
            contentWidth: comicViews.implicitWidth
            contentHeight: Theme.chipHeight
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds

            Row {
                id: comicViews
                spacing: Theme.spaceS

                AppChip {
                    visible: AppController.canGoUpFolder
                    text: "↑ " + (AppController.folderCrumbs.length > 1
                                  ? AppController.folderCrumbs[AppController.folderCrumbs.length - 2].name
                                  : "")
                    onClicked: AppController.goUpFolder()
                }
                AppChip {
                    text: AppController.showFavorites
                          ? "收藏 " + AppController.favoriteCount + " ✓"
                          : "收藏 " + AppController.favoriteCount
                    selected: AppController.showFavorites
                    onClicked: AppController.setShowFavorites(!AppController.showFavorites)
                }
                AppChip {
                    text: AppController.showFinished
                          ? "已看过 " + AppController.finishedCount + " ✓"
                          : "已看过 " + AppController.finishedCount
                    selected: AppController.showFinished
                    onClicked: AppController.setShowFinished(!AppController.showFinished)
                }
                AppChip {
                    visible: AppController.authorFilter !== ""
                    selected: true
                    text: (AppController.authorFilterIsCircle ? "社团 · " : "作者 · ")
                          + AppController.authorFilter + "  ×"
                    onClicked: AppController.clearAuthorFilter()
                }
            }
        }

        // ---------------- 网格 ----------------
        GridView {
            id: gridView
            clip: true
            boundsBehavior: Flickable.DragAndOvershootBounds

            property bool restoring: false

            function rememberPosition() {
                if (restoring) return
                if (!root.visible) return
                // 下拉刷新会把 contentY 拉到负数（过冲），此时 indexAt(1, 1)
                // 落在被下推的网格第 0 行上，会把位置记成 0。过冲期间直接跳过。
                if (gridView.contentY < 0) return
                const idx = gridView.indexAt(1, gridView.contentY + 1)
                if (idx < 0) return
                AppController.gridFirstIndex = idx
                AppController.gridScrollY = gridView.contentY
            }

            Timer {
                id: scrollSaveTimer
                interval: 250
                onTriggered: rememberPosition()
            }

            Component.onDestruction: rememberPosition()

            // 数据是网络异步回来的，可能好几秒后才到，所以重试窗口给足 12 秒。
            function scheduleRestore() {
                restoreTimer.attempts = 0
                restoreTimer.restart()
            }

            Timer {
                id: restoreTimer
                property int attempts: 0
                interval: 150
                repeat: true
                onTriggered: {
                    attempts++
                    const idx = AppController.gridFirstIndex
                    const y = AppController.gridScrollY

                    if (idx < 0 && y <= 0) { stop(); return }
                    if (gridView.count <= 0) {
                        if (attempts >= 80) stop()
                        return
                    }

                    gridView.restoring = true
                    if (idx > 0 && idx < gridView.count) {
                        gridView.positionViewAtIndex(idx, GridView.Beginning)
                    } else if (y > 0 && gridView.contentHeight > gridView.height + y) {
                        gridView.contentY = y
                    }
                    gridView.restoring = false

                    const nowIdx = gridView.indexAt(1, Math.max(gridView.contentY, 0) + 1)
                    if (idx < 0 || (nowIdx >= 0 && Math.abs(nowIdx - idx) <= 1)) {
                        stop()
                        return
                    }
                    if (attempts >= 80) stop()
                }
            }

            onContentYChanged: {
                if (root.visible && !restoring && contentY >= 0) {
                    scrollSaveTimer.restart()
                }
                if (contentY < -80 && !refreshIndicator.refreshing) {
                    refreshIndicator.refreshing = true
                    AppController.updateComicsInFolder()
                    refreshResetTimer.restart()
                }
            }

            cellWidth: width / Math.max(AppController.columnCount, 1)
            // 高度按「封面 + 固定两行标题」算：以前只留 34dp，两行标题会被下一行封面盖掉
            cellHeight: cellWidth * Theme.coverRatio + Theme.spaceS
                        + Math.round(Theme.fontSizeLabelSmall * 1.35) * 2 + Theme.spaceS
            reuseItems: true
            cacheBuffer: cellHeight * 2
            Layout.leftMargin: Theme.pagePadding
            Layout.rightMargin: Theme.pagePadding
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: AppController.comicsModel

            delegate: Item {
                id: cell
                width: GridView.view.cellWidth
                height: GridView.view.cellHeight

                Item {
                    id: coverBox
                    width: parent.width - Theme.gridGap
                    height: width * Theme.coverRatio
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.gridGap / 2
                    anchors.top: parent.top
                    anchors.topMargin: Theme.gridGap / 2
                    clip: true

                    Image {
                        id: cover
                        anchors.fill: parent
                        source: AppController.coverImageSource(model.hash)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        retainWhileLoading: true
                        // 统一按 3:2 卡片裁切，横版与竖版封面都不会顶出留白
                        clip: true
                    }

                    // 收藏星标
                    Label {
                        visible: AppController.isFavorite(model.comicId)
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.margins: Theme.spaceXs
                        text: "★"
                        color: Theme.favorite
                        font.pixelSize: Theme.fontSizeLabel
                        style: Text.Outline
                        styleColor: Theme.scrim
                    }

                    // 阅读进度角标
                    Rectangle {
                        visible: model.currentPage > 0
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: Theme.spaceXs
                        height: progressLabel.implicitHeight + Theme.spaceXs
                        width: progressLabel.implicitWidth + Theme.spaceS
                        radius: Theme.radiusXs
                        color: Theme.scrim

                        Label {
                            id: progressLabel
                            anchors.centerIn: parent
                            color: "white"
                            font.pixelSize: Theme.fontSizeCaption
                            text: `${model.currentPage}/${model.pageCount}`
                        }
                    }
                }

                Label {
                    id: titleLabel
                    anchors.top: coverBox.bottom
                    anchors.topMargin: Theme.spaceS
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: Theme.gridGap / 2
                    anchors.rightMargin: Theme.gridGap / 2
                    text: model.display
                    font.pixelSize: Theme.fontSizeLabelSmall
                    font.weight: Font.Medium
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Math.round(Theme.fontSizeLabelSmall * 1.35)
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: Theme.onSurface
                }

                TapHandler {
                    onTapped: AppController.selectedComicId = model.comicId
                }
            }
            ScrollBar.vertical: ScrollBar { }
        }

        // ---------------- 分页栏 ----------------
        Item {
            visible: AppController.pagedMode
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? Theme.pageBarHeight : 0

            Rectangle {
                anchors.fill: parent
                color: Theme.surfaceContainerLow
            }

            Item {
                anchors.fill: parent
                anchors.leftMargin: Theme.spaceS
                anchors.rightMargin: Theme.spaceS

                // 翻页组在分页栏正中：‹ 第 n / N 页 ›
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 0

                    ToolButton {
                        implicitWidth: Theme.iconButtonSize
                        implicitHeight: Theme.iconButtonSize
                        padding: 0
                        text: "‹"
                        font.pixelSize: Theme.fontSizeHeadline
                        enabled: AppController.listPage > 0
                        opacity: enabled ? 1.0 : 0.35
                        onClicked: AppController.prevListPage()
                    }
                    Label {
                        text: `第 ${AppController.listPage + 1} / ${AppController.listPageCount} 页`
                        font.pixelSize: Theme.fontSizeBody
                        color: Theme.onSurfaceVariant
                    }
                    ToolButton {
                        implicitWidth: Theme.iconButtonSize
                        implicitHeight: Theme.iconButtonSize
                        padding: 0
                        text: "›"
                        font.pixelSize: Theme.fontSizeHeadline
                        enabled: AppController.listPage < AppController.listPageCount - 1
                        opacity: enabled ? 1.0 : 0.35
                        onClicked: AppController.nextListPage()
                    }
                }

                Button {
                    id: pageSizeButton
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    flat: true
                    text: `每页 ${AppController.pageSize} 本`
                    font.pixelSize: Theme.fontSizeLabelSmall
                    onClicked: pageSizeMenu.open()
                }
            }
        }

        // 刷新提示（Snackbar 形态）
        Rectangle {
            id: refreshIndicator
            parent: root
            property bool refreshing: false
            visible: refreshing
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.spaceXl
            width: refreshLabel.implicitWidth + Theme.spaceXl * 2
            height: Theme.chipHeight + Theme.spaceS
            radius: Theme.radiusS
            color: Theme.inverseSurface

            Text {
                id: refreshLabel
                anchors.centerIn: parent
                color: Theme.inverseOnSurface
                font.pixelSize: Theme.fontSizeLabelSmall
                text: "正在刷新…"
            }
        }

        Timer {
            id: refreshResetTimer
            interval: 1800
            onTriggered: refreshIndicator.refreshing = false
        }

        function ensureComics() {
            if (AppController.connectionState !== AppController.Connected) return
            if (AppController.selectedLibraryId === -1) return
            if (AppController.totalComicCount === 0) {
                AppController.updateComicsInFolder()
            }
        }

        Component.onCompleted: ensureComics()
        onVisibleChanged: {
            if (visible) {
                ensureComics()
                gridView.scheduleRestore()
            }
        }

        Connections {
            target: AppController
            function onComicsReloaded() {
                gridView.scheduleRestore()
            }
            function onListPageChanged() {
                if (AppController.pagedMode) {
                    gridView.positionViewAtBeginning()
                }
            }
            function onPagedModeChanged() {
                pagedSwitch.checked = AppController.pagedMode
                gridView.positionViewAtBeginning()
            }
            function onCurrentLibraryIdChanged() {
                if (AppController.selectedLibraryId !== -1) {
                    AppController.updateComicsInFolder()
                }
            }
        }
    }

    // ---------------- 排序 ----------------
    function applySort(value) {
        switch (value) {
        case "addedDesc": AppController.setSort(0, false); break
        case "addedAsc": AppController.setSort(0, true); break
        case "nameAsc": AppController.setSort(1, false); break
        case "nameDesc": AppController.setSort(1, true); break
        case "authorAsc": AppController.setSort(2, false); break
        case "authorDesc": AppController.setSort(2, true); break
        case "circleAsc": AppController.setSort(6, false); break
        case "circleDesc": AppController.setSort(6, true); break
        case "sizeDesc": AppController.setSort(3, false); break
        case "sizeAsc": AppController.setSort(3, true); break
        case "pagesDesc": AppController.setSort(4, false); break
        case "pagesAsc": AppController.setSort(4, true); break
        case "random": AppController.reshuffleRandom(); break
        }
    }

    AppMenu {
        id: pageSizeMenu
        parent: root
        x: root.width - width - Theme.pagePadding
        y: root.height - Theme.pageBarHeight - height - Theme.spaceS

        entries: [
            { text: "100 本", value: 100, checked: AppController.pageSize === 100 },
            { text: "50 本", value: 50, checked: AppController.pageSize === 50 },
            { text: "20 本", value: 20, checked: AppController.pageSize === 20 },
            { separator: true },
            { text: "自定义…", value: 0 }
        ]
        onActivated: function(value) {
            if (value === 0) {
                pageSizeDialog.open()
            } else {
                AppController.pageSize = value
            }
        }
    }

    // ---------------- 每页数量自定义对话框 ----------------
    Dialog {
        id: pageSizeDialog
        title: "每页漫画数量"
        modal: true
        width: Math.min(root.width - Theme.pagePadding * 2, 360)
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        standardButtons: Dialog.Ok | Dialog.Cancel

        ColumnLayout {
            spacing: Theme.spaceM

            Label {
                Layout.fillWidth: true
                text: "每页显示的本数（1–2000）"
                font.pixelSize: Theme.fontSizeLabelSmall
                color: Theme.onSurfaceVariant
                wrapMode: Text.Wrap
            }
            AppTextField {
                id: pageSizeField
                Layout.fillWidth: true
                inputMethodHints: Qt.ImhDigitsOnly
                validator: IntValidator { bottom: 1; top: 2000 }
                onAccepted: pageSizeDialog.accept()
            }
        }

        onOpened: {
            pageSizeField.text = String(AppController.pageSize)
            pageSizeField.forceActiveFocus()
        }
        onAccepted: {
            const n = parseInt(pageSizeField.text)
            if (!isNaN(n) && n > 0) {
                AppController.pageSize = n
            }
        }
    }

    // ---------------- 底部面板：目录 / 排序 / 设置 ----------------
    // 目录上百个时侧边抽屉没法用：累积的扁平列表越长越难找，也看不出自己在第几层。
    // 改成逐层进入 + 面包屑，面板里永远只有这一层的子目录。
    Popup {
        id: folderSheet
        parent: root
        width: root.width
        // 每个分段按自己的内容给高度：
        // 目录要看得见更多行；叶子层和设置页内容少，撑满只会留一大片空白。
        height: {
            if (tab === 0) {
                return folderListView.count === 0 ? Math.min(root.height * 0.34, 300)
                                                  : Math.min(root.height * 0.86, 700)
            }
            if (tab === 1) {
                return Math.min(root.height * 0.66, 580)
            }
            return Math.min(contentItem.implicitHeight + Theme.spaceM, root.height * 0.7)
        }
        x: 0
        y: root.height - height
        modal: true
        dim: true
        focus: true
        closePolicy: Popup.CloseOnPressOutside | Popup.CloseOnEscape

        property int tab: 0   // 0 目录 / 1 排序 / 2 设置

        background: Rectangle {
            color: Theme.surfaceContainerLow
            topLeftRadius: Theme.radiusL
            topRightRadius: Theme.radiusL
        }

        contentItem: ColumnLayout {
            spacing: 0

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Theme.spaceS
                width: 36
                height: 4
                radius: 2
                color: Theme.outlineVariant
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.pagePadding
                Layout.rightMargin: Theme.pagePadding
                Layout.topMargin: Theme.spaceM
                spacing: Theme.spaceS

                Label {
                    Layout.fillWidth: true
                    text: "目录与显示"
                    font.pixelSize: Theme.fontSizeTitle
                    font.weight: Font.Medium
                    color: Theme.onSurface
                }
                AppChip {
                    visible: folderSheet.tab === 0 && AppController.currentFolderName !== ""
                             && AppController.canGoUpFolder
                    text: "回到顶层"
                    onClicked: AppController.goToCrumb(0)
                }
            }

            // 分段
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.pagePadding
                Layout.rightMargin: Theme.pagePadding
                Layout.topMargin: Theme.spaceS
                spacing: Theme.spaceS

                AppChip {
                    text: "目录"
                    selected: folderSheet.tab === 0
                    onClicked: folderSheet.tab = 0
                }
                AppChip {
                    text: "排序"
                    selected: folderSheet.tab === 1
                    onClicked: folderSheet.tab = 1
                }
                AppChip {
                    text: "设置"
                    selected: folderSheet.tab === 2
                    onClicked: folderSheet.tab = 2
                }
                Item { Layout.fillWidth: true }
            }

            // 面包屑：点任意一层直接跳回去
            Flickable {
                visible: folderSheet.tab === 0
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.chipHeight
                Layout.minimumHeight: Theme.chipHeight
                Layout.leftMargin: Theme.pagePadding
                Layout.rightMargin: Theme.pagePadding
                Layout.topMargin: Theme.spaceS
                contentWidth: crumbRow.implicitWidth
                contentHeight: Theme.chipHeight
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: crumbRow
                    spacing: Theme.spaceXs

                    Repeater {
                        model: AppController.folderCrumbs

                        Row {
                            required property var modelData
                            required property int index
                            spacing: Theme.spaceXs

                            Label {
                                visible: index > 0
                                text: "›"
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: Theme.fontSizeLabelSmall
                                color: Theme.onSurfaceVariant
                            }
                            AppChip {
                                text: modelData.name
                                selected: index === AppController.folderCrumbs.length - 1
                                onClicked: AppController.goToCrumb(index)
                            }
                        }
                    }
                }
            }

            StackLayout {
                currentIndex: folderSheet.tab
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: Theme.spaceXs
                Layout.bottomMargin: Theme.spaceS

                // 子目录
                Item {
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        Label {
                            Layout.fillWidth: true
                            Layout.leftMargin: Theme.pagePadding
                            Layout.rightMargin: Theme.pagePadding
                            Layout.topMargin: Theme.spaceS
                            Layout.bottomMargin: Theme.spaceXs
                            visible: folderListView.count === 0
                            text: "这一层没有子目录，所有书都在这里了"
                            font.pixelSize: Theme.fontSizeLabelSmall
                            color: Theme.onSurfaceVariant
                            wrapMode: Text.Wrap
                        }

                        ListView {
                            id: folderListView
                            clip: true
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            model: AppController.foldersModel
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: ItemDelegate {
                                width: ListView.view.width
                                height: Theme.listItemCompact
                                leftPadding: Theme.pagePadding
                                rightPadding: Theme.pagePadding
                                onClicked: AppController.openFolder(model.folderId, model.display)

                                contentItem: RowLayout {
                                    spacing: Theme.spaceS
                                    Label {
                                        Layout.fillWidth: true
                                        text: model.display
                                        font.pixelSize: Theme.fontSizeBody
                                        color: Theme.onSurface
                                        elide: Text.ElideRight
                                    }
                                    Label {
                                        text: "›"
                                        font.pixelSize: Theme.fontSizeTitle
                                        color: Theme.onSurfaceVariant
                                    }
                                }
                            }
                        }
                    }
                }

                // 排序
                ListView {
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: [
                        { label: "添加时间　新在前", value: "addedDesc", mode: 0, asc: false },
                        { label: "添加时间　旧在前", value: "addedAsc", mode: 0, asc: true },
                        { label: "名称 A-Z", value: "nameAsc", mode: 1, asc: false },
                        { label: "名称 Z-A", value: "nameDesc", mode: 1, asc: true },
                        { label: "作者 A-Z", value: "authorAsc", mode: 2, asc: false },
                        { label: "作者 Z-A", value: "authorDesc", mode: 2, asc: true },
                        { label: "社团 A-Z", value: "circleAsc", mode: 6, asc: false },
                        { label: "社团 Z-A", value: "circleDesc", mode: 6, asc: true },
                        { label: "文件大小　大在前", value: "sizeDesc", mode: 3, asc: false },
                        { label: "文件大小　小在前", value: "sizeAsc", mode: 3, asc: true },
                        { label: "页数　多在前", value: "pagesDesc", mode: 4, asc: false },
                        { label: "页数　少在前", value: "pagesAsc", mode: 4, asc: true },
                        { label: "随机洗牌", value: "random", mode: 5, asc: false }
                    ]

                    delegate: ItemDelegate {
                        required property var modelData
                        width: ListView.view.width
                        height: Theme.listItemCompact
                        leftPadding: Theme.pagePadding
                        rightPadding: Theme.pagePadding
                        highlighted: AppController.sortMode === modelData.mode
                                     && AppController.sortAscending === modelData.asc
                        background: Rectangle {
                            color: parent.highlighted ? Theme.secondaryContainer : "transparent"
                        }
                        onClicked: root.applySort(modelData.value)

                        contentItem: RowLayout {
                            spacing: Theme.spaceS
                            Label {
                                Layout.fillWidth: true
                                text: modelData.label
                                font.pixelSize: Theme.fontSizeBody
                                color: AppController.sortMode === modelData.mode
                                       && AppController.sortAscending === modelData.asc
                                       ? Theme.primary : Theme.onSurface
                                elide: Text.ElideRight
                            }
                            Label {
                                visible: AppController.sortMode === modelData.mode
                                         && AppController.sortAscending === modelData.asc
                                text: "✓"
                                font.pixelSize: Theme.fontSizeBody
                                color: Theme.primary
                            }
                        }
                    }
                }

                // 设置
                ColumnLayout {
                    spacing: 0

                    Label {
                        Layout.leftMargin: Theme.pagePadding
                        Layout.topMargin: Theme.spaceS
                        text: "每行列数"
                        font.pixelSize: Theme.fontSizeLabelSmall
                        color: Theme.onSurfaceVariant
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: Theme.pagePadding
                        Layout.rightMargin: Theme.pagePadding
                        Layout.topMargin: Theme.spaceXs
                        spacing: Theme.spaceS

                        Repeater {
                            model: [1, 2, 3, 4]
                            AppChip {
                                text: String(modelData)
                                selected: AppController.columnCount === modelData
                                onClicked: AppController.columnCount = modelData
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: Theme.pagePadding
                        Layout.rightMargin: Theme.pagePadding
                        Layout.topMargin: Theme.spaceM
                        spacing: Theme.spaceS

                        Label {
                            Layout.fillWidth: true
                            text: "分页浏览"
                            font.pixelSize: Theme.fontSizeLabel
                            color: Theme.onSurfaceVariant
                        }
                        Switch {
                            id: pagedSwitch
                            Component.onCompleted: checked = AppController.pagedMode
                            onClicked: AppController.pagedMode = checked
                        }
                    }

                    ColumnLayout {
                        visible: AppController.pagedMode
                        Layout.fillWidth: true
                        Layout.leftMargin: Theme.pagePadding
                        Layout.rightMargin: Theme.pagePadding
                        Layout.topMargin: Theme.spaceXs
                        spacing: Theme.spaceXs

                        Label {
                            Layout.fillWidth: true
                            text: "每页 " + AppController.pageSize + " 本"
                            font.pixelSize: Theme.fontSizeLabelSmall
                            color: Theme.onSurfaceVariant
                        }
                        RowLayout {
                            spacing: Theme.spaceS
                            Repeater {
                                model: [100, 50, 20]
                                AppChip {
                                    text: String(modelData)
                                    selected: AppController.pageSize === modelData
                                    onClicked: AppController.pageSize = modelData
                                }
                            }
                            AppChip {
                                text: "自定义…"
                                selected: false
                                onClicked: pageSizeDialog.open()
                            }
                            Item { Layout.fillWidth: true }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        Layout.topMargin: Theme.spaceM
                        Layout.leftMargin: Theme.pagePadding
                        Layout.rightMargin: Theme.pagePadding
                        color: Theme.outlineVariant
                    }

                    ItemDelegate {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Theme.listItemCompact
                        leftPadding: Theme.pagePadding
                        rightPadding: Theme.pagePadding
                        text: "小说书架"
                        font.pixelSize: Theme.fontSizeBody
                        onClicked: {
                            folderSheet.close()
                            Novel.openShelf()
                        }
                    }
                    ItemDelegate {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Theme.listItemCompact
                        leftPadding: Theme.pagePadding
                        rightPadding: Theme.pagePadding
                        text: "切换漫画库"
                        font.pixelSize: Theme.fontSizeBody
                        onClicked: {
                            folderSheet.close()
                            AppController.selectedLibraryId = -1
                        }
                    }

                    Item { Layout.fillHeight: true }
                }
            }
        }
    }

}
