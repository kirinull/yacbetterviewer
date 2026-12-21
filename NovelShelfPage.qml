import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader

Control {
    id: page
    padding: 0

    // 书架外观设置（只在本机生效，不参与跨设备同步）
    Settings {
        id: prefs
        category: "novelShelf"
        property int columns: 3
    }

    readonly property int columns: prefs.columns
    readonly property bool inFavorites: Novel.listView === "favorites"
    readonly property bool inFinished: Novel.listView === "finished"

    // 长按卡片弹出的快捷操作，针对当前按下的这本书
    property string menuBookId: ""
    property bool menuFavorite: false
    property bool menuFinished: false

    // 书架滚动位置（模型重填后用它复位）
    property real savedY: 0

    readonly property bool hasFilter: Novel.folderFilter !== "" || Novel.seriesFilter !== ""
                                      || Novel.authorFilter !== "" || Novel.filter !== ""

    // 换排序 / 换视图 / 改筛选时属新结果集，回到顶部
    Connections {
        target: Novel
        function onSortChanged() { page.savedY = 0 }
        function onListViewChanged() { page.savedY = 0 }
        function onFilterChanged() { page.savedY = 0 }
        function onFolderFilterChanged() { page.savedY = 0 }
        function onAuthorFilterChanged() { page.savedY = 0 }
        function onSeriesFilterChanged() { page.savedY = 0 }
    }

    function subtitle() {
        if (Novel.totalCount === 0 && Novel.state === Novel.Loading) {
            return "读取中…"
        }
        const parts = [Novel.totalCount + " 本"]
        if (inFavorites) {
            parts.push("收藏")
        } else if (inFinished) {
            parts.push("已读完")
        }
        if (Novel.folderFilter !== "") {
            parts.push("目录：" + Novel.folderFilter)
        }
        if (Novel.seriesFilter !== "") {
            parts.push("系列：" + Novel.seriesFilter)
        }
        if (Novel.authorFilter !== "") {
            parts.push("作者：" + Novel.authorFilter)
        }
        if (parts.length === 1) {
            parts.push("全部")
        }
        return parts.join(" · ")
    }

    onVisibleChanged: {
        if (!visible) {
            Qt.inputMethod.hide()
            searchField.focus = false
        }
    }

    contentItem: ColumnLayout {
        spacing: 0

        // ---------------- 顶部应用栏 ----------------
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.appBarHeight

            ToolButton {
                id: shelfBack
                anchors.left: parent.left
                anchors.leftMargin: Theme.spaceXs
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: Theme.iconButtonSize
                implicitHeight: Theme.iconButtonSize
                padding: 0
                onClicked: Novel.closeShelf()
                contentItem: Label {
                    anchors.fill: parent
                    text: "←"
                    font.pixelSize: Theme.fontSizeTitleLarge
                    color: Theme.onSurface
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }

            // 设置入口：只在需要时打开列数 / 同步 / 服务地址，低频操作放溢出菜单位
            ToolButton {
                id: shelfMore
                anchors.right: parent.right
                anchors.rightMargin: Theme.spaceXs
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: Theme.iconButtonSize
                implicitHeight: Theme.iconButtonSize
                padding: 0
                onClicked: settingsSheet.open()
                contentItem: Label {
                    anchors.fill: parent
                    text: "⋯"
                    font.pixelSize: Theme.fontSizeTitle
                    font.weight: Font.Medium
                    color: Theme.onSurface
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }

            ToolButton {
                id: shelfBookmarks
                anchors.right: shelfMore.left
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

            ColumnLayout {
                anchors.left: shelfBack.right
                anchors.right: shelfBookmarks.left
                anchors.leftMargin: Theme.spaceXs
                anchors.rightMargin: Theme.spaceXs
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0

                Label {
                    Layout.fillWidth: true
                    text: "小说"
                    font.pixelSize: Theme.fontSizeTitleLarge
                    font.weight: Font.Medium
                    color: Theme.onSurface
                    elide: Text.ElideRight
                }
                Label {
                    Layout.fillWidth: true
                    text: page.subtitle()
                    font.pixelSize: Theme.fontSizeLabelSmall
                    color: Theme.onSurfaceVariant
                    elide: Text.ElideRight
                }
            }
        }

        // ---------------- 搜索（Material 胶囊搜索栏，48dp） ----------------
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

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.spaceM
                    anchors.rightMargin: Theme.spaceXs
                    spacing: Theme.spaceS

                    // 手绘放大镜，不依赖字体字形
                    Item {
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18

                        Rectangle {
                            x: 0; y: 0
                            width: 13; height: 13
                            radius: 6.5
                            color: "transparent"
                            border.width: 1.6
                            border.color: Theme.onSurfaceVariant
                        }
                        Rectangle {
                            x: 11; y: 12
                            width: 7; height: 1.6
                            radius: 1
                            rotation: 45
                            color: Theme.onSurfaceVariant
                        }
                    }

                    TextField {
                        id: searchField
                        Layout.fillWidth: true
                        padding: 0
                        leftPadding: 0
                        rightPadding: 0
                        background: null
                        font.pixelSize: Theme.fontSizeBody
                        color: Theme.onSurface
                        placeholderText: "搜索书名或作者"
                        placeholderTextColor: Theme.onSurfaceVariant
                        selectByMouse: true
                        onTextChanged: filterDebounce.restart()

                        Timer {
                            id: filterDebounce
                            interval: 250
                            onTriggered: Novel.filter = searchField.text
                        }
                    }

                    AbstractButton {
                        visible: searchField.text !== ""
                        implicitWidth: 32
                        implicitHeight: 32
                        padding: 0
                        background: null
                        onClicked: {
                            searchField.text = ""
                            Novel.filter = ""
                        }
                        contentItem: Text {
                            anchors.centerIn: parent
                            text: "×"
                            font.pixelSize: Theme.fontSizeTitle
                            color: Theme.onSurfaceVariant
                        }
                    }
                }
            }

            // 筛选入口：与胶囊并列的独立 56×48 触控区。
            // 搜索栏在屏幕上方本来就不属于拇指热区，这里只做入口，
            // 真正要逐层挑选的目录树放到从底部升起的面板里。
            AbstractButton {
                id: filterEntry
                Layout.preferredWidth: 64
                Layout.preferredHeight: Theme.touchTarget
                padding: 0
                // 底色跟胶囊同级，视觉上算同一组控件
                background: Rectangle {
                    radius: Theme.touchTarget / 2
                    color: Theme.surfaceContainerHigh
                }
                onClicked: filterSheet.open()

                // 文字用 Label 铺满再对齐居中：交给 Row + anchors.centerIn
                // 会被 Control 的 contentItem 定位规则挤到顶部
                contentItem: Label {
                    anchors.fill: parent
                    text: "筛选"
                    font.pixelSize: Theme.fontSizeLabelSmall
                    font.weight: page.hasFilter ? Font.Medium : Font.Normal
                    color: page.hasFilter ? Theme.primary : Theme.onSurfaceVariant
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                // 有筛选生效时右上角挂一个小圆点当徽标
                Rectangle {
                    visible: page.hasFilter
                    width: 6
                    height: 6
                    radius: 3
                    color: Theme.primary
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.rightMargin: 12
                    anchors.topMargin: 9
                }
            }
        }

        // ---------------- 视图切换 ----------------
        // 用 Flickable + Row 而不是横向 ListView：高度由我们自己给，
        // ColumnLayout 不会把它压扁（ListView 被挤压时会把下面一行顶上来）。
        Flickable {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.chipHeight
            Layout.minimumHeight: Theme.chipHeight
            Layout.leftMargin: Theme.pagePadding
            Layout.rightMargin: Theme.pagePadding
            Layout.bottomMargin: Theme.spaceS
            contentWidth: shelfViews.implicitWidth
            contentHeight: Theme.chipHeight
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds

            Row {
                id: shelfViews
                spacing: Theme.spaceS

                AppChip {
                    text: page.hasFilter ? "全部" : "全部 " + Novel.totalCount
                    selected: Novel.listView === "all"
                    onClicked: Novel.listView = "all"
                }
                AppChip {
                    text: "收藏 " + Novel.favoriteCount
                    selected: Novel.listView === "favorites"
                    onClicked: Novel.listView = "favorites"
                }
                AppChip {
                    text: "已读完 " + Novel.finishedCount
                    selected: Novel.listView === "finished"
                    onClicked: Novel.listView = "finished"
                }
            }
        }

        // 当前生效的目录 / 系列 / 作者筛选，可一键清除
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Theme.pagePadding
            Layout.rightMargin: Theme.pagePadding
            Layout.bottomMargin: Theme.spaceS
            spacing: Theme.spaceS
            visible: page.hasFilter

            AppChip {
                visible: Novel.folderFilter !== ""
                text: "目录：" + Novel.folderFilter + "  ×"
                selected: true
                onClicked: Novel.folderFilter = ""
            }
            AppChip {
                visible: Novel.seriesFilter !== ""
                text: "系列：" + Novel.seriesFilter + "  ×"
                selected: true
                onClicked: Novel.seriesFilter = ""
            }
            AppChip {
                visible: Novel.authorFilter !== ""
                text: "作者：" + Novel.authorFilter + "  ×"
                selected: true
                onClicked: Novel.authorFilter = ""
            }
            Item { Layout.fillWidth: true }
        }

        // ---------------- 书架 ----------------
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            GridView {
                id: grid
                anchors.fill: parent
                anchors.leftMargin: Theme.pagePadding
                anchors.rightMargin: Theme.pagePadding
                // 给系统手势条留出空间，最后一行不被遮住
                anchors.bottomMargin: Theme.spaceL
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: Novel.booksModel

                cellWidth: width / Math.max(1, page.columns)
                cellHeight: cellWidth * Theme.coverRatio + 58
                reuseItems: true

                // 返回书架时恢复滚动位置：模型重填后按记录的 contentY 复位
                property bool restoring: false
                onContentYChanged: {
                    if (!restoring && contentY > 0) {
                        page.savedY = contentY
                    }
                }
                onCountChanged: {
                    if (page.savedY > 0 && !restoring) {
                        restoring = true
                        contentY = Math.min(page.savedY, Math.max(0, contentHeight - height))
                        restoring = false
                    }
                }

                delegate: Item {
                    id: cell
                    width: GridView.view.cellWidth
                    height: GridView.view.cellHeight

                    Rectangle {
                        id: coverBox
                        x: Theme.gridGap / 2
                        y: Theme.gridGap / 2
                        width: parent.width - Theme.gridGap
                        height: width * Theme.coverRatio
                        color: Theme.surfaceContainer
                        radius: Theme.radiusXs
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: model.cover ? Novel.coverUrl(model.id) : ""
                            // 小说封面比例不统一，按完整画面适配，不裁掉书名
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: true
                        }

                        Label {
                            visible: !model.cover
                            anchors.centerIn: parent
                            text: (model.title && model.title.length > 0) ? model.title.substring(0, 1) : "书"
                            font.pixelSize: Theme.fontSizeHeadline
                            font.weight: Font.Medium
                            color: Theme.onSurfaceVariant
                            opacity: 0.45
                        }

                        // 收藏角标
                        Rectangle {
                            visible: model.favorite
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.margins: Theme.spaceXs
                            width: starLabel.implicitWidth + Theme.spaceS
                            height: starLabel.implicitHeight + 2
                            radius: Theme.radiusXs
                            color: Theme.scrim

                            Label {
                                id: starLabel
                                anchors.centerIn: parent
                                text: "★"
                                font.pixelSize: Theme.fontSizeCaption
                                color: Theme.favorite
                            }
                        }

                        // 已读完角标 / 进度角标
                        Rectangle {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: Theme.spaceXs
                            visible: model.finished || model.percent >= 0.005
                            height: percentLabel.implicitHeight + Theme.spaceXs
                            width: percentLabel.implicitWidth + Theme.spaceS
                            radius: Theme.radiusXs
                            color: Theme.scrim

                            Label {
                                id: percentLabel
                                anchors.centerIn: parent
                                text: model.finished ? "读完" : Math.round(model.percent * 100) + "%"
                                font.pixelSize: Theme.fontSizeCaption
                                color: "white"
                            }
                        }
                    }

                    Item {
                        id: titleBox
                        anchors.top: coverBox.bottom
                        anchors.topMargin: Theme.spaceS
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: Theme.gridGap / 2
                        anchors.rightMargin: Theme.gridGap / 2
                        // 固定两行高度，不同长度的书名下作者行仍然对齐
                        // lineHeight 用固定值：Proportional 会乘上字体自然行高，
                        // 实际行高比 fontSize*factor 更大，算不准卡片高度
                        readonly property int titleLine: Math.round(Theme.fontSizeLabelSmall * 1.35)
                        height: titleLine * 2 + 4

                        Label {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignTop
                            text: model.title
                            font.pixelSize: Theme.fontSizeLabelSmall
                            font.weight: Font.Medium
                            lineHeightMode: Text.FixedHeight
                            lineHeight: titleBox.titleLine
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            color: Theme.onSurface
                        }
                    }

                    Label {
                        anchors.top: titleBox.bottom
                        anchors.topMargin: 2
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: Theme.gridGap / 2
                        anchors.rightMargin: Theme.gridGap / 2
                        // 作者优先；作者缺失时只在系列名不出现在书名里才显示，避免与书名重复
                        text: {
                            if (model.author !== "") return model.author
                            if (model.series !== "" && model.title.indexOf(model.series) < 0) return model.series
                            return ""
                        }
                        visible: text !== ""
                        font.pixelSize: Theme.fontSizeCaption
                        color: Theme.onSurfaceVariant
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    TapHandler {
                        onTapped: {
                            Qt.inputMethod.hide()
                            Novel.selectBook(model.id)
                        }
                        onLongPressed: {
                            page.menuBookId = model.id
                            page.menuFavorite = model.favorite
                            page.menuFinished = model.finished
                            bookMenu.open()
                        }
                    }
                }
            }

            // 加载中
            ColumnLayout {
                anchors.centerIn: parent
                spacing: Theme.spaceM
                visible: Novel.state === Novel.Loading && grid.count === 0

                BusyIndicator {
                    running: parent.visible
                    Layout.alignment: Qt.AlignHCenter
                }
                Label {
                    text: "正在读取书架…"
                    font.pixelSize: Theme.fontSizeBody
                    color: Theme.onSurfaceVariant
                }
            }

            // 错误
            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(page.width - Theme.pagePadding * 4, 420)
                spacing: Theme.spaceM
                visible: Novel.state === Novel.Error

                Label {
                    Layout.fillWidth: true
                    text: "连不上小说服务"
                    font.pixelSize: Theme.fontSizeTitle
                    font.weight: Font.Medium
                    color: Theme.onSurface
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: Novel.errorMessage
                    font.pixelSize: Theme.fontSizeLabelSmall
                    lineHeight: Theme.lineHeightBody
                    color: Theme.onSurfaceVariant
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                }
                Label {
                    Layout.fillWidth: true
                    text: "当前地址：" + Novel.baseUrl
                    font.pixelSize: Theme.fontSizeCaption
                    color: Theme.onSurfaceVariant
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                }
                AppButton {
                    Layout.alignment: Qt.AlignHCenter
                    text: "重试"
                    onClicked: Novel.refresh()
                }
                AppButton {
                    Layout.alignment: Qt.AlignHCenter
                    variant: "text"
                    text: "修改服务地址"
                    onClicked: serverDialog.open()
                }
            }

            // 空
            Label {
                anchors.centerIn: parent
                visible: Novel.state !== Novel.Loading && Novel.state !== Novel.Error && grid.count === 0
                text: Novel.filter !== "" ? "没有匹配的书"
                      : (page.inFavorites ? "还没有收藏的书"
                      : (page.inFinished ? "还没有读完的书" : "书架是空的"))
                font.pixelSize: Theme.fontSizeBody
                color: Theme.onSurfaceVariant
            }
        }
    }

    // ---------------- 长按卡片的快捷操作 ----------------
    AppMenu {
        id: bookMenu
        parent: page

        x: Math.round((page.width - width) / 2)
        y: Math.round((page.height - height) / 2)

        entries: [
            { text: page.menuFavorite ? "取消收藏" : "加入收藏", value: "favorite" },
            { text: page.menuFinished ? "移出已读完" : "标记读完", value: "finished" },
            { separator: true },
            { text: "查看详情", value: "detail" }
        ]

        onActivated: function(value) {
            if (value === "favorite") {
                Novel.toggleFavorite(page.menuBookId)
            } else if (value === "finished") {
                Novel.markFinished(page.menuBookId, !page.menuFinished)
            } else if (value === "detail") {
                Novel.selectBook(page.menuBookId)
            }
        }
    }

    // ---------------- 筛选底部弹层：目录 / 作者 / 系列 ----------------
    // 目录是“浏览/选择”操作，放在左抽屉既挤占阅读宽度，也不符合单手可达；
    // 改成从底部弹出的半屏面板：拇指可达、点一下就收起、不打断书架位置。
    Popup {
        id: filterSheet
        parent: page
        width: page.width
        height: Math.min(page.height * 0.72, 620)
        x: 0
        y: page.height - height
        modal: true
        dim: true
        focus: true
        closePolicy: Popup.CloseOnPressOutside | Popup.CloseOnEscape

        background: Rectangle {
            color: Theme.surfaceContainerLow
            topLeftRadius: Theme.radiusL
            topRightRadius: Theme.radiusL
        }

        property int tab: 0   // 0 目录 / 1 作者 / 2 系列

        contentItem: ColumnLayout {
            spacing: 0

            // 拖动条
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
                    text: "筛选"
                    font.pixelSize: Theme.fontSizeTitle
                    font.weight: Font.Medium
                    color: Theme.onSurface
                }
                AppChip {
                    visible: page.hasFilter
                    text: "清除全部"
                    onClicked: {
                        Novel.folderFilter = ""
                        Novel.seriesFilter = ""
                        Novel.authorFilter = ""
                        Novel.filter = ""
                        page.savedY = 0
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.pagePadding
                Layout.rightMargin: Theme.pagePadding
                Layout.topMargin: Theme.spaceS
                spacing: Theme.spaceS

                AppChip {
                    text: "目录"
                    selected: filterSheet.tab === 0
                    onClicked: filterSheet.tab = 0
                }
                AppChip {
                    text: "作者"
                    selected: filterSheet.tab === 1
                    onClicked: filterSheet.tab = 1
                }
                AppChip {
                    text: "系列"
                    selected: filterSheet.tab === 2
                    onClicked: filterSheet.tab = 2
                }
                AppChip {
                    text: "排序"
                    selected: filterSheet.tab === 3
                    onClicked: filterSheet.tab = 3
                }
                Item { Layout.fillWidth: true }
            }

            StackLayout {
                currentIndex: filterSheet.tab
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: Theme.spaceS
                Layout.bottomMargin: Theme.spaceS

                // 目录树
                ListView {
                    clip: true
                    model: Novel.foldersModel
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: ItemDelegate {
                        width: ListView.view.width
                        height: Theme.listItemCompact
                        leftPadding: Theme.pagePadding + model.depth * Theme.spaceL
                        rightPadding: Theme.pagePadding
                        highlighted: Novel.folderFilter === model.id
                        background: Rectangle {
                            color: parent.highlighted ? Theme.secondaryContainer : "transparent"
                        }
                        onClicked: {
                            Novel.folderFilter = model.id
                            filterSheet.close()
                        }

                        contentItem: RowLayout {
                            spacing: Theme.spaceS
                            Label {
                                Layout.fillWidth: true
                                text: model.title
                                font.pixelSize: Theme.fontSizeBody
                                font.weight: Novel.folderFilter === model.id ? Font.Medium : Font.Normal
                                color: Novel.folderFilter === model.id ? Theme.primary : Theme.onSurface
                                elide: Text.ElideRight
                            }
                            Label {
                                text: String(model.count)
                                font.pixelSize: Theme.fontSizeCaption
                                color: Theme.onSurfaceVariant
                            }
                        }
                    }
                }

                // 作者
                ListView {
                    clip: true
                    model: Novel.authorsModel
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: ItemDelegate {
                        width: ListView.view.width
                        height: Theme.listItemCompact
                        leftPadding: Theme.pagePadding
                        rightPadding: Theme.pagePadding
                        highlighted: Novel.authorFilter === model.title
                        background: Rectangle {
                            color: parent.highlighted ? Theme.secondaryContainer : "transparent"
                        }
                        onClicked: {
                            Novel.authorFilter = model.title
                            filterSheet.close()
                        }

                        contentItem: RowLayout {
                            spacing: Theme.spaceS
                            Label {
                                Layout.fillWidth: true
                                text: model.title
                                font.pixelSize: Theme.fontSizeBody
                                color: Novel.authorFilter === model.title ? Theme.primary : Theme.onSurface
                                elide: Text.ElideRight
                            }
                            Label {
                                text: String(model.count)
                                font.pixelSize: Theme.fontSizeCaption
                                color: Theme.onSurfaceVariant
                            }
                        }
                    }
                }

                // 系列
                ListView {
                    clip: true
                    model: Novel.seriesModel
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: ItemDelegate {
                        width: ListView.view.width
                        height: Theme.listItemCompact
                        leftPadding: Theme.pagePadding
                        rightPadding: Theme.pagePadding
                        highlighted: Novel.seriesFilter === model.title
                        background: Rectangle {
                            color: parent.highlighted ? Theme.secondaryContainer : "transparent"
                        }
                        onClicked: {
                            Novel.seriesFilter = model.title
                            filterSheet.close()
                        }

                        contentItem: RowLayout {
                            spacing: Theme.spaceS
                            Label {
                                Layout.fillWidth: true
                                text: model.title
                                font.pixelSize: Theme.fontSizeBody
                                color: Novel.seriesFilter === model.title ? Theme.primary : Theme.onSurface
                                elide: Text.ElideRight
                            }
                            Label {
                                text: String(model.count)
                                font.pixelSize: Theme.fontSizeCaption
                                color: Theme.onSurfaceVariant
                            }
                        }
                    }
                }
                // 排序
                ListView {
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: [
                        { key: "added", label: "最近添加" },
                        { key: "title", label: "名称 A-Z" },
                        { key: "author", label: "作者 A-Z" },
                        { key: "folder", label: "目录顺序" },
                        { key: "chapters", label: "章节数多到少" },
                        { key: "size", label: "体积大到小" },
                        { key: "random", label: "随机洗牌" }
                    ]

                    delegate: ItemDelegate {
                        required property var modelData
                        width: ListView.view.width
                        height: Theme.listItemCompact
                        leftPadding: Theme.pagePadding
                        rightPadding: Theme.pagePadding
                        highlighted: Novel.sort === modelData.key
                        background: Rectangle {
                            color: parent.highlighted ? Theme.secondaryContainer : "transparent"
                        }
                        onClicked: {
                            Novel.sort = modelData.key
                            Novel.refresh()
                            filterSheet.close()
                        }

                        contentItem: RowLayout {
                            spacing: Theme.spaceS
                            Label {
                                Layout.fillWidth: true
                                text: modelData.label
                                font.pixelSize: Theme.fontSizeBody
                                color: Novel.sort === modelData.key ? Theme.primary : Theme.onSurface
                            }
                            Label {
                                visible: Novel.sort === modelData.key
                                text: "✓"
                                font.pixelSize: Theme.fontSizeBody
                                color: Theme.primary
                            }
                        }
                    }
                }

            }
        }
    }

    // ---------------- 设置底部弹层：列数 / 同步 / 服务地址 ----------------
    Popup {
        id: settingsSheet
        parent: page
        width: page.width
        // 内容多少决定高度，最多占屏幕七成
        height: Math.min(contentItem.implicitHeight, page.height * 0.7)
        x: 0
        y: page.height - height
        modal: true
        dim: true
        focus: true
        closePolicy: Popup.CloseOnPressOutside | Popup.CloseOnEscape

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

            Label {
                Layout.leftMargin: Theme.pagePadding
                Layout.topMargin: Theme.spaceM
                text: "显示与连接"
                font.pixelSize: Theme.fontSizeTitle
                font.weight: Font.Medium
                color: Theme.onSurface
            }

            Label {
                Layout.leftMargin: Theme.pagePadding
                Layout.topMargin: Theme.spaceM
                text: "每行本数"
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
                    model: [2, 3, 4]
                    AppChip {
                        text: String(modelData)
                        selected: page.columns === modelData
                        onClicked: prefs.columns = modelData
                    }
                }
                Item { Layout.fillWidth: true }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                Layout.topMargin: Theme.spaceL
                Layout.leftMargin: Theme.pagePadding
                Layout.rightMargin: Theme.pagePadding
                color: Theme.outlineVariant
            }

            ItemDelegate {
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.listItemHeight
                leftPadding: Theme.pagePadding
                rightPadding: Theme.pagePadding
                onClicked: Sync.pullNow()

                contentItem: RowLayout {
                    spacing: Theme.spaceS
                    Label {
                        Layout.fillWidth: true
                        text: "同步：" + Sync.statusText
                        font.pixelSize: Theme.fontSizeLabelSmall
                        color: Theme.onSurfaceVariant
                        elide: Text.ElideRight
                    }
                    Label {
                        text: "立即同步"
                        font.pixelSize: Theme.fontSizeLabelSmall
                        color: Theme.primary
                    }
                }
            }

            ItemDelegate {
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.listItemHeight
                leftPadding: Theme.pagePadding
                rightPadding: Theme.pagePadding
                onClicked: {
                    settingsSheet.close()
                    serverDialog.open()
                }

                contentItem: RowLayout {
                    Label {
                        Layout.fillWidth: true
                        text: "服务地址"
                        font.pixelSize: Theme.fontSizeBody
                        color: Theme.onSurface
                    }
                    Label {
                        text: Novel.baseUrl
                        font.pixelSize: Theme.fontSizeCaption
                        color: Theme.onSurfaceVariant
                        elide: Text.ElideMiddle
                        Layout.maximumWidth: 180
                    }
                }
            }

            Item {
                Layout.preferredHeight: Theme.spaceS
            }
        }
    }

    // ---------------- 服务地址 ----------------
    Dialog {
        id: serverDialog
        title: "小说服务地址"
        modal: true
        width: Math.min(page.width - Theme.pagePadding * 2, 420)
        x: Math.round((page.width - width) / 2)
        y: Math.round((page.height - height) / 2)
        standardButtons: Dialog.NoButton

        contentItem: ColumnLayout {
            // 固定内容宽度：否则 ColumnLayout 用子项 implicitWidth，长文案会把内容撑出对话框
            width: serverDialog.availableWidth
            spacing: Theme.spaceM

            Label {
                Layout.fillWidth: true
                text: "电脑上运行 server/start.bat 后，填这台电脑的局域网地址，例如 http://192.168.1.10:8894"
                font.pixelSize: Theme.fontSizeLabelSmall
                lineHeight: Theme.lineHeightBody
                color: Theme.onSurfaceVariant
                wrapMode: Text.Wrap
            }
            AppTextField {
                id: serverField
                Layout.fillWidth: true
                placeholderText: "服务地址"
                inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhUrlCharactersOnly
            }
        }

        footer: RowLayout {
            spacing: Theme.spaceS
            Item { Layout.fillWidth: true }
            AppButton {
                variant: "text"
                text: "取消"
                onClicked: serverDialog.reject()
            }
            AppButton {
                text: "确定"
                onClicked: serverDialog.accept()
            }
        }

        onOpened: serverField.text = Novel.baseUrl
        onAccepted: {
            Novel.baseUrl = serverField.text
            Novel.refresh()
            Novel.refreshSeries()
            Novel.refreshFolders()
            Novel.refreshAuthors()
        }
    }

    Component.onCompleted: {
        if (Novel.state === Novel.Idle && Novel.bookCount === 0) {
            Novel.refresh()
            Novel.refreshSeries()
            Novel.refreshFolders()
            Novel.refreshAuthors()
        }
    }
}
