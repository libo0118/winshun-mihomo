import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: toolsRoot

    Component.onDestruction: controller.setDialogOpen(false)

    readonly property string subpage: String(controller.toolsSubpage || "")

    // Adaptive settings local edit state
    property bool enabledVal: true
    property string l2ActionVal: "relay_tun"
    property bool l3TunVal: true
    property bool l3SysProxyVal: false
    property bool flushDnsVal: true
    property bool easytierCoexistVal: true
    property string tunStackVal: "mixed"
    property string customYamlVal: ""
    property var anchorsList: []
    property int anchorSecretFocusCount: 0
    property bool advancedExpanded: false
    property string logLevelFilter: "all"

    readonly property var netInfo: controller.detectedNetworkInfo || ({})
    readonly property var netInterfaces: Array.isArray(netInfo.interfaces) ? netInfo.interfaces : []
    readonly property var netProbes: Array.isArray(netInfo.probes) ? netInfo.probes : []

    function handleEscape() {
        if (overrideYamlPopup.visible) {
            overrideYamlPopup.close()
            return true
        }
        if (toolsRoot.subpage.length > 0) {
            controller.toolsSubpage = ""
            return true
        }
        return false
    }

    function cloneAnchors(rawList) {
        const out = []
        if (!Array.isArray(rawList)) return out
        for (let i = 0; i < rawList.length; ++i) {
            const a = rawList[i] || ({})
            out.push({
                name: String(a.name || ""),
                host: String(a.host || ""),
                proxyPort: Number(a.proxyPort || 7890),
                apiPort: Number(a.apiPort || 9090),
                apiSecret: String(a.apiSecret || ""),
                gatewayMac: String(a.gatewayMac || ""),
                ssid: String(a.ssid || ""),
                enabled: a.enabled !== undefined ? Boolean(a.enabled) : true
            })
        }
        return out
    }

    function syncFromController() {
        const cfg = controller.adaptiveSettings || ({})
        enabledVal = cfg.enabled !== undefined ? Boolean(cfg.enabled) : true
        l2ActionVal = String(cfg.l2Action || "relay_tun")
        l3TunVal = cfg.l3TunEnabled !== undefined ? Boolean(cfg.l3TunEnabled) : true
        l3SysProxyVal = Boolean(cfg.l3SystemProxy)
        flushDnsVal = cfg.flushDnsOnSwitch !== undefined ? Boolean(cfg.flushDnsOnSwitch) : true
        easytierCoexistVal = cfg.easytierCoexist !== undefined ? Boolean(cfg.easytierCoexist) : true
        tunStackVal = String(cfg.tunStack || "mixed")
        customYamlVal = String(cfg.customOverrideYaml || "")
        anchorsList = cloneAnchors(cfg.sideRouters)

        timeoutField.text = String(cfg.probeTimeoutMs !== undefined ? cfg.probeTimeoutMs : 500)
        debounceField.text = String(cfg.debounceMs !== undefined ? cfg.debounceMs : 1500)
        mixedPortField.text = String(cfg.mixedPort !== undefined ? cfg.mixedPort : 7890)
        apiPortField.text = String(cfg.apiPort !== undefined ? cfg.apiPort : 19090)
        trustedMacsArea.text = String(cfg.trustedGatewayMacsText || "")
        trustedSsidsArea.text = String(cfg.trustedSsidsText || "")
        excludeCidrsArea.text = String(cfg.excludeCidrsText || "")
        bypassProcArea.text = String(cfg.bypassProcessesText || "")
        fakeIpArea.text = String(cfg.fakeIpFiltersText || "")
    }

    function buildMergedPayload() {
        const base = controller.adaptiveSettings || ({})
        const out = {}
        const keys = Object.keys(base)
        for (let i = 0; i < keys.length; ++i) {
            out[keys[i]] = base[keys[i]]
        }
        const tMs = parseInt(timeoutField.text.trim(), 10)
        const dMs = parseInt(debounceField.text.trim(), 10)
        const mp = parseInt(mixedPortField.text.trim(), 10)
        const ap = parseInt(apiPortField.text.trim(), 10)

        out.enabled = enabledVal
        out.l2Action = l2ActionVal
        out.l3TunEnabled = l3TunVal
        out.l3SystemProxy = l3SysProxyVal
        out.flushDnsOnSwitch = flushDnsVal
        out.easytierCoexist = easytierCoexistVal
        out.tunStack = tunStackVal
        out.probeTimeoutMs = isNaN(tMs) ? 500 : tMs
        out.debounceMs = isNaN(dMs) ? 1500 : dMs
        out.mixedPort = isNaN(mp) ? 7890 : mp
        out.apiPort = isNaN(ap) ? 19090 : ap
        out.sideRouters = cloneAnchors(anchorsList)
        out.trustedGatewayMacsText = trustedMacsArea.text
        out.trustedSsidsText = trustedSsidsArea.text
        out.excludeCidrsText = excludeCidrsArea.text
        out.bypassProcessesText = bypassProcArea.text
        out.fakeIpFiltersText = fakeIpArea.text
        out.customOverrideYaml = customYamlVal
        return out
    }

    function saveAllSettings() {
        controller.saveAdaptiveSettings(buildMergedPayload())
    }

    function addAnchor() {
        const host = newAnchorHost.text.trim()
        if (host.length === 0) return
        const name = newAnchorName.text.trim() || host
        const pPort = parseInt(newAnchorProxyPort.text.trim(), 10)
        const aPort = parseInt(newAnchorApiPort.text.trim(), 10)
        const next = cloneAnchors(anchorsList)
        next.push({
            name: name,
            host: host,
            proxyPort: isNaN(pPort) ? 7890 : pPort,
            apiPort: isNaN(aPort) ? 9090 : aPort,
            apiSecret: newAnchorSecret.text.trim(),
            gatewayMac: "",
            ssid: "",
            enabled: true
        })
        anchorsList = next
        newAnchorName.text = ""
        newAnchorHost.text = ""
        newAnchorProxyPort.text = "7890"
        newAnchorApiPort.text = "9090"
        newAnchorSecret.text = ""
        saveAllSettings()
    }

    function updateAnchorSecret(idx, secretText) {
        const next = cloneAnchors(anchorsList)
        if (idx >= 0 && idx < next.length) {
            next[idx].apiSecret = String(secretText || "").trim()
            anchorsList = next
            saveAllSettings()
        }
    }

    function toggleAnchorEnabled(idx, val) {
        const next = cloneAnchors(anchorsList)
        if (idx >= 0 && idx < next.length) {
            next[idx].enabled = val
            anchorsList = next
            saveAllSettings()
        }
    }

    function removeAnchor(idx) {
        const next = []
        for (let i = 0; i < anchorsList.length; ++i) {
            if (i !== idx) next.push(anchorsList[i])
        }
        anchorsList = next
        saveAllSettings()
    }

    function levelColor(level) {
        const l = String(level || "").toLowerCase()
        if (l === "error") return theme.delayBad
        if (l === "warn" || l === "warning") return theme.delayWarn
        if (l === "debug") return theme.faint
        return theme.accent
    }

    Component.onCompleted: syncFromController()

    Connections {
        target: controller
        function onAdaptiveChanged() {
            if (!timeoutField.activeFocus && !debounceField.activeFocus
                && !mixedPortField.activeFocus && !apiPortField.activeFocus
                && !newAnchorName.activeFocus && !newAnchorHost.activeFocus
                && !newAnchorProxyPort.activeFocus && !newAnchorApiPort.activeFocus
                && !newAnchorSecret.activeFocus && toolsRoot.anchorSecretFocusCount <= 0
                && !trustedMacsArea.fieldActiveFocus && !trustedSsidsArea.fieldActiveFocus
                && !excludeCidrsArea.fieldActiveFocus && !bypassProcArea.fieldActiveFocus
                && !fakeIpArea.fieldActiveFocus && !overrideYamlPopup.visible) {
                toolsRoot.syncFromController()
            }
        }
    }

    component ToolMenuRow: Item {
        id: menuRow
        property string iconName: ""
        property color iconColor: theme.subtext
        property string titleText: ""
        property string summaryText: ""
        property bool showChevron: true
        property bool clickable: true
        signal clicked()

        implicitHeight: 50

        Rectangle {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            radius: 12
            color: menuRow.clickable && rowMouse.containsMouse ? theme.hover : "transparent"
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            MhIcon {
                name: menuRow.iconName
                size: 18
                color: menuRow.iconColor
            }

            Text {
                Layout.fillWidth: true
                text: menuRow.titleText
                color: theme.text
                font.pixelSize: theme.fontSizeBody
                elide: Text.ElideRight
            }

            Text {
                visible: menuRow.summaryText.length > 0
                text: menuRow.summaryText
                color: theme.subtext
                font.pixelSize: theme.fontSizeSmall
                elide: Text.ElideRight
            }

            MhIcon {
                visible: menuRow.showChevron
                name: "chevron_right"
                size: 15
                color: theme.faint
            }
        }

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: menuRow.clickable
            cursorShape: menuRow.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: menuRow.clickable
            onClicked: menuRow.clicked()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // =====================================================================
        // 58px Autonomous View Header (adapts to home / subpage)
        // =====================================================================
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 58

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                spacing: 10

                UiControls.MhIconButton {
                    visible: toolsRoot.subpage.length > 0
                    iconName: "chevron_left"
                    tooltip: "返回"
                    onClicked: controller.toolsSubpage = ""
                }

                Text {
                    text: toolsRoot.subpage === "adaptive"
                        ? "智能自适应"
                        : (toolsRoot.subpage === "network"
                            ? "网络与内核设置"
                            : (toolsRoot.subpage === "logs" ? "运行日志" : "工具"))
                    color: theme.text
                    font.pixelSize: theme.fontSizeTitle
                    font.weight: Font.Bold
                }

                Item { Layout.fillWidth: true }

                // Adaptive subpage actions
                UiControls.MhButton {
                    visible: toolsRoot.subpage === "adaptive"
                    tonalStyle: true
                    compact: true
                    text: controller.adaptiveProbing ? "探测中…" : "立即探测"
                    enabled: !controller.busy && !controller.adaptiveProbing
                    onClicked: controller.triggerAdaptiveCheckNow(true)
                }

                UiControls.MhButton {
                    visible: toolsRoot.subpage === "adaptive" || toolsRoot.subpage === "network"
                    primaryStyle: true
                    compact: true
                    text: "保存"
                    enabled: !controller.busy
                    onClicked: toolsRoot.saveAllSettings()
                }

                // Logs subpage actions
                UiControls.MhSegmentedBar {
                    visible: toolsRoot.subpage === "logs"
                    compact: true
                    currentValue: toolsRoot.logLevelFilter
                    options: [
                        { value: "all", label: "全部" },
                        { value: "info", label: "INFO" },
                        { value: "warn", label: "WARN" },
                        { value: "error", label: "ERROR" }
                    ]
                    onActivated: (val) => { toolsRoot.logLevelFilter = val }
                }

                UiControls.MhIconButton {
                    visible: toolsRoot.subpage === "logs"
                    iconName: "trash"
                    dangerStyle: true
                    tooltip: "清空日志"
                    enabled: controller.logModel.count > 0
                    onClicked: controller.clearLogs()
                }
            }
        }

        // =====================================================================
        // Content Stack Area
        // =====================================================================
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // -----------------------------------------------------------------
            // 1. Tools Home Page (subpage === "")
            // -----------------------------------------------------------------
            ScrollView {
                id: homeScroll
                visible: toolsRoot.subpage === ""
                anchors.fill: parent
                contentWidth: availableWidth
                clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                Item {
                    width: homeScroll.availableWidth
                    implicitHeight: homeCol.implicitHeight + 24

                    ColumnLayout {
                        id: homeCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 22
                        anchors.rightMargin: 22
                        anchors.topMargin: 4
                        spacing: 18

                        // Group 1: Proxy & Adaptive
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.leftMargin: 6
                                text: "代理与自适应"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeSmall
                                font.weight: Font.Bold
                            }

                            UiControls.MhCard {
                                Layout.fillWidth: true
                                elevated: true
                                customRadius: 20
                                implicitHeight: grp1Col.implicitHeight

                                ColumnLayout {
                                    id: grp1Col
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    spacing: 0

                                    ToolMenuRow {
                                        Layout.fillWidth: true
                                        iconName: "shield"
                                        iconColor: theme.accent
                                        titleText: "智能自适应（L1 / L2 / L3）"
                                        summaryText: controller.activeTierBadge || "未启用"
                                        onClicked: controller.toolsSubpage = "adaptive"
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 46
                                        Layout.rightMargin: 16
                                        Layout.preferredHeight: 1
                                        color: theme.hairline
                                    }

                                    ToolMenuRow {
                                        Layout.fillWidth: true
                                        iconName: "router"
                                        iconColor: theme.accent
                                        titleText: "网络与内核设置"
                                        summaryText: {
                                            const cfg = controller.adaptiveSettings || ({})
                                            return String(cfg.mixedPort !== undefined ? cfg.mixedPort : 7890)
                                                + " · " + String(cfg.tunStack || "mixed")
                                        }
                                        onClicked: controller.toolsSubpage = "network"
                                    }
                                }
                            }
                        }

                        // Group 2: Diagnostics & Maintenance
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.leftMargin: 6
                                text: "诊断与维护"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeSmall
                                font.weight: Font.Bold
                            }

                            UiControls.MhCard {
                                Layout.fillWidth: true
                                elevated: true
                                customRadius: 20
                                implicitHeight: grp2Col.implicitHeight

                                ColumnLayout {
                                    id: grp2Col
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    spacing: 0

                                    ToolMenuRow {
                                        Layout.fillWidth: true
                                        iconName: "log"
                                        titleText: "运行日志"
                                        summaryText: controller.logModel.count + " 条"
                                        onClicked: controller.toolsSubpage = "logs"
                                    }

                                    Rectangle { Layout.fillWidth: true; Layout.leftMargin: 46; Layout.rightMargin: 16; Layout.preferredHeight: 1; color: theme.hairline }

                                    ToolMenuRow {
                                        Layout.fillWidth: true
                                        iconName: "refresh"
                                        titleText: "刷新 Windows DNS 缓存"
                                        summaryText: "立即执行"
                                        showChevron: false
                                        onClicked: controller.flushDnsNow()
                                    }

                                    Rectangle { Layout.fillWidth: true; Layout.leftMargin: 46; Layout.rightMargin: 16; Layout.preferredHeight: 1; color: theme.hairline }

                                    ToolMenuRow {
                                        Layout.fillWidth: true
                                        iconName: "folder"
                                        titleText: "打开数据目录"
                                        summaryText: "浏览"
                                        showChevron: false
                                        onClicked: controller.openDataDir()
                                    }

                                    Rectangle { Layout.fillWidth: true; Layout.leftMargin: 46; Layout.rightMargin: 16; Layout.preferredHeight: 1; color: theme.hairline }

                                    ToolMenuRow {
                                        Layout.fillWidth: true
                                        iconName: "info"
                                        titleText: "关于与内核信息"
                                        summaryText: "v" + controller.appVersion
                                            + " · " + (controller.coreVersionText || "Mihomo")
                                            + " · " + (controller.isElevated ? "管理员" : "标准权限")
                                        showChevron: false
                                        onClicked: controller.copyText(controller.dataDirPath)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // 2. Adaptive Subpage (subpage === "adaptive")
            // -----------------------------------------------------------------
            ScrollView {
                id: adaptiveScroll
                visible: toolsRoot.subpage === "adaptive"
                anchors.fill: parent
                contentWidth: availableWidth
                clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                Item {
                    width: adaptiveScroll.availableWidth
                    implicitHeight: adaptiveCol.implicitHeight + 28

                    ColumnLayout {
                        id: adaptiveCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 22
                        anchors.rightMargin: 22
                        anchors.topMargin: 4
                        spacing: 16

                        // Group 1: Core Adaptive Controls
                        UiControls.MhCard {
                            Layout.fillWidth: true
                            elevated: true
                            customRadius: 20
                            implicitHeight: corePolicyCol.implicitHeight

                            ColumnLayout {
                                id: corePolicyCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                // Enable toggle
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 50
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        spacing: 12
                                        Text {
                                            Layout.fillWidth: true
                                            text: "启用智能自适应"
                                            color: theme.text
                                            font.pixelSize: theme.fontSizeBody
                                        }
                                        Text {
                                            text: controller.activeTierBadge || "未启用"
                                            color: theme.accent
                                            font.pixelSize: theme.fontSizeSmall
                                            font.weight: Font.Bold
                                        }
                                        UiControls.MhSwitch {
                                            id: enabledSw
                                            onToggled: toolsRoot.enabledVal = checked
                                            Binding { target: enabledSw; property: "checked"; value: toolsRoot.enabledVal }
                                        }
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.leftMargin: 16; Layout.rightMargin: 16; Layout.preferredHeight: 1; color: theme.hairline }

                                // Manual Override
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 52
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        spacing: 12
                                        Text {
                                            Layout.fillWidth: true
                                            text: "运行模式覆写"
                                            color: theme.text
                                            font.pixelSize: theme.fontSizeBody
                                        }
                                        UiControls.MhSegmentedBar {
                                            compact: true
                                            currentValue: controller.adaptiveOverride
                                            options: [
                                                { value: "auto", label: "自动" },
                                                { value: "force_local", label: "本机 TUN" },
                                                { value: "force_standby", label: "待机" }
                                            ]
                                            onActivated: (val) => controller.setAdaptiveOverride(val)
                                        }
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.leftMargin: 16; Layout.rightMargin: 16; Layout.preferredHeight: 1; color: theme.hairline }

                                // L2 Policy
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 52
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        spacing: 12
                                        Text {
                                            Layout.fillWidth: true
                                            text: "L2 同网段旁路由策略"
                                            color: theme.text
                                            font.pixelSize: theme.fontSizeBody
                                        }
                                        UiControls.MhSegmentedBar {
                                            compact: true
                                            currentValue: toolsRoot.l2ActionVal
                                            options: [
                                                { value: "relay_tun", label: "TUN 接力" },
                                                { value: "system_proxy", label: "系统代理" },
                                                { value: "standby", label: "待机" }
                                            ]
                                            onActivated: (val) => { toolsRoot.l2ActionVal = val }
                                        }
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.leftMargin: 16; Layout.rightMargin: 16; Layout.preferredHeight: 1; color: theme.hairline }

                                // L3 defaults + Flush DNS
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 50
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        spacing: 16
                                        Text {
                                            Layout.fillWidth: true
                                            text: "L3 外网接管与切换清理"
                                            color: theme.text
                                            font.pixelSize: theme.fontSizeBody
                                        }
                                        UiControls.MhSwitch {
                                            id: l3TunSw
                                            text: "TUN"
                                            onToggled: toolsRoot.l3TunVal = checked
                                            Binding { target: l3TunSw; property: "checked"; value: toolsRoot.l3TunVal }
                                        }
                                        UiControls.MhSwitch {
                                            id: l3SysSw
                                            text: "系统代理"
                                            onToggled: toolsRoot.l3SysProxyVal = checked
                                            Binding { target: l3SysSw; property: "checked"; value: toolsRoot.l3SysProxyVal }
                                        }
                                        UiControls.MhSwitch {
                                            id: flushDnsSw
                                            text: "清 DNS"
                                            onToggled: toolsRoot.flushDnsVal = checked
                                            Binding { target: flushDnsSw; property: "checked"; value: toolsRoot.flushDnsVal }
                                        }
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.leftMargin: 16; Layout.rightMargin: 16; Layout.preferredHeight: 1; color: theme.hairline }

                                // Compact Probe Timeout / Debounce Row
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 52
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        spacing: 10

                                        Text {
                                            Layout.fillWidth: true
                                            text: "探测超时 / 防抖 (ms)"
                                            color: theme.text
                                            font.pixelSize: theme.fontSizeBody
                                        }

                                        UiControls.MhTextField {
                                            id: timeoutField
                                            Layout.preferredWidth: 78
                                            monoFont: true
                                            placeholderText: "500"
                                        }

                                        Text { text: "/"; color: theme.faint; font.pixelSize: theme.fontSizeSmall }

                                        UiControls.MhTextField {
                                            id: debounceField
                                            Layout.preferredWidth: 78
                                            monoFont: true
                                            placeholderText: "1500"
                                        }
                                    }
                                }
                            }
                        }

                        // Group 2: Side Router Anchors
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: 6
                                Layout.rightMargin: 6
                                Text {
                                    text: "旁路由锚点"
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeSmall
                                    font.weight: Font.Bold
                                }
                                Text {
                                    text: String(toolsRoot.anchorsList.length)
                                    color: theme.faint
                                    font.pixelSize: theme.fontSizeCaption
                                    font.family: "Consolas"
                                }
                                Item { Layout.fillWidth: true }
                            }

                            UiControls.MhCard {
                                Layout.fillWidth: true
                                elevated: true
                                customRadius: 20
                                implicitHeight: anchorsCol.implicitHeight

                                ColumnLayout {
                                    id: anchorsCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    spacing: 0

                                    Repeater {
                                        model: toolsRoot.anchorsList
                                        delegate: ColumnLayout {
                                            required property var modelData
                                            required property int index
                                            readonly property bool hasSecret: String(modelData.apiSecret || "").length > 0
                                            Layout.fillWidth: true
                                            spacing: 0

                                            Item {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 50

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 16
                                                    anchors.rightMargin: 12
                                                    spacing: 10

                                                    UiControls.MhCheckBox {
                                                        checked: Boolean(modelData.enabled)
                                                        onToggled: toolsRoot.toggleAnchorEnabled(index, checked)
                                                    }

                                                    Text {
                                                        Layout.preferredWidth: 112
                                                        text: String(modelData.name || "未命名")
                                                        color: theme.text
                                                        font.pixelSize: theme.fontSizeBody
                                                        font.weight: Font.Bold
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: String(modelData.host || "")
                                                            + ":" + Number(modelData.proxyPort || 7890)
                                                            + " / :" + Number(modelData.apiPort || 9090)
                                                        color: theme.subtext
                                                        font.pixelSize: theme.fontSizeCaption
                                                        font.family: "Consolas"
                                                        elide: Text.ElideRight
                                                    }

                                                    UiControls.MhTextField {
                                                        id: anchorSecretField
                                                        Layout.preferredWidth: 148
                                                        implicitHeight: 30
                                                        monoFont: true
                                                        echoMode: TextInput.Password
                                                        placeholderText: hasSecret ? "已配 Secret" : "API Secret"
                                                        text: String(modelData.apiSecret || "")
                                                        onActiveFocusChanged: {
                                                            toolsRoot.anchorSecretFocusCount += activeFocus ? 1 : -1
                                                            if (toolsRoot.anchorSecretFocusCount < 0) toolsRoot.anchorSecretFocusCount = 0
                                                        }
                                                        Keys.onReturnPressed: toolsRoot.updateAnchorSecret(index, anchorSecretField.text)
                                                        Keys.onEnterPressed: toolsRoot.updateAnchorSecret(index, anchorSecretField.text)
                                                    }

                                                    UiControls.MhIconButton {
                                                        iconName: "check"
                                                        iconColor: theme.accent
                                                        tooltip: "保存密钥"
                                                        enabled: !controller.busy
                                                        onClicked: toolsRoot.updateAnchorSecret(index, anchorSecretField.text)
                                                    }

                                                    UiControls.MhIconButton {
                                                        iconName: "trash"
                                                        dangerStyle: true
                                                        tooltip: "删除锚点"
                                                        onClicked: toolsRoot.removeAnchor(index)
                                                    }
                                                }
                                            }

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.leftMargin: 16
                                                Layout.rightMargin: 16
                                                Layout.preferredHeight: 1
                                                color: theme.hairline
                                            }
                                        }
                                    }

                                    // Add Anchor Row
                                    Item {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 54

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            anchors.rightMargin: 12
                                            spacing: 8

                                            UiControls.MhTextField {
                                                id: newAnchorName
                                                Layout.preferredWidth: 108
                                                placeholderText: "名称"
                                            }
                                            UiControls.MhTextField {
                                                id: newAnchorHost
                                                Layout.fillWidth: true
                                                monoFont: true
                                                placeholderText: "旁路由 IP"
                                            }
                                            UiControls.MhTextField {
                                                id: newAnchorProxyPort
                                                Layout.preferredWidth: 62
                                                monoFont: true
                                                text: "7890"
                                            }
                                            UiControls.MhTextField {
                                                id: newAnchorApiPort
                                                Layout.preferredWidth: 62
                                                monoFont: true
                                                text: "9090"
                                            }
                                            UiControls.MhTextField {
                                                id: newAnchorSecret
                                                Layout.preferredWidth: 126
                                                monoFont: true
                                                echoMode: TextInput.Password
                                                placeholderText: "Secret (可选)"
                                                Keys.onReturnPressed: toolsRoot.addAnchor()
                                                Keys.onEnterPressed: toolsRoot.addAnchor()
                                            }
                                            UiControls.MhIconButton {
                                                iconName: "plus"
                                                tonal: true
                                                tooltip: "添加锚点"
                                                enabled: newAnchorHost.text.trim().length > 0
                                                onClicked: toolsRoot.addAnchor()
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Group 3: Collapsible Advanced Coexistence & Trust Rules (Default Collapsed)
                        UiControls.MhCard {
                            Layout.fillWidth: true
                            elevated: true
                            customRadius: 20
                            implicitHeight: advCol.implicitHeight

                            ColumnLayout {
                                id: advCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 50

                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        anchors.topMargin: 3
                                        anchors.bottomMargin: 3
                                        radius: 12
                                        color: advToggleMouse.containsMouse ? theme.hover : "transparent"
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        spacing: 10

                                        MhIcon {
                                            name: "lock"
                                            size: 17
                                            color: theme.subtext
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: "高级共存与信任规则"
                                            color: theme.text
                                            font.pixelSize: theme.fontSizeBody
                                            font.weight: Font.Bold
                                        }

                                        Text {
                                            text: "网卡 " + toolsRoot.netInterfaces.length + " · 探测 " + toolsRoot.netProbes.length
                                            color: theme.subtext
                                            font.pixelSize: theme.fontSizeCaption
                                        }

                                        MhIcon {
                                            name: toolsRoot.advancedExpanded ? "chevron_down" : "chevron_right"
                                            size: 15
                                            color: theme.faint
                                        }
                                    }

                                    MouseArea {
                                        id: advToggleMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: toolsRoot.advancedExpanded = !toolsRoot.advancedExpanded
                                    }
                                }

                                ColumnLayout {
                                    visible: toolsRoot.advancedExpanded
                                    Layout.fillWidth: true
                                    spacing: 12

                                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.hairline }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 16
                                        Layout.rightMargin: 16
                                        Layout.bottomMargin: 16
                                        spacing: 12

                                        // EasyTier Coexist Toggle
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                Layout.fillWidth: true
                                                text: "EasyTier 双 TUN 共存保护"
                                                color: theme.text
                                                font.pixelSize: theme.fontSizeBody
                                            }
                                            UiControls.MhSwitch {
                                                id: coexistSw
                                                onToggled: toolsRoot.easytierCoexistVal = checked
                                                Binding { target: coexistSw; property: "checked"; value: toolsRoot.easytierCoexistVal }
                                            }
                                        }

                                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.hairline }

                                        // Physical Interfaces
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: "物理网卡"
                                                color: theme.subtext
                                                font.pixelSize: theme.fontSizeCaption
                                                font.weight: Font.Bold
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: toolsRoot.netInfo.checkedAt ? String(toolsRoot.netInfo.checkedAt) : ""
                                                color: theme.faint
                                                font.pixelSize: theme.fontSizeCaption
                                                font.family: "Consolas"
                                            }
                                        }

                                        Text {
                                            visible: toolsRoot.netInterfaces.length === 0
                                            text: "暂无物理网卡记录"
                                            color: theme.faint
                                            font.pixelSize: theme.fontSizeCaption
                                        }

                                        Repeater {
                                            model: toolsRoot.netInterfaces
                                            delegate: Rectangle {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                implicitHeight: 42
                                                radius: 10
                                                color: theme.cardSurface

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 12
                                                    anchors.rightMargin: 10
                                                    spacing: 8

                                                    Text {
                                                        text: String(modelData.friendlyName || "网卡")
                                                        color: modelData.isDefaultRoute ? theme.accent : theme.text
                                                        font.pixelSize: theme.fontSizeSmall
                                                        font.weight: modelData.isDefaultRoute ? Font.Bold : Font.Normal
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: String(modelData.localIpv4 || "-") + "/" + Number(modelData.prefixLength || 24)
                                                            + " · GW " + String(modelData.gatewayIpv4 || "-")
                                                            + (modelData.ssid ? (" · " + String(modelData.ssid)) : "")
                                                        color: theme.subtext
                                                        font.pixelSize: theme.fontSizeCaption
                                                        font.family: "Consolas"
                                                        elide: Text.ElideRight
                                                    }

                                                    UiControls.MhButton {
                                                        visible: String(modelData.gatewayMac || "").length > 0
                                                        compact: true
                                                        subtleStyle: true
                                                        text: "+ MAC"
                                                        onClicked: controller.addTrustedGatewayMac(String(modelData.gatewayMac))
                                                    }

                                                    UiControls.MhButton {
                                                        visible: String(modelData.ssid || "").length > 0
                                                        compact: true
                                                        subtleStyle: true
                                                        text: "+ SSID"
                                                        onClicked: controller.addTrustedSsid(String(modelData.ssid))
                                                    }
                                                }
                                            }
                                        }

                                        // Probe Results
                                        Text {
                                            visible: toolsRoot.netProbes.length > 0
                                            text: "旁路由探测明细"
                                            color: theme.subtext
                                            font.pixelSize: theme.fontSizeCaption
                                            font.weight: Font.Bold
                                        }

                                        Repeater {
                                            model: toolsRoot.netProbes
                                            delegate: Rectangle {
                                                required property var modelData
                                                readonly property bool ok: Boolean(modelData.proxyReachable)
                                                Layout.fillWidth: true
                                                implicitHeight: 36
                                                radius: 10
                                                color: theme.cardSurface

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 12
                                                    anchors.rightMargin: 12
                                                    spacing: 10

                                                    Text {
                                                        Layout.preferredWidth: 112
                                                        text: String(modelData.anchorName || modelData.host || "")
                                                        color: theme.text
                                                        font.pixelSize: theme.fontSizeSmall
                                                        font.weight: Font.Bold
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: String(modelData.host || "") + ":" + Number(modelData.proxyPort || 7890)
                                                            + (modelData.viaInterface ? (" · " + modelData.viaInterface) : "")
                                                        color: theme.subtext
                                                        font.pixelSize: theme.fontSizeCaption
                                                        font.family: "Consolas"
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        text: modelData.isDefaultGateway
                                                            ? "默认网关"
                                                            : (modelData.sameSubnet ? "同网段" : "跨网段")
                                                        color: modelData.sameSubnet ? theme.accent : theme.faint
                                                        font.pixelSize: theme.fontSizeCaption
                                                    }

                                                    Text {
                                                        text: ok
                                                            ? ("可达 " + (Number(modelData.latencyMs) >= 0 ? (modelData.latencyMs + "ms") : ""))
                                                            : "不可达"
                                                        color: ok ? theme.delayGood : theme.faint
                                                        font.pixelSize: theme.fontSizeCaption
                                                        font.weight: ok ? Font.Bold : Font.Normal
                                                    }
                                                }
                                            }
                                        }

                                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.hairline }

                                        // Trusted MAC & SSID
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 4
                                                Text { text: "信任网关 MAC"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                                UiControls.MhTextArea {
                                                    id: trustedMacsArea
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 72
                                                    placeholderText: "AA:BB:CC:DD:EE:FF"
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 4
                                                Text { text: "信任 Wi-Fi SSID"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                                UiControls.MhTextArea {
                                                    id: trustedSsidsArea
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 72
                                                    monoFont: false
                                                    placeholderText: "Home-WiFi-5G"
                                                }
                                            }
                                        }

                                        // EasyTier Exclude CIDRs / Processes / Fake-IP Filters
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 4
                                                Text { text: "排除网段 (CIDR)"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                                UiControls.MhTextArea {
                                                    id: excludeCidrsArea
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 88
                                                    placeholderText: "10.66.66.0/24"
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 4
                                                Text { text: "直连放行进程"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                                UiControls.MhTextArea {
                                                    id: bypassProcArea
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 88
                                                    placeholderText: "EasyTierPlugin.exe"
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 4
                                                Text { text: "Fake-IP 过滤"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                                UiControls.MhTextArea {
                                                    id: fakeIpArea
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 88
                                                    placeholderText: "*.lan"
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

            // -----------------------------------------------------------------
            // 3. Network & Core Settings Subpage (subpage === "network")
            // -----------------------------------------------------------------
            ScrollView {
                id: networkScroll
                visible: toolsRoot.subpage === "network"
                anchors.fill: parent
                contentWidth: availableWidth
                clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                Item {
                    width: networkScroll.availableWidth
                    implicitHeight: networkCol.implicitHeight + 28

                    ColumnLayout {
                        id: networkCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 22
                        anchors.rightMargin: 22
                        anchors.topMargin: 4
                        spacing: 16

                        UiControls.MhCard {
                            Layout.fillWidth: true
                            elevated: true
                            customRadius: 20
                            implicitHeight: netRowsCol.implicitHeight

                            ColumnLayout {
                                id: netRowsCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                // Mixed port
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 50
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        Text { Layout.fillWidth: true; text: "混合代理端口 (mixed-port)"; color: theme.text; font.pixelSize: theme.fontSizeBody }
                                        UiControls.MhTextField {
                                            id: mixedPortField
                                            Layout.preferredWidth: 100
                                            monoFont: true
                                            placeholderText: "7890"
                                        }
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.leftMargin: 16; Layout.rightMargin: 16; Layout.preferredHeight: 1; color: theme.hairline }

                                // API port
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 50
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        Text { Layout.fillWidth: true; text: "控制 API 端口"; color: theme.text; font.pixelSize: theme.fontSizeBody }
                                        UiControls.MhTextField {
                                            id: apiPortField
                                            Layout.preferredWidth: 100
                                            monoFont: true
                                            placeholderText: "19090"
                                        }
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.leftMargin: 16; Layout.rightMargin: 16; Layout.preferredHeight: 1; color: theme.hairline }

                                // TUN stack
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 52
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        Text { Layout.fillWidth: true; text: "TUN 协议栈"; color: theme.text; font.pixelSize: theme.fontSizeBody }
                                        UiControls.MhSegmentedBar {
                                            compact: true
                                            currentValue: toolsRoot.tunStackVal
                                            options: [
                                                { value: "mixed", label: "mixed" },
                                                { value: "gvisor", label: "gvisor" },
                                                { value: "system", label: "system" }
                                            ]
                                            onActivated: (val) => { toolsRoot.tunStackVal = val }
                                        }
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.leftMargin: 16; Layout.rightMargin: 16; Layout.preferredHeight: 1; color: theme.hairline }

                                // Allow LAN
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 50
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        Text { Layout.fillWidth: true; text: "允许局域网连接 (allow-lan)"; color: theme.text; font.pixelSize: theme.fontSizeBody }
                                        UiControls.MhSwitch {
                                            id: allowLanSw
                                            enabled: !controller.busy
                                            onToggled: controller.toggleAllowLan(checked)
                                            Binding { target: allowLanSw; property: "checked"; value: controller.allowLan }
                                        }
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.leftMargin: 16; Layout.rightMargin: 16; Layout.preferredHeight: 1; color: theme.hairline }

                                // Auto start adaptive
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 50
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        Text { Layout.fillWidth: true; text: "启动时自动运行自适应引擎"; color: theme.text; font.pixelSize: theme.fontSizeBody }
                                        UiControls.MhSwitch {
                                            id: autoStartSw
                                            enabled: !controller.busy
                                            onToggled: controller.setAutoStartAdaptive(checked)
                                            Binding { target: autoStartSw; property: "checked"; value: controller.autoStartAdaptive }
                                        }
                                    }
                                }

                                Rectangle { Layout.fillWidth: true; Layout.leftMargin: 16; Layout.rightMargin: 16; Layout.preferredHeight: 1; color: theme.hairline }

                                // Built-in optimizations summary
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 50
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        spacing: 12
                                        Text { text: "内置优化"; color: theme.text; font.pixelSize: theme.fontSizeBody }
                                        Item { Layout.fillWidth: true }
                                        Text {
                                            text: "unified-delay · tcp-concurrent · ipv6:false · memconservative"
                                            color: theme.subtext
                                            font.pixelSize: theme.fontSizeCaption
                                            font.family: "Consolas"
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }

                        // Custom Override YAML Entry Card
                        UiControls.MhCard {
                            Layout.fillWidth: true
                            elevated: true
                            customRadius: 20
                            implicitHeight: 52

                            ToolMenuRow {
                                anchors.fill: parent
                                iconName: "edit"
                                iconColor: theme.accent
                                titleText: "自定义覆写 YAML"
                                summaryText: toolsRoot.customYamlVal.trim().length > 0 ? "已配置" : "未配置"
                                onClicked: {
                                    overrideYamlArea.text = toolsRoot.customYamlVal
                                    overrideYamlPopup.open()
                                }
                            }
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // 4. Logs Subpage (subpage === "logs")
            // -----------------------------------------------------------------
            Item {
                visible: toolsRoot.subpage === "logs"
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                anchors.bottomMargin: 18

                UiControls.MhCard {
                    anchors.fill: parent
                    elevated: true
                    customRadius: 20

                    Item {
                        anchors.fill: parent
                        anchors.margins: 12

                        ColumnLayout {
                            visible: controller.logModel.count === 0
                            anchors.centerIn: parent
                            spacing: 8

                            MhIcon {
                                Layout.alignment: Qt.AlignHCenter
                                name: "log"
                                size: 28
                                color: theme.faint
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "暂无运行日志"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeSmall
                            }
                        }

                        ListView {
                            id: logListView
                            visible: controller.logModel.count > 0
                            anchors.fill: parent
                            clip: true
                            reuseItems: true
                            model: controller.logModel
                            spacing: 2
                            onCountChanged: if (count > 0) positionViewAtEnd()

                            ScrollBar.vertical: ScrollBar {
                                policy: ScrollBar.AsNeeded
                                width: 6
                            }

                            delegate: Rectangle {
                                readonly property string lvl: String(model.level || "info").toLowerCase()
                                readonly property bool passFilter: toolsRoot.logLevelFilter === "all"
                                    || lvl === toolsRoot.logLevelFilter
                                    || (toolsRoot.logLevelFilter === "warn" && lvl === "warning")

                                visible: passFilter
                                width: ListView.view ? Math.max(0, ListView.view.width - 8) : 0
                                height: passFilter ? (logRow.implicitHeight + 10) : 0
                                radius: 8
                                color: index % 2 === 0 ? theme.cardSurface : "transparent"

                                RowLayout {
                                    id: logRow
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Text {
                                        text: model.time || ""
                                        color: theme.faint
                                        font.pixelSize: theme.fontSizeCaption
                                        font.family: "Consolas"
                                    }

                                    Text {
                                        Layout.preferredWidth: 44
                                        text: String(model.level || "INFO").toUpperCase()
                                        color: toolsRoot.levelColor(model.level)
                                        font.pixelSize: theme.fontSizeCaption
                                        font.weight: Font.Bold
                                        font.family: "Consolas"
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
    }

    // =========================================================================
    // Custom Override YAML Modal Editor
    // =========================================================================
    Popup {
        id: overrideYamlPopup
        x: Math.max(16, Math.floor((toolsRoot.width - width) / 2))
        y: Math.max(16, Math.floor((toolsRoot.height - height) / 2))
        width: Math.max(360, Math.min(toolsRoot.width - 48, 720))
        height: Math.max(260, Math.min(toolsRoot.height - 44, 480))
        modal: true
        focus: true
        padding: 18
        closePolicy: Popup.CloseOnEscape

        onOpened: controller.setDialogOpen(true)
        onClosed: controller.setDialogOpen(false)

        background: UiControls.MhCard {
            elevated: true
            customRadius: 20
            border.width: 1
            border.color: theme.hairline
        }

        contentItem: ColumnLayout {
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "自定义覆写 YAML"
                    color: theme.text
                    font.pixelSize: theme.fontSizeSection
                    font.weight: Font.Bold
                }

                UiControls.MhIconButton {
                    iconName: "close"
                    tooltip: "关闭"
                    onClicked: overrideYamlPopup.close()
                }
            }

            UiControls.MhTextArea {
                id: overrideYamlArea
                Layout.fillWidth: true
                Layout.fillHeight: true
                monoFont: true
                placeholderText: "# 追加合并到运行时配置的 YAML 片段"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                UiControls.MhButton {
                    subtleStyle: true
                    text: "清空"
                    onClicked: overrideYamlArea.text = ""
                }

                Item { Layout.fillWidth: true }

                UiControls.MhButton {
                    subtleStyle: true
                    text: "取消"
                    onClicked: overrideYamlPopup.close()
                }

                UiControls.MhButton {
                    primaryStyle: true
                    text: "保存"
                    enabled: !controller.busy
                    onClicked: {
                        toolsRoot.customYamlVal = overrideYamlArea.text
                        toolsRoot.saveAllSettings()
                        overrideYamlPopup.close()
                    }
                }
            }
        }
    }
}
