import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader

Control {
    id: page
    padding: 0

    function applyFilter() {
        Novel.filter = searchField.text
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

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.spaceXs
                anchors.rightMargin: Theme.spaceS
                spacing: Theme.spaceXs

                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    onClicked: Novel.closeShelf()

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
                        text: "小说"
                        font.pixelSize: Theme.fontSizeTitleLarge
                        font.weight: Font.Medium
                        color: Theme.onSurface
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.fillWidth: true
                        text: {
                            const total = Novel.bookCount
                            const series = Novel.seriesFilter
                            return series === "" ? `${total} 本 · 全部` : `${total} 本 · ${series}`
                        }
                        font.pixelSize: Theme.fontSizeLabelSmall
                        color: Theme.onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }

                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    text: "刷新"
                    font.pixelSize: Theme.fontSizeLabelSmall
                    enabled: Novel.state !== Novel.Loading
                    onClicked: {
                        Novel.refresh()
                        Novel.refreshSeries()
                    }
                }

                ToolButton {
                    implicitWidth: Theme.iconButtonSize
                    implicitHeight: Theme.iconButtonSize
                    padding: 0
                    text: "服务"
                    font.pixelSize: Theme.fontSizeLabelSmall
                    onClicked: serverDialog.open()
                }
            }
        }

        // ---------------- 搜索 ----------------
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
                placeholderText: "搜索书名或作者"
                onTextChanged: filterDebounce.restart()

                Timer {
                    id: filterDebounce
                    interval: 250
                    onTriggered: page.applyFilter()
                }
            }

            ToolButton {
                visible: searchField.text !== ""
                anchors.right: searchField.right
                anchors.rightMargin: Theme.spaceXs
                anchors.verticalCenter: searchField.verticalCenter
                implicitWidth: 40
                implicitHeight: 40
                text: "✕"
                font.pixelSize: Theme.fontSizeTitle
                onClicked: {
                    searchField.text = ""
                    Novel.filter = ""
                }
            }
        }

        // ---------------- 系列筛选 ----------------
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Theme.pagePadding
            Layout.rightMargin: Theme.pagePadding
            Layout.bottomMargin: Theme.spaceS
            spacing: Theme.spaceS

            AppChip {
                text: "全部"
                selected: Novel.seriesFilter === ""
                onClicked: Novel.seriesFilter = ""
            }

            ListView {
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.chipHeight
                orientation: ListView.Horizontal
                clip: true
                spacing: Theme.spaceS
                model: Novel.seriesModel

                delegate: AppChip {
                    text: model.title
                    selected: Novel.seriesFilter === model.title
                    onClicked: Novel.seriesFilter = (Novel.seriesFilter === model.title) ? "" : model.title
                }
            }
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
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: Novel.booksModel

                readonly property int columns: Math.max(2, Math.min(4, Math.floor(width / 140)))
                cellWidth: width / columns
                cellHeight: cellWidth * Theme.coverRatio + 72
                reuseItems: true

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
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: model.cover ? Novel.coverUrl(model.id) : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                        }

                        Label {
                            visible: !model.cover
                            anchors.centerIn: parent
                            text: (model.title && model.title.length > 0) ? model.title.substring(0, 1) : "书"
                            font.pixelSize: Theme.fontSizeDisplay
                            color: Theme.onSurfaceVariant
                        }

                        Rectangle {
                            visible: model.percent > 0
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: Theme.spaceXs
                            height: percentLabel.implicitHeight + Theme.spaceXs
                            width: percentLabel.implicitWidth + Theme.spaceS
                            radius: Theme.radiusXs
                            color: Theme.scrim

                            Label {
                                id: percentLabel
                                anchors.centerIn: parent
                                text: Math.round(model.percent * 100) + "%"
                                font.pixelSize: Theme.fontSizeCaption
                                color: "white"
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
                        text: model.title
                        font.pixelSize: Theme.fontSizeLabelSmall
                        font.weight: Font.Medium
                        lineHeight: Theme.lineHeightLabel
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        color: Theme.onSurface
                    }

                    Label {
                        anchors.top: titleLabel.bottom
                        anchors.topMargin: 2
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: Theme.gridGap / 2
                        anchors.rightMargin: Theme.gridGap / 2
                        text: model.author !== ""
                              ? model.author
                              : (model.series !== "" ? model.series : model.format.toUpperCase())
                        font.pixelSize: Theme.fontSizeCaption
                        color: Theme.onSurfaceVariant
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    TapHandler {
                        onTapped: {
                            Qt.inputMethod.hide()
                            Novel.openBook(model.id)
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
                text: Novel.filter !== "" ? "没有匹配的书" : "书架是空的"
                font.pixelSize: Theme.fontSizeBody
                color: Theme.onSurfaceVariant
            }
        }
    }

    Dialog {
        id: serverDialog
        title: "小说服务地址"
        modal: true
        width: Math.min(page.width - Theme.pagePadding * 2, 420)
        x: Math.round((page.width - width) / 2)
        y: Math.round((page.height - height) / 2)
        standardButtons: Dialog.Ok | Dialog.Cancel

        ColumnLayout {
            spacing: Theme.spaceM

            Label {
                Layout.fillWidth: true
                text: "电脑上运行 novel-server 后，填这台电脑的局域网地址，例如 http://192.168.1.10:8894"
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

        onOpened: serverField.text = Novel.baseUrl
        onAccepted: {
            Novel.baseUrl = serverField.text
            Novel.refresh()
            Novel.refreshSeries()
        }
    }

    Component.onCompleted: {
    }
}
