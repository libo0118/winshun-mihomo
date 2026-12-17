import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: connRoot

    property string activeSubTab: "connections"
    property string logLevelFilter: "all"

    function levelColor(level) {
        const l = String(level || "").toLowerCase()
        if (l === "error") return theme.danger
        if (l === "warn" || l === "warning") return theme.warningText
        if (l === "debug") return theme.faint
        return theme.accent
    }

    function levelBg(level) {
        const l = String(level || "").toLowerCase()
        if (l === "error") return theme.withAlpha(theme.danger, theme.dark ? 0.22 : 0.12)
        if (l === "warn" || l === "warning") return theme.warningBg
        return theme.infoBg
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        // Top Control & Filter Card
        UiControls.MhCard {
            Layout.fillWidth: true
            implicitHeight: topCtrlCol.implicitHeight + 24

            ColumnLayout {
                id: topCtrlCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    UiControls.MhSegmentedBar {
                        Layout.preferredWidth: 260
                        compact: true
                        currentValue: connRoot.activeSubTab
                        options: [
                            { value: "connections", label: "活跃连接 (" + controller.connectionCount + ")" },
                            { value: "logs", label: "运行日志 (" + controller.logModel.count + ")" }
                        ]
                        onActivated: (val) => { connRoot.activeSubTab = val }
                    }

                    UiControls.MhTextField {
                        id: filterField
                        visible: connRoot.activeSubTab === "connections"
                        Layout.fillWidth: true
                        placeholderText: "按进程、主机、规则或链路搜索（例如 antigravity / language_server）…"
                        text: controller.connectionFilter
                        onTextChanged: {
                            if (controller.connectionFilter !== text) {
                                controller.connectionFilter = text
                            }
                        }
                    }

                    Item {
                        visible: connRoot.activeSubTab !== "connections"
                        Layout.fillWidth: true
                    }

                    UiControls.MhButton {
                        tonalStyle: true
                        compact: true
                        text: "刷 DNS 缓存"
                        enabled: !controller.busy
                        onClicked: controller.flushDnsNow()
                    }

                    UiControls.MhButton {
                        visible: connRoot.activeSubTab === "connections"
                        dangerStyle: true
                        compact: true
                        text: "断开全部"
                        enabled: !controller.busy && controller.connectionCount > 0
                        onClicked: controller.closeAllConnections()
                    }

                    UiControls.MhButton {
                        visible: connRoot.activeSubTab === "logs"
                        compact: true
                        text: "清空日志"
                        onClicked: controller.clearLogs()
                    }
                }

                // Quick Process Filter Chips (for Connections tab)
                RowLayout {
                    visible: connRoot.activeSubTab === "connections"
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "快捷过滤："
                        color: theme.faint
                        font.pixelSize: theme.fontSizeCaption
                    }

                    Repeater {
                        model: [
                            { label: "全部", val: "" },
                            { label: "antigravity", val: "antigravity" },
                            { label: "language_server", val: "language_server" },
                            { label: "google", val: "google" },
                            { label: "github", val: "github" },
                            { label: "DIRECT", val: "DIRECT" }
                        ]
                        delegate: UiControls.MhButton {
                            required property var modelData
                            compact: true
                            pill: true
                            tonalStyle: controller.connectionFilter.toLowerCase() === modelData.val.toLowerCase()
                            subtleStyle: controller.connectionFilter.toLowerCase() !== modelData.val.toLowerCase()
                            text: modelData.label
                            implicitHeight: 24
                            onClicked: {
                                filterField.text = modelData.val
                                controller.connectionFilter = modelData.val
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }
                }

                // Log Level Filter Chips (for Logs tab)
                RowLayout {
                    visible: connRoot.activeSubTab === "logs"
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "日志级别："
                        color: theme.faint
                        font.pixelSize: theme.fontSizeCaption
                    }

                    Repeater {
                        model: [
                            { label: "全部", val: "all" },
                            { label: "INFO", val: "info" },
                            { label: "WARN", val: "warn" },
                            { label: "ERROR", val: "error" }
                        ]
                        delegate: UiControls.MhButton {
                            required property var modelData
                            compact: true
                            pill: true
                            tonalStyle: connRoot.logLevelFilter === modelData.val
                            subtleStyle: connRoot.logLevelFilter !== modelData.val
                            text: modelData.label
                            implicitHeight: 24
                            onClicked: connRoot.logLevelFilter = modelData.val
                        }
                    }

                    Item { Layout.fillWidth: true }
                }
            }
        }

        // =====================================================================
        // Active Connections Table Card
        // =====================================================================
        UiControls.MhCard {
            visible: connRoot.activeSubTab === "connections"
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 6

                // Table Header
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    spacing: 8

                    Text { Layout.preferredWidth: 120; text: "来源进程"; color: theme.faint; font.pixelSize: theme.fontSizeCaption; font.weight: Font.DemiBold }
                    Text { Layout.fillWidth: true; text: "目标主机"; color: theme.faint; font.pixelSize: theme.fontSizeCaption; font.weight: Font.DemiBold }
                    Text { Layout.preferredWidth: 130; text: "命中规则"; color: theme.faint; font.pixelSize: theme.fontSizeCaption; font.weight: Font.DemiBold }
                    Text { Layout.preferredWidth: 135; text: "代理链路"; color: theme.faint; font.pixelSize: theme.fontSizeCaption; font.weight: Font.DemiBold }
                    Text { Layout.preferredWidth: 115; horizontalAlignment: Text.AlignRight; text: "↓ 下载 / ↑ 上传"; color: theme.faint; font.pixelSize: theme.fontSizeCaption; font.weight: Font.DemiBold }
                    Text { Layout.preferredWidth: 54; horizontalAlignment: Text.AlignCenter; text: "操作"; color: theme.faint; font.pixelSize: theme.fontSizeCaption; font.weight: Font.DemiBold }
                }

                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.softBorder }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        visible: controller.connectionModel.count === 0
                        anchors.centerIn: parent
                        text: controller.coreRunning
                            ? (controller.connectionFilter.length > 0 ? "没有匹配当前关键词的连接" : "当前无活跃连接")
                            : "本机内核未运行（当前为待机或旁路由直连模式）"
                        color: theme.faint
                        font.pixelSize: theme.fontSizeSmall
                    }

                    ListView {
                        anchors.fill: parent
                        clip: true
                        model: controller.connectionModel
                        spacing: 4
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                        delegate: Rectangle {
                            width: ListView.view ? Math.max(0, ListView.view.width - 6) : 0
                            height: 38
                            radius: theme.rounded ? 8 : 0
                            color: index % 2 === 0 ? theme.cardSurface : "transparent"
                            border.width: index % 2 === 0 ? 1 : 0
                            border.color: theme.softBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 6
                                spacing: 8

                                Text {
                                    Layout.preferredWidth: 120
                                    text: model.processName || "-"
                                    color: theme.accent
                                    font.pixelSize: theme.fontSizeCaption
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    UiControls.MhBadge {
                                        visible: String(model.network || "").length > 0
                                        labelText: String(model.network || "").toUpperCase()
                                        badgeHeight: 18
                                        horizontalPad: 5
                                        bgColor: theme.tonalContainer
                                        textColor: theme.accent
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: model.host || "-"
                                        color: theme.text
                                        font.pixelSize: theme.fontSizeCaption
                                        font.family: "Consolas"
                                        elide: Text.ElideRight
                                    }
                                }

                                Text {
                                    Layout.preferredWidth: 130
                                    text: model.rule || "-"
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeCaption
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.preferredWidth: 135
                                    text: model.chains || "-"
                                    color: theme.text
                                    font.pixelSize: theme.fontSizeCaption
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.preferredWidth: 115
                                    horizontalAlignment: Text.AlignRight
                                    text: (model.downloadText || "0 B") + " / " + (model.uploadText || "0 B")
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeCaption
                                    font.family: "Consolas"
                                    elide: Text.ElideRight
                                }

                                UiControls.MhButton {
                                    Layout.preferredWidth: 52
                                    compact: true
                                    dangerStyle: true
                                    implicitHeight: 24
                                    text: "断开"
                                    onClicked: controller.closeConnection(model.id)
                                }
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // Live Logs Stream Card
        // =====================================================================
        UiControls.MhCard {
            visible: connRoot.activeSubTab === "logs"
            Layout.fillWidth: true
            Layout.fillHeight: true

            Item {
                anchors.fill: parent
                anchors.margins: 12

                Text {
                    visible: controller.logModel.count === 0
                    anchors.centerIn: parent
                    text: "暂无内核与自适应运行日志"
                    color: theme.faint
                    font.pixelSize: theme.fontSizeSmall
                }

                ListView {
                    id: fullLogList
                    anchors.fill: parent
                    clip: true
                    model: controller.logModel
                    spacing: 4
                    onCountChanged: if (count > 0) positionViewAtEnd()
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                    delegate: Rectangle {
                        readonly property string lvl: String(model.level || "info").toLowerCase()
                        readonly property bool passFilter: connRoot.logLevelFilter === "all"
                            || lvl === connRoot.logLevelFilter
                            || (connRoot.logLevelFilter === "warn" && lvl === "warning")

                        visible: passFilter
                        width: ListView.view ? Math.max(0, ListView.view.width - 6) : 0
                        height: passFilter ? (logRow.implicitHeight + 8) : 0
                        radius: theme.rounded ? 6 : 0
                        color: index % 2 === 0 ? theme.cardSurface : "transparent"

                        RowLayout {
                            id: logRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8

                            Text {
                                text: model.time || ""
                                color: theme.faint
                                font.pixelSize: theme.fontSizeCaption
                                font.family: "Consolas"
                            }

                            UiControls.MhBadge {
                                labelText: String(model.level || "INFO").toUpperCase()
                                badgeHeight: 18
                                horizontalPad: 6
                                boldText: true
                                bgColor: connRoot.levelBg(model.level)
                                textColor: connRoot.levelColor(model.level)
                            }

                            Text {
                                text: "[" + (model.source || "app") + "]"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeCaption
                                font.family: "Consolas"
                            }

                            Text {
                                Layout.fillWidth: true
                                text: model.message || ""
                                color: theme.text
                                font.pixelSize: theme.fontSizeSmall
                                font.family: "Consolas"
                                wrapMode: Text.WrapAnywhere
                            }
                        }
                    }
                }
            }
        }
    }
}
