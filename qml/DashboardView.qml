import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: dashRoot
    signal navigateRequested(int tabIndex)

    property string bottomTab: "conn"

    readonly property var profSummary: controller.selectedProfileSummary || ({})
    readonly property real profUsedRatio: {
        const raw = Number(profSummary.usedPercent !== undefined ? profSummary.usedPercent : 0)
        if (!isFinite(raw) || raw <= 0) return 0.0
        return Math.max(0.0, Math.min(1.0, raw > 1.0 ? (raw / 100.0) : raw))
    }
    readonly property int profUsedPctInt: Math.round(profUsedRatio * 100)

    function modeLabel(mode) {
        const m = String(mode || "").toLowerCase()
        if (m === "global") return "全局模式"
        if (m === "direct") return "直连模式"
        return "规则模式"
    }

    function tierKind(tier) {
        const t = String(tier || "")
        if (t === "l1_gateway_standby" || t === "l2_lan_standby") return "info"
        if (t === "l2_lan_relay_tun" || t === "l2_lan_system_proxy"
            || t === "l3_local_tun" || t === "l3_local_proxy" || t === "forced_local_tun") return "success"
        if (t === "no_network") return "warning"
        return "neutral"
    }

    function latencyText(ms) {
        if (ms > 0) return ms + " ms"
        if (ms === 0) return "超时"
        return "待测"
    }

    function latencyBg(ms) {
        if (ms <= 0) return theme.badgeNeutralBg
        if (ms <= 180) return theme.successBg
        if (ms <= 450) return theme.warningBg
        return theme.withAlpha(theme.danger, theme.dark ? 0.22 : 0.12)
    }

    function latencyFg(ms) {
        if (ms <= 0) return theme.badgeNeutralText
        if (ms <= 180) return theme.successText
        if (ms <= 450) return theme.warningText
        return theme.danger
    }

    ScrollView {
        id: dashScroll
        anchors.fill: parent
        contentWidth: availableWidth
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

        Item {
            width: dashScroll.availableWidth
            implicitHeight: dashCol.implicitHeight + 32

            ColumnLayout {
                id: dashCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                spacing: 12

                readonly property real gap: 12
                readonly property real unitW: Math.max(150, (width - gap * 3) / 4)
                readonly property real span2W: unitW * 2 + gap
                readonly property real bottomLeftW: Math.max(320, (width - gap) * 0.65)
                readonly property real bottomRightW: Math.max(200, width - gap - bottomLeftW)

                // =============================================================
                // Row 1: Hero (2) + Upload Sparkline (1) + Download Sparkline (1)
                // =============================================================
                RowLayout {
                    Layout.fillWidth: true
                    spacing: dashCol.gap

                    // Hero Status Card (2 cols)
                    UiControls.MhCard {
                        Layout.preferredWidth: dashCol.span2W
                        Layout.fillWidth: true
                        Layout.preferredHeight: 166
                        clip: true
                        border.width: controller.proxyActive ? 1.5 : 1
                        border.color: controller.proxyActive ? theme.activeCardBorder : theme.softBorder

                        // Expressive Organic Cloud Blob Background
                        Canvas {
                            anchors.fill: parent
                            antialiasing: true
                            property color blobCol: theme.tonalBlob
                            property bool activeState: controller.proxyActive
                            onBlobColChanged: requestPaint()
                            onActiveStateChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                            Component.onCompleted: requestPaint()

                            onPaint: {
                                if (width <= 4 || height <= 4) return
                                const ctx = getContext("2d")
                                if (!ctx) return
                                ctx.reset()
                                const c = blobCol
                                const r = Math.round(c.r * 255)
                                const g = Math.round(c.g * 255)
                                const b = Math.round(c.b * 255)
                                const a = Math.max(0.18, c.a)

                                ctx.beginPath()
                                ctx.moveTo(width * 0.56, 0)
                                ctx.bezierCurveTo(
                                    width * 0.52, height * 0.36,
                                    width * 0.66, height * 0.42,
                                    width * 0.60, height * 0.74
                                )
                                ctx.bezierCurveTo(
                                    width * 0.56, height * 0.90,
                                    width * 0.68, height,
                                    width * 0.78, height
                                )
                                ctx.lineTo(width, height)
                                ctx.lineTo(width, 0)
                                ctx.closePath()
                                ctx.fillStyle = "rgba(" + r + "," + g + "," + b + "," + a + ")"
                                ctx.fill()

                                // Soft secondary circle accent
                                ctx.beginPath()
                                ctx.arc(width * 0.88, height * 0.22, Math.min(width, height) * 0.30, 0, Math.PI * 2)
                                ctx.fillStyle = "rgba(" + r + "," + g + "," + b + "," + (a * 0.55) + ")"
                                ctx.fill()
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 14

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 8

                                // Top status badges
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        text: "状态"
                                        color: theme.subtext
                                        font.pixelSize: theme.fontSizeSmall
                                        font.weight: Font.DemiBold
                                    }

                                    UiControls.MhBadge {
                                        readonly property string kind: dashRoot.tierKind(controller.activeTier)
                                        labelText: controller.activeTierBadge || "未启用"
                                        hasBorder: true
                                        boldText: true
                                        dotColor: controller.proxyActive
                                            ? "#10B981"
                                            : (kind === "info" ? theme.accent : theme.faint)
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

                                    UiControls.MhBadge {
                                        labelText: dashRoot.modeLabel(controller.proxyMode)
                                        bgColor: theme.tonalContainer
                                        textColor: theme.accent
                                        boldText: true
                                    }
                                }

                                // Hero address & readiness
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Text {
                                        Layout.fillWidth: true
                                        text: controller.heroAddressText || "127.0.0.1:7890"
                                        color: theme.text
                                        font.pixelSize: theme.fontSizeHero
                                        font.weight: Font.Bold
                                        elide: Text.ElideRight
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        UiControls.MhBadge {
                                            readonly property bool ready: controller.antigravityLatencyMs > 0
                                            labelText: ready
                                                ? ("反重力就绪 · " + controller.antigravityLatencyMs + " ms")
                                                : (controller.coreRunning ? "本机内核已接管" : "旁路由 / 待机模式")
                                            badgeHeight: 20
                                            horizontalPad: 8
                                            bgColor: ready ? theme.successBg : theme.cardSurface
                                            textColor: ready ? theme.successText : theme.subtext
                                            borderColor: ready ? theme.successBorder : theme.softBorder
                                            hasBorder: true
                                        }
                                    }
                                }

                                Item { Layout.fillHeight: true }

                                // Bottom 2-column metadata
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 18

                                    ColumnLayout {
                                        spacing: 1
                                        Text {
                                            text: "运行时长"
                                            color: theme.faint
                                            font.pixelSize: theme.fontSizeCaption
                                        }
                                        Text {
                                            text: controller.uptimeText || "00:00:00"
                                            color: theme.text
                                            font.pixelSize: theme.fontSizeBody
                                            font.weight: Font.DemiBold
                                            font.family: "Consolas"
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 1
                                        Layout.preferredHeight: 26
                                        color: theme.softBorder
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            text: "当前链路 / 旁路由"
                                            color: theme.faint
                                            font.pixelSize: theme.fontSizeCaption
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: controller.heroSubtitleText || "等待自适应检测"
                                            color: theme.text
                                            font.pixelSize: theme.fontSizeSmall
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }

                            // Scalloped Play/Pause FAB
                            UiControls.MhScallopedFab {
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: 68
                                implicitHeight: 68
                                active: controller.proxyActive
                                busy: controller.busy
                                onClicked: controller.togglePrimaryRun()
                            }
                        }
                    }

                    // Upload Speed Sparkline Card (1 col)
                    UiControls.MhCard {
                        Layout.preferredWidth: dashCol.unitW
                        Layout.fillWidth: true
                        Layout.preferredHeight: 166
                        clip: true

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.topMargin: 14
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.bottomMargin: 8
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Text {
                                    text: "↑ 上传"
                                    color: theme.chartUpload
                                    font.pixelSize: theme.fontSizeSmall
                                    font.weight: Font.DemiBold
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: "峰值 " + (controller.peakUpSpeedText || "0 B/s")
                                    color: theme.faint
                                    font.pixelSize: theme.fontSizeCaption
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: controller.upSpeedText || "0 B/s"
                                color: theme.text
                                font.pixelSize: 20
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "总计 " + (controller.totalUpText || "0 B")
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeCaption
                                elide: Text.ElideRight
                            }

                            Item { Layout.fillHeight: true }

                            UiControls.MhSparklineCanvas {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 54
                                values: controller.upHistory
                                strokeColor: theme.chartUpload
                            }
                        }
                    }

                    // Download Speed Sparkline Card (1 col)
                    UiControls.MhCard {
                        Layout.preferredWidth: dashCol.unitW
                        Layout.fillWidth: true
                        Layout.preferredHeight: 166
                        clip: true

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.topMargin: 14
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.bottomMargin: 8
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Text {
                                    text: "↓ 下载"
                                    color: theme.chartDownload
                                    font.pixelSize: theme.fontSizeSmall
                                    font.weight: Font.DemiBold
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: "峰值 " + (controller.peakDownSpeedText || "0 B/s")
                                    color: theme.faint
                                    font.pixelSize: theme.fontSizeCaption
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: controller.downSpeedText || "0 B/s"
                                color: theme.text
                                font.pixelSize: 20
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "总计 " + (controller.totalDownText || "0 B")
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeCaption
                                elide: Text.ElideRight
                            }

                            Item { Layout.fillHeight: true }

                            UiControls.MhSparklineCanvas {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 54
                                values: controller.downHistory
                                strokeColor: theme.chartDownload
                            }
                        }
                    }
                }

                // =============================================================
                // Row 2: Quick Control Strip (2 : 1 : 1)
                // =============================================================
                RowLayout {
                    Layout.fillWidth: true
                    spacing: dashCol.gap

                    // Outbound Mode Card (2 cols)
                    UiControls.MhCard {
                        Layout.preferredWidth: dashCol.span2W
                        Layout.fillWidth: true
                        Layout.preferredHeight: 64

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: 12

                            ColumnLayout {
                                spacing: 1
                                Text {
                                    text: "出站模式"
                                    color: theme.text
                                    font.pixelSize: theme.fontSizeSection
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: controller.proxyMode === "global"
                                        ? "所有流量走代理"
                                        : (controller.proxyMode === "direct" ? "所有流量直连" : "按规则智能分流")
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeCaption
                                }
                            }

                            Item { Layout.fillWidth: true }

                            UiControls.MhSegmentedBar {
                                Layout.preferredWidth: 232
                                enabled: !controller.busy
                                currentValue: controller.proxyMode || "rule"
                                options: [
                                    { value: "rule", label: "规则" },
                                    { value: "global", label: "全局" },
                                    { value: "direct", label: "直连" }
                                ]
                                onActivated: (val) => controller.setProxyMode(val)
                            }
                        }
                    }

                    // System Proxy Toggle Card (1 col)
                    UiControls.MhCard {
                        Layout.preferredWidth: dashCol.unitW
                        Layout.fillWidth: true
                        Layout.preferredHeight: 64

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 8

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: "系统代理"
                                    color: theme.text
                                    font.pixelSize: theme.fontSizeSection
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: controller.systemProxyEnabled ? "已写入 WinINet" : "未接管"
                                    color: controller.systemProxyEnabled ? theme.successText : theme.subtext
                                    font.pixelSize: theme.fontSizeCaption
                                    elide: Text.ElideRight
                                }
                            }

                            UiControls.MhSwitch {
                                id: sysProxySw
                                enabled: !controller.busy
                                onToggled: controller.toggleSystemProxy(checked)
                                Binding {
                                    target: sysProxySw
                                    property: "checked"
                                    value: controller.systemProxyEnabled
                                }
                            }
                        }
                    }

                    // TUN Mode Toggle Card (1 col)
                    UiControls.MhCard {
                        Layout.preferredWidth: dashCol.unitW
                        Layout.fillWidth: true
                        Layout.preferredHeight: 64

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 8

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: "TUN 接管"
                                    color: theme.text
                                    font.pixelSize: theme.fontSizeSection
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: controller.tunEnabled
                                        ? "Wintun 已接管"
                                        : (controller.isElevated ? "虚拟网卡待命" : "需管理员权限")
                                    color: controller.tunEnabled ? theme.successText : theme.subtext
                                    font.pixelSize: theme.fontSizeCaption
                                    elide: Text.ElideRight
                                }
                            }

                            UiControls.MhSwitch {
                                id: tunSw
                                enabled: !controller.busy
                                onToggled: controller.toggleTun(checked)
                                Binding {
                                    target: tunSw
                                    property: "checked"
                                    value: controller.tunEnabled
                                }
                            }
                        }
                    }
                }

                // =============================================================
                // Row 3: 4 Equal Bento Metric Cards (1 : 1 : 1 : 1)
                // =============================================================
                RowLayout {
                    Layout.fillWidth: true
                    spacing: dashCol.gap

                    // Card 1: Intranet IP + Allow LAN
                    UiControls.MhCard {
                        Layout.preferredWidth: dashCol.unitW
                        Layout.fillWidth: true
                        Layout.preferredHeight: 148

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 13
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    text: "内网 IP"
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeSmall
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                UiControls.MhButton {
                                    compact: true
                                    subtleStyle: true
                                    text: "复制"
                                    onClicked: controller.copyText(controller.intranetIp)
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: controller.intranetIp || "127.0.0.1"
                                color: theme.text
                                font.pixelSize: 16
                                font.weight: Font.Bold
                                font.family: "Consolas"
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: controller.activeGatewayText ? ("网关 " + controller.activeGatewayText) : "未检测默认网关"
                                color: theme.faint
                                font.pixelSize: theme.fontSizeCaption
                                elide: Text.ElideRight
                            }

                            Item { Layout.fillHeight: true }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: theme.rounded ? 10 : 0
                                color: theme.cardSurface
                                border.width: 1
                                border.color: theme.softBorder

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 6

                                    Text {
                                        Layout.fillWidth: true
                                        text: "允许局域网"
                                        color: theme.text
                                        font.pixelSize: theme.fontSizeCaption
                                        elide: Text.ElideRight
                                    }

                                    UiControls.MhSwitch {
                                        id: allowLanSw
                                        enabled: !controller.busy
                                        onToggled: controller.toggleAllowLan(checked)
                                        Binding {
                                            target: allowLanSw
                                            property: "checked"
                                            value: controller.allowLan
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Card 2: Active Profile Subscription + Wavy Progress
                    UiControls.MhCard {
                        Layout.preferredWidth: dashCol.unitW
                        Layout.fillWidth: true
                        Layout.preferredHeight: 148

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 13
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text {
                                    Layout.fillWidth: true
                                    text: "配置订阅"
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeSmall
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                UiControls.MhButton {
                                    compact: true
                                    subtleStyle: true
                                    text: "切换 →"
                                    onClicked: dashRoot.navigateRequested(2)
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: String(dashRoot.profSummary.name || "尚未导入配置")
                                color: theme.text
                                font.pixelSize: theme.fontSizeSection
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    text: String(dashRoot.profSummary.expireText || "--")
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeCaption
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: dashRoot.profUsedPctInt + "%"
                                    color: theme.accent
                                    font.pixelSize: theme.fontSizeCaption
                                    font.weight: Font.DemiBold
                                }
                            }

                            UiControls.MhWavyProgressBar {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 14
                                value: dashRoot.profUsedRatio
                                activeColor: theme.accentFill
                                trackColor: theme.softBorder
                            }

                            Item { Layout.fillHeight: true }

                            Text {
                                Layout.fillWidth: true
                                text: String(dashRoot.profSummary.usageText || "支持远程订阅与本地 YAML")
                                color: theme.faint
                                font.pixelSize: theme.fontSizeCaption
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Card 3: Service Connectivity (Antigravity / GitHub / Side-Router)
                    UiControls.MhCard {
                        Layout.preferredWidth: dashCol.unitW
                        Layout.fillWidth: true
                        Layout.preferredHeight: 148

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 13
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    text: "服务连通性"
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeSmall
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                UiControls.MhButton {
                                    compact: true
                                    subtleStyle: true
                                    text: controller.healthChecking ? "检测中" : "重测"
                                    enabled: !controller.healthChecking
                                    onClicked: controller.checkServiceHealthNow()
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                radius: theme.rounded ? 9 : 0
                                color: theme.cardSurface
                                border.width: 1
                                border.color: theme.softBorder

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 7
                                    spacing: 6
                                    Text {
                                        Layout.fillWidth: true
                                        text: "Antigravity"
                                        color: theme.text
                                        font.pixelSize: theme.fontSizeCaption
                                        elide: Text.ElideRight
                                    }
                                    UiControls.MhBadge {
                                        labelText: dashRoot.latencyText(controller.antigravityLatencyMs)
                                        badgeHeight: 20
                                        horizontalPad: 7
                                        boldText: true
                                        bgColor: dashRoot.latencyBg(controller.antigravityLatencyMs)
                                        textColor: dashRoot.latencyFg(controller.antigravityLatencyMs)
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                radius: theme.rounded ? 9 : 0
                                color: theme.cardSurface
                                border.width: 1
                                border.color: theme.softBorder

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 7
                                    spacing: 6
                                    Text {
                                        Layout.fillWidth: true
                                        text: "GitHub"
                                        color: theme.text
                                        font.pixelSize: theme.fontSizeCaption
                                        elide: Text.ElideRight
                                    }
                                    UiControls.MhBadge {
                                        labelText: dashRoot.latencyText(controller.githubLatencyMs)
                                        badgeHeight: 20
                                        horizontalPad: 7
                                        boldText: true
                                        bgColor: dashRoot.latencyBg(controller.githubLatencyMs)
                                        textColor: dashRoot.latencyFg(controller.githubLatencyMs)
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "旁路由: " + (controller.sideRouterLatencyMs > 0
                                    ? (controller.sideRouterLatencyMs + " ms 可达")
                                    : "未命中 / 本机接管")
                                color: theme.faint
                                font.pixelSize: theme.fontSizeCaption
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Card 4: Core & Memory Usage
                    UiControls.MhCard {
                        Layout.preferredWidth: dashCol.unitW
                        Layout.fillWidth: true
                        Layout.preferredHeight: 148

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 13
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    text: "内存占用"
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeSmall
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                UiControls.MhBadge {
                                    labelText: controller.coreRunning ? "内核活跃" : "仅 UI"
                                    badgeHeight: 20
                                    horizontalPad: 7
                                    bgColor: controller.coreRunning ? theme.infoBg : theme.badgeNeutralBg
                                    textColor: controller.coreRunning ? theme.infoText : theme.badgeNeutralText
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: (controller.totalMemoryMb || 0).toFixed(1) + " MB"
                                color: theme.text
                                font.pixelSize: 20
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }

                            // Dual-color memory bar
                            Rectangle {
                                id: memTrack
                                Layout.fillWidth: true
                                Layout.preferredHeight: 8
                                radius: theme.rounded ? 4 : 0
                                color: theme.cardSurface
                                clip: true

                                readonly property real totalVal: Math.max(0.1, controller.totalMemoryMb)
                                readonly property real appFrac: Math.min(1.0, Math.max(0.0, controller.appMemoryMb / totalVal))
                                readonly property real coreFrac: Math.min(1.0 - appFrac, Math.max(0.0, controller.coreMemoryMb / totalVal))

                                Rectangle {
                                    x: 0
                                    y: 0
                                    height: parent.height
                                    width: parent.width * memTrack.appFrac
                                    color: theme.accentFill
                                }

                                Rectangle {
                                    x: parent.width * memTrack.appFrac
                                    y: 0
                                    height: parent.height
                                    width: parent.width * memTrack.coreFrac
                                    color: theme.chartDownload
                                }
                            }

                            Item { Layout.fillHeight: true }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Row {
                                    spacing: 4
                                    Rectangle {
                                        width: 7
                                        height: 7
                                        radius: 3.5
                                        color: theme.accentFill
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: "UI " + (controller.appMemoryMb || 0).toFixed(1) + "M"
                                        color: theme.subtext
                                        font.pixelSize: theme.fontSizeCaption
                                    }
                                }

                                Row {
                                    spacing: 4
                                    Rectangle {
                                        width: 7
                                        height: 7
                                        radius: 3.5
                                        color: theme.chartDownload
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: "内核 " + (controller.coreMemoryMb || 0).toFixed(1) + "M"
                                        color: theme.subtext
                                        font.pixelSize: theme.fontSizeCaption
                                    }
                                }
                            }
                        }
                    }
                }

                // =============================================================
                // Row 4: Bottom Two-Column Bento (2 : 1)
                // =============================================================
                RowLayout {
                    Layout.fillWidth: true
                    spacing: dashCol.gap

                    // Left Card: Connections / Adaptive / Logs switcher
                    UiControls.MhCard {
                        Layout.preferredWidth: dashCol.bottomLeftW
                        Layout.fillWidth: true
                        Layout.preferredHeight: 248

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                UiControls.MhSegmentedBar {
                                    compact: true
                                    Layout.preferredWidth: 310
                                    currentValue: dashRoot.bottomTab
                                    options: [
                                        { value: "conn", label: "实时连接 (" + controller.connectionCount + ")" },
                                        { value: "adaptive", label: "自适应状态" },
                                        { value: "logs", label: "运行日志" }
                                    ]
                                    onActivated: (val) => { dashRoot.bottomTab = val }
                                }

                                Item { Layout.fillWidth: true }

                                UiControls.MhButton {
                                    compact: true
                                    subtleStyle: true
                                    text: dashRoot.bottomTab === "adaptive" ? "配置自适应 →" : "全部详情 →"
                                    onClicked: dashRoot.navigateRequested(dashRoot.bottomTab === "adaptive" ? 3 : 4)
                                }
                            }

                            // Tab 1: Top 6 Live Connections
                            ColumnLayout {
                                visible: dashRoot.bottomTab === "conn"
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 4

                                // Compact Table Header
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 6
                                    Layout.rightMargin: 6
                                    spacing: 8

                                    Text { Layout.preferredWidth: 100; text: "进程"; color: theme.faint; font.pixelSize: theme.fontSizeCaption; font.weight: Font.DemiBold }
                                    Text { Layout.fillWidth: true; text: "目标主机"; color: theme.faint; font.pixelSize: theme.fontSizeCaption; font.weight: Font.DemiBold }
                                    Text { Layout.preferredWidth: 110; text: "链路"; color: theme.faint; font.pixelSize: theme.fontSizeCaption; font.weight: Font.DemiBold }
                                    Text { Layout.preferredWidth: 68; horizontalAlignment: Text.AlignRight; text: "↓ / ↑"; color: theme.faint; font.pixelSize: theme.fontSizeCaption; font.weight: Font.DemiBold }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.softBorder }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Text {
                                        visible: controller.connectionModel.count === 0
                                        anchors.centerIn: parent
                                        width: Math.max(120, parent.width - 24)
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.WordWrap
                                        text: controller.coreRunning
                                            ? "当前暂无活跃代理连接"
                                            : (controller.hasGatewaySource
                                                ? (String(controller.proxyApiError || "").length > 0
                                                    ? ("旁路由连接拉取受限：" + controller.proxyApiError)
                                                    : "当前由旁路由托管流量，暂无活跃连接记录")
                                                : "本机内核处于待机状态（旁路由或未启动）")
                                        color: theme.faint
                                        font.pixelSize: theme.fontSizeSmall
                                    }

                                    ListView {
                                        anchors.fill: parent
                                        clip: true
                                        model: controller.connectionModel
                                        spacing: 3
                                        delegate: Rectangle {
                                            visible: index < 6
                                            width: ListView.view ? ListView.view.width : 0
                                            height: index < 6 ? 26 : 0
                                            radius: theme.rounded ? 6 : 0
                                            color: index % 2 === 0 ? "transparent" : theme.cardSurface

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 6
                                                anchors.rightMargin: 6
                                                spacing: 8

                                                Text {
                                                    Layout.preferredWidth: 100
                                                    text: model.processName || "-"
                                                    color: theme.accent
                                                    font.pixelSize: theme.fontSizeCaption
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: model.host || "-"
                                                    color: theme.text
                                                    font.pixelSize: theme.fontSizeCaption
                                                    font.family: "Consolas"
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    Layout.preferredWidth: 110
                                                    text: model.chains || "-"
                                                    color: theme.subtext
                                                    font.pixelSize: theme.fontSizeCaption
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    Layout.preferredWidth: 68
                                                    horizontalAlignment: Text.AlignRight
                                                    text: model.downloadText
                                                    color: theme.subtext
                                                    font.pixelSize: theme.fontSizeCaption
                                                    font.family: "Consolas"
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Tab 2: Adaptive Engine Quick Summary & Override
                            ColumnLayout {
                                visible: dashRoot.bottomTab === "adaptive"
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 10

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: theme.rounded ? 10 : 0
                                    color: theme.cardSurface
                                    border.width: 1
                                    border.color: theme.softBorder

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 6

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            UiControls.MhBadge {
                                                labelText: controller.activeTierBadge || "未启用"
                                                boldText: true
                                                hasBorder: true
                                                bgColor: theme.infoBg
                                                borderColor: theme.infoBorder
                                                textColor: theme.infoText
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: "当前网关: " + (controller.activeGatewayText || "未知")
                                                color: theme.subtext
                                                font.pixelSize: theme.fontSizeCaption
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            text: controller.adaptiveReason || "尚未执行 L1 / L2 / L3 物理网卡探测。"
                                            color: theme.text
                                            font.pixelSize: theme.fontSizeSmall
                                            wrapMode: Text.WordWrap
                                            verticalAlignment: Text.AlignTop
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    UiControls.MhButton {
                                        compact: true
                                        primaryStyle: controller.adaptiveOverride === "auto"
                                        tonalStyle: controller.adaptiveOverride !== "auto"
                                        text: "自动模式"
                                        enabled: !controller.busy
                                        onClicked: controller.setAdaptiveOverride("auto")
                                    }
                                    UiControls.MhButton {
                                        compact: true
                                        primaryStyle: controller.adaptiveOverride === "force_local"
                                        tonalStyle: controller.adaptiveOverride !== "force_local"
                                        text: "强制本机 TUN"
                                        enabled: !controller.busy
                                        onClicked: controller.setAdaptiveOverride("force_local")
                                    }
                                    UiControls.MhButton {
                                        compact: true
                                        primaryStyle: controller.adaptiveOverride === "force_standby"
                                        tonalStyle: controller.adaptiveOverride !== "force_standby"
                                        text: "强制待机"
                                        enabled: !controller.busy
                                        onClicked: controller.setAdaptiveOverride("force_standby")
                                    }

                                    Item { Layout.fillWidth: true }

                                    UiControls.MhButton {
                                        compact: true
                                        text: controller.adaptiveProbing ? "探测中…" : "立即探测"
                                        enabled: !controller.busy && !controller.adaptiveProbing
                                        onClicked: controller.triggerAdaptiveCheckNow(true)
                                    }
                                }
                            }

                            // Tab 3: Live Logs Preview
                            Item {
                                visible: dashRoot.bottomTab === "logs"
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Text {
                                    visible: controller.logModel.count === 0
                                    anchors.centerIn: parent
                                    text: "暂无运行日志"
                                    color: theme.faint
                                    font.pixelSize: theme.fontSizeSmall
                                }

                                ListView {
                                    anchors.fill: parent
                                    clip: true
                                    model: controller.logModel
                                    spacing: 3
                                    onCountChanged: if (count > 0) positionViewAtEnd()
                                    delegate: RowLayout {
                                        width: ListView.view ? ListView.view.width : 0
                                        spacing: 6

                                        Text {
                                            text: model.time || ""
                                            color: theme.faint
                                            font.pixelSize: theme.fontSizeCaption
                                            font.family: "Consolas"
                                        }
                                        Text {
                                            text: "[" + (model.source || "core") + "]"
                                            color: model.level === "error"
                                                ? theme.danger
                                                : (model.level === "warn" ? theme.warningText : theme.accent)
                                            font.pixelSize: theme.fontSizeCaption
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: model.message || ""
                                            color: theme.text
                                            font.pixelSize: theme.fontSizeCaption
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Right Card: Proxy Groups Summary (top 5)
                    UiControls.MhCard {
                        Layout.preferredWidth: dashCol.bottomRightW
                        Layout.fillWidth: true
                        Layout.preferredHeight: 248

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: "代理组"
                                    color: theme.text
                                    font.pixelSize: theme.fontSizeSection
                                    font.weight: Font.DemiBold
                                }

                                UiControls.MhBadge {
                                    labelText: String(controller.proxyGroupCount)
                                    badgeHeight: 19
                                    horizontalPad: 6
                                    bgColor: theme.tonalContainer
                                    textColor: theme.accent
                                    boldText: true
                                }

                                UiControls.MhBadge {
                                    visible: controller.effectiveProxySource === "gateway"
                                        || controller.effectiveProxySource === "local_live"
                                        || controller.effectiveProxySource === "local_preview"
                                    labelText: controller.effectiveProxySource === "gateway"
                                        ? "旁路由"
                                        : (controller.effectiveProxySource === "local_live" ? "本机" : "订阅预览")
                                    badgeHeight: 19
                                    horizontalPad: 6
                                    boldText: true
                                    bgColor: controller.effectiveProxySource === "gateway"
                                        ? theme.infoBg
                                        : (controller.effectiveProxySource === "local_live" ? theme.successBg : theme.warningBg)
                                    textColor: controller.effectiveProxySource === "gateway"
                                        ? theme.infoText
                                        : (controller.effectiveProxySource === "local_live" ? theme.successText : theme.warningText)
                                }

                                Item { Layout.fillWidth: true }

                                UiControls.MhButton {
                                    compact: true
                                    subtleStyle: true
                                    text: "全部 →"
                                    onClicked: dashRoot.navigateRequested(1)
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                ColumnLayout {
                                    visible: controller.proxyGroupModel.count === 0
                                    anchors.centerIn: parent
                                    width: Math.max(120, parent.width - 16)
                                    spacing: 8

                                    Text {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.WordWrap
                                        text: String(controller.proxyApiError || "").length > 0
                                            ? controller.proxyApiError
                                            : "核心启动或连上旁路由 API 后显示策略组"
                                        color: String(controller.proxyApiError || "").length > 0 ? theme.danger : theme.faint
                                        font.pixelSize: theme.fontSizeCaption
                                    }

                                    UiControls.MhButton {
                                        visible: String(controller.proxyApiError || "").length > 0
                                        Layout.alignment: Qt.AlignHCenter
                                        compact: true
                                        tonalStyle: true
                                        text: "填写 API Secret"
                                        onClicked: dashRoot.navigateRequested(3)
                                    }
                                }

                                ListView {
                                    anchors.fill: parent
                                    clip: true
                                    model: controller.proxyGroupModel
                                    spacing: 6
                                    delegate: Rectangle {
                                        id: pgRow
                                        visible: index < 5
                                        width: ListView.view ? ListView.view.width : 0
                                        height: index < 5 ? 34 : 0
                                        radius: theme.rounded ? 10 : 0
                                        color: pgMouse.containsMouse ? theme.hover : theme.cardSurface
                                        border.width: 1
                                        border.color: pgMouse.containsMouse ? theme.accent : theme.softBorder

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Rectangle {
                                                Layout.preferredWidth: 22
                                                Layout.preferredHeight: 22
                                                radius: 11
                                                color: theme.tonalContainer

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: model.monogram || "P"
                                                    color: theme.accent
                                                    font.pixelSize: theme.fontSizeCaption
                                                    font.weight: Font.Bold
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: model.name || ""
                                                color: theme.text
                                                font.pixelSize: theme.fontSizeSmall
                                                font.weight: Font.Medium
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.maximumWidth: 115
                                                text: model.current || "-"
                                                color: theme.accent
                                                font.pixelSize: theme.fontSizeCaption
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            id: pgMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                controller.selectProxyGroup(model.name)
                                                dashRoot.navigateRequested(1)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
