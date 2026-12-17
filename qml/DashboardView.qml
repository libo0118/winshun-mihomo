import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Shapes

Item {
    id: dashRoot

    readonly property var profSummary: controller.selectedProfileSummary || ({})
    readonly property real profUsedRatio: {
        const raw = Number(profSummary.usedPercent !== undefined ? profSummary.usedPercent : 0)
        if (!isFinite(raw) || raw <= 0) return 0.0
        return Math.max(0.0, Math.min(1.0, raw > 1.0 ? (raw / 100.0) : raw))
    }
    readonly property int profUsedPctInt: Math.round(profUsedRatio * 100)

    readonly property string cookie12Svg: "M 97.50 50.00 C 97.50 51.89 94.69 53.97 93.13 55.68 C 91.57 57.38 88.64 58.40 88.15 60.22 C 87.66 62.05 89.69 64.39 90.19 66.65 C 90.69 68.90 92.08 72.11 91.14 73.75 C 90.19 75.39 86.71 75.78 84.51 76.48 C 82.31 77.18 79.27 76.59 77.93 77.93 C 76.59 79.27 77.18 82.31 76.48 84.51 C 75.78 86.71 75.39 90.19 73.75 91.14 C 72.11 92.08 68.90 90.69 66.65 90.19 C 64.39 89.69 62.05 87.66 60.22 88.15 C 58.40 88.64 57.38 91.57 55.68 93.13 C 53.97 94.69 51.89 97.50 50.00 97.50 C 48.11 97.50 46.03 94.69 44.32 93.13 C 42.62 91.57 41.60 88.64 39.78 88.15 C 37.95 87.66 35.61 89.69 33.35 90.19 C 31.10 90.69 27.89 92.08 26.25 91.14 C 24.61 90.19 24.22 86.71 23.52 84.51 C 22.82 82.31 23.41 79.27 22.07 77.93 C 20.73 76.59 17.69 77.18 15.49 76.48 C 13.29 75.78 9.81 75.39 8.86 73.75 C 7.92 72.11 9.31 68.90 9.81 66.65 C 10.31 64.39 12.34 62.05 11.85 60.22 C 11.36 58.40 8.43 57.38 6.87 55.68 C 5.31 53.97 2.50 51.89 2.50 50.00 C 2.50 48.11 5.31 46.03 6.87 44.32 C 8.43 42.62 11.36 41.60 11.85 39.78 C 12.34 37.95 10.31 35.61 9.81 33.35 C 9.31 31.10 7.92 27.89 8.86 26.25 C 9.81 24.61 13.29 24.22 15.49 23.52 C 17.69 22.82 20.73 23.41 22.07 22.07 C 23.41 20.73 22.82 17.69 23.52 15.49 C 24.22 13.29 24.61 9.81 26.25 8.86 C 27.89 7.92 31.10 9.31 33.35 9.81 C 35.61 10.31 37.95 12.34 39.78 11.85 C 41.60 11.36 42.62 8.43 44.32 6.87 C 46.03 5.31 48.11 2.50 50.00 2.50 C 51.89 2.50 53.97 5.31 55.68 6.87 C 57.38 8.43 58.40 11.36 60.22 11.85 C 62.05 12.34 64.39 10.31 66.65 9.81 C 68.90 9.31 72.11 7.92 73.75 8.86 C 75.39 9.81 75.78 13.29 76.48 15.49 C 77.18 17.69 76.59 20.73 77.93 22.07 C 79.27 23.41 82.31 22.82 84.51 23.52 C 86.71 24.22 90.19 24.61 91.14 26.25 C 92.08 27.89 90.69 31.10 90.19 33.35 C 89.69 35.61 87.66 37.95 88.15 39.78 C 88.64 41.60 91.57 42.62 93.13 44.32 C 94.69 46.03 97.50 48.11 97.50 50.00 Z"

    function handleEscape() {
        if (liveStatusPopup.visible) {
            liveStatusPopup.close()
        }
    }

    function shortTierName(tier) {
        const t = String(tier || "")
        if (t === "l1_gateway_standby") return "L1 旁路由"
        if (t === "l2_lan_relay_tun") return "L2 接力"
        if (t === "l2_lan_system_proxy") return "L2 代理"
        if (t === "l2_lan_standby") return "L2 待机"
        if (t === "l3_local_tun" || t === "forced_local_tun") return "L3 本机"
        if (t === "l3_local_proxy") return "L3 代理"
        if (t === "forced_standby") return "强制待机"
        if (t === "no_network") return "无网络"
        return "待机"
    }

    function liveStatusDotColor() {
        if (String(controller.proxyApiError || "").length > 0) return theme.delayBad
        if (controller.proxyActive || controller.activeTier === "l1_gateway_standby") return theme.delayGood
        if (controller.activeTier === "no_network") return theme.delayWarn
        return theme.faint
    }

    function latencyText(ms) {
        if (ms > 0) return ms + " ms"
        if (ms === 0) return "超时"
        return "--"
    }

    function latencyColor(ms) {
        if (ms < 0) return theme.faint
        if (ms === 0 || ms >= 600) return theme.delayBad
        if (ms <= 260) return theme.delayGood
        return theme.delayWarn
    }

    function sourceShortLabel() {
        const s = String(controller.effectiveProxySource || "")
        if (s === "gateway") return "旁路由"
        if (s === "local_live") return "本机"
        if (s === "local_preview") return "预览"
        return ""
    }

    readonly property int gap: 12
    readonly property int padH: 22
    readonly property int gridW: Math.max(600, Math.floor(dashRoot.width - padH * 2))
    readonly property int colW: Math.floor((gridW - gap * 3) / 4)
    readonly property int span2W: colW * 2 + gap
    readonly property int r4LeftW: Math.floor((gridW - gap) * 0.60)
    readonly property int r4RightW: gridW - gap - r4LeftW

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // =====================================================================
        // 58px Clean Header Bar (Single Title + LiveStatus Pill + Refresh Icon)
        // =====================================================================
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 58

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: dashRoot.padH
                anchors.rightMargin: dashRoot.padH
                spacing: 10

                Text {
                    text: "仪表盘"
                    color: theme.text
                    font.pixelSize: theme.fontSizeTitle
                    font.weight: Font.Bold
                }

                Item { Layout.fillWidth: true }

                // FlClash LiveStatus Compact Pill Button
                Rectangle {
                    id: liveStatusBtn
                    implicitWidth: liveStatusRow.implicitWidth + 20
                    implicitHeight: 34
                    radius: theme.rounded ? 17 : 0
                    color: liveStatusMouse.containsMouse || liveStatusPopup.visible
                        ? theme.insetSurface : theme.surface
                    Behavior on color { ColorAnimation { duration: 90 } }

                    Row {
                        id: liveStatusRow
                        anchors.centerIn: parent
                        spacing: 7

                        Rectangle {
                            width: 7
                            height: 7
                            radius: 3.5
                            color: dashRoot.liveStatusDotColor()
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: dashRoot.shortTierName(controller.activeTier)
                            color: theme.text
                            font.pixelSize: theme.fontSizeSmall
                            font.weight: Font.Bold
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        MhIcon {
                            name: "chevron_down"
                            size: 14
                            color: theme.subtext
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: liveStatusMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (liveStatusPopup.visible) liveStatusPopup.close()
                            else liveStatusPopup.open()
                        }
                    }
                }

                UiControls.MhIconButton {
                    iconName: "refresh"
                    iconColor: theme.subtext
                    tonal: true
                    tooltip: "刷新状态 (F5)"
                    enabled: !controller.busy
                    onClicked: controller.refreshAllNow()
                }
            }
        }

        // =====================================================================
        // 4-Column FlClash Bento Grid
        // =====================================================================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: dashRoot.padH
            Layout.rightMargin: dashRoot.padH
            Layout.bottomMargin: 18
            spacing: dashRoot.gap

            // -----------------------------------------------------------------
            // Row 1 (156px): Hero Status Card (2) + Upload (1) + Download (1)
            // -----------------------------------------------------------------
            Row {
                Layout.fillWidth: true
                height: 156
                spacing: dashRoot.gap

                // Hero Status Card (2 cols)
                UiControls.MhCard {
                    width: dashRoot.span2W
                    height: 156
                    elevated: true
                    customRadius: 24

                    // Clipped decorative 12-lobe watermark layer
                    Item {
                        anchors.fill: parent
                        clip: true

                        Shape {
                            width: 100
                            height: 100
                            x: parent.width - 150
                            y: -48
                            preferredRendererType: controller.hardwareAccelerated ? Shape.CurveRenderer : Shape.GeometryRenderer
                            transform: Scale { xScale: 2.2; yScale: 2.2 }

                            ShapePath {
                                strokeColor: "transparent"
                                strokeWidth: 0
                                fillColor: theme.withAlpha(theme.accent, theme.dark ? 0.12 : 0.08)
                                PathSvg { path: dashRoot.cookie12Svg }
                            }
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 20
                        anchors.rightMargin: 20
                        anchors.topMargin: 16
                        anchors.bottomMargin: 16
                        spacing: 14

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 6

                            // Top label + status pill
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                MhIcon {
                                    name: "shield"
                                    size: 16
                                    color: theme.subtext
                                }

                                Text {
                                    text: "状态"
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeSmall
                                    font.weight: Font.Bold
                                }

                                UiControls.MhBadge {
                                    labelText: controller.activeTierBadge || "未启用"
                                    dotColor: dashRoot.liveStatusDotColor()
                                    bgColor: theme.cardSurface
                                    textColor: theme.text
                                    boldText: true
                                    badgeHeight: 22
                                }
                            }

                            // Hero main address / status
                            Text {
                                Layout.fillWidth: true
                                Layout.topMargin: 2
                                text: controller.heroAddressText || "127.0.0.1:7890"
                                color: theme.text
                                font.pixelSize: theme.fontSizeHero
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }

                            Item { Layout.fillHeight: true }

                            // Bottom 2-column plain metadata (no nested boxes)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 24

                                ColumnLayout {
                                    spacing: 2
                                    Text {
                                        text: "运行时长"
                                        color: theme.faint
                                        font.pixelSize: theme.fontSizeCaption
                                    }
                                    Text {
                                        text: controller.uptimeText || "00:00:00"
                                        color: theme.text
                                        font.pixelSize: theme.fontSizeBody
                                        font.weight: Font.Bold
                                        font.family: "Consolas"
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        text: "当前链路"
                                        color: theme.faint
                                        font.pixelSize: theme.fontSizeCaption
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: controller.heroSubtitleText || "等待自适应检测"
                                        color: theme.text
                                        font.pixelSize: theme.fontSizeSmall
                                        font.weight: Font.Bold
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        // Signature 80px 9-lobe Scalloped Vector FAB
                        UiControls.MhScallopedFab {
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 80
                            implicitHeight: 80
                            active: controller.proxyActive
                            busy: controller.busy
                            onClicked: controller.togglePrimaryRun()
                        }
                    }
                }

                // Upload Speed Card (1 col)
                UiControls.MhCard {
                    width: dashRoot.colW
                    height: 156
                    elevated: true
                    customRadius: 24

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        anchors.topMargin: 14
                        anchors.bottomMargin: 10
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            MhIcon { name: "up"; size: 15; color: theme.chartUpload }
                            Text {
                                text: "上传"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeSmall
                                font.weight: Font.Bold
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: controller.peakUpSpeedText || "0 B/s"
                                color: theme.faint
                                font.pixelSize: theme.fontSizeCaption
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            text: controller.upSpeedText || "0 B/s"
                            color: theme.text
                            font.pixelSize: 20
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "总计 " + (controller.totalUpText || "0 B")
                            color: theme.faint
                            font.pixelSize: theme.fontSizeCaption
                            elide: Text.ElideRight
                        }

                        Item { Layout.fillHeight: true }

                        UiControls.MhSparklineCanvas {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 46
                            values: controller.upHistory
                            strokeColor: theme.chartUpload
                        }
                    }
                }

                // Download Speed Card (1 col)
                UiControls.MhCard {
                    width: dashRoot.colW
                    height: 156
                    elevated: true
                    customRadius: 24

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        anchors.topMargin: 14
                        anchors.bottomMargin: 10
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            MhIcon { name: "down"; size: 15; color: theme.chartDownload }
                            Text {
                                text: "下载"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeSmall
                                font.weight: Font.Bold
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: controller.peakDownSpeedText || "0 B/s"
                                color: theme.faint
                                font.pixelSize: theme.fontSizeCaption
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            text: controller.downSpeedText || "0 B/s"
                            color: theme.text
                            font.pixelSize: 20
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "总计 " + (controller.totalDownText || "0 B")
                            color: theme.faint
                            font.pixelSize: theme.fontSizeCaption
                            elide: Text.ElideRight
                        }

                        Item { Layout.fillHeight: true }

                        UiControls.MhSparklineCanvas {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 46
                            values: controller.downHistory
                            strokeColor: theme.chartDownload
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // Row 2 (56px): Outbound Mode (2) + System Proxy (1) + TUN (1)
            // -----------------------------------------------------------------
            Row {
                Layout.fillWidth: true
                height: 56
                spacing: dashRoot.gap

                UiControls.MhCard {
                    width: dashRoot.span2W
                    height: 56
                    elevated: true
                    customRadius: 22

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 10
                        spacing: 10

                        MhIcon { name: "mode"; size: 17; color: theme.subtext }

                        Text {
                            text: "出站"
                            color: theme.text
                            font.pixelSize: theme.fontSizeBody
                            font.weight: Font.Bold
                        }

                        Item { Layout.fillWidth: true }

                        UiControls.MhSegmentedBar {
                            Layout.preferredWidth: Math.min(270, Math.floor(dashRoot.span2W * 0.62))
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

                UiControls.MhCard {
                    width: dashRoot.colW
                    height: 56
                    elevated: true
                    customRadius: 22

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 14
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: "系统代理"
                            color: theme.text
                            font.pixelSize: theme.fontSizeBody
                            font.weight: Font.Bold
                            elide: Text.ElideRight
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

                UiControls.MhCard {
                    width: dashRoot.colW
                    height: 56
                    elevated: true
                    customRadius: 22

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 14
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: "TUN 接管"
                            color: theme.text
                            font.pixelSize: theme.fontSizeBody
                            font.weight: Font.Bold
                            elide: Text.ElideRight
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

            // -----------------------------------------------------------------
            // Row 3 (136px): Profile + Intranet IP + Connectivity + Memory
            // -----------------------------------------------------------------
            Row {
                Layout.fillWidth: true
                height: 136
                spacing: dashRoot.gap

                // Card 1: Active Profile + Wavy Progress
                UiControls.MhCard {
                    width: dashRoot.colW
                    height: 136
                    elevated: true
                    customRadius: 24

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 14
                        anchors.topMargin: 13
                        anchors.bottomMargin: 13
                        spacing: 5

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            MhIcon { name: "profiles"; size: 15; color: theme.subtext }
                            Text {
                                Layout.fillWidth: true
                                text: "配置"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeSmall
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }
                            UiControls.MhIconButton {
                                iconName: "refresh"
                                iconSize: 14
                                size: 26
                                iconColor: theme.subtext
                                tooltip: "更新订阅"
                                enabled: !controller.busy && controller.selectedProfileId.length > 0
                                onClicked: controller.updateProfileSubscription(controller.selectedProfileId)
                            }
                            UiControls.MhIconButton {
                                iconName: "chevron_right"
                                iconSize: 14
                                size: 26
                                iconColor: theme.subtext
                                tooltip: "配置管理"
                                onClicked: controller.openPage(2)
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: String(dashRoot.profSummary.name || "未导入配置")
                            color: theme.text
                            font.pixelSize: theme.fontSizeBody
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: String(dashRoot.profSummary.expireText || "--")
                                color: theme.faint
                                font.pixelSize: theme.fontSizeCaption
                                elide: Text.ElideRight
                            }
                            Text {
                                text: dashRoot.profUsedPctInt + "%"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeCaption
                                font.weight: Font.Bold
                            }
                        }

                        Item { Layout.fillHeight: true }

                        UiControls.MhWavyProgress {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 12
                            value: dashRoot.profUsedRatio
                            activeColor: theme.accentFill
                            trackColor: theme.insetSurface
                        }

                        Text {
                            Layout.fillWidth: true
                            text: String(dashRoot.profSummary.usageText || "前往导入订阅")
                            color: theme.faint
                            font.pixelSize: theme.fontSizeCaption
                            elide: Text.ElideRight
                        }
                    }
                }

                // Card 2: Intranet Address (clean, zero nested boxes)
                UiControls.MhCard {
                    width: dashRoot.colW
                    height: 136
                    elevated: true
                    customRadius: 24

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 14
                        anchors.topMargin: 13
                        anchors.bottomMargin: 14
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            MhIcon { name: "wifi"; size: 15; color: theme.subtext }
                            Text {
                                Layout.fillWidth: true
                                text: "内网地址"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeSmall
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }
                            UiControls.MhIconButton {
                                iconName: "copy"
                                iconSize: 14
                                size: 26
                                iconColor: theme.subtext
                                tooltip: "复制内网 IP"
                                onClicked: controller.copyText(controller.intranetIp)
                            }
                        }

                        Item { Layout.fillHeight: true }

                        Text {
                            Layout.fillWidth: true
                            text: controller.intranetIp || "127.0.0.1"
                            color: theme.text
                            font.pixelSize: 18
                            font.weight: Font.Bold
                            font.family: "Consolas"
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "网关 " + (controller.activeGatewayText || "--")
                            color: theme.faint
                            font.pixelSize: theme.fontSizeCaption
                            font.family: "Consolas"
                            elide: Text.ElideRight
                        }
                    }
                }

                // Card 3: Connectivity (plain colored ms numbers, tap to test)
                UiControls.MhCard {
                    width: dashRoot.colW
                    height: 136
                    elevated: true
                    customRadius: 24

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        enabled: !controller.healthChecking
                        onClicked: controller.checkServiceHealthNow()
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 14
                        anchors.topMargin: 13
                        anchors.bottomMargin: 14
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            MhIcon { name: "bolt"; size: 15; color: theme.subtext }
                            Text {
                                Layout.fillWidth: true
                                text: "连通性"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeSmall
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }
                            UiControls.MhIconButton {
                                iconName: "refresh"
                                iconSize: 14
                                size: 26
                                iconColor: theme.subtext
                                tooltip: "重新测速"
                                enabled: !controller.healthChecking
                                onClicked: controller.checkServiceHealthNow()
                            }
                        }

                        Item { Layout.fillHeight: true }

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: "Google"
                                color: theme.text
                                font.pixelSize: theme.fontSizeSmall
                            }
                            Text {
                                text: controller.healthChecking ? "…" : dashRoot.latencyText(controller.antigravityLatencyMs)
                                color: dashRoot.latencyColor(controller.antigravityLatencyMs)
                                font.pixelSize: theme.fontSizeSmall
                                font.weight: Font.Bold
                                font.family: "Consolas"
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: "GitHub"
                                color: theme.text
                                font.pixelSize: theme.fontSizeSmall
                            }
                            Text {
                                text: controller.healthChecking ? "…" : dashRoot.latencyText(controller.githubLatencyMs)
                                color: dashRoot.latencyColor(controller.githubLatencyMs)
                                font.pixelSize: theme.fontSizeSmall
                                font.weight: Font.Bold
                                font.family: "Consolas"
                            }
                        }
                    }
                }

                // Card 4: Memory Footprint
                UiControls.MhCard {
                    width: dashRoot.colW
                    height: 136
                    elevated: true
                    customRadius: 24

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        anchors.topMargin: 13
                        anchors.bottomMargin: 14
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            MhIcon { name: "memory"; size: 15; color: theme.subtext }
                            Text {
                                Layout.fillWidth: true
                                text: "内存"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeSmall
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }
                        }

                        Item { Layout.fillHeight: true }

                        Text {
                            Layout.fillWidth: true
                            text: (controller.totalMemoryMb || 0).toFixed(1) + " MB"
                            color: theme.text
                            font.pixelSize: 19
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            id: memTrack
                            Layout.fillWidth: true
                            Layout.preferredHeight: 6
                            radius: theme.rounded ? 3 : 0
                            color: theme.insetSurface
                            clip: true

                            readonly property real totalVal: Math.max(0.1, controller.totalMemoryMb)
                            readonly property real appFrac: Math.min(1.0, Math.max(0.0, controller.appMemoryMb / totalVal))
                            readonly property real coreFrac: Math.min(1.0 - appFrac, Math.max(0.0, controller.coreMemoryMb / totalVal))

                            Rectangle {
                                x: 0; y: 0; height: parent.height
                                width: Math.floor(parent.width * memTrack.appFrac)
                                color: theme.accentFill
                            }
                            Rectangle {
                                x: Math.floor(parent.width * memTrack.appFrac); y: 0; height: parent.height
                                width: Math.floor(parent.width * memTrack.coreFrac)
                                color: theme.chartDownload
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "UI " + (controller.appMemoryMb || 0).toFixed(0) + "M · 内核 " + (controller.coreMemoryMb || 0).toFixed(0) + "M"
                            color: theme.faint
                            font.pixelSize: theme.fontSizeCaption
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // Row 4 (Expanded, 3 : 2): Live Connections Table + Proxy Groups
            // -----------------------------------------------------------------
            Row {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 196
                spacing: dashRoot.gap

                // Left (60%): Zebra Live Connections Mini Table
                UiControls.MhCard {
                    width: dashRoot.r4LeftW
                    height: parent.height
                    elevated: true
                    customRadius: 24

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 14
                        anchors.topMargin: 14
                        anchors.bottomMargin: 14
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            MhIcon { name: "connections"; size: 16; color: theme.subtext }
                            Text {
                                text: "实时连接"
                                color: theme.text
                                font.pixelSize: theme.fontSizeSection
                                font.weight: Font.Bold
                            }
                            UiControls.MhBadge {
                                labelText: String(controller.connectionCount)
                                bgColor: theme.cardSurface
                                textColor: theme.subtext
                                boldText: true
                                badgeHeight: 20
                                horizontalPad: 7
                            }
                            Item { Layout.fillWidth: true }
                            UiControls.MhIconButton {
                                iconName: "chevron_right"
                                iconSize: 15
                                size: 28
                                iconColor: theme.subtext
                                tooltip: "查看全部连接"
                                onClicked: controller.openPage(3)
                            }
                        }

                        // Compact Table Header (no horizontal rule clutter)
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 8
                            Layout.rightMargin: 8
                            spacing: 8

                            Text { Layout.preferredWidth: 96; text: "进程"; color: theme.faint; font.pixelSize: theme.fontSizeCaption }
                            Text { Layout.fillWidth: true; text: "目标主机"; color: theme.faint; font.pixelSize: theme.fontSizeCaption }
                            Text { Layout.preferredWidth: 108; text: "链路"; color: theme.faint; font.pixelSize: theme.fontSizeCaption }
                            Text { Layout.preferredWidth: 68; horizontalAlignment: Text.AlignRight; text: "流量"; color: theme.faint; font.pixelSize: theme.fontSizeCaption }
                        }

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
                                    ? "当前暂无活跃连接"
                                    : (controller.hasGatewaySource
                                        ? (String(controller.proxyApiError || "").length > 0
                                            ? controller.proxyApiError
                                            : "旁路由托管中，暂无活跃连接")
                                        : "代理未运行")
                                color: theme.faint
                                font.pixelSize: theme.fontSizeSmall
                            }

                            ListView {
                                anchors.fill: parent
                                clip: true
                                reuseItems: true
                                model: controller.connectionModel
                                spacing: 2
                                delegate: Rectangle {
                                    width: ListView.view ? ListView.view.width : 0
                                    height: 32
                                    radius: theme.rounded ? 10 : 0
                                    color: index % 2 === 1 ? theme.cardSurface : "transparent"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        spacing: 8

                                        Text {
                                            Layout.preferredWidth: 96
                                            text: model.processName || "-"
                                            color: theme.text
                                            font.pixelSize: theme.fontSizeCaption
                                            font.weight: Font.Bold
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: model.host || "-"
                                            color: theme.subtext
                                            font.pixelSize: theme.fontSizeCaption
                                            font.family: "Consolas"
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.preferredWidth: 108
                                            text: model.chains || "-"
                                            color: theme.subtext
                                            font.pixelSize: theme.fontSizeCaption
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.preferredWidth: 68
                                            horizontalAlignment: Text.AlignRight
                                            text: model.downloadText || "0 B"
                                            color: theme.faint
                                            font.pixelSize: theme.fontSizeCaption
                                            font.family: "Consolas"
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: controller.openPage(3)
                                    }
                                }
                            }
                        }
                    }
                }

                // Right (40%): Proxy Groups Shortcut List
                UiControls.MhCard {
                    width: dashRoot.r4RightW
                    height: parent.height
                    elevated: true
                    customRadius: 24

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 14
                        anchors.topMargin: 14
                        anchors.bottomMargin: 14
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            MhIcon { name: "proxies"; size: 16; color: theme.subtext }
                            Text {
                                text: "代理组"
                                color: theme.text
                                font.pixelSize: theme.fontSizeSection
                                font.weight: Font.Bold
                            }
                            UiControls.MhBadge {
                                labelText: String(controller.proxyGroupCount)
                                bgColor: theme.cardSurface
                                textColor: theme.subtext
                                boldText: true
                                badgeHeight: 20
                                horizontalPad: 7
                            }
                            Text {
                                visible: dashRoot.sourceShortLabel().length > 0
                                text: dashRoot.sourceShortLabel()
                                color: theme.faint
                                font.pixelSize: theme.fontSizeCaption
                            }
                            Item { Layout.fillWidth: true }
                            UiControls.MhIconButton {
                                iconName: "chevron_right"
                                iconSize: 15
                                size: 28
                                iconColor: theme.subtext
                                tooltip: "全部代理组"
                                onClicked: controller.openPage(1)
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
                                        : "暂无策略组"
                                    color: String(controller.proxyApiError || "").length > 0 ? theme.delayBad : theme.faint
                                    font.pixelSize: theme.fontSizeSmall
                                }

                                UiControls.MhButton {
                                    visible: String(controller.proxyApiError || "").length > 0
                                    Layout.alignment: Qt.AlignHCenter
                                    compact: true
                                    tonalStyle: true
                                    text: "去填密钥"
                                    onClicked: controller.openPage(4, "adaptive")
                                }
                            }

                            ListView {
                                anchors.fill: parent
                                clip: true
                                reuseItems: true
                                model: controller.proxyGroupModel
                                spacing: 6
                                delegate: Rectangle {
                                    id: pgRow
                                    width: ListView.view ? ListView.view.width : 0
                                    height: 39
                                    radius: theme.rounded ? 14 : 0
                                    color: pgMouse.containsMouse ? theme.insetSurface : theme.cardSurface
                                    Behavior on color { ColorAnimation { duration: 90 } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 12
                                        spacing: 9

                                        Rectangle {
                                            Layout.preferredWidth: 24
                                            Layout.preferredHeight: 24
                                            radius: theme.rounded ? 8 : 0
                                            color: theme.surface

                                            Text {
                                                anchors.centerIn: parent
                                                text: model.monogram || "P"
                                                color: theme.text
                                                font.pixelSize: theme.fontSizeCaption
                                                font.weight: Font.Bold
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: model.name || ""
                                            color: theme.text
                                            font.pixelSize: theme.fontSizeSmall
                                            font.weight: Font.Bold
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.maximumWidth: 112
                                            text: model.current || "-"
                                            color: theme.subtext
                                            font.pixelSize: theme.fontSizeCaption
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
                                            controller.openPage(1)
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

    // =========================================================================
    // LiveStatus Floating Card Popup (308px, FlClash-inspired)
    // =========================================================================
    Popup {
        id: liveStatusPopup
        x: Math.max(12, Math.floor(dashRoot.width - width - 22))
        y: 54
        width: 308
        padding: 16
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: UiControls.MhCard {
            elevated: true
            customRadius: 20
            color: theme.surface
        }

        contentItem: ColumnLayout {
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 8
                    Layout.preferredHeight: 8
                    radius: 4
                    color: dashRoot.liveStatusDotColor()
                }

                Text {
                    Layout.fillWidth: true
                    text: controller.activeTierBadge || "自适应引擎"
                    color: theme.text
                    font.pixelSize: theme.fontSizeSection
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                }

                UiControls.MhIconButton {
                    iconName: "refresh"
                    iconSize: 15
                    size: 28
                    tonal: true
                    iconColor: theme.subtext
                    tooltip: "立即探测"
                    enabled: !controller.busy && !controller.adaptiveProbing
                    onClicked: controller.triggerAdaptiveCheckNow(true)
                }
            }

            Text {
                Layout.fillWidth: true
                text: controller.adaptiveReason || "依据物理网卡自动选择最优代理层级"
                color: theme.subtext
                font.pixelSize: theme.fontSizeSmall
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }

            UiControls.MhSegmentedBar {
                Layout.fillWidth: true
                compact: true
                enabled: !controller.busy
                currentValue: controller.adaptiveOverride || "auto"
                options: [
                    { value: "auto", label: "自动" },
                    { value: "force_local", label: "本机 TUN" },
                    { value: "force_standby", label: "待机" }
                ]
                onActivated: (val) => controller.setAdaptiveOverride(val)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "网关 " + (controller.activeGatewayText || "--")
                    color: theme.faint
                    font.pixelSize: theme.fontSizeCaption
                    font.family: "Consolas"
                    elide: Text.ElideRight
                }

                UiControls.MhButton {
                    compact: true
                    tonalStyle: true
                    text: "自适应设置"
                    onClicked: {
                        liveStatusPopup.close()
                        controller.openPage(4, "adaptive")
                    }
                }
            }
        }
    }
}
