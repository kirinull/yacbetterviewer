import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader

ApplicationWindow {
    id: window
    width: 480
    height: 640
    visible: true
    title: qsTr("yacbetterviewer")
    color: Theme.surface

    // Material 3 主题：颜色角色全部来自 Theme
    Material.theme: Theme.isDark ? Material.Dark : Material.Light
    Material.primary: Theme.primary
    Material.accent: Theme.primary
    Material.background: Theme.surface
    Material.foreground: Theme.onSurface

    SystemPalette {
        id: sysPalette
        colorGroup: SystemPalette.Active
    }

    Component.onCompleted: {
        Theme.isDark = sysPalette.window.hslLightness < 0.5
    }

    // 关键：列表页必须常驻。
    // 之前用 Loader 切页，从详情返回时 ComicSelectionPage 被销毁重建，
    // 滚动位置无论怎么记都难还原 —— 像素和索引在数据重新加载后都会错位。
    // 改成 StackLayout 后各页常驻，滚动位置天然保留。
    //
    // 详情页仍用 Loader 按需加载：它依赖 selectedComicId，
    // 常驻会在没有选中时也初始化，索引无效会出问题。
    StackLayout {
        anchors.fill: parent
        currentIndex: {
            if (Novel.view === "bookmarks") return 7
            if (Novel.view === "detail") return 6
            if (Novel.view === "reader") return 5
            if (Novel.view === "shelf") return 4
            if (AppController.connectionState !== AppController.Connected) return 0
            if (AppController.selectedLibraryId === -1) return 1
            if (AppController.selectedComicId === "") return 2
            return 3
        }

        ConnectServerPage {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
        LibrarySelectionPage {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
        ComicSelectionPage {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

        Item {
            Loader {
                anchors.fill: parent
                active: AppController.selectedComicId !== ""
                source: "ComicOverviewPage.qml"
            }
        }

        NovelShelfPage {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

        NovelReaderPage {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

        NovelOverviewPage {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

        NovelBookmarksPage {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }

    // 全局 Snackbar：收藏 / 已读完 / 书签等操作的即时反馈
    // 文案由 NovelController 在动作完成后给出，这里只管展示与自动消失
    Rectangle {
        id: snackbar
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.spaceXl
        width: Math.min(parent.width - Theme.pagePadding * 2, 420)
        height: Math.max(Theme.touchTarget, snackLabel.implicitHeight + Theme.spaceM * 2)
        radius: Theme.radiusS
        color: Theme.inverseSurface
        visible: opacity > 0
        opacity: Novel.toast !== "" ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: Theme.durationMedium } }

        Label {
            id: snackLabel
            anchors.centerIn: parent
            width: parent.width - Theme.spaceL * 2
            text: Novel.toast
            color: Theme.inverseOnSurface
            font.pixelSize: Theme.fontSizeLabel
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignLeft
        }
    }

    // Android 的返回键与全面屏返回手势都走 closing。
    // 这里按层级逐级返回，最外层才真正退出。
    onClosing: function(close) {
        if (Qt.platform.os !== "android") return

        close.accepted = false

        if (Novel.view === "bookmarks") {
            Novel.closeBookmarks()
        } else if (Novel.view === "detail") {
            Novel.closeDetail()
        } else if (Novel.view === "reader") {
            Novel.closeBook()
        } else if (Novel.view === "shelf") {
            Novel.closeShelf()
        } else if (AppController.selectedComicOpened) {
            AppController.closeComic()
        } else if (AppController.selectedComicId !== "") {
            AppController.selectedComicId = ""
        } else if (AppController.authorFilter !== "") {
            AppController.clearAuthorFilter()
        } else if (AppController.selectedLibraryId !== -1) {
            AppController.selectedLibraryId = -1
        } else {
            Qt.exit(0)
        }
    }
}
