import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ApplicationWindow {
    id: root
    visible: false
    width: 1080
    height: 720
    minimumWidth: 880
    minimumHeight: 580
    color: theme.page
    title: "Mihomo"

    palette.window: theme.surface
    palette.windowText: theme.text
    palette.base: theme.surface
    palette.text: theme.text
    palette.button: theme.cardSurface
    palette.buttonText: theme.text
    palette.highlight: theme.accentFill
    palette.highlightedText: theme.accentText

    property bool sidebarCollapsed: false
    property bool toastVisible: false
    property string toastText: ""
    property bool toastIsError: false

    readonly property var navItems: [
        { title: "仪表盘", icon: "dashboard" },
        { title: "代理", icon: "proxies" },
        { title: "配置", icon: "profiles" },
        { title: "连接", icon: "connections" },
        { title: "工具", icon: "tools" }
    ]

    function pageSourceForTab(tabIdx) {
        switch (tabIdx) {
        case 1: return "qrc:/mh/qml/ProxiesView.qml"
        case 2: return "qrc:/mh/qml/ProfilesView.qml"
        case 3: return "qrc:/mh/qml/ConnectionsView.qml"
        case 4: return "qrc:/mh/qml/ToolsView.qml"
        default: return "qrc:/mh/qml/DashboardView.qml"
        }
    }

    onClosing: (close) => {
        if (!controller.standaloneMode && !controller.shuttingDown) {
            close.accepted = false
            controller.hideWindow()
        }
    }

    Timer {
        id: toastTimer
        interval: 3000
        repeat: false
        onTriggered: root.toastVisible = false
    }

    Connections {
        target: controller
        function onStatusChanged() {
            const msg = String(controller.statusMessage || "").trim()
            if (msg.length === 0 || msg === "就绪") {
                return
            }
            root.toastText = msg
            root.toastIsError = Boolean(controller.statusError)
            root.toastVisible = true
            toastTimer.restart()
        }
    }

    Shortcut {
        sequence: "F5"
        enabled: root.visible && !controller.busy && !controller.dialogOpen
        onActivated: controller.refreshAllNow()
    }

    Shortcut {
        sequence: "Ctrl+F"
        enabled: root.visible && !controller.dialogOpen
        onActivated: {
            if (pageLoader.item && typeof pageLoader.item.focusSearch === "function") {
                pageLoader.item.focusSearch()
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible
        onActivated: {
            if (root.toastVisible) {
                root.toastVisible = false
            }
            if (pageLoader.item && typeof pageLoader.item.handleEscape === "function") {
                pageLoader.item.handleEscape()
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // =====================================================================
        // Left Collapsible Navigation Rail (168px expanded / 52px collapsed)
        // =====================================================================
        Rectangle {
            id: sidebar
            readonly property int targetWidth: root.sidebarCollapsed ? 52 : 168
            Layout.preferredWidth: targetWidth
            Layout.minimumWidth: targetWidth
            Layout.maximumWidth: targetWidth
            Layout.fillHeight: true
            color: theme.sidebarBackground

            ColumnLayout {
                anchors.fill: parent
                anchors.topMargin: 16
                anchors.bottomMargin: 14
                anchors.leftMargin: root.sidebarCollapsed ? 6 : 10
                anchors.rightMargin: root.sidebarCollapsed ? 6 : 10
                spacing: 4

                Repeater {
                    model: root.navItems
                    delegate: Rectangle {
                        id: navBtn
                        required property var modelData
                        required property int index
                        readonly property bool selected: controller.activeTab === index

                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        radius: theme.rounded ? 10 : 0
                        color: selected
                            ? theme.hover
                            : (navMouse.containsMouse ? theme.hover : "transparent")
                        Behavior on color { ColorAnimation { duration: 90 } }

                        // Left active accent bar
                        Rectangle {
                            visible: navBtn.selected
                            width: 3
                            height: 18
                            radius: 1.5
                            color: theme.accent
                            anchors.left: parent.left
                            anchors.leftMargin: 3
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: root.sidebarCollapsed ? 0 : 12
                            anchors.rightMargin: root.sidebarCollapsed ? 0 : 10
                            spacing: 10

                            Item {
                                Layout.fillWidth: root.sidebarCollapsed
                                Layout.preferredWidth: root.sidebarCollapsed ? 40 : 20
                                Layout.preferredHeight: 20

                                MhIcon {
                                    anchors.centerIn: parent
                                    name: navBtn.modelData.icon
                                    size: 18
                                    filled: navBtn.selected
                                    color: navBtn.selected ? theme.accent : theme.subtext
                                }
                            }

                            Text {
                                visible: !root.sidebarCollapsed
                                Layout.fillWidth: true
                                text: navBtn.modelData.title
                                color: navBtn.selected ? theme.text : theme.subtext
                                font.pixelSize: theme.fontSizeBody
                                font.weight: navBtn.selected ? Font.Bold : Font.Normal
                                elide: Text.ElideRight
                            }
                        }

                        ToolTip.visible: root.sidebarCollapsed && navMouse.containsMouse
                        ToolTip.text: navBtn.modelData.title
                        ToolTip.delay: 350

                        MouseArea {
                            id: navMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: controller.openPage(navBtn.index)
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                // Bottom-left collapse toggle button
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: root.sidebarCollapsed ? 3 : 4

                    UiControls.MhIconButton {
                        iconName: "collapse"
                        iconSize: 17
                        size: 34
                        iconColor: theme.subtext
                        tooltip: root.sidebarCollapsed ? "展开侧栏" : "收起侧栏"
                        onClicked: root.sidebarCollapsed = !root.sidebarCollapsed
                    }

                    Item {
                        visible: !root.sidebarCollapsed
                        Layout.fillWidth: true
                    }
                }
            }
        }

        // Single 1px hairline divider between sidebar and main workspace
        Rectangle {
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            color: theme.hairline
        }

        // =====================================================================
        // Right Main Workspace (Single-Page On-Demand Loader)
        // =====================================================================
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Loader {
                id: pageLoader
                anchors.fill: parent
                source: root.pageSourceForTab(controller.activeTab)
            }

            // Transient Bottom-Center Toast Pill (auto-dismisses after 3s)
            UiControls.MhCard {
                id: toastCard
                visible: root.toastVisible && root.toastText.length > 0
                elevated: true
                customRadius: 18
                color: root.toastIsError ? theme.danger : theme.surface
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 18
                width: Math.min(Math.max(160, toastRow.implicitWidth + 28), Math.max(220, parent.width - 48))
                height: 36

                RowLayout {
                    id: toastRow
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, toastCard.width - 24)
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: root.toastIsError ? "#FFFFFF" : theme.delayGood
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.toastText
                        color: root.toastIsError ? "#FFFFFF" : theme.text
                        font.pixelSize: theme.fontSizeSmall
                        font.weight: Font.Normal
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toastVisible = false
                }
            }
        }
    }
}
