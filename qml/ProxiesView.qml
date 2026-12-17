import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: proxiesRoot

    property string searchKeyword: ""

    function delayBg(level) {
        if (level === "good") return theme.successBg
        if (level === "warn") return theme.warningBg
        if (level === "bad") return theme.withAlpha(theme.danger, theme.dark ? 0.22 : 0.12)
        return theme.badgeNeutralBg
    }

    function delayFg(level) {
        if (level === "good") return theme.successText
        if (level === "warn") return theme.warningText
        if (level === "bad") return theme.danger
        return theme.badgeNeutralText
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        // Top Proxy Group Horizontal Pill Tabs
        UiControls.MhCard {
            Layout.fillWidth: true
            Layout.preferredHeight: 62

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 10

                Flickable {
                    id: groupFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: groupRow.implicitWidth
                    contentHeight: height
                    clip: true
                    flickableDirection: Flickable.HorizontalFlick

                    Row {
                        id: groupRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            visible: controller.proxyGroupModel.count === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "暂无可用代理组（核心启动或旁路由 API 可达后自动加载）"
                            color: theme.faint
                            font.pixelSize: theme.fontSizeSmall
                        }

                        Repeater {
                            model: controller.proxyGroupModel
                            delegate: Rectangle {
                                id: groupChip
                                readonly property bool isSel: model.name === controller.selectedGroupName
                                height: 38
                                width: chipRow.implicitWidth + 20
                                radius: theme.rounded ? 19 : 0
                                color: isSel
                                    ? theme.accentFill
                                    : (chipMouse.containsMouse ? theme.hover : theme.cardSurface)
                                border.width: isSel ? 0 : 1
                                border.color: chipMouse.containsMouse ? theme.accent : theme.softBorder
                                Behavior on color { ColorAnimation { duration: 100 } }

                                Row {
                                    id: chipRow
                                    anchors.centerIn: parent
                                    spacing: 7

                                    Rectangle {
                                        width: 22
                                        height: 22
                                        radius: 11
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: groupChip.isSel
                                            ? theme.withAlpha(theme.accentText, 0.22)
                                            : theme.tonalContainer

                                        Text {
                                            anchors.centerIn: parent
                                            text: model.monogram || "P"
                                            color: groupChip.isSel ? theme.accentText : theme.accent
                                            font.pixelSize: theme.fontSizeCaption
                                            font.weight: Font.Bold
                                        }
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: model.name || ""
                                        color: groupChip.isSel ? theme.accentText : theme.text
                                        font.pixelSize: theme.fontSizeSmall
                                        font.weight: groupChip.isSel ? Font.DemiBold : Font.Normal
                                    }

                                    Text {
                                        visible: (model.current || "").length > 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "· " + model.current
                                        color: groupChip.isSel
                                            ? theme.withAlpha(theme.accentText, 0.85)
                                            : theme.subtext
                                        font.pixelSize: theme.fontSizeCaption
                                    }
                                }

                                MouseArea {
                                    id: chipMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: controller.selectProxyGroup(model.name)
                                }
                            }
                        }
                    }
                }

                UiControls.MhButton {
                    primaryStyle: true
                    pill: true
                    text: "一键测速"
                    enabled: !controller.busy && controller.selectedGroupName.length > 0
                    onClicked: controller.testGroupDelays(controller.selectedGroupName)
                }
            }
        }

        // Sub-header: Group summary + node search box
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: controller.selectedGroupName.length > 0
                    ? ("当前策略组：" + controller.selectedGroupName)
                    : "代理节点列表"
                color: theme.text
                font.pixelSize: theme.fontSizeSection
                font.weight: Font.DemiBold
            }

            UiControls.MhBadge {
                labelText: controller.proxyNodeModel.count + " 个节点"
                bgColor: theme.tonalContainer
                textColor: theme.accent
                boldText: true
            }

            Text {
                text: "左键切换节点 · 右键或点测速检测单节点延迟"
                color: theme.faint
                font.pixelSize: theme.fontSizeCaption
            }

            Item { Layout.fillWidth: true }

            UiControls.MhTextField {
                id: nodeSearch
                Layout.preferredWidth: 210
                placeholderText: "筛选节点名称或协议…"
                onTextChanged: proxiesRoot.searchKeyword = text.trim().toLowerCase()
            }
        }

        // Responsive 2-3 Column Node Card Grid
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            UiControls.MhCard {
                visible: controller.proxyNodeModel.count === 0
                anchors.fill: parent

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 10

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "当前策略组暂无节点"
                        color: theme.text
                        font.pixelSize: theme.fontSizeSection
                        font.weight: Font.DemiBold
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "请先在「配置订阅」中导入配置并启动代理，或确保旁路由控制 API 可达"
                        color: theme.subtext
                        font.pixelSize: theme.fontSizeSmall
                    }
                }
            }

            ScrollView {
                id: nodeScroll
                visible: controller.proxyNodeModel.count > 0
                anchors.fill: parent
                contentWidth: availableWidth
                clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                Item {
                    id: nodeGridHost
                    width: nodeScroll.availableWidth
                    implicitHeight: nodeFlow.implicitHeight + 12

                    readonly property int cols: width >= 740 ? 3 : 2
                    readonly property real gap: 10
                    readonly property real cardW: Math.max(200, Math.floor((width - 8 - gap * (cols - 1)) / cols))

                    Flow {
                        id: nodeFlow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 8
                        spacing: nodeGridHost.gap

                        Repeater {
                            model: controller.proxyNodeModel
                            delegate: UiControls.MhCard {
                                id: nodeCard
                                readonly property bool matchesFilter: proxiesRoot.searchKeyword.length === 0
                                    || String(model.name || "").toLowerCase().indexOf(proxiesRoot.searchKeyword) >= 0
                                    || String(model.type || "").toLowerCase().indexOf(proxiesRoot.searchKeyword) >= 0

                                visible: matchesFilter
                                width: matchesFilter ? nodeGridHost.cardW : 0
                                height: matchesFilter ? 76 : 0
                                highlighted: Boolean(model.selected)
                                interactive: true
                                hovered: cardMouse.containsMouse
                                customRadius: 12

                                MouseArea {
                                    id: cardMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            controller.testSingleNodeDelay(model.name)
                                        } else {
                                            controller.selectProxyNode(controller.selectedGroupName, model.name)
                                        }
                                    }
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 11
                                    spacing: 8

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            visible: Boolean(model.selected)
                                            Layout.preferredWidth: 7
                                            Layout.preferredHeight: 7
                                            radius: 3.5
                                            color: theme.accentFill
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: model.name || ""
                                            color: model.selected ? theme.accent : theme.text
                                            font.pixelSize: theme.fontSizeBody
                                            font.weight: model.selected ? Font.Bold : Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        UiControls.MhButton {
                                            compact: true
                                            subtleStyle: true
                                            text: "测速"
                                            implicitHeight: 22
                                            leftPadding: 6
                                            rightPadding: 6
                                            enabled: !controller.busy
                                            onClicked: controller.testSingleNodeDelay(model.name)
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        UiControls.MhBadge {
                                            labelText: model.type || "Proxy"
                                            badgeHeight: 20
                                            horizontalPad: 7
                                            bgColor: theme.cardSurface
                                            textColor: theme.subtext
                                            hasBorder: true
                                            borderColor: theme.softBorder
                                        }

                                        Item { Layout.fillWidth: true }

                                        UiControls.MhBadge {
                                            visible: String(model.delayText || "").length > 0
                                            labelText: model.delayText || ""
                                            badgeHeight: 20
                                            horizontalPad: 8
                                            boldText: true
                                            bgColor: proxiesRoot.delayBg(model.delayLevel)
                                            textColor: proxiesRoot.delayFg(model.delayLevel)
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
