import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader

Item {
    id: root

    // ---------------- 文件夹抽屉 ----------------
    Drawer {
        id: drawer
        width: Math.min(Theme.drawerWidth, parent.width * 0.86)
        height: parent.height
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

                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.pagePadding
                    anchors.verticalCenter: parent.verticalCenter
                    text: "文件夹"
                    font.pixelSize: Theme.fontSizeTitleLarge
                    font.weight: Font.Medium
                    color: Theme.onSurface
                }
            }

            ListView {
                id: folderList
                clip: true
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: AppController.foldersModel
                delegate: ItemDelegate {
                    width: folderList.width
                    height: Theme.listItemHeight
                    leftPadding: Theme.pagePadding
                    rightPadding: Theme.spaceL
                    onClicked: function() {
                        AppController.updateComicsInFolder(model.folderId)
                        drawer.close()
                    }
                    contentItem: RowLayout {
                        spacing: Theme.spaceM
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
                text: "选择漫画库"
                font.pixelSize: Theme.fontSizeBodyLarge
                onClicked: AppController.selectedLibraryId = -1
            }

            ItemDelegate {
                Layout.fillWidth: true
                height: Theme.listItemHeight
                leftPadding: Theme.pagePadding
                rightPadding: Theme.pagePadding
                text: "小说书架"
                font.pixelSize: Theme.fontSizeBodyLarge
                onClicked: {
                    drawer.close()
                    Novel.openShelf()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.outlineVariant
            }

            Label {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.pagePadding
                Layout.topMargin: Theme.spaceM
                text: "显示设置"
                font.pixelSize: Theme.fontSizeTitle
                font.weight: Font.Medium
                color: Theme.onSurface
            }

            // 列数
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.pagePadding
                Layout.rightMargin: Theme.pagePadding
                Layout.topMargin: Theme.spaceS
                spacing: Theme.spaceS

                Label {
                    text: "列数"
                    font.pixelSize: Theme.fontSizeLabel
                    color: Theme.onSurfaceVariant
                    Layout.preferredWidth: 44
                }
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

            // 分页开关
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.pagePadding
                Layout.rightMargin: Theme.spaceS
                Layout.topMargin: Theme.spaceS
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

            // 每页数量
            ColumnLayout {
                visible: AppController.pagedMode
                Layout.fillWidth: true
                Layout.leftMargin: Theme.pagePadding
                Layout.rightMargin: Theme.pagePadding
                Layout.bottomMargin: Theme.spaceXl
                spacing: Theme.spaceXs

                Label {
                    Layout.fillWidth: true
                    text: `每页 ${AppController.pageSize} 本`
                    font.pixelSize: Theme.fontSizeLabelSmall
                    color: Theme.onSurfaceVariant
                }
                RowLayout {
                    spacing: Theme.spaceS
                    AppChip {
                        text: "100"
                        selected: AppController.pageSize === 100
                        onClicked: AppController.pageSize = 100
                    }
                    AppChip {
                        text: "50"
                        selected: AppController.pageSize === 50
                        onClicked: AppController.pageSize = 50
                    }
                    AppChip {
                        text: "20"
                        selected: AppController.pageSize === 20
                        onClicked: AppController.pageSize = 20
                    }
                    AppChip {
                        text: "自定义…"
                        selected: false
                        onClicked: pageSizeDialog.open()
                    }
                    Item { Layout.fillWidth: true }
                }
            }
        }
    }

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

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.spaceXs
                anchors.rightMargin: Theme.spaceXs
                spacing: Theme.spaceXs

                // 三条横线：打开文件夹导航（手绘，避免字体缺字形变成方框）
                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    onClicked: drawer.open()

                    contentItem: Item {
                        implicitWidth: 20
                        implicitHeight: 16
                        Column {
                            anchors.centerIn: parent
                            spacing: 4
                            Repeater {
                                model: 3
                                Rectangle {
                                    width: 20
                                    height: 2
                                    radius: 1
                                    color: Theme.onSurface
                                }
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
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
                        text: `${AppController.filteredCount} / ${AppController.totalComicCount}`
                        font.pixelSize: Theme.fontSizeLabelSmall
                        color: Theme.onSurfaceVariant
                    }
                }

                // 浏览历史
                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    onClicked: historyDrawer.open()

                    contentItem: Item {
                        implicitWidth: 20
                        implicitHeight: 20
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
                            x: parent.width / 2 - 1
                            y: 6
                            width: 2
                            height: 5
                            color: Theme.onSurface
                        }
                        Rectangle {
                            x: parent.width / 2
                            y: parent.height / 2 - 1
                            width: 4
                            height: 2
                            color: Theme.onSurface
                        }
                    }
                }

                // 已看过视图
                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    text: "✓"
                    font.pixelSize: Theme.fontSizeTitle
                    opacity: AppController.showFinished ? 1.0 : 0.45
                    onClicked: AppController.setShowFinished(!AppController.showFinished)
                }

                // 收藏视图
                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    text: "★"
                    font.pixelSize: Theme.fontSizeTitle
                    opacity: AppController.showFavorites ? 1.0 : 0.45
                    onClicked: AppController.setShowFavorites(!AppController.showFavorites)
                }

                // 排序（手绘三横线，避免字体缺字形）
                ToolButton {
                    id: sortButton
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    onClicked: sortMenu.open()

                    contentItem: Item {
                        implicitWidth: 20
                        implicitHeight: 16
                        Column {
                            anchors.centerIn: parent
                            spacing: 4
                            Repeater {
                                model: [18, 13, 8]
                                Rectangle {
                                    width: modelData
                                    height: 2
                                    radius: 1
                                    color: Theme.onSurface
                                }
                            }
                        }
                    }
                }
            }
        }

        // 搜索栏
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.fieldHeight + Theme.spaceM + Theme.spaceXs

            AppTextField {
                id: searchField
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: Theme.pagePadding
                anchors.rightMargin: Theme.pagePadding
                anchors.topMargin: Theme.spaceXs
                placeholderText: "搜索标题"
                // 防抖：每敲一个字符就 setFilter 会触发一次全量重建
                // （clear + 2243 行 appendRow + 排序），打字时肉眼可见掉帧。
                onTextChanged: filterDebounce.restart()

                Timer {
                    id: filterDebounce
                    interval: 180
                    onTriggered: AppController.setFilter(searchField.text)
                }
            }
        }

        // 作者 / 社团筛选条
        RowLayout {
            visible: AppController.authorFilter !== ""
            Layout.fillWidth: true
            Layout.leftMargin: Theme.pagePadding
            Layout.rightMargin: Theme.pagePadding
            Layout.bottomMargin: Theme.spaceS
            spacing: Theme.spaceS

            AppChip {
                Layout.fillWidth: true
                selected: true
                text: (AppController.authorFilterIsCircle ? "社团 · " : "作者 · ")
                      + AppController.authorFilter
                onClicked: AppController.clearAuthorFilter()
            }
            ToolButton {
                implicitWidth: Theme.iconButtonSize
                implicitHeight: Theme.iconButtonSize
                padding: 0
                text: "✕"
                font.pixelSize: Theme.fontSizeTitle
                onClicked: AppController.clearAuthorFilter()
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
            cellHeight: cellWidth * Theme.coverRatio + Theme.spaceM + 34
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
                    lineHeight: Theme.lineHeightLabel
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

    // ---------------- 排序菜单 ----------------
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
        id: sortMenu
        parent: root
        x: root.width - width - Theme.pagePadding
        y: Theme.appBarHeight + Theme.spaceS

        entries: [
            { text: "添加时间↓　新在前", value: "addedDesc", checked: AppController.sortMode === 0 && !AppController.sortAscending },
            { text: "添加时间↑　旧在前", value: "addedAsc", checked: AppController.sortMode === 0 && AppController.sortAscending },
            { separator: true },
            { text: "名称 A-Z", value: "nameAsc", checked: AppController.sortMode === 1 && !AppController.sortAscending },
            { text: "名称 Z-A", value: "nameDesc", checked: AppController.sortMode === 1 && AppController.sortAscending },
            { separator: true },
            { text: "作者 A-Z", value: "authorAsc", checked: AppController.sortMode === 2 && !AppController.sortAscending },
            { text: "作者 Z-A", value: "authorDesc", checked: AppController.sortMode === 2 && AppController.sortAscending },
            { separator: true },
            { text: "社团 A-Z", value: "circleAsc", checked: AppController.sortMode === 6 && !AppController.sortAscending },
            { text: "社团 Z-A", value: "circleDesc", checked: AppController.sortMode === 6 && AppController.sortAscending },
            { separator: true },
            { text: "文件大小↓　大在前", value: "sizeDesc", checked: AppController.sortMode === 3 && !AppController.sortAscending },
            { text: "文件大小↑　小在前", value: "sizeAsc", checked: AppController.sortMode === 3 && AppController.sortAscending },
            { separator: true },
            { text: "页数↓　多在前", value: "pagesDesc", checked: AppController.sortMode === 4 && !AppController.sortAscending },
            { text: "页数↑　少在前", value: "pagesAsc", checked: AppController.sortMode === 4 && AppController.sortAscending },
            { separator: true },
            { text: "随机洗牌", value: "random", checked: AppController.sortMode === 5 }
        ]
        onActivated: function(value) { applySort(value) }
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
}
