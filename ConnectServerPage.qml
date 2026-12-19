import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import net.blumia.pineapple.comic.reader

Control {
    id: page
    padding: 0

    contentItem: Item {
        id: viewport

        ColumnLayout {
            id: content
            width: Math.min(page.width - Theme.pagePadding * 2, Theme.maxContentWidth)
            x: Math.max(Theme.pagePadding, (page.width - width) / 2)
            y: Math.max(Theme.pagePadding, Math.min(page.height * 0.15, (page.height - height) / 2))
            spacing: Theme.spaceL

            Label {
                Layout.fillWidth: true
                text: "yacbetterviewer"
                font.pixelSize: Theme.fontSizeHeadline
                font.weight: Font.Medium
                color: Theme.onSurface
            }

            Label {
                Layout.fillWidth: true
                text: "连接 YACReader Library Server"
                font.pixelSize: Theme.fontSizeBody
                lineHeight: Theme.lineHeightBody
                color: Theme.onSurfaceVariant
                wrapMode: Text.Wrap
            }

            AppCard {
                Layout.fillWidth: true
                Layout.topMargin: Theme.spaceS
                implicitHeight: form.implicitHeight + Theme.spaceXl * 2

                ColumnLayout {
                    id: form
                    anchors.fill: parent
                    anchors.margins: Theme.spaceXl
                    spacing: Theme.spaceM

                    AppTextField {
                        id: baseUrlEdit
                        Layout.fillWidth: true
                        placeholderText: "服务器地址"
                        inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhUrlCharactersOnly
                        enabled: AppController.connectionState === AppController.NotConnected
                    }

                    Label {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: AppController.lastErrorMessage
                        font.pixelSize: Theme.fontSizeLabelSmall
                        lineHeight: Theme.lineHeightBody
                        color: Theme.error
                        wrapMode: Text.Wrap
                    }

                    AppButton {
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.spaceXs
                        text: AppController.connectionState === AppController.NotConnected
                              ? "连接" : "正在连接…"
                        enabled: baseUrlEdit.enabled
                        onClicked: {
                            settings.setValue("server_url", baseUrlEdit.text)
                            AppController.connectServer(baseUrlEdit.text)
                        }
                    }
                }
            }

            // 小说书架：不依赖漫画服务器，独立入口
            AppButton {
                Layout.fillWidth: true
                variant: "text"
                text: "打开小说书架"
                onClicked: Novel.openShelf()
            }

            // 首次使用引导：地址为空时显示
            ColumnLayout {
                Layout.fillWidth: true
                visible: baseUrlEdit.text === ""
                spacing: Theme.spaceXs

                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeLabelSmall
                    lineHeight: Theme.lineHeightBody
                    color: Theme.onSurfaceVariant
                    text: "这是一个阅读客户端，本身不含漫画。需要先在电脑上运行 "
                        + "YACReader Library Server，这里填入它的地址才能连上。"
                }

                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeCaption
                    lineHeight: Theme.lineHeightBody
                    color: Theme.onSurfaceVariant
                    opacity: 0.8
                    text: "地址形如 http://192.168.1.10:8080，用电脑的局域网 IP。"
                        + "手机需要和电脑在同一个 Wi-Fi 下。"
                }
            }
        }
    }

    Settings {
        id: settings
        Component.onCompleted: function() {
            let srvUrl = settings.value("server_url", "")
            if (srvUrl !== "") {
                baseUrlEdit.text = srvUrl
            }
        }
    }
}
