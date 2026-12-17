import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: proxiesRoot

    property bool searchOpen: false
    property string searchKeyword: ""
    property bool hideTimeoutNodes: false
    property var filteredNodesCache: []

    readonly property bool isPreviewMode: controller.effectiveProxySource === "local_preview"
    readonly property bool hasApiErr: String(controller.proxyApiError || "").length > 0
    readonly property bool isFiltering: searchKeyword.length > 0 || hideTimeoutNodes

    readonly property string titleDisplayText: {
        if (controller.effectiveProxySource === "gateway") {
            const lbl = String(controller.gatewaySourceLabel || "").trim()
            return lbl.length > 0 ? ("旁路由 · " + lbl) : "旁路由网关"
        }
        const localLbl = String(controller.localSourceLabel || "").trim()
        return localLbl.length > 0 ? ("本机订阅 · " + localLbl) : "本机订阅"
    }

    function focusSearch() {
        searchOpen = true
        searchField.forceActiveFocus()
    }

    function closeSearch() {
        searchOpen = false
        searchField.text = ""
        searchKeyword = ""
    }

    function toggleSearch() {
        if (searchOpen) closeSearch()
        else focusSearch()
    }

    function handleEscape() {
        if (sourcePopup.visible) { sourcePopup.close(); return }
        if (moreMenuPopup.visible) { moreMenuPopup.close(); return }
        if (allGroupsPopup.visible) { allGroupsPopup.close(); return }
        if (searchOpen) { closeSearch() }
    }

    function delayColorFor(level) {
        if (level === "good") return theme.delayGood
        if (level === "warn") return theme.delayWarn
        if (level === "bad") return theme.delayBad
        return theme.faint
    }

    function rebuildFilteredNodes() {
        if (!isFiltering) {
            filteredNodesCache = []
            return
        }
        const m = controller.proxyNodeModel
        if (!m) {
            filteredNodesCache = []
            return
        }
        const kw = searchKeyword
        const hideBad = hideTimeoutNodes
        const n = m.count
        const out = []
        for (let i = 0; i < n; ++i) {
            const idx = m.index(i, 0)
            const nm = String(m.data(idx, 257) || "")
            const tp = String(m.data(idx, 258) || "")
            const dm = Number(m.data(idx, 259))
            const dt = String(m.data(idx, 260) || "")
            const dl = String(m.data(idx, 261) || "none")
            const sel = Boolean(m.data(idx, 262))
            if (hideBad && (dm === 0 || dl === "bad")) continue
            if (kw.length > 0 && nm.toLowerCase().indexOf(kw) < 0 && tp.toLowerCase().indexOf(kw) < 0) continue
            out.push({ name: nm, type: tp, delayMs: dm, delayText: dt, delayLevel: dl, selected: sel })
        }
        filteredNodesCache = out
    }

    onSearchKeywordChanged: rebuildFilteredNodes()
    onHideTimeoutNodesChanged: rebuildFilteredNodes()

    Connections {
        target: controller
        function onProxiesChanged() {
            if (proxiesRoot.isFiltering) {
                proxiesRoot.rebuildFilteredNodes()
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // =====================================================================
        // 58px FlClash Header: Clickable Source Dropdown + [Search | Bolt] + More
        // =====================================================================
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 58

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                spacing: 10

                // Native FlClash Title Dropdown Menu (0 extra vertical height!)
                Rectangle {
                    id: sourceTitleBtn
                    implicitWidth: sourceTitleRow.implicitWidth + 14
                    implicitHeight: 36
                    radius: theme.rounded ? 10 : 0
                    color: sourceTitleMouse.containsMouse || sourcePopup.visible
                        ? theme.hover : "transparent"
                    Behavior on color { ColorAnimation { duration: 90 } }

                    Row {
                        id: sourceTitleRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: proxiesRoot.titleDisplayText
                            color: theme.text
                            font.pixelSize: theme.fontSizeTitle
                            font.weight: Font.Bold
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        MhIcon {
                            name: "chevron_down"
                            size: 16
                            color: theme.subtext
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: sourceTitleMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (sourcePopup.visible) sourcePopup.close()
                            else sourcePopup.open()
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                // Expandable Inline Search Box (240px, hidden by default)
                UiControls.MhTextField {
                    id: searchField
                    visible: proxiesRoot.searchOpen
                    Layout.preferredWidth: 240
                    implicitHeight: 34
                    placeholderText: "搜索节点或协议…"
                    onTextChanged: proxiesRoot.searchKeyword = text.trim().toLowerCase()
                    Keys.onEscapePressed: proxiesRoot.closeSearch()
                }

                // FlClash Dual Icon Pill Group: [Search | Delay Test]
                UiControls.MhIconPillGroup {
                    UiControls.MhIconButton {
                        iconName: "search"
                        iconSize: 16
                        size: 28
                        iconColor: theme.text
                        active: proxiesRoot.searchOpen
                        tooltip: "搜索节点 (Ctrl+F)"
                        onClicked: proxiesRoot.toggleSearch()
                    }

                    UiControls.MhIconButton {
                        iconName: "bolt"
                        iconSize: 16
                        size: 28
                        iconColor: theme.text
                        tooltip: "一键测速"
                        enabled: !controller.busy && controller.proxyInteractive && controller.selectedGroupName.length > 0
                        onClicked: controller.testGroupDelays(controller.selectedGroupName)
                    }
                }

                // Overflow Menu Button
                UiControls.MhIconButton {
                    id: moreBtn
                    iconName: "more"
                    iconSize: 17
                    tonal: true
                    iconColor: theme.text
                    tooltip: "更多操作"
                    onClicked: {
                        if (moreMenuPopup.visible) moreMenuPopup.close()
                        else moreMenuPopup.open()
                    }
                }
            }
        }

        // =====================================================================
        // Conditional 32px Borderless Light Notice (0px when healthy!)
        // =====================================================================
        Item {
            visible: proxiesRoot.hasApiErr || proxiesRoot.isPreviewMode
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? 40 : 0

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                anchors.verticalCenter: parent.verticalCenter
                height: 32
                radius: theme.rounded ? 12 : 0
                color: proxiesRoot.hasApiErr
                    ? theme.withAlpha(theme.delayBad, theme.dark ? 0.16 : 0.10)
                    : theme.cardSurface

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: proxiesRoot.hasApiErr
                            ? controller.proxyApiError
                            : "当前为订阅离线预览，启动本机 TUN 后可实时测速与切换"
                        color: proxiesRoot.hasApiErr ? theme.delayBad : theme.subtext
                        font.pixelSize: theme.fontSizeCaption
                        elide: Text.ElideRight
                    }

                    UiControls.MhButton {
                        compact: true
                        subtleStyle: true
                        implicitHeight: 24
                        text: proxiesRoot.hasApiErr ? "去填密钥" : "启动本机 TUN"
                        enabled: !controller.busy
                        onClicked: {
                            if (proxiesRoot.hasApiErr) controller.openPage(4, "adaptive")
                            else controller.startLocalCoreNow()
                        }
                    }
                }
            }
        }

        // =====================================================================
        // Floating Group Tabs Strip (Directly on theme.page, no outer card!)
        // =====================================================================
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 46

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                spacing: 8

                ListView {
                    id: groupTabList
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    orientation: ListView.Horizontal
                    spacing: 8
                    clip: true
                    model: controller.proxyGroupModel

                    delegate: Rectangle {
                        id: groupPill
                        readonly property bool isSel: model.name === controller.selectedGroupName
                        height: 36
                        width: Math.max(60, Math.ceil(pillLbl.implicitWidth) + 32)
                        radius: theme.rounded ? 18 : 0
                        color: isSel
                            ? theme.accentFill
                            : (pillMouse.containsMouse ? theme.insetSurface : theme.surface)
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            id: pillLbl
                            anchors.centerIn: parent
                            text: model.name || ""
                            color: groupPill.isSel ? theme.accentText : theme.subtext
                            font.pixelSize: theme.fontSizeSmall
                            font.weight: groupPill.isSel ? Font.Bold : Font.Normal
                            elide: Text.ElideRight
                        }

                        MouseArea {
                            id: pillMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: controller.selectProxyGroup(model.name)
                        }
                    }
                }

                UiControls.MhIconButton {
                    visible: controller.proxyGroupModel.count > 0
                    iconName: "chevron_down"
                    iconSize: 16
                    tonal: true
                    iconColor: theme.subtext
                    tooltip: "全部策略组"
                    onClicked: allGroupsPopup.open()
                }
            }
        }

        // =====================================================================
        // Virtualized Responsive Node Grid (3-4 cols, 72px cards, 3 elements)
        // =====================================================================
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            readonly property int displayedCount: proxiesRoot.isFiltering
                ? proxiesRoot.filteredNodesCache.length
                : controller.proxyNodeModel.count

            // Clean Empty State
            ColumnLayout {
                visible: parent.displayedCount === 0
                anchors.centerIn: parent
                width: Math.max(240, Math.min(parent.width - 48, 440))
                spacing: 10

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: proxiesRoot.hasApiErr
                        ? "无法加载旁路由节点"
                        : (proxiesRoot.isFiltering ? "无匹配节点" : "暂无可用节点")
                    color: proxiesRoot.hasApiErr ? theme.delayBad : theme.text
                    font.pixelSize: theme.fontSizeSection
                    font.weight: Font.Bold
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: proxiesRoot.hasApiErr
                        ? controller.proxyApiError
                        : (proxiesRoot.isFiltering
                            ? "尝试清空搜索词或关闭「仅看可用节点」"
                            : "可在「配置」页导入订阅，或点击左上标题切换旁路由网关")
                    color: theme.subtext
                    font.pixelSize: theme.fontSizeSmall
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 4
                    spacing: 8

                    UiControls.MhButton {
                        visible: proxiesRoot.hasApiErr
                        primaryStyle: true
                        text: "去填密钥"
                        onClicked: controller.openPage(4, "adaptive")
                    }

                    UiControls.MhButton {
                        visible: proxiesRoot.hasApiErr
                        tonalStyle: true
                        text: "查看本机订阅"
                        onClicked: controller.setProxyViewSource("local")
                    }

                    UiControls.MhButton {
                        visible: !proxiesRoot.hasApiErr && !proxiesRoot.isFiltering
                        primaryStyle: true
                        text: "前往配置"
                        onClicked: controller.openPage(2)
                    }

                    UiControls.MhButton {
                        visible: proxiesRoot.isFiltering
                        tonalStyle: true
                        text: "重置筛选"
                        onClicked: {
                            proxiesRoot.hideTimeoutNodes = false
                            proxiesRoot.closeSearch()
                        }
                    }
                }
            }

            GridView {
                id: nodeGrid
                visible: parent.displayedCount > 0
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 14
                anchors.topMargin: 6
                anchors.bottomMargin: 16
                clip: true
                reuseItems: true

                readonly property int availW: Math.max(400, Math.floor(width))
                readonly property int cols: Math.max(2, Math.min(4, Math.floor(availW / 235)))

                cellWidth: Math.floor(availW / cols)
                cellHeight: 80
                model: proxiesRoot.isFiltering ? proxiesRoot.filteredNodesCache : controller.proxyNodeModel
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                delegate: Item {
                    id: cellWrap
                    width: GridView.view ? GridView.view.cellWidth : 240
                    height: 80

                    readonly property var _row: proxiesRoot.isFiltering
                        ? (typeof modelData !== "undefined" && modelData ? modelData : null)
                        : (typeof model !== "undefined" && model ? model : null)
                    readonly property string nodeName: _row && _row.name !== undefined ? String(_row.name) : ""
                    readonly property string nodeType: _row && _row.type !== undefined ? String(_row.type) : "Proxy"
                    readonly property string nodeDelayText: _row && _row.delayText !== undefined ? String(_row.delayText) : ""
                    readonly property string nodeDelayLevel: _row && _row.delayLevel !== undefined ? String(_row.delayLevel) : "none"
                    readonly property bool nodeSelected: _row ? Boolean(_row.selected) : false

                    UiControls.MhCard {
                        anchors.fill: parent
                        anchors.rightMargin: 8
                        anchors.bottomMargin: 8
                        customRadius: 16
                        selected: cellWrap.nodeSelected
                        interactive: controller.proxyInteractive
                        hovered: cardMouse.containsMouse

                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: controller.proxyInteractive ? Qt.PointingHandCursor : Qt.ArrowCursor
                            enabled: controller.proxyInteractive && !controller.busy
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    controller.testSingleNodeDelay(cellWrap.nodeName)
                                } else {
                                    controller.selectProxyNode(controller.selectedGroupName, cellWrap.nodeName)
                                }
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 13
                            anchors.rightMargin: 12
                            anchors.topMargin: 11
                            anchors.bottomMargin: 10
                            spacing: 6

                            // Line 1: Node Name + Selected Check Circle
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    text: cellWrap.nodeName
                                    color: theme.text
                                    font.pixelSize: theme.fontSizeBody
                                    font.weight: cellWrap.nodeSelected ? Font.Bold : Font.Normal
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: cellWrap.nodeSelected
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    radius: 9
                                    color: theme.accentFill

                                    MhIcon {
                                        anchors.centerIn: parent
                                        name: "check"
                                        size: 11
                                        strokeWidth: 2.2
                                        color: theme.accentText
                                    }
                                }
                            }

                            // Line 2: Plain Protocol Text + Colored Delay Text / Bolt Icon
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    text: cellWrap.nodeType
                                    color: theme.subtext
                                    font.pixelSize: theme.fontSizeCaption
                                    elide: Text.ElideRight
                                }

                                Item {
                                    implicitWidth: Math.max(24, cellWrap.nodeDelayText.length > 0 ? Math.ceil(delayLbl.implicitWidth) + 4 : 20)
                                    implicitHeight: 20

                                    Text {
                                        id: delayLbl
                                        visible: cellWrap.nodeDelayText.length > 0
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: cellWrap.nodeDelayText
                                        color: proxiesRoot.delayColorFor(cellWrap.nodeDelayLevel)
                                        font.pixelSize: theme.fontSizeCaption
                                        font.weight: Font.Bold
                                        font.family: "Consolas"
                                    }

                                    MhIcon {
                                        visible: cellWrap.nodeDelayText.length === 0
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "bolt"
                                        size: 14
                                        color: delayMouse.containsMouse ? theme.accent : theme.faint
                                    }

                                    MouseArea {
                                        id: delayMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: controller.proxyInteractive ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        enabled: controller.proxyInteractive && !controller.busy
                                        onClicked: controller.testSingleNodeDelay(cellWrap.nodeName)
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
    // Source Switcher Dropdown Popup (attached to top-left title)
    // =========================================================================
    Popup {
        id: sourcePopup
        x: 22
        y: 52
        width: 248
        padding: 6
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: UiControls.MhCard {
            elevated: true
            customRadius: 16
            color: theme.surface
        }

        contentItem: ColumnLayout {
            spacing: 2

            Repeater {
                model: [
                    {
                        value: "gateway",
                        label: "旁路由网关" + (controller.hasGatewaySource && controller.gatewaySourceLabel.length > 0
                            ? (" · " + controller.gatewaySourceLabel) : ""),
                        icon: "router"
                    },
                    {
                        value: "local",
                        label: "本机订阅" + (controller.localSourceLabel.length > 0
                            ? (" · " + controller.localSourceLabel) : ""),
                        icon: "profiles"
                    }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isCur: (modelData.value === "gateway" && controller.effectiveProxySource === "gateway")
                        || (modelData.value === "local" && controller.effectiveProxySource !== "gateway")
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: theme.rounded ? 10 : 0
                    color: srcItemMouse.containsMouse ? theme.hover : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        MhIcon {
                            name: modelData.icon
                            size: 16
                            color: isCur ? theme.accent : theme.subtext
                        }

                        Text {
                            Layout.fillWidth: true
                            text: modelData.label
                            color: isCur ? theme.accent : theme.text
                            font.pixelSize: theme.fontSizeSmall
                            font.weight: isCur ? Font.Bold : Font.Normal
                            elide: Text.ElideRight
                        }

                        MhIcon {
                            visible: isCur
                            name: "check"
                            size: 15
                            color: theme.accent
                        }
                    }

                    MouseArea {
                        id: srcItemMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            controller.setProxyViewSource(modelData.value)
                            sourcePopup.close()
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Overflow Menu Popup ([More] button)
    // =========================================================================
    Popup {
        id: moreMenuPopup
        x: Math.max(12, Math.floor(proxiesRoot.width - width - 22))
        y: 52
        width: 196
        padding: 6
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: UiControls.MhCard {
            elevated: true
            customRadius: 16
            color: theme.surface
        }

        contentItem: ColumnLayout {
            spacing: 2

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 36
                radius: theme.rounded ? 10 : 0
                color: hideBadMouse.containsMouse ? theme.hover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    spacing: 8
                    Text { Layout.fillWidth: true; text: "仅看可用节点"; color: theme.text; font.pixelSize: theme.fontSizeSmall }
                    MhIcon { visible: proxiesRoot.hideTimeoutNodes; name: "check"; size: 15; color: theme.accent }
                }
                MouseArea {
                    id: hideBadMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        proxiesRoot.hideTimeoutNodes = !proxiesRoot.hideTimeoutNodes
                        moreMenuPopup.close()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 36
                radius: theme.rounded ? 10 : 0
                color: tunStartMouse.containsMouse ? theme.hover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    spacing: 8
                    MhIcon { name: "shield"; size: 15; color: theme.subtext }
                    Text { Layout.fillWidth: true; text: "启动本机 TUN"; color: theme.text; font.pixelSize: theme.fontSizeSmall }
                }
                MouseArea {
                    id: tunStartMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        controller.startLocalCoreNow()
                        moreMenuPopup.close()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 36
                radius: theme.rounded ? 10 : 0
                color: refNodesMouse.containsMouse ? theme.hover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    spacing: 8
                    MhIcon { name: "refresh"; size: 15; color: theme.subtext }
                    Text { Layout.fillWidth: true; text: "刷新节点"; color: theme.text; font.pixelSize: theme.fontSizeSmall }
                }
                MouseArea {
                    id: refNodesMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        controller.refreshAllNow()
                        moreMenuPopup.close()
                    }
                }
            }
        }
    }

    // =========================================================================
    // All Groups Quick Jump Popup
    // =========================================================================
    Popup {
        id: allGroupsPopup
        x: Math.max(12, Math.floor(proxiesRoot.width - width - 22))
        y: 102
        width: 240
        height: Math.max(80, Math.min(320, controller.proxyGroupModel.count * 38 + 16))
        padding: 6
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: UiControls.MhCard {
            elevated: true
            customRadius: 16
            color: theme.surface
        }

        contentItem: ListView {
            clip: true
            model: controller.proxyGroupModel
            spacing: 2
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 5 }

            delegate: Rectangle {
                readonly property bool isSel: model.name === controller.selectedGroupName
                width: ListView.view ? ListView.view.width : 220
                height: 36
                radius: theme.rounded ? 10 : 0
                color: grpPopMouse.containsMouse ? theme.hover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: model.name || ""
                        color: isSel ? theme.accent : theme.text
                        font.pixelSize: theme.fontSizeSmall
                        font.weight: isSel ? Font.Bold : Font.Normal
                        elide: Text.ElideRight
                    }

                    MhIcon {
                        visible: isSel
                        name: "check"
                        size: 15
                        color: theme.accent
                    }
                }

                MouseArea {
                    id: grpPopMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        controller.selectProxyGroup(model.name)
                        allGroupsPopup.close()
                    }
                }
            }
        }
    }
}
