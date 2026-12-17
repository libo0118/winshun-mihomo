import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: settingsRoot

    property string tunStackVal: "mixed"

    function syncFromController() {
        const cfg = controller.adaptiveSettings || ({})
        mixedPortField.text = String(cfg.mixedPort !== undefined ? cfg.mixedPort : 7890)
        apiPortField.text = String(cfg.apiPort !== undefined ? cfg.apiPort : 19090)
        tunStackVal = String(cfg.tunStack || "mixed")
        customYamlArea.text = String(cfg.customOverrideYaml || "")
    }

    function saveSettings() {
        const base = controller.adaptiveSettings || ({})
        const out = {}
        const keys = Object.keys(base)
        for (let i = 0; i < keys.length; ++i) {
            out[keys[i]] = base[keys[i]]
        }
        const mp = parseInt(mixedPortField.text.trim(), 10)
        const ap = parseInt(apiPortField.text.trim(), 10)
        out.mixedPort = isNaN(mp) ? 7890 : mp
        out.apiPort = isNaN(ap) ? 19090 : ap
        out.tunStack = tunStackVal
        out.customOverrideYaml = customYamlArea.text
        controller.saveAdaptiveSettings(out)
    }

    Component.onCompleted: syncFromController()

    Connections {
        target: controller
        function onAdaptiveChanged() {
            if (!mixedPortField.activeFocus && !apiPortField.activeFocus && !customYamlArea.fieldActiveFocus) {
                settingsRoot.syncFromController()
            }
        }
    }

    ScrollView {
        id: setScroll
        anchors.fill: parent
        contentWidth: availableWidth
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

        Item {
            width: setScroll.availableWidth
            implicitHeight: setCol.implicitHeight + 32

            ColumnLayout {
                id: setCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                spacing: 12

                // Top Row: 2 Equal Bento Cards
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    // Left Card: Core Ports, TUN Stack & Startup
                    UiControls.MhCard {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        implicitHeight: coreFormCol.implicitHeight + 28

                        ColumnLayout {
                            id: coreFormCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 14
                            spacing: 12

                            Text {
                                text: "核心端口与 TUN 协议栈"
                                color: theme.text
                                font.pixelSize: theme.fontSizeSection
                                font.weight: Font.Bold
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Text { text: "混合代理端口 (mixed-port)"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                    UiControls.MhTextField {
                                        id: mixedPortField
                                        Layout.fillWidth: true
                                        monoFont: true
                                        placeholderText: "7890"
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Text { text: "本机控制 API 端口"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                    UiControls.MhTextField {
                                        id: apiPortField
                                        Layout.fillWidth: true
                                        monoFont: true
                                        placeholderText: "19090"
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 5

                                Text {
                                    text: "TUN 协议栈（推荐 mixed 兼顾性能与兼容性）"
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeCaption
                                }

                                UiControls.MhSegmentedBar {
                                    Layout.fillWidth: true
                                    compact: true
                                    currentValue: settingsRoot.tunStackVal
                                    options: [
                                        { value: "mixed", label: "mixed（推荐）" },
                                        { value: "gvisor", label: "gvisor" },
                                        { value: "system", label: "system" }
                                    ]
                                    onActivated: (val) => { settingsRoot.tunStackVal = val }
                                }
                            }

                            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.softBorder }

                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text { text: "启动时自动运行自适应引擎"; color: theme.text; font.pixelSize: theme.fontSizeSmall; font.weight: Font.Medium }
                                    Text { text: "随 WinShun 拉起插件后立即执行 L1/L2/L3 网络探测"; color: theme.faint; font.pixelSize: theme.fontSizeCaption }
                                }
                                UiControls.MhSwitch {
                                    id: autoStartSw
                                    enabled: !controller.busy
                                    onToggled: controller.setAutoStartAdaptive(checked)
                                    Binding {
                                        target: autoStartSw
                                        property: "checked"
                                        value: controller.autoStartAdaptive
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text { text: "允许局域网共享代理 (allow-lan)"; color: theme.text; font.pixelSize: theme.fontSizeSmall; font.weight: Font.Medium }
                                    Text { text: "允许同网段设备通过本机混合端口接入"; color: theme.faint; font.pixelSize: theme.fontSizeCaption }
                                }
                                UiControls.MhSwitch {
                                    id: setAllowLanSw
                                    enabled: !controller.busy
                                    onToggled: controller.toggleAllowLan(checked)
                                    Binding {
                                        target: setAllowLanSw
                                        property: "checked"
                                        value: controller.allowLan
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Item { Layout.fillWidth: true }
                                UiControls.MhButton {
                                    primaryStyle: true
                                    text: "保存核心设置"
                                    enabled: !controller.busy
                                    onClicked: settingsRoot.saveSettings()
                                }
                            }
                        }
                    }

                    // Right Card: Core Version, Privileges & Data Directory
                    UiControls.MhCard {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        implicitHeight: infoCol.implicitHeight + 28

                        ColumnLayout {
                            id: infoCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 14
                            spacing: 10

                            Text {
                                text: "核心信息、权限与工具"
                                color: theme.text
                                font.pixelSize: theme.fontSizeSection
                                font.weight: Font.Bold
                            }

                            // Info Rows
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 38
                                radius: theme.rounded ? 10 : 0
                                color: theme.cardSurface
                                border.width: 1
                                border.color: theme.softBorder

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    Text { text: "插件版本"; color: theme.subtext; font.pixelSize: theme.fontSizeSmall }
                                    Item { Layout.fillWidth: true }
                                    Text { text: "WinShun Mihomo v" + controller.appVersion; color: theme.text; font.pixelSize: theme.fontSizeSmall; font.weight: Font.DemiBold }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 38
                                radius: theme.rounded ? 10 : 0
                                color: theme.cardSurface
                                border.width: 1
                                border.color: theme.softBorder

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8
                                    Text { text: "Mihomo 内核"; color: theme.subtext; font.pixelSize: theme.fontSizeSmall }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: controller.coreVersionText || "Mihomo Meta"
                                        color: theme.text
                                        font.pixelSize: theme.fontSizeCaption
                                        font.family: "Consolas"
                                        elide: Text.ElideRight
                                    }
                                    UiControls.MhBadge {
                                        labelText: controller.coreBinaryAvailable ? "就绪" : "缺失"
                                        badgeHeight: 20
                                        horizontalPad: 7
                                        boldText: true
                                        bgColor: controller.coreBinaryAvailable
                                            ? theme.successBg
                                            : theme.withAlpha(theme.danger, theme.dark ? 0.22 : 0.12)
                                        textColor: controller.coreBinaryAvailable ? theme.successText : theme.danger
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 38
                                radius: theme.rounded ? 10 : 0
                                color: theme.cardSurface
                                border.width: 1
                                border.color: theme.softBorder

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    Text { text: "运行权限"; color: theme.subtext; font.pixelSize: theme.fontSizeSmall }
                                    Item { Layout.fillWidth: true }
                                    UiControls.MhBadge {
                                        labelText: controller.isElevated ? "管理员权限（支持 TUN）" : "标准权限（TUN 需提权）"
                                        badgeHeight: 21
                                        horizontalPad: 8
                                        boldText: true
                                        bgColor: controller.isElevated ? theme.successBg : theme.warningBg
                                        textColor: controller.isElevated ? theme.successText : theme.warningText
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: "数据目录"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 34
                                    radius: theme.rounded ? 8 : 0
                                    color: theme.cardSurface
                                    border.width: 1
                                    border.color: theme.softBorder

                                    Text {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: Text.AlignVCenter
                                        text: controller.dataDirPath || "-"
                                        color: theme.subtext
                                        font.pixelSize: theme.fontSizeCaption
                                        font.family: "Consolas"
                                        elide: Text.ElideMiddle
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                UiControls.MhButton {
                                    tonalStyle: true
                                    text: "打开数据目录"
                                    onClicked: controller.openDataDir()
                                }

                                UiControls.MhButton {
                                    text: "复制路径"
                                    onClicked: controller.copyText(controller.dataDirPath)
                                }

                                UiControls.MhButton {
                                    text: "刷新 DNS 缓存"
                                    enabled: !controller.busy
                                    onClicked: controller.flushDnsNow()
                                }

                                Item { Layout.fillWidth: true }
                            }
                        }
                    }
                }

                // =============================================================
                // Bottom Card: Custom Override YAML Editor
                // =============================================================
                UiControls.MhCard {
                    Layout.fillWidth: true
                    implicitHeight: ovCol.implicitHeight + 28

                    ColumnLayout {
                        id: ovCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: "自定义覆写 YAML（追加合并到 L3 运行时配置）"
                                    color: theme.text
                                    font.pixelSize: theme.fontSizeSection
                                    font.weight: Font.Bold
                                }
                                Text {
                                    text: "可在此补充 sniffer、hosts 或额外策略片段，不会修改原始订阅文件"
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeCaption
                                }
                            }

                            UiControls.MhButton {
                                compact: true
                                text: "清空"
                                onClicked: customYamlArea.text = ""
                            }

                            UiControls.MhButton {
                                primaryStyle: true
                                compact: true
                                text: "保存覆写 YAML"
                                enabled: !controller.busy
                                onClicked: settingsRoot.saveSettings()
                            }
                        }

                        UiControls.MhTextArea {
                            id: customYamlArea
                            Layout.fillWidth: true
                            Layout.preferredHeight: 190
                            monoFont: true
                            placeholderText: "# 示例：\n# sniffer:\n#   enable: true\n#   sniff:\n#     TLS:\n#       ports: [443, 8443]"
                        }
                    }
                }
            }
        }
    }
}
