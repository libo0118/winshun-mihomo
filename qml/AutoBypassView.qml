import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: abRoot

    property bool enabledVal: true
    property string l2ActionVal: "relay_tun"
    property bool l3TunVal: true
    property bool l3SysProxyVal: false
    property bool flushDnsVal: true
    property bool easytierCoexistVal: true
    property var anchorsList: []
    property int anchorSecretFocusCount: 0

    readonly property var netInfo: controller.detectedNetworkInfo || ({})
    readonly property var netInterfaces: Array.isArray(netInfo.interfaces) ? netInfo.interfaces : []
    readonly property var netProbes: Array.isArray(netInfo.probes) ? netInfo.probes : []

    readonly property bool isL1Active: controller.activeTier === "l1_gateway_standby"
    readonly property bool isL2Active: controller.activeTier === "l2_lan_relay_tun"
        || controller.activeTier === "l2_lan_system_proxy"
        || controller.activeTier === "l2_lan_standby"
    readonly property bool isL3Active: controller.activeTier === "l3_local_tun"
        || controller.activeTier === "l3_local_proxy"
        || controller.activeTier === "forced_local_tun"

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
        anchorsList = cloneAnchors(cfg.sideRouters)

        timeoutField.text = String(cfg.probeTimeoutMs !== undefined ? cfg.probeTimeoutMs : 500)
        debounceField.text = String(cfg.debounceMs !== undefined ? cfg.debounceMs : 1500)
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
        out.enabled = enabledVal
        out.l2Action = l2ActionVal
        out.l3TunEnabled = l3TunVal
        out.l3SystemProxy = l3SysProxyVal
        out.flushDnsOnSwitch = flushDnsVal
        out.easytierCoexist = easytierCoexistVal
        out.probeTimeoutMs = isNaN(tMs) ? 500 : tMs
        out.debounceMs = isNaN(dMs) ? 1500 : dMs
        out.sideRouters = cloneAnchors(anchorsList)
        out.trustedGatewayMacsText = trustedMacsArea.text
        out.trustedSsidsText = trustedSsidsArea.text
        out.excludeCidrsText = excludeCidrsArea.text
        out.bypassProcessesText = bypassProcArea.text
        out.fakeIpFiltersText = fakeIpArea.text
        return out
    }

    function saveSettings() {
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
        saveSettings()
    }

    function updateAnchorSecret(idx, secretText) {
        const next = cloneAnchors(anchorsList)
        if (idx >= 0 && idx < next.length) {
            next[idx].apiSecret = String(secretText || "").trim()
            anchorsList = next
            saveSettings()
        }
    }

    function toggleAnchorEnabled(idx, val) {
        const next = cloneAnchors(anchorsList)
        if (idx >= 0 && idx < next.length) {
            next[idx].enabled = val
            anchorsList = next
            saveSettings()
        }
    }

    function removeAnchor(idx) {
        const next = []
        for (let i = 0; i < anchorsList.length; ++i) {
            if (i !== idx) next.push(anchorsList[i])
        }
        anchorsList = next
        saveSettings()
    }

    Component.onCompleted: syncFromController()

    Connections {
        target: controller
        function onAdaptiveChanged() {
            if (!timeoutField.activeFocus && !debounceField.activeFocus
                && !newAnchorName.activeFocus && !newAnchorHost.activeFocus
                && !newAnchorProxyPort.activeFocus && !newAnchorApiPort.activeFocus
                && !newAnchorSecret.activeFocus && abRoot.anchorSecretFocusCount <= 0
                && !trustedMacsArea.fieldActiveFocus && !trustedSsidsArea.fieldActiveFocus
                && !excludeCidrsArea.fieldActiveFocus && !bypassProcArea.fieldActiveFocus
                && !fakeIpArea.fieldActiveFocus) {
                abRoot.syncFromController()
            }
        }
    }

    ScrollView {
        id: abScroll
        anchors.fill: parent
        contentWidth: availableWidth
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

        Item {
            width: abScroll.availableWidth
            implicitHeight: abCol.implicitHeight + 32

            ColumnLayout {
                id: abCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                spacing: 12

                // =============================================================
                // 1. Visual L1 -> L2 -> L3 Flowchart & Manual Override Card
                // =============================================================
                UiControls.MhCard {
                    Layout.fillWidth: true
                    implicitHeight: flowCardCol.implicitHeight + 28

                    ColumnLayout {
                        id: flowCardCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: "三级网络自适应决策流（L1 → L2 → L3）"
                                    color: theme.text
                                    font.pixelSize: theme.fontSizeSection
                                    font.weight: Font.Bold
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: controller.adaptiveReason || "依据物理网卡默认路由、同网段旁路由直连探测自动切换"
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeSmall
                                    wrapMode: Text.WordWrap
                                }
                            }

                            UiControls.MhBadge {
                                labelText: controller.activeTierBadge || "未启用"
                                boldText: true
                                hasBorder: true
                                dotColor: controller.proxyActive ? "#10B981" : theme.accent
                                bgColor: controller.proxyActive ? theme.successBg : theme.infoBg
                                borderColor: controller.proxyActive ? theme.successBorder : theme.infoBorder
                                textColor: controller.proxyActive ? theme.successText : theme.infoText
                            }

                            UiControls.MhButton {
                                tonalStyle: true
                                compact: true
                                text: controller.adaptiveProbing ? "探测中…" : "立即探测"
                                enabled: !controller.busy && !controller.adaptiveProbing
                                onClicked: controller.triggerAdaptiveCheckNow(true)
                            }
                        }

                        // L1 -> L2 -> L3 Visual Pipeline
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            // L1 Node
                            UiControls.MhCard {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 96
                                customRadius: 12
                                highlighted: abRoot.isL1Active
                                color: abRoot.isL1Active ? theme.infoBg : theme.cardSurface
                                border.color: abRoot.isL1Active ? theme.infoBorder : theme.softBorder

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 11
                                    spacing: 4
                                    RowLayout {
                                        Layout.fillWidth: true
                                        UiControls.MhBadge {
                                            labelText: "L1"
                                            badgeHeight: 20
                                            horizontalPad: 7
                                            boldText: true
                                            bgColor: abRoot.isL1Active ? theme.accentFill : theme.badgeNeutralBg
                                            textColor: abRoot.isL1Active ? theme.accentText : theme.badgeNeutralText
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: "透明旁路由网关"
                                            color: abRoot.isL1Active ? theme.infoText : theme.text
                                            font.pixelSize: theme.fontSizeSmall
                                            font.weight: Font.Bold
                                            elide: Text.ElideRight
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: "默认网关即旁路由（或命中信任 MAC/SSID）→ 自动纯待机、零 TUN 零代理开销"
                                        color: theme.subtext
                                        font.pixelSize: theme.fontSizeCaption
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }

                            Text {
                                text: "→"
                                color: theme.faint
                                font.pixelSize: 16
                                font.weight: Font.Bold
                            }

                            // L2 Node
                            UiControls.MhCard {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 96
                                customRadius: 12
                                highlighted: abRoot.isL2Active
                                color: abRoot.isL2Active ? theme.successBg : theme.cardSurface
                                border.color: abRoot.isL2Active ? theme.successBorder : theme.softBorder

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 11
                                    spacing: 4
                                    RowLayout {
                                        Layout.fillWidth: true
                                        UiControls.MhBadge {
                                            labelText: "L2"
                                            badgeHeight: 20
                                            horizontalPad: 7
                                            boldText: true
                                            bgColor: abRoot.isL2Active ? theme.accentFill : theme.badgeNeutralBg
                                            textColor: abRoot.isL2Active ? theme.accentText : theme.badgeNeutralText
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: "同网段旁路由接力"
                                            color: abRoot.isL2Active ? theme.successText : theme.text
                                            font.pixelSize: theme.fontSizeSmall
                                            font.weight: Font.Bold
                                            elide: Text.ElideRight
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: "物理同网段直达旁路由（严防 EasyTier 绕回）→ 轻量 TUN 接力 / 系统代理 / 待机"
                                        color: theme.subtext
                                        font.pixelSize: theme.fontSizeCaption
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }

                            Text {
                                text: "→"
                                color: theme.faint
                                font.pixelSize: 16
                                font.weight: Font.Bold
                            }

                            // L3 Node
                            UiControls.MhCard {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 96
                                customRadius: 12
                                highlighted: abRoot.isL3Active
                                color: abRoot.isL3Active ? theme.activeCardBg : theme.cardSurface
                                border.color: abRoot.isL3Active ? theme.activeCardBorder : theme.softBorder

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 11
                                    spacing: 4
                                    RowLayout {
                                        Layout.fillWidth: true
                                        UiControls.MhBadge {
                                            labelText: "L3"
                                            badgeHeight: 20
                                            horizontalPad: 7
                                            boldText: true
                                            bgColor: abRoot.isL3Active ? theme.accentFill : theme.badgeNeutralBg
                                            textColor: abRoot.isL3Active ? theme.accentText : theme.badgeNeutralText
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: "外网本机全量代理"
                                            color: abRoot.isL3Active ? theme.accent : theme.text
                                            font.pixelSize: theme.fontSizeSmall
                                            font.weight: Font.Bold
                                            elide: Text.ElideRight
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: "出差 / 手机热点 / 无旁路由 → 拉起本机 Mihomo 全量订阅 + Wintun TUN"
                                        color: theme.subtext
                                        font.pixelSize: theme.fontSizeCaption
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }
                        }

                        // Three-State Manual Override Bar
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Text {
                                text: "手动覆写"
                                color: theme.subtext
                                font.pixelSize: theme.fontSizeSmall
                                font.weight: Font.DemiBold
                            }

                            UiControls.MhSegmentedBar {
                                Layout.preferredWidth: 340
                                compact: true
                                enabled: !controller.busy
                                currentValue: controller.adaptiveOverride || "auto"
                                options: [
                                    { value: "auto", label: "自动模式" },
                                    { value: "force_local", label: "强制本机 TUN" },
                                    { value: "force_standby", label: "强制待机" }
                                ]
                                onActivated: (val) => controller.setAdaptiveOverride(val)
                            }

                            Item { Layout.fillWidth: true }

                            UiControls.MhSwitch {
                                id: adaptiveMasterSw
                                text: "启用自适应引擎"
                                boldLabel: true
                                onToggled: {
                                    abRoot.enabledVal = checked
                                    abRoot.saveSettings()
                                }
                                Binding {
                                    target: adaptiveMasterSw
                                    property: "checked"
                                    value: abRoot.enabledVal
                                }
                            }
                        }
                    }
                }

                // =============================================================
                // 2. L2 Strategy & Timing Card
                // =============================================================
                UiControls.MhCard {
                    Layout.fillWidth: true
                    implicitHeight: stratCol.implicitHeight + 28

                    ColumnLayout {
                        id: stratCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 12

                        Text {
                            text: "L2 同网段策略与切网行为"
                            color: theme.text
                            font.pixelSize: theme.fontSizeSection
                            font.weight: Font.Bold
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            ColumnLayout {
                                spacing: 2
                                Text {
                                    text: "L2 接力方式"
                                    color: theme.text
                                    font.pixelSize: theme.fontSizeSmall
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: "推荐使用轻量 TUN 接力，确保 Antigravity 等不走系统代理的进程也能透明走旁路由"
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeCaption
                                }
                            }

                            Item { Layout.fillWidth: true }

                            UiControls.MhSegmentedBar {
                                Layout.preferredWidth: 380
                                compact: true
                                currentValue: abRoot.l2ActionVal
                                options: [
                                    { value: "relay_tun", label: "轻量 TUN 接力（推荐）" },
                                    { value: "system_proxy", label: "纯系统代理" },
                                    { value: "standby", label: "纯待机" }
                                ]
                                onActivated: (val) => { abRoot.l2ActionVal = val }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 18

                            UiControls.MhCheckBox {
                                id: l3TunCb
                                text: "L3 外网默认启用 Wintun TUN"
                                onToggled: abRoot.l3TunVal = checked
                                Binding { target: l3TunCb; property: "checked"; value: abRoot.l3TunVal }
                            }

                            UiControls.MhCheckBox {
                                id: l3SysCb
                                text: "L3 外网同时设置系统代理"
                                onToggled: abRoot.l3SysProxyVal = checked
                                Binding { target: l3SysCb; property: "checked"; value: abRoot.l3SysProxyVal }
                            }

                            UiControls.MhCheckBox {
                                id: flushDnsCb
                                text: "层级切换时自动刷新 DNS 缓存"
                                onToggled: abRoot.flushDnsVal = checked
                                Binding { target: flushDnsCb; property: "checked"; value: abRoot.flushDnsVal }
                            }

                            Item { Layout.fillWidth: true }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14

                            Text { text: "探测超时 (ms)"; color: theme.subtext; font.pixelSize: theme.fontSizeSmall }
                            UiControls.MhTextField {
                                id: timeoutField
                                Layout.preferredWidth: 96
                                monoFont: true
                                placeholderText: "500"
                            }

                            Text { text: "切网防抖 (ms)"; color: theme.subtext; font.pixelSize: theme.fontSizeSmall }
                            UiControls.MhTextField {
                                id: debounceField
                                Layout.preferredWidth: 96
                                monoFont: true
                                placeholderText: "1500"
                            }

                            Item { Layout.fillWidth: true }

                            UiControls.MhButton {
                                primaryStyle: true
                                text: "保存策略设置"
                                enabled: !controller.busy
                                onClicked: abRoot.saveSettings()
                            }
                        }
                    }
                }

                // =============================================================
                // 3. Side-Router Anchors Card
                // =============================================================
                UiControls.MhCard {
                    Layout.fillWidth: true
                    implicitHeight: anchorCol.implicitHeight + 28

                    ColumnLayout {
                        id: anchorCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "旁路由锚点列表（仅同网段物理网卡直连探测）"
                                color: theme.text
                                font.pixelSize: theme.fontSizeSection
                                font.weight: Font.Bold
                            }
                            UiControls.MhBadge {
                                labelText: abRoot.anchorsList.length + " 台"
                                bgColor: theme.tonalContainer
                                textColor: theme.accent
                                boldText: true
                            }
                            Item { Layout.fillWidth: true }
                        }

                        Repeater {
                            model: abRoot.anchorsList
                            delegate: Rectangle {
                                id: anchorRowCard
                                required property var modelData
                                required property int index
                                readonly property bool hasSecret: String(modelData.apiSecret || "").length > 0
                                Layout.fillWidth: true
                                implicitHeight: 46
                                radius: theme.rounded ? 10 : 0
                                color: theme.cardSurface
                                border.width: 1
                                border.color: theme.softBorder

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    UiControls.MhCheckBox {
                                        checked: Boolean(modelData.enabled)
                                        onToggled: abRoot.toggleAnchorEnabled(index, checked)
                                    }

                                    Text {
                                        Layout.preferredWidth: 118
                                        text: String(modelData.name || "未命名")
                                        color: theme.text
                                        font.pixelSize: theme.fontSizeSmall
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: String(modelData.host || "")
                                            + "  (代理 :" + Number(modelData.proxyPort || 7890)
                                            + " / API :" + Number(modelData.apiPort || 9090) + ")"
                                        color: theme.subtext
                                        font.pixelSize: theme.fontSizeCaption
                                        font.family: "Consolas"
                                        elide: Text.ElideRight
                                    }

                                    UiControls.MhBadge {
                                        labelText: anchorRowCard.hasSecret ? "已配 Secret" : "无 Secret"
                                        badgeHeight: 20
                                        horizontalPad: 7
                                        bgColor: anchorRowCard.hasSecret ? theme.successBg : theme.badgeNeutralBg
                                        textColor: anchorRowCard.hasSecret ? theme.successText : theme.badgeNeutralText
                                    }

                                    UiControls.MhTextField {
                                        id: anchorSecretField
                                        Layout.preferredWidth: 142
                                        implicitHeight: 28
                                        monoFont: true
                                        echoMode: TextInput.Password
                                        placeholderText: "API Secret"
                                        text: String(modelData.apiSecret || "")
                                        onActiveFocusChanged: {
                                            abRoot.anchorSecretFocusCount += activeFocus ? 1 : -1
                                            if (abRoot.anchorSecretFocusCount < 0) abRoot.anchorSecretFocusCount = 0
                                        }
                                        Keys.onReturnPressed: abRoot.updateAnchorSecret(index, anchorSecretField.text)
                                        Keys.onEnterPressed: abRoot.updateAnchorSecret(index, anchorSecretField.text)
                                    }

                                    UiControls.MhButton {
                                        compact: true
                                        tonalStyle: true
                                        text: "保存密钥"
                                        enabled: !controller.busy
                                        onClicked: abRoot.updateAnchorSecret(index, anchorSecretField.text)
                                    }

                                    UiControls.MhButton {
                                        compact: true
                                        dangerStyle: true
                                        text: "删除"
                                        onClicked: abRoot.removeAnchor(index)
                                    }
                                }
                            }
                        }

                        // Add new anchor form
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            UiControls.MhTextField {
                                id: newAnchorName
                                Layout.preferredWidth: 120
                                placeholderText: "名称，如 home-gw"
                            }
                            UiControls.MhTextField {
                                id: newAnchorHost
                                Layout.fillWidth: true
                                monoFont: true
                                placeholderText: "旁路由 IP，如 192.168.10.252"
                            }
                            UiControls.MhTextField {
                                id: newAnchorProxyPort
                                Layout.preferredWidth: 68
                                monoFont: true
                                text: "7890"
                                placeholderText: "代理端口"
                            }
                            UiControls.MhTextField {
                                id: newAnchorApiPort
                                Layout.preferredWidth: 68
                                monoFont: true
                                text: "9090"
                                placeholderText: "API 端口"
                            }
                            UiControls.MhTextField {
                                id: newAnchorSecret
                                Layout.preferredWidth: 138
                                monoFont: true
                                echoMode: TextInput.Password
                                placeholderText: "API Secret (可选)"
                                Keys.onReturnPressed: abRoot.addAnchor()
                                Keys.onEnterPressed: abRoot.addAnchor()
                            }
                            UiControls.MhButton {
                                tonalStyle: true
                                text: "+ 添加锚点"
                                enabled: newAnchorHost.text.trim().length > 0
                                onClicked: abRoot.addAnchor()
                            }
                        }
                    }
                }

                // =============================================================
                // 4. Live Physical Interfaces & Probe Results Card
                // =============================================================
                UiControls.MhCard {
                    Layout.fillWidth: true
                    implicitHeight: detectCol.implicitHeight + 28

                    ColumnLayout {
                        id: detectCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "物理网卡与实时探测结果"
                                color: theme.text
                                font.pixelSize: theme.fontSizeSection
                                font.weight: Font.Bold
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: abRoot.netInfo.checkedAt ? ("检测时间: " + abRoot.netInfo.checkedAt) : "尚未探测"
                                color: theme.faint
                                font.pixelSize: theme.fontSizeCaption
                            }
                        }

                        Text {
                            text: "已识别的物理网卡（自动剔除 EasyTier / Wintun / 虚拟网卡）"
                            color: theme.subtext
                            font.pixelSize: theme.fontSizeCaption
                        }

                        Text {
                            visible: abRoot.netInterfaces.length === 0
                            text: "暂未捕获到物理网卡信息，点击「立即探测」刷新"
                            color: theme.faint
                            font.pixelSize: theme.fontSizeSmall
                        }

                        Repeater {
                            model: abRoot.netInterfaces
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: ifaceRow.implicitHeight + 14
                                radius: theme.rounded ? 10 : 0
                                color: theme.cardSurface
                                border.width: 1
                                border.color: modelData.isDefaultRoute ? theme.activeCardBorder : theme.softBorder

                                RowLayout {
                                    id: ifaceRow
                                    anchors.fill: parent
                                    anchors.margins: 7
                                    spacing: 8

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        RowLayout {
                                            spacing: 6
                                            Text {
                                                text: String(modelData.friendlyName || "网卡")
                                                color: theme.text
                                                font.pixelSize: theme.fontSizeSmall
                                                font.weight: Font.DemiBold
                                            }
                                            UiControls.MhBadge {
                                                visible: Boolean(modelData.isDefaultRoute)
                                                labelText: "默认出口"
                                                badgeHeight: 18
                                                horizontalPad: 6
                                                bgColor: theme.infoBg
                                                textColor: theme.infoText
                                                boldText: true
                                            }
                                            UiControls.MhBadge {
                                                visible: String(modelData.ssid || "").length > 0
                                                labelText: "Wi-Fi: " + String(modelData.ssid || "")
                                                badgeHeight: 18
                                                horizontalPad: 6
                                                bgColor: theme.tonalContainer
                                                textColor: theme.accent
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: "本机 " + String(modelData.localIpv4 || "-") + "/" + Number(modelData.prefixLength || 24)
                                                + "  |  网关 " + String(modelData.gatewayIpv4 || "-")
                                                + (modelData.gatewayMac ? ("  (" + modelData.gatewayMac + ")") : "")
                                            color: theme.subtext
                                            font.pixelSize: theme.fontSizeCaption
                                            font.family: "Consolas"
                                            elide: Text.ElideRight
                                        }
                                    }

                                    UiControls.MhButton {
                                        visible: String(modelData.gatewayMac || "").length > 0
                                        compact: true
                                        text: "+ 信任 MAC"
                                        onClicked: controller.addTrustedGatewayMac(String(modelData.gatewayMac))
                                    }

                                    UiControls.MhButton {
                                        visible: String(modelData.ssid || "").length > 0
                                        compact: true
                                        text: "+ 信任 Wi-Fi"
                                        onClicked: controller.addTrustedSsid(String(modelData.ssid))
                                    }
                                }
                            }
                        }

                        Text {
                            visible: abRoot.netProbes.length > 0
                            text: "旁路由探测明细"
                            color: theme.subtext
                            font.pixelSize: theme.fontSizeCaption
                            Layout.topMargin: 4
                        }

                        Repeater {
                            model: abRoot.netProbes
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 36
                                radius: theme.rounded ? 9 : 0
                                color: theme.cardSurface
                                border.width: 1
                                border.color: theme.softBorder

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Text {
                                        Layout.preferredWidth: 120
                                        text: String(modelData.anchorName || modelData.host || "")
                                        color: theme.text
                                        font.pixelSize: theme.fontSizeSmall
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: String(modelData.host || "") + ":" + Number(modelData.proxyPort || 7890)
                                            + (modelData.viaInterface ? ("  via " + modelData.viaInterface) : "")
                                        color: theme.subtext
                                        font.pixelSize: theme.fontSizeCaption
                                        font.family: "Consolas"
                                        elide: Text.ElideRight
                                    }

                                    UiControls.MhBadge {
                                        labelText: modelData.sameSubnet ? "同网段" : "跨网段"
                                        badgeHeight: 20
                                        horizontalPad: 7
                                        bgColor: modelData.sameSubnet ? theme.infoBg : theme.badgeNeutralBg
                                        textColor: modelData.sameSubnet ? theme.infoText : theme.badgeNeutralText
                                    }

                                    UiControls.MhBadge {
                                        visible: Boolean(modelData.isDefaultGateway)
                                        labelText: "默认网关"
                                        badgeHeight: 20
                                        horizontalPad: 7
                                        bgColor: theme.successBg
                                        textColor: theme.successText
                                    }

                                    UiControls.MhBadge {
                                        readonly property bool ok: Boolean(modelData.proxyReachable)
                                        labelText: ok
                                            ? ("可达 " + (Number(modelData.latencyMs) >= 0 ? (modelData.latencyMs + "ms") : ""))
                                            : "不可达"
                                        badgeHeight: 20
                                        horizontalPad: 7
                                        boldText: ok
                                        bgColor: ok ? theme.successBg : theme.badgeNeutralBg
                                        textColor: ok ? theme.successText : theme.badgeNeutralText
                                    }
                                }
                            }
                        }
                    }
                }

                // =============================================================
                // 5. Trusted Gateways & EasyTier Dual-TUN Coexistence Card
                // =============================================================
                UiControls.MhCard {
                    Layout.fillWidth: true
                    implicitHeight: coexistCol.implicitHeight + 28

                    ColumnLayout {
                        id: coexistCol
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
                                    text: "信任网络与 EasyTier 双 TUN 共存配置"
                                    color: theme.text
                                    font.pixelSize: theme.fontSizeSection
                                    font.weight: Font.Bold
                                }
                                Text {
                                    text: "自动排除 EasyTier 内网网段与进程，并过滤内网域名 Fake-IP，避免双虚拟网卡回环与解析污染"
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeCaption
                                    wrapMode: Text.WordWrap
                                }
                            }

                            UiControls.MhSwitch {
                                id: coexistSw
                                text: "EasyTier 共存保护"
                                onToggled: abRoot.easytierCoexistVal = checked
                                Binding { target: coexistSw; property: "checked"; value: abRoot.easytierCoexistVal }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: "信任网关 MAC（每行一个）"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                UiControls.MhTextArea {
                                    id: trustedMacsArea
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 74
                                    placeholderText: "AA:BB:CC:DD:EE:FF"
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: "信任 Wi-Fi SSID（每行一个）"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                UiControls.MhTextArea {
                                    id: trustedSsidsArea
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 74
                                    monoFont: false
                                    placeholderText: "Home-WiFi-5G"
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: "TUN 排除网段 (route-exclude-address)"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                UiControls.MhTextArea {
                                    id: excludeCidrsArea
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 96
                                    placeholderText: "10.66.66.0/24\n10.88.88.0/24\n192.168.0.0/16"
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: "直连放行进程 (PROCESS-NAME)"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                UiControls.MhTextArea {
                                    id: bypassProcArea
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 96
                                    placeholderText: "EasyTierPlugin.exe\neasytier-core.exe"
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: "Fake-IP 过滤域名 (fake-ip-filter)"; color: theme.subtext; font.pixelSize: theme.fontSizeCaption }
                                UiControls.MhTextArea {
                                    id: fakeIpArea
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 96
                                    placeholderText: "*.lan\n*.siasunagv.cn"
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Item { Layout.fillWidth: true }
                            UiControls.MhButton {
                                primaryStyle: true
                                text: "保存共存与信任配置"
                                enabled: !controller.busy
                                onClicked: abRoot.saveSettings()
                            }
                        }
                    }
                }
            }
        }
    }
}
