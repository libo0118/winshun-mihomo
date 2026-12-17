import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: profilesRoot

    property string editingProfileId: ""
    property string editingProfileName: ""
    property string confirmDeleteId: ""

    function openYamlEditor(profileId, profileName) {
        editingProfileId = profileId
        editingProfileName = profileName
        yamlArea.text = controller.readProfileYaml(profileId)
        yamlPopup.open()
    }

    function submitSubscription() {
        const url = subUrlField.text.trim()
        if (url.length === 0) return
        controller.addSubscriptionProfile(subNameField.text.trim(), url)
        subNameField.text = ""
        subUrlField.text = ""
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        // Top Add Subscription / Local Import Bar
        UiControls.MhCard {
            Layout.fillWidth: true
            implicitHeight: addBarCol.implicitHeight + 24

            ColumnLayout {
                id: addBarCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "添加订阅或本地配置"
                        color: theme.text
                        font.pixelSize: theme.fontSizeSection
                        font.weight: Font.DemiBold
                    }

                    Item { Layout.fillWidth: true }

                    UiControls.MhButton {
                        tonalStyle: true
                        compact: true
                        text: "导入本地 YAML"
                        enabled: !controller.busy
                        onClicked: controller.importLocalProfileFile()
                    }

                    UiControls.MhButton {
                        compact: true
                        text: "新建直连模板"
                        enabled: !controller.busy
                        onClicked: controller.createDefaultLocalProfile()
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    UiControls.MhTextField {
                        id: subNameField
                        Layout.preferredWidth: 180
                        placeholderText: "配置名称（可选）"
                    }

                    UiControls.MhTextField {
                        id: subUrlField
                        Layout.fillWidth: true
                        monoFont: true
                        placeholderText: "粘贴订阅链接 https://..."
                        Keys.onReturnPressed: profilesRoot.submitSubscription()
                        Keys.onEnterPressed: profilesRoot.submitSubscription()
                    }

                    UiControls.MhButton {
                        primaryStyle: true
                        text: "下载导入"
                        enabled: !controller.busy && subUrlField.text.trim().length > 0
                        onClicked: profilesRoot.submitSubscription()
                    }
                }
            }
        }

        // Section Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "已导入的配置"
                color: theme.text
                font.pixelSize: theme.fontSizeSection
                font.weight: Font.DemiBold
            }

            UiControls.MhBadge {
                labelText: controller.profileModel.count + " 份"
                bgColor: theme.tonalContainer
                textColor: theme.accent
                boldText: true
            }

            Item { Layout.fillWidth: true }

            Text {
                text: "点击卡片即可激活配置，L3 外网模式下自动合入 EasyTier 共存规则"
                color: theme.faint
                font.pixelSize: theme.fontSizeCaption
            }
        }

        // Profiles List / Grid
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            UiControls.MhCard {
                visible: controller.profileModel.count === 0
                anchors.fill: parent

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 10

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "尚未添加任何配置文件"
                        color: theme.text
                        font.pixelSize: theme.fontSizeSection
                        font.weight: Font.DemiBold
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "在上方粘贴机场订阅链接，或点击「导入本地 YAML」/「新建直连模板」"
                        color: theme.subtext
                        font.pixelSize: theme.fontSizeSmall
                    }

                    UiControls.MhButton {
                        Layout.alignment: Qt.AlignHCenter
                        primaryStyle: true
                        text: "创建一份默认模板"
                        enabled: !controller.busy
                        onClicked: controller.createDefaultLocalProfile()
                    }
                }
            }

            ScrollView {
                id: profileScroll
                visible: controller.profileModel.count > 0
                anchors.fill: parent
                contentWidth: availableWidth
                clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                Item {
                    width: profileScroll.availableWidth
                    implicitHeight: profListCol.implicitHeight + 12

                    ColumnLayout {
                        id: profListCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 8
                        spacing: 10

                        Repeater {
                            model: controller.profileModel
                            delegate: UiControls.MhCard {
                                id: profCard
                                Layout.fillWidth: true
                                implicitHeight: profInner.implicitHeight + 24
                                highlighted: Boolean(model.isSelected)
                                interactive: true
                                hovered: profHover.containsMouse

                                MouseArea {
                                    id: profHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!model.isSelected) {
                                            controller.selectProfile(model.id)
                                        }
                                    }
                                }

                                ColumnLayout {
                                    id: profInner
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 14
                                    spacing: 8

                                    // Title + Badges + Actions
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Text {
                                            text: model.name || "未命名配置"
                                            color: model.isSelected ? theme.accent : theme.text
                                            font.pixelSize: theme.fontSizeSection
                                            font.weight: Font.Bold
                                            elide: Text.ElideRight
                                        }

                                        UiControls.MhBadge {
                                            visible: Boolean(model.isSelected)
                                            labelText: "当前激活"
                                            boldText: true
                                            hasBorder: true
                                            dotColor: "#10B981"
                                            bgColor: theme.successBg
                                            borderColor: theme.successBorder
                                            textColor: theme.successText
                                        }

                                        UiControls.MhBadge {
                                            labelText: model.sourceType === "remote" ? "远程订阅" : "本地文件"
                                            bgColor: theme.tonalContainer
                                            textColor: theme.accent
                                        }

                                        UiControls.MhBadge {
                                            labelText: (model.proxyCount || 0) + " 节点"
                                            bgColor: theme.cardSurface
                                            textColor: theme.subtext
                                            hasBorder: true
                                            borderColor: theme.softBorder
                                        }

                                        Item { Layout.fillWidth: true }

                                        UiControls.MhButton {
                                            visible: !model.isSelected
                                            compact: true
                                            primaryStyle: true
                                            text: "启用"
                                            enabled: !controller.busy
                                            onClicked: controller.selectProfile(model.id)
                                        }

                                        UiControls.MhButton {
                                            visible: model.sourceType === "remote"
                                            compact: true
                                            text: "更新订阅"
                                            enabled: !controller.busy
                                            onClicked: controller.updateProfileSubscription(model.id)
                                        }

                                        UiControls.MhButton {
                                            compact: true
                                            tonalStyle: true
                                            text: "编辑 YAML"
                                            enabled: !controller.busy
                                            onClicked: profilesRoot.openYamlEditor(model.id, model.name)
                                        }

                                        UiControls.MhButton {
                                            compact: true
                                            dangerStyle: true
                                            text: profilesRoot.confirmDeleteId === model.id ? "确认删除" : "删除"
                                            enabled: !controller.busy
                                            onClicked: {
                                                if (profilesRoot.confirmDeleteId === model.id) {
                                                    profilesRoot.confirmDeleteId = ""
                                                    controller.deleteProfile(model.id)
                                                } else {
                                                    profilesRoot.confirmDeleteId = model.id
                                                }
                                            }
                                        }
                                    }

                                    // Subscription URL (for remote)
                                    Text {
                                        visible: model.sourceType === "remote" && String(model.subscriptionUrl || "").length > 0
                                        Layout.fillWidth: true
                                        text: model.subscriptionUrl || ""
                                        color: theme.faint
                                        font.pixelSize: theme.fontSizeCaption
                                        font.family: "Consolas"
                                        elide: Text.ElideMiddle
                                    }

                                    // Last error warning
                                    Rectangle {
                                        visible: String(model.lastError || "").length > 0
                                        Layout.fillWidth: true
                                        implicitHeight: errTxt.implicitHeight + 10
                                        radius: theme.rounded ? 8 : 0
                                        color: theme.withAlpha(theme.danger, theme.dark ? 0.20 : 0.10)
                                        border.width: 1
                                        border.color: theme.withAlpha(theme.danger, 0.45)

                                        Text {
                                            id: errTxt
                                            anchors.fill: parent
                                            anchors.margins: 5
                                            text: "更新异常：" + (model.lastError || "")
                                            color: theme.danger
                                            font.pixelSize: theme.fontSizeCaption
                                            wrapMode: Text.WordWrap
                                        }
                                    }

                                    // Wavy Usage Bar & Footer Info
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 12

                                        Text {
                                            text: model.usageText || ""
                                            color: theme.subtext
                                            font.pixelSize: theme.fontSizeCaption
                                        }

                                        UiControls.MhWavyProgressBar {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 14
                                            readonly property real pctRaw: Number(model.usedPercent || 0)
                                            value: Math.max(0.0, Math.min(1.0, pctRaw > 1.0 ? pctRaw / 100.0 : pctRaw))
                                            activeColor: model.isSelected ? theme.accentFill : theme.subtext
                                            trackColor: theme.softBorder
                                        }

                                        Text {
                                            text: Math.round(Number(model.usedPercent || 0)) + "%"
                                            color: theme.accent
                                            font.pixelSize: theme.fontSizeCaption
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            text: "有效期: " + (model.expireText || "--")
                                            color: theme.subtext
                                            font.pixelSize: theme.fontSizeCaption
                                        }

                                        Text {
                                            text: "更新: " + (model.lastUpdated || "未更新")
                                            color: theme.faint
                                            font.pixelSize: theme.fontSizeCaption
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

    // Embedded YAML Editor Modal Popup
    Popup {
        id: yamlPopup
        x: Math.max(12, Math.round((profilesRoot.width - width) / 2))
        y: Math.max(12, Math.round((profilesRoot.height - height) / 2))
        width: Math.max(320, Math.min(profilesRoot.width - 48, 760))
        height: Math.max(260, Math.min(profilesRoot.height - 40, 540))
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape
        padding: 16

        onOpened: controller.setDialogOpen(true)
        onClosed: controller.setDialogOpen(false)

        background: UiControls.MhCard {
            color: theme.surface
            border.color: theme.activeCardBorder
            border.width: 1.5
        }

        contentItem: ColumnLayout {
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: "编辑配置 YAML · " + profilesRoot.editingProfileName
                        color: theme.text
                        font.pixelSize: theme.fontSizeSection
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }
                    Text {
                        text: "保存前将使用 mihomo -t 校验语法，若为当前激活配置将自动热重载"
                        color: theme.subtext
                        font.pixelSize: theme.fontSizeCaption
                    }
                }

                UiControls.MhCloseButton {
                    onClicked: yamlPopup.close()
                }
            }

            UiControls.MhTextArea {
                id: yamlArea
                Layout.fillWidth: true
                Layout.fillHeight: true
                monoFont: true
                placeholderText: "# 在此编辑 Mihomo YAML 配置..."
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item { Layout.fillWidth: true }

                UiControls.MhButton {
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
