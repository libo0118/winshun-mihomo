import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ApplicationWindow {
    id: root
    visible: false
    width: 1080
    height: 720
    minimumWidth: 900
    minimumHeight: 600
    color: theme.page
    title: "Mihomo 智能代理"

    palette.window: theme.surface
    palette.windowText: theme.text
    palette.base: theme.control
    palette.text: theme.text
    palette.button: theme.control
    palette.buttonText: theme.text
    palette.highlight: theme.accentFill
    palette.highlightedText: theme.accentText

    property int activeTab: 0

    readonly property var navItems: [
        { title: "仪表盘", subtitle: "实时状态与自适应概览", icon: "dashboard" },
        { title: "代理节点", subtitle: "策略组选择与节点测速", icon: "proxies" },
        { title: "配置订阅", subtitle: "远程订阅与本地 YAML 管理", icon: "profiles" },
        { title: "智能自适应", subtitle: "L1 / L2 / L3 旁路由探测与 EasyTier 共存", icon: "adaptive" },
        { title: "实时连接", subtitle: "活跃会话排查与内核运行日志", icon: "connections" },
        { title: "工具与设置", subtitle: "端口、TUN 协议栈与自定义覆写", icon: "settings" }
    ]

    function tierAccentKind(tier) {
        const t = String(tier || "")
        if (t === "l1_gateway_standby" || t === "l2_lan_standby") return "info"
        if (t === "l2_lan_relay_tun" || t === "l2_lan_system_proxy"
            || t === "l3_local_tun" || t === "l3_local_proxy" || t === "forced_local_tun") return "success"
        if (t === "no_network") return "warning"
        return "neutral"
    }

    function openTab(idx) {
        if (idx >= 0 && idx < navItems.length) {
            root.activeTab = idx
        }
    }

    onClosing: (close) => {
        if (!controller.standaloneMode && !controller.shuttingDown) {
            close.accepted = false
            controller.hideWindow()
        }
    }

    Shortcut {
        sequence: "F5"
        enabled: root.visible && !controller.busy && !controller.dialogOpen
        onActivated: controller.refreshAllNow()
    }

    Connections {
        target: controller
        function onNavigateTabRequested(tabIndex) {
            root.openTab(tabIndex)
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // =====================================================================
        // Left Sidebar (192px)
        // =====================================================================
        Rectangle {
            id: sidebar
            Layout.preferredWidth: 192
            Layout.minimumWidth: 192
            Layout.maximumWidth: 192
            Layout.fillHeight: true
            color: theme.sidebarBackground

            ColumnLayout {
                anchors.fill: parent
                anchors.topMargin: 16
                anchors.bottomMargin: 14
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 12

                // Brand Header
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        radius: theme.rounded ? 11 : 0
                        color: theme.tonalContainer

                        Image {
                            anchors.centerIn: parent
                            width: 24
                            height: 24
                            source: "qrc:/mh/icon.png"
                            sourceSize.width: 48
                            sourceSize.height: 48
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: "Mihomo"
                            color: theme.text
                            font.pixelSize: theme.fontSizeTitle
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "v" + controller.appVersion
                            color: theme.subtext
                            font.pixelSize: theme.fontSizeCaption
                            elide: Text.ElideRight
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: theme.softBorder
                }

                // Navigation List (6 items)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: root.navItems
                        delegate: Rectangle {
                            id: navItem
                            required property var modelData
                            required property int index
                            readonly property bool selected: root.activeTab === index

                            Layout.fillWidth: true
                            Layout.preferredHeight: 40
                            radius: theme.rounded ? 12 : 0
                            color: selected
                                ? theme.navActiveBg
                                : (navMouse.containsMouse ? theme.hover : "transparent")
                            Behavior on color { ColorAnimation { duration: 100 } }

                            // Left active pill indicator
                            Rectangle {
                                visible: navItem.selected
                                width: 3
                                height: 18
                                radius: 1.5
                                color: theme.accentFill
                                anchors.left: parent.left
                                anchors.leftMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 10
                                spacing: 10

                                Canvas {
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16
                                    property string iconName: navItem.modelData.icon
                                    property color iconColor: navItem.selected ? theme.accent : theme.subtext
                                    onIconColorChanged: requestPaint()
                                    onWidthChanged: requestPaint()
                                    onHeightChanged: requestPaint()
                                    Component.onCompleted: requestPaint()

                                    onPaint: {
                                        if (width <= 0 || height <= 0) return
                                        const ctx = getContext("2d")
                                        if (!ctx) return
                                        ctx.reset()
                                        const c = iconColor
                                        const strokeCss = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a + ")"
                                        ctx.strokeStyle = strokeCss
                                        ctx.fillStyle = strokeCss
                                        ctx.lineWidth = 1.5
                                        ctx.lineCap = "round"
                                        ctx.lineJoin = "round"

                                        if (iconName === "dashboard") {
                                            ctx.strokeRect(2, 2, 5, 5)
                                            ctx.strokeRect(9, 2, 5, 5)
                                            ctx.strokeRect(2, 9, 5, 5)
                                            ctx.strokeRect(9, 9, 5, 5)
                                        } else if (iconName === "proxies") {
                                            ctx.beginPath()
                                            ctx.arc(8, 8, 6, 0, Math.PI * 2)
                                            ctx.moveTo(2.5, 8)
                                            ctx.lineTo(13.5, 8)
                                            ctx.moveTo(8, 2)
                                            ctx.quadraticCurveTo(11.5, 8, 8, 14)
                                            ctx.moveTo(8, 2)
                                            ctx.quadraticCurveTo(4.5, 8, 8, 14)
                                            ctx.stroke()
                                        } else if (iconName === "profiles") {
                                            ctx.beginPath()
                                            ctx.moveTo(4, 2)
                                            ctx.lineTo(10, 2)
                                            ctx.lineTo(13, 5)
                                            ctx.lineTo(13, 14)
                                            ctx.lineTo(4, 14)
                                            ctx.closePath()
                                            ctx.moveTo(6.5, 8.5)
                                            ctx.lineTo(10.5, 8.5)
                                            ctx.moveTo(6.5, 11)
                                            ctx.lineTo(10.5, 11)
                                            ctx.stroke()
                                        } else if (iconName === "adaptive") {
                                            ctx.beginPath()
                                            ctx.moveTo(8, 2)
                                            ctx.lineTo(14, 5.2)
                                            ctx.lineTo(8, 8.4)
                                            ctx.lineTo(2, 5.2)
                                            ctx.closePath()
                                            ctx.moveTo(2.5, 9.2)
                                            ctx.lineTo(8, 12.2)
                                            ctx.lineTo(13.5, 9.2)
                                            ctx.moveTo(2.5, 12.2)
                                            ctx.lineTo(8, 14.8)
                                            ctx.lineTo(13.5, 12.2)
                                            ctx.stroke()
                                        } else if (iconName === "connections") {
                                            ctx.beginPath()
                                            ctx.moveTo(2, 9)
                                            ctx.lineTo(5, 9)
                                            ctx.lineTo(7, 3.5)
                                            ctx.lineTo(9.5, 12.5)
                                            ctx.lineTo(11.5, 8)
                                            ctx.lineTo(14, 8)
                                            ctx.stroke()
                                        } else {
                                            ctx.beginPath()
                                            ctx.arc(8, 8, 2.4, 0, Math.PI * 2)
                                            ctx.stroke()
                                            for (let k = 0; k < 6; ++k) {
                                                const a = (k / 6) * Math.PI * 2
                                                ctx.beginPath()
                                                ctx.moveTo(8 + Math.cos(a) * 4.2, 8 + Math.sin(a) * 4.2)
                                                ctx.lineTo(8 + Math.cos(a) * 6.2, 8 + Math.sin(a) * 6.2)
                                                ctx.stroke()
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: navItem.modelData.title
                                    color: navItem.selected ? theme.accent : theme.text
                                    font.pixelSize: theme.fontSizeBody
                                    font.weight: navItem.selected ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }

                                UiControls.MhBadge {
                                    visible: navItem.index === 4 && controller.connectionCount > 0
                                    labelText: String(controller.connectionCount)
                                    badgeHeight: 18
                                    horizontalPad: 6
                                    bgColor: navItem.selected ? theme.accentFill : theme.badgeNeutralBg
                                    textColor: navItem.selected ? theme.accentText : theme.badgeNeutralText
                                }
                            }

                            MouseArea {
                                id: navMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.activeTab = navItem.index
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                // Persistent Mini Adaptive Status Card
                UiControls.MhCard {
                    Layout.fillWidth: true
                    implicitHeight: miniAdaptiveCol.implicitHeight + 20
                    tonal: true
                    interactive: true
                    hovered: miniAdaptiveMouse.containsMouse
                    customRadius: 12

                    ColumnLayout {
                        id: miniAdaptiveCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 10
                        spacing: 7

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: "自适应引擎"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeCaption
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                width: 7
                                height: 7
                                radius: 3.5
                                color: controller.proxyActive
                                    ? "#10B981"
                                    : (root.tierAccentKind(controller.activeTier) === "info"
                                        ? theme.accent : theme.faint)
                            }
                        }

                        UiControls.MhBadge {
                            Layout.fillWidth: true
                            labelText: controller.activeTierBadge || "未启用"
                            badgeHeight: 22
                            boldText: true
                            hasBorder: true
                            maxLabelWidth: 136
                            readonly property string kind: root.tierAccentKind(controller.activeTier)
                            bgColor: kind === "success" ? theme.successBg
                                : (kind === "info" ? theme.infoBg
                                    : (kind === "warning" ? theme.warningBg : theme.badgeNeutralBg))
                            borderColor: kind === "success" ? theme.successBorder
                                : (kind === "info" ? theme.infoBorder
                                    : (kind === "warning" ? theme.warningBorder : theme.softBorder))
                            textColor: kind === "success" ? theme.successText
                                : (kind === "info" ? theme.infoText
                                    : (kind === "warning" ? theme.warningText : theme.badgeNeutralText))
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            UiControls.MhBadge {
                                labelText: controller.isElevated ? "管理员" : "标准权限"
                                badgeHeight: 19
                                horizontalPad: 6
                                bgColor: controller.isElevated ? theme.successBg : theme.warningBg
                                textColor: controller.isElevated ? theme.successText : theme.warningText
                            }

                            UiControls.MhBadge {
                                labelText: controller.coreBinaryAvailable ? "内核就绪" : "内核缺失"
                                badgeHeight: 19
                                horizontalPad: 6
                                bgColor: controller.coreBinaryAvailable
                                    ? theme.infoBg
                                    : theme.withAlpha(theme.danger, theme.dark ? 0.22 : 0.12)
                                textColor: controller.coreBinaryAvailable ? theme.infoText : theme.danger
                            }
                        }
                    }

                    MouseArea {
                        id: miniAdaptiveMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activeTab = 3
                    }
                }
            }
        }

        // Sidebar right hairline
        Rectangle {
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            color: theme.softBorder
        }

        // =====================================================================
        // Right Main Workspace
        // =====================================================================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // Top Header Bar
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 58
                color: theme.page

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 20
                    spacing: 12

                    ColumnLayout {
                        spacing: 1

                        Text {
                            text: root.navItems[root.activeTab].title
                            color: theme.text
                            font.pixelSize: 19
                            font.weight: Font.Bold
                        }

                        Text {
                            text: root.navItems[root.activeTab].subtitle
                            color: theme.subtext
                            font.pixelSize: theme.fontSizeCaption
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Status Toast Pill
                    Rectangle {
                        visible: controller.statusMessage.length > 0
                        Layout.maximumWidth: 320
                        implicitWidth: Math.min(320, statusRow.implicitWidth + 18)
                        implicitHeight: 28
                        radius: theme.rounded ? 14 : 0
                        color: controller.statusError
                            ? theme.withAlpha(theme.danger, theme.dark ? 0.22 : 0.12)
                            : theme.surface
                        border.width: 1
                        border.color: controller.statusError
                            ? theme.withAlpha(theme.danger, 0.55)
                            : theme.softBorder

                        RowLayout {
                            id: statusRow
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 6

                            Rectangle {
                                Layout.preferredWidth: 6
                                Layout.preferredHeight: 6
                                radius: 3
                                color: controller.statusError
                                    ? theme.danger
                                    : (controller.busy ? theme.warningText : "#10B981")
                            }

                            Text {
                                Layout.fillWidth: true
                                text: controller.statusMessage
                                color: controller.statusError ? theme.danger : theme.subtext
                                font.pixelSize: theme.fontSizeCaption
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Health Indicator Pill
                    UiControls.MhBadge {
                        readonly property bool agOk: controller.antigravityLatencyMs > 0
                        readonly property bool checking: controller.healthChecking
                        labelText: checking
                            ? "测速中…"
                            : (agOk ? ("Google " + controller.antigravityLatencyMs + " ms") : "连通性待测")
                        badgeHeight: 28
                        horizontalPad: 10
                        hasBorder: true
                        dotColor: checking ? theme.warningText : (agOk ? "#10B981" : theme.faint)
                        bgColor: agOk ? theme.successBg : theme.surface
                        borderColor: agOk ? theme.successBorder : theme.softBorder
                        textColor: agOk ? theme.successText : theme.subtext

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            enabled: !controller.healthChecking
                            onClicked: controller.checkServiceHealthNow()
                        }
                    }

                    UiControls.MhButton {
                        compact: true
                        tonalStyle: true
                        pill: true
                        text: controller.busy ? "同步中…" : "刷新"
                        enabled: !controller.busy
                        onClicked: controller.refreshAllNow()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: theme.softBorder
            }

            // 6 Stacked Views
            StackLayout {
                id: viewStack
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: root.activeTab

                DashboardView {
                    onNavigateRequested: (idx) => root.openTab(idx)
                }

                ProxiesView {
                    onNavigateRequested: (idx) => root.openTab(idx)
                }

                ProfilesView {}

                AutoBypassView {}

                ConnectionsView {}

                SettingsView {}
            }
        }
    }
}
