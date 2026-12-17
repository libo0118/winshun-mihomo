import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: profilesRoot

    Component.onDestruction: controller.setDialogOpen(false)

    property string editingProfileId: ""
    property string editingProfileName: ""
    property string menuProfileId: ""
    property string menuProfileName: ""
    property string menuSourceType: "local"
    property string menuSubscriptionUrl: ""
    property bool confirmDeleteArmed: false

    function handleEscape() {
        if (yamlPopup.visible) {
            yamlPopup.close()
            return true
        }
        if (subDialog.visible) {
            subDialog.close()
            return true
        }
        if (cardMenu.visible) {
            cardMenu.close()
            return true
        }
        if (importMenu.visible) {
            importMenu.close()
            return true
        }
        return false
    }

    function formatShortTime(ts) {
        const s = String(ts || "").trim()
        if (s.length === 0 || s === "未更新") return "未更新"
        if (s.length >= 16 && s.charAt(4) === "-") {
            return s.slice(5, 16)
        }
        return s
    }

    function buildSubtitle(sourceType, proxyCount, usageText, lastError) {
        const err = String(lastError || "").trim()
        if (err.length > 0) {
            return "更新失败 · " + err
        }
        const parts = [sourceType === "remote" ? "远程" : "本地", String(proxyCount || 0) + " 节点"]
        const u = String(usageText || "").trim()
        if (u.length > 0 && u !== "本地配置文件" && u !== "无流量统计") {
            parts.push(u)
        }
        return parts.join(" · ")
    }

    function openYamlEditor(profileId, profileName) {
        editingProfileId = profileId
        editingProfileName = profileName
        yamlArea.text = controller.readProfileYaml(profileId)
        yamlPopup.open()
    }

    function openCardMenu(anchorItem, id, name, sourceType, subUrl) {
        menuProfileId = id
        menuProfileName = name
        menuSourceType = sourceType
        menuSubscriptionUrl = subUrl
        confirmDeleteArmed = false
        const pt = anchorItem.mapToItem(profilesRoot, 0, anchorItem.height)
        cardMenu.x = Math.max(12, Math.min(profilesRoot.width - cardMenu.width - 12, Math.floor(pt.x - cardMenu.width + anchorItem.width)))
        cardMenu.y = Math.max(12, Math.min(profilesRoot.height - cardMenu.implicitHeight - 12, Math.floor(pt.y + 4)))
        cardMenu.open()
    }

    function submitSubscription() {
        const url = subUrlField.text.trim()
        if (url.length === 0) return
        controller.addSubscriptionProfile(subNameField.text.trim(), url)
        subNameField.text = ""
        subUrlField.text = ""
        subDialog.close()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // =====================================================================
        // 58px Autonomous View Header
        // =====================================================================
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 58

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                spacing: 10

                Text {
                    text: "配置"
                    color: theme.text
                    font.pixelSize: theme.fontSizeTitle
                    font.weight: Font.Bold
                }

                Item { Layout.fillWidth: true }

                UiControls.MhIconButton {
                    iconName: "refresh"
                    tooltip: "刷新当前订阅"
                    enabled: !controller.busy && controller.selectedProfileId.length > 0
                    onClicked: controller.updateProfileSubscription(controller.selectedProfileId)
                }

                Rectangle {
                    id: importTrigger
                    implicitWidth: importTriggerRow.implicitWidth + 24
                    implicitHeight: 34
                    radius: 17
                    color: importTriggerMouse.pressed
                        ? theme.pressed
                        : (importTriggerMouse.containsMouse ? theme.accent : theme.accentFill)
                    Behavior on color { ColorAnimation { duration: 100 } }

                    RowLayout {
                        id: importTriggerRow
                        anchors.centerIn: parent
                        spacing: 6

                        MhIcon {
                            name: "plus"
                            size: 14
                            color: theme.accentText
                            strokeWidth: 2.0
                        }

                        Text {
                            text: "导入"
                            color: theme.accentText
                            font.pixelSize: theme.fontSizeSmall
                            font.weight: Font.Bold
                        }

                        MhIcon {
                            name: "chevron_down"
                            size: 13
                            color: theme.accentText
                            strokeWidth: 2.0
                        }
                    }

                    MouseArea {
                        id: importTriggerMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        enabled: !controller.busy
                        onClicked: {
                            const pt = importTrigger.mapToItem(profilesRoot, 0, importTrigger.height)
                            importMenu.x = Math.max(12, Math.min(profilesRoot.width - importMenu.width - 12, Math.floor(pt.x + importTrigger.width - importMenu.width)))
                            importMenu.y = Math.floor(pt.y + 6)
                            importMenu.open()
                        }
                    }
                }
            }
        }

        // =====================================================================
        // Body: Empty State or 2-Column Virtualized GridView
        // =====================================================================
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: 22
            Layout.rightMargin: 22
            Layout.bottomMargin: 18

            // Empty State
            UiControls.MhCard {
                visible: controller.profileModel.count === 0
                anchors.fill: parent
                elevated: true
                customRadius: 20

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 12

                    MhIcon {
                        Layout.alignment: Qt.AlignHCenter
                        name: "profiles"
                        size: 32
                        color: theme.faint
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "暂无配置文件"
                        color: theme.text
                        font.pixelSize: theme.fontSizeSection
                        font.weight: Font.Bold
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8

                        UiControls.MhButton {
                            primaryStyle: true
                            text: "从订阅链接导入"
                            enabled: !controller.busy
                            onClicked: {
                                subDialog.open()
                                subUrlField.forceActiveFocus()
                            }
                        }

                        UiControls.MhButton {
                            tonalStyle: true
                            text: "新建空白模板"
                            enabled: !controller.busy
                            onClicked: controller.createDefaultLocalProfile()
                        }
                    }
                }
            }

            // 2-Column Responsive Virtualized GridView
            GridView {
                id: profileGrid
                visible: controller.profileModel.count > 0
                anchors.fill: parent
                clip: true
                reuseItems: true
                model: controller.profileModel

                readonly property int cols: width >= 660 ? 2 : 1
                readonly property int colGap: 12
                readonly property int rowGap: 10
                readonly property int scrollReserve: 8
                readonly property int cardWidth: Math.max(220, Math.floor((width - scrollReserve - colGap * (cols - 1)) / cols))

                cellWidth: cardWidth + colGap
                cellHeight: 68 + rowGap

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 6
                }

                delegate: Item {
                    id: profDelegate
                    width: profileGrid.cellWidth
                    height: profileGrid.cellHeight

                    readonly property bool hasError: String(model.lastError || "").trim().length > 0
                    readonly property real pctRaw: Number(model.usedPercent || 0)
                    readonly property real usedRatio: Math.max(0.0, Math.min(1.0, pctRaw > 1.0 ? pctRaw / 100.0 : pctRaw))

                    UiControls.MhCard {
                        id: profCard
                        width: profileGrid.cardWidth
                        height: 68
                        customRadius: 18
                        elevated: true
                        selected: Boolean(model.isSelected)
                        interactive: true
                        hovered: cardArea.containsMouse

                        MouseArea {
                            id: cardArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!model.isSelected) {
                                    controller.selectProfile(model.id)
                                }
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 10
                            spacing: 10

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    text: model.name || "未命名配置"
                                    color: model.isSelected ? theme.accent : theme.text
                                    font.pixelSize: theme.fontSizeBody
                                    font.weight: Font.Bold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: profilesRoot.buildSubtitle(model.sourceType, model.proxyCount, model.usageText, model.lastError)
                                    color: profDelegate.hasError ? theme.delayBad : theme.subtext
                                    font.pixelSize: theme.fontSizeCaption
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                text: profilesRoot.formatShortTime(model.lastUpdated)
                                color: theme.faint
                                font.pixelSize: theme.fontSizeCaption
                            }

                            Rectangle {
                                visible: Boolean(model.isSelected)
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                radius: 10
                                color: theme.accentFill

                                MhIcon {
                                    anchors.centerIn: parent
                                    name: "check"
                                    size: 12
                                    color: theme.accentText
                                    strokeWidth: 2.2
                                }
                            }

                            UiControls.MhIconButton {
                                id: cardMoreBtn
                                iconName: "more"
                                iconSize: 16
                                iconColor: theme.subtext
                                tooltip: "更多操作"
                                onClicked: profilesRoot.openCardMenu(
                                    cardMoreBtn,
                                    String(model.id || ""),
                                    String(model.name || ""),
                                    String(model.sourceType || "local"),
                                    String(model.subscriptionUrl || "")
                                )
                            }
                        }

                        // Subtle bottom usage hairline indicator for remote subscriptions with quota
                        Rectangle {
                            visible: profDelegate.usedRatio > 0.001
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 18
                            anchors.rightMargin: 18
                            anchors.bottomMargin: 4
                            height: 2
                            radius: 1
                            color: theme.insetSurface

                            Rectangle {
                                width: Math.floor(parent.width * profDelegate.usedRatio)
                                height: parent.height
                                radius: 1
                                color: model.isSelected ? theme.accentFill : theme.subtext
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Import Dropdown Popup
    // =========================================================================
    Popup {
        id: importMenu
        width: 188
        padding: 6
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: UiControls.MhCard {
            elevated: true
            customRadius: 16
            border.width: 1
            border.color: theme.hairline
        }

        contentItem: ColumnLayout {
            spacing: 2

            Repeater {
                model: [
                    { key: "sub", icon: "plus", label: "从订阅链接导入" },
                    { key: "file", icon: "folder", label: "导入本地 YAML" },
                    { key: "tpl", icon: "profiles", label: "新建空白模板" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: 10
                    color: impRowMouse.containsMouse ? theme.hover : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        MhIcon {
                            name: modelData.icon
                            size: 15
                            color: theme.subtext
                        }

                        Text {
                            Layout.fillWidth: true
                            text: modelData.label
                            color: theme.text
                            font.pixelSize: theme.fontSizeSmall
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: impRowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            importMenu.close()
                            if (modelData.key === "sub") {
                                subDialog.open()
                                subUrlField.forceActiveFocus()
                            } else if (modelData.key === "file") {
                                controller.importLocalProfileFile()
                            } else {
                                controller.createDefaultLocalProfile()
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Profile Card Action Menu
    // =========================================================================
    Popup {
        id: cardMenu
        width: 172
        padding: 6
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onClosed: profilesRoot.confirmDeleteArmed = false

        background: UiControls.MhCard {
            elevated: true
            customRadius: 16
            border.width: 1
            border.color: theme.hairline
        }

        contentItem: ColumnLayout {
            spacing: 2

            // Update subscription (remote only)
            Rectangle {
                visible: profilesRoot.menuSourceType === "remote"
                Layout.fillWidth: true
                implicitHeight: 36
                radius: 10
                color: updMouse.containsMouse ? theme.hover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10
                    MhIcon { name: "refresh"; size: 15; color: theme.subtext }
                    Text { Layout.fillWidth: true; text: "更新订阅"; color: theme.text; font.pixelSize: theme.fontSizeSmall }
                }

                MouseArea {
                    id: updMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: !controller.busy
                    onClicked: {
                        const pid = profilesRoot.menuProfileId
                        cardMenu.close()
                        controller.updateProfileSubscription(pid)
                    }
                }
            }

            // Edit YAML
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 36
                radius: 10
                color: editMouse.containsMouse ? theme.hover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10
                    MhIcon { name: "edit"; size: 15; color: theme.subtext }
                    Text { Layout.fillWidth: true; text: "编辑 YAML"; color: theme.text; font.pixelSize: theme.fontSizeSmall }
                }

                MouseArea {
                    id: editMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: !controller.busy
                    onClicked: {
                        const pid = profilesRoot.menuProfileId
                        const pname = profilesRoot.menuProfileName
                        cardMenu.close()
                        profilesRoot.openYamlEditor(pid, pname)
                    }
                }
            }

            // Copy subscription URL (remote only)
            Rectangle {
                visible: profilesRoot.menuSourceType === "remote" && profilesRoot.menuSubscriptionUrl.length > 0
                Layout.fillWidth: true
                implicitHeight: 36
                radius: 10
                color: copyMouse.containsMouse ? theme.hover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10
                    MhIcon { name: "copy"; size: 15; color: theme.subtext }
                    Text { Layout.fillWidth: true; text: "复制订阅链接"; color: theme.text; font.pixelSize: theme.fontSizeSmall }
                }

                MouseArea {
                    id: copyMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const url = profilesRoot.menuSubscriptionUrl
                        cardMenu.close()
                        controller.copyText(url)
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                Layout.topMargin: 2
                Layout.bottomMargin: 2
                Layout.preferredHeight: 1
                color: theme.hairline
            }

            // Delete (two-step inline arm)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 36
                radius: 10
                color: delMouse.containsMouse ? theme.withAlpha(theme.delayBad, theme.dark ? 0.18 : 0.10) : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10
                    MhIcon { name: "trash"; size: 15; color: theme.delayBad }
                    Text {
                        Layout.fillWidth: true
                        text: profilesRoot.confirmDeleteArmed ? "确认删除" : "删除"
                        color: theme.delayBad
                        font.pixelSize: theme.fontSizeSmall
                        font.weight: profilesRoot.confirmDeleteArmed ? Font.Bold : Font.Normal
                    }
                }

                MouseArea {
                    id: delMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: !controller.busy
                    onClicked: {
                        if (profilesRoot.confirmDeleteArmed) {
                            const pid = profilesRoot.menuProfileId
                            cardMenu.close()
                            controller.deleteProfile(pid)
                        } else {
                            profilesRoot.confirmDeleteArmed = true
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Add Subscription Dialog
    // =========================================================================
    Popup {
        id: subDialog
        x: Math.max(16, Math.floor((profilesRoot.width - width) / 2))
        y: Math.max(16, Math.floor((profilesRoot.height - implicitHeight) / 2))
        width: Math.max(320, Math.min(profilesRoot.width - 48, 440))
        modal: true
        focus: true
        padding: 20
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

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
                    text: "从订阅链接导入"
                    color: theme.text
                    font.pixelSize: theme.fontSizeSection
                    font.weight: Font.Bold
                }

                UiControls.MhIconButton {
                    iconName: "close"
                    tooltip: "关闭"
                    onClicked: subDialog.close()
                }
            }

            UiControls.MhTextField {
                id: subUrlField
                Layout.fillWidth: true
                monoFont: true
                placeholderText: "订阅链接 https://..."
                Keys.onReturnPressed: profilesRoot.submitSubscription()
                Keys.onEnterPressed: profilesRoot.submitSubscription()
            }

            UiControls.MhTextField {
                id: subNameField
                Layout.fillWidth: true
                placeholderText: "配置名称（可选）"
                Keys.onReturnPressed: profilesRoot.submitSubscription()
                Keys.onEnterPressed: profilesRoot.submitSubscription()
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 8

                Item { Layout.fillWidth: true }

                UiControls.MhButton {
                    subtleStyle: true
                    text: "取消"
                    onClicked: subDialog.close()
                }

                UiControls.MhButton {
                    primaryStyle: true
                    text: "导入"
                    enabled: !controller.busy && subUrlField.text.trim().length > 0
                    onClicked: profilesRoot.submitSubscription()
                }
            }
        }
    }

    // =========================================================================
    // YAML Editor Modal Popup
    // =========================================================================
    Popup {
        id: yamlPopup
        x: Math.max(16, Math.floor((profilesRoot.width - width) / 2))
        y: Math.max(16, Math.floor((profilesRoot.height - height) / 2))
        width: Math.max(360, Math.min(profilesRoot.width - 48, 760))
        height: Math.max(280, Math.min(profilesRoot.height - 44, 520))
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
                    text: "编辑配置 · " + profilesRoot.editingProfileName
                    color: theme.text
                    font.pixelSize: theme.fontSizeSection
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                }

                UiControls.MhIconButton {
                    iconName: "close"
                    tooltip: "关闭"
                    onClicked: yamlPopup.close()
                }
            }

            UiControls.MhTextArea {
                id: yamlArea
                Layout.fillWidth: true
                Layout.fillHeight: true
                monoFont: true
                placeholderText: "# Mihomo YAML"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item { Layout.fillWidth: true }

                UiControls.MhButton {
                    subtleStyle: true
                    text: "取消"
                    onClicked: yamlPopup.close()
                }

                UiControls.MhButton {
                    primaryStyle: true
                    text: "保存并校验"
                    enabled: !controller.busy && profilesRoot.editingProfileId.length > 0
                    onClicked: {
                        controller.saveProfileYaml(profilesRoot.editingProfileId, yamlArea.text)
                        yamlPopup.close()
                    }
                }
            }
        }
    }
}
