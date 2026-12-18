import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader

Item {
    id: root
    anchors.fill: parent

    // 跟随系统主题取前景色，浅色/深色主题下都能保证对比度
    SystemPalette {
        id: sysPalette
        colorGroup: SystemPalette.Active
    }

    Drawer {
        id: drawer
        width: Math.min(0.66 * parent.width, 320)
        height: parent.height

        ColumnLayout {
            anchors.fill: parent
            ListView {
                id: listView
                clip: true
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: AppController.foldersModel
                delegate: ItemDelegate {
                    text: model.display
                    width: listView.width
                    onClicked: function() {
                        AppController.updateComicsInFolder(model.folderId)
                        drawer.close()
                    }
                }
            }
            Button {
                Layout.fillWidth: true
                text: "Select Library"
                onClicked: function() {
                    AppController.selectedLibraryId = -1
                }
            }

            // ---- 显示设置 ----
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Qt.rgba(0.5, 0.5, 0.5, 0.3)
            }
            Label {
                text: "显示设置"
                font.pixelSize: 13
                font.bold: true
                Layout.leftMargin: 12
                Layout.topMargin: 2
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                spacing: 4

                Label {
                    text: "列数"
                    font.pixelSize: 13
                    Layout.preferredWidth: 52
                }
                ToolButton {
                    text: "1"
                    font.pixelSize: 13
                    Layout.preferredWidth: 36
                    opacity: AppController.columnCount === 1 ? 1.0 : 0.45
                    onClicked: AppController.columnCount = 1
                }
                ToolButton {
                    text: "2"
                    font.pixelSize: 13
                    Layout.preferredWidth: 36
                    opacity: AppController.columnCount === 2 ? 1.0 : 0.45
                    onClicked: AppController.columnCount = 2
                }
                ToolButton {
                    text: "3"
                    font.pixelSize: 13
                    Layout.preferredWidth: 36
                    opacity: AppController.columnCount === 3 ? 1.0 : 0.45
                    onClicked: AppController.columnCount = 3
                }
                ToolButton {
                    text: "4"
                    font.pixelSize: 13
                    Layout.preferredWidth: 36
                    opacity: AppController.columnCount === 4 ? 1.0 : 0.45
                    onClicked: AppController.columnCount = 4
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 4
                spacing: 2

                Label {
                    text: "分页浏览"
                    font.pixelSize: 13
                    Layout.fillWidth: true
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
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                spacing: 2

                Label {
                    text: `每页数量：${AppController.pageSize} 本`
                    font.pixelSize: 12
                    opacity: 0.7
                }
                RowLayout {
                    spacing: 4
                    ToolButton {
                        text: "100"
                        font.pixelSize: 13
                        Layout.preferredWidth: 42
                        opacity: AppController.pageSize === 100 ? 1.0 : 0.45
                        onClicked: AppController.pageSize = 100
                    }
                    ToolButton {
                        text: "50"
                        font.pixelSize: 13
                        Layout.preferredWidth: 42
                        opacity: AppController.pageSize === 50 ? 1.0 : 0.45
                        onClicked: AppController.pageSize = 50
                    }
                    ToolButton {
                        text: "20"
                        font.pixelSize: 13
                        Layout.preferredWidth: 42
                        opacity: AppController.pageSize === 20 ? 1.0 : 0.45
                        onClicked: AppController.pageSize = 20
                    }
                    ToolButton {
                        text: "自定义…"
                        font.pixelSize: 13
                        onClicked: pageSizeDialog.open()
                    }
                }
            }
        }
    }

    // 浏览历史面板：按打开时间倒序，点击直接进详情页
    Drawer {
        id: historyDrawer
        // Popup 里取 parent.width 拿不到真实宽度（是 overlay），会算出 0，
        // 于是退回到内容固有宽度，面板只剩几十像素。用固定值。
        width: 360
        height: Overlay.overlay ? Overlay.overlay.height : 640
        edge: Qt.LeftEdge

        // 每次打开重算一次；historyChanged 时也会刷新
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
                Layout.margins: 8
                Label {
                    text: "浏览历史"
                    font.bold: true
                    font.pixelSize: 16
                    Layout.fillWidth: true
                    color: sysPalette.windowText
                }
                ToolButton {
                    text: "清空"
                    font.pixelSize: 13
                    enabled: historyDrawer.hist.length > 0
                    onClicked: AppController.clearHistory()
                }
            }

            Label {
                visible: historyDrawer.hist.length === 0
                text: "还没有浏览记录"
                Layout.fillWidth: true
                Layout.topMargin: 24
                horizontalAlignment: Text.AlignHCenter
                color: sysPalette.windowText
                opacity: 0.5
            }

            ListView {
                id: historyList
                clip: true
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: historyDrawer.hist
                delegate: ItemDelegate {
                    width: historyList.width
                    onClicked: function() {
                        AppController.openComicFromHistory(modelData.comicId)
                        historyDrawer.close()
                    }

                    contentItem: Column {
                        spacing: 2
                        Label {
                            text: modelData.title
                            width: historyList.width - 30
                            elide: Text.ElideRight
                            maximumLineCount: 2
                            wrapMode: Text.WordWrap
                            font.pixelSize: 13
                            color: sysPalette.windowText
                        }
                        Label {
                            text: modelData.currentPage > 0
                                  ? `读到 ${modelData.currentPage}/${modelData.pageCount}`
                                  : `${modelData.pageCount} 页`
                            font.pixelSize: 11
                            color: sysPalette.windowText
                            opacity: 0.55
                        }
                    }
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 2
            spacing: 0

            // 三条横线：打开文件夹导航（手绘，避免字体缺字形变成方框）
            ToolButton {
                flat: true
                Layout.preferredWidth: 40
                padding: 0
                onClicked: function() {
                    drawer.open();
                }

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
                                color: sysPalette.windowText
                            }
                        }
                    }
                }
            }

            // 浏览历史
            ToolButton {
                id: historyButton
                flat: true
                Layout.preferredWidth: 36
                padding: 0
                onClicked: historyDrawer.open()

                // 时钟图标用手绘，与三条横线同理，不依赖字体字形
                contentItem: Item {
                    implicitWidth: 18
                    implicitHeight: 18
                    Rectangle {
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        radius: 7.5
                        color: "transparent"
                        border.width: 1.8
                        border.color: sysPalette.windowText
                    }
                    Rectangle {
                        x: parent.width / 2 - 0.9
                        y: 5
                        width: 1.8
                        height: 5
                        color: sysPalette.windowText
                    }
                    Rectangle {
                        x: parent.width / 2
                        y: parent.height / 2 - 0.9
                        width: 4
                        height: 1.8
                        color: sysPalette.windowText
                    }
                }
            }

            // 已看过视图
            ToolButton {
                id: finishedButton
                flat: true
                text: "✓"
                font.pixelSize: 18
                Layout.preferredWidth: 36
                padding: 0
                opacity: AppController.showFinished ? 1.0 : 0.45
                onClicked: AppController.setShowFinished(!AppController.showFinished)
            }

            // 收藏视图
            ToolButton {
                id: favButton
                flat: true
                text: "★"
                font.pixelSize: 18
                Layout.preferredWidth: 36
                padding: 0
                opacity: AppController.showFavorites ? 1.0 : 0.45
                onClicked: AppController.setShowFavorites(!AppController.showFavorites)
            }

            TextField {
                id: searchField
                Layout.fillWidth: true
                Layout.minimumWidth: 90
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

            ToolButton {
                id: sortButton
                flat: true
                text: "⇅"
                font.pixelSize: 18
                onClicked: sortMenu.open()

                Menu {
                    id: sortMenu
                    y: sortButton.height

                    MenuItem {
                        text: "添加时间 ↓ 新"
                        checkable: true
                        checked: AppController.sortMode === 0 && !AppController.sortAscending
                        onTriggered: AppController.setSort(0, false)
                    }
                    MenuItem {
                        text: "添加时间 ↑ 旧"
                        checkable: true
                        checked: AppController.sortMode === 0 && AppController.sortAscending
                        onTriggered: AppController.setSort(0, true)
                    }
                    MenuSeparator { }
                    MenuItem {
                        text: "名称 A-Z"
                        checkable: true
                        checked: AppController.sortMode === 1 && !AppController.sortAscending
                        onTriggered: AppController.setSort(1, false)
                    }
                    MenuItem {
                        text: "名称 Z-A"
                        checkable: true
                        checked: AppController.sortMode === 1 && AppController.sortAscending
                        onTriggered: AppController.setSort(1, true)
                    }
                    MenuSeparator { }
                    MenuItem {
                        text: "作者 A-Z"
                        checkable: true
                        checked: AppController.sortMode === 2 && !AppController.sortAscending
                        onTriggered: AppController.setSort(2, false)
                    }
                    MenuItem {
                        text: "作者 Z-A"
                        checkable: true
                        checked: AppController.sortMode === 2 && AppController.sortAscending
                        onTriggered: AppController.setSort(2, true)
                    }
                    MenuSeparator { }
                    MenuItem {
                        text: "社团 A-Z"
                        checkable: true
                        checked: AppController.sortMode === 6 && !AppController.sortAscending
                        onTriggered: AppController.setSort(6, false)
                    }
                    MenuItem {
                        text: "社团 Z-A"
                        checkable: true
                        checked: AppController.sortMode === 6 && AppController.sortAscending
                        onTriggered: AppController.setSort(6, true)
                    }
                    MenuSeparator { }
                    MenuItem {
                        text: "大小 ↓ 大"
                        checkable: true
                        checked: AppController.sortMode === 3 && !AppController.sortAscending
                        onTriggered: AppController.setSort(3, false)
                    }
                    MenuItem {
                        text: "大小 ↑ 小"
                        checkable: true
                        checked: AppController.sortMode === 3 && AppController.sortAscending
                        onTriggered: AppController.setSort(3, true)
                    }
                    MenuSeparator { }
                    MenuItem {
                        text: "页数 ↓ 多"
                        checkable: true
                        checked: AppController.sortMode === 4 && !AppController.sortAscending
                        onTriggered: AppController.setSort(4, false)
                    }
                    MenuItem {
                        text: "页数 ↑ 少"
                        checkable: true
                        checked: AppController.sortMode === 4 && AppController.sortAscending
                        onTriggered: AppController.setSort(4, true)
                    }
                    MenuSeparator { }
                    MenuItem {
                        text: "随机洗牌"
                        checkable: true
                        checked: AppController.sortMode === 5
                        onTriggered: AppController.reshuffleRandom()
                    }
                    MenuSeparator { }
                    MenuItem {
                        text: "1 列"
                        checkable: true
                        checked: AppController.columnCount === 1
                        onTriggered: AppController.columnCount = 1
                    }
                    MenuItem {
                        text: "2 列"
                        checkable: true
                        checked: AppController.columnCount === 2
                        onTriggered: AppController.columnCount = 2
                    }
                    MenuItem {
                        text: "3 列"
                        checkable: true
                        checked: AppController.columnCount === 3
                        onTriggered: AppController.columnCount = 3
                    }
                    MenuItem {
                        text: "4 列"
                        checkable: true
                        checked: AppController.columnCount === 4
                        onTriggered: AppController.columnCount = 4
                    }
                }
            }
            Label {
                text: `${AppController.filteredCount}/${AppController.totalComicCount}`
                font.pixelSize: 12
                color: sysPalette.windowText
                opacity: 0.75
            }
        }

        // 作者筛选条：从详情页点作者进来时显示
        Rectangle {
            visible: AppController.authorFilter !== ""
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            color: "#1AC2185B"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 6

                Label {
                    Layout.fillWidth: true
                    text: (AppController.authorFilterIsCircle ? "社团：" : "作者：")
                          + AppController.authorFilter
                    font.pixelSize: 13
                    color: "#C2185B"
                    elide: Text.ElideRight
                }
                ToolButton {
                    text: "✕"
                    font.pixelSize: 14
                    Layout.preferredWidth: 32
                    padding: 0
                    onClicked: AppController.clearAuthorFilter()
                }
            }
        }

        GridView {
            id: gridView
            clip: true
            // 允许下拉过冲，用来触发刷新
            boundsBehavior: Flickable.DragAndOvershootBounds

            // 滚动时持续记录（防抖 250ms 落定）。
            // 只靠 onMovementEnded 会漏：手指慢慢拖的时候不一定触发。
            // restoring 用于避免恢复过程把自己又记一遍。
            property bool restoring: false

            // 记住「第一个可见的是第几个」。像素值在数据重新加载后不可靠：
            // 布局还没算完时给 contentY 赋值会被立刻重置回 0。
            function rememberPosition() {
                if (restoring) return
                // 页面不可见时不记：StackLayout 切页时 GridView 的布局会变。
                if (!root.visible) return
                // 下拉刷新会把 contentY 拉到负数（过冲），此时 indexAt(1, 1)
                // 落在被下推的网格第 0 行上，会把位置记成 0。过冲期间直接跳过。
                if (gridView.contentY < 0) return
                const idx = gridView.indexAt(1, gridView.contentY + 1)
                if (idx < 0) return          // 拿不到就跳过，不要兜底成 0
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
            // 每拍都检查：数据够不够撑起滚动、当前是否已经到位。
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
                    // Timer 自己的作用域里看不到 GridView 的属性，要用 gridView 前缀。
                    // 之前写 count 直接报 ReferenceError，每次 tick 都失败。
                    if (gridView.count <= 0) {
                        if (attempts >= 80) stop()
                        return
                    }

                    gridView.restoring = true
                    if (idx > 0 && idx < gridView.count) {
                        // 用索引定位：不依赖像素，布局没算完也能定位
                        gridView.positionViewAtIndex(idx, GridView.Beginning)
                    } else if (y > 0 && gridView.contentHeight > gridView.height + y) {
                        gridView.contentY = y
                    }
                    gridView.restoring = false

                    // 再校验一次是否真的到位
                    const nowIdx = gridView.indexAt(1, Math.max(gridView.contentY, 0) + 1)
                    if (idx < 0 || (nowIdx >= 0 && Math.abs(nowIdx - idx) <= 1)) {
                        stop()
                        return
                    }
                    if (attempts >= 80) stop()
                }
            }

            // contentY 变化时做两件事：
            // 1) 防抖记录滚动位置（重启定时器，indexAt 交给 rememberPosition，不重复算）
            // 2) 下拉超过 80px 触发刷新
            onContentYChanged: {
                // 过冲（下拉刷新）期间 contentY 为负，不能参与位置记录。
                // 只重启定时器，不在这里算 indexAt：每个像素都算一遍太贵，
                // 且定时器 250ms 后本来就要重算一次。
                if (root.visible && !restoring && contentY >= 0) {
                    scrollSaveTimer.restart()
                }
                if (contentY < -80 && !refreshIndicator.refreshing) {
                    refreshIndicator.refreshing = true
                    AppController.updateComicsInFolder()
                    refreshResetTimer.restart()
                }
            }
            // 每格 = 封面(3:2) + 两行标题（固定预留 34px）
            cellWidth: width / Math.max(AppController.columnCount, 1)
            cellHeight: cellWidth * 3 / 2 + 34
            // 开复用 + 预创建缓冲：快滑时少造一批 delegate，
            // 也不用每次重新跑 6 处绑定和 2 次 Q_INVOKABLE。
            // 这个 delegate 不保存 per-index 状态，复用是安全的。
            reuseItems: true
            cacheBuffer: cellHeight * 2
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: AppController.comicsModel
            delegate: Item {
                id: cell
                width: GridView.view.cellWidth
                height: GridView.view.cellHeight

                Image {
                    id: cover
                    width: parent.width
                    height: parent.width * 3 / 2
                    source: AppController.coverImageSource(model.hash)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    retainWhileLoading: true
                }

                // 收藏星标
                Label {
                    visible: AppController.isFavorite(model.comicId)
                    anchors.left: cover.left
                    anchors.top: cover.top
                    anchors.margins: 4
                    text: "★"
                    color: "#FFD54F"
                    font.pixelSize: 14
                    style: Text.Outline
                    styleColor: "#99000000"
                }

                // 阅读进度角标
                Rectangle {
                    visible: model.currentPage > 0
                    anchors.right: cover.right
                    anchors.bottom: cover.bottom
                    anchors.margins: 4
                    height: progressLabel.implicitHeight + 4
                    width: progressLabel.implicitWidth + 10
                    radius: 4
                    color: "#CC000000"

                    Label {
                        id: progressLabel
                        anchors.centerIn: parent
                        color: "white"
                        font.pixelSize: 10
                        text: `${model.currentPage}/${model.pageCount}`
                    }
                }

                Label {
                    id: titleLabel
                    anchors.top: cover.bottom
                    anchors.topMargin: 4
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 2
                    anchors.rightMargin: 2
                    text: model.display
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    lineHeight: 1.15
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: sysPalette.windowText
                }

                TapHandler {
                    onTapped: AppController.selectedComicId = model.comicId
                }
            }
            ScrollBar.vertical: ScrollBar { }
        }

        // 分页栏：仅在分页模式显示。放在列表下方，和上下页、每页数量同一条。
        Rectangle {
            id: pageBar
            visible: AppController.pagedMode
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? 46 : 0
            color: sysPalette.window

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 4
                anchors.rightMargin: 4
                spacing: 2

                ToolButton {
                    text: "‹"
                    font.pixelSize: 22
                    Layout.preferredWidth: 44
                    padding: 0
                    enabled: AppController.listPage > 0
                    opacity: enabled ? 1.0 : 0.35
                    onClicked: AppController.prevListPage()
                }
                Label {
                    text: `第 ${AppController.listPage + 1} / ${AppController.listPageCount} 页`
                    font.pixelSize: 13
                    color: sysPalette.windowText
                    Layout.alignment: Qt.AlignVCenter
                }
                ToolButton {
                    text: "›"
                    font.pixelSize: 22
                    Layout.preferredWidth: 44
                    padding: 0
                    enabled: AppController.listPage < AppController.listPageCount - 1
                    opacity: enabled ? 1.0 : 0.35
                    onClicked: AppController.nextListPage()
                }
                Item {
                    Layout.fillWidth: true
                }
                ToolButton {
                    text: `每页 ${AppController.pageSize} 本`
                    font.pixelSize: 13
                    onClicked: pageSizeMenu.open()

                    Menu {
                        id: pageSizeMenu
                        MenuItem {
                            text: "100 本"
                            checkable: true
                            checked: AppController.pageSize === 100
                            onTriggered: AppController.pageSize = 100
                        }
                        MenuItem {
                            text: "50 本"
                            checkable: true
                            checked: AppController.pageSize === 50
                            onTriggered: AppController.pageSize = 50
                        }
                        MenuItem {
                            text: "20 本"
                            checkable: true
                            checked: AppController.pageSize === 20
                            onTriggered: AppController.pageSize = 20
                        }
                        MenuSeparator { }
                        MenuItem {
                            text: "自定义…"
                            onTriggered: pageSizeDialog.open()
                        }
                    }
                }
            }
        }

        // 刷新状态提示
        Rectangle {
            id: refreshIndicator
            // 它不是 ColumnLayout 的布局项，以 root 为父项浮在底部；
            // 留在布局里会和 anchors 冲突（Qt 警告 undefined behavior）
            parent: root
            property bool refreshing: false
            visible: refreshing
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 20
            width: refreshLabel.implicitWidth + 28
            height: refreshLabel.implicitHeight + 14
            radius: height / 2
            color: "#CC000000"

            Label {
                id: refreshLabel
                anchors.centerIn: parent
                color: "white"
                font.pixelSize: 12
                text: "正在刷新…"
            }
        }

        Timer {
            id: refreshResetTimer
            interval: 1800
            onTriggered: refreshIndicator.refreshing = false
        }

        // 同 LibrarySelectionPage：页面可能被提前创建，那时还没连上服务器，
        // 请求会静默失败。改为页面可见时确保加载过。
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
                // 从详情页返回时主动恢复一次位置。
                // StackLayout 切页会让 GridView 重新布局，光靠「页面常驻」不够稳。
                gridView.scheduleRestore()
            }
        }

        Connections {
            target: AppController
            // 数据到位（或筛后数量变化）才具备还原条件
            function onComicsReloaded() {
                gridView.scheduleRestore()
            }
            // 切换页或切换分页模式，回到顶部
            function onListPageChanged() {
                if (AppController.pagedMode) {
                    gridView.positionViewAtBeginning()
                }
            }
            function onPagedModeChanged() {
                pagedSwitch.checked = AppController.pagedMode
                gridView.positionViewAtBeginning()
            }
            // 换库后要重新拉这个库的数据。ensureComics 只在 totalComicCount 为 0 时才会拉，
            // 从有数据的库切到另一个库时会继续显示旧库的列表。
            function onCurrentLibraryIdChanged() {
                if (AppController.selectedLibraryId !== -1) {
                    AppController.updateComicsInFolder()
                }
            }
        }
    }

    // 每页数量自定义对话框
    Dialog {
        id: pageSizeDialog
        title: "每页漫画数量"
        modal: true
        width: Math.min(root.width * 0.8, 320)
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        standardButtons: Dialog.Ok | Dialog.Cancel

        ColumnLayout {
            spacing: 8
            Label {
                text: "每页显示的本数（1–2000）"
                font.pixelSize: 12
                opacity: 0.7
            }
            TextField {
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
