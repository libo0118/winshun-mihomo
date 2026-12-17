import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Shapes

Item {
    component MhCard: Rectangle {
        id: mhCard
        property bool elevated: false
        property bool blockTone: false
        property bool tonal: false
        property bool selected: false
        property bool highlighted: false
        property bool interactive: false
        property bool hovered: false
        property real customRadius: -1

        readonly property bool isSelectedVisual: selected || highlighted

        radius: customRadius >= 0
            ? (theme.rounded ? customRadius : 0)
            : (theme.rounded ? 20 : 0)
        color: (blockTone || tonal)
            ? theme.cardSurface
            : (interactive && hovered ? theme.cardSurface : theme.surface)
        border.width: isSelectedVisual ? 1.5 : 0
        border.color: isSelectedVisual ? theme.accent : "transparent"

        Behavior on color { ColorAnimation { duration: 100 } }

        // Soft non-shader elevation shadow (only when not clipped)
        Rectangle {
            z: -1
            visible: mhCard.elevated && !mhCard.clip
            x: 0
            y: 1
            width: parent.width
            height: parent.height
            radius: parent.radius
            color: theme.cardShadow
        }
    }

    component MhButton: Button {
        id: mhBtn
        property bool primaryStyle: false
        property bool tonalStyle: false
        property bool dangerStyle: false
        property bool subtleStyle: false
        property bool compact: false
        property bool pill: true
        property string iconName: ""

        implicitHeight: compact ? 30 : 34
        leftPadding: compact ? 12 : 16
        rightPadding: compact ? 12 : 16
        hoverEnabled: true
        focusPolicy: Qt.NoFocus

        readonly property color rawTextColor: primaryStyle
            ? theme.accentText
            : (tonalStyle
                ? theme.accent
                : (dangerStyle ? theme.danger : theme.text))
        readonly property color effectiveTextColor: enabled
            ? rawTextColor
            : theme.withAlpha(rawTextColor, 0.42)

        contentItem: Row {
            spacing: mhBtn.iconName.length > 0 && mhBtn.text.length > 0 ? 6 : 0
            anchors.centerIn: parent

            MhIcon {
                visible: mhBtn.iconName.length > 0
                name: mhBtn.iconName
                size: mhBtn.compact ? 14 : 16
                color: mhBtn.effectiveTextColor
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                visible: mhBtn.text.length > 0
                text: mhBtn.text
                color: mhBtn.effectiveTextColor
                font.pixelSize: mhBtn.compact ? theme.fontSizeCaption : theme.fontSizeSmall
                font.weight: (mhBtn.primaryStyle || mhBtn.tonalStyle) ? Font.Bold : Font.Normal
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        background: Rectangle {
            radius: theme.rounded
                ? (mhBtn.pill ? Math.floor(height / 2) : 12)
                : 0
            color: !mhBtn.enabled
                ? (mhBtn.subtleStyle ? "transparent" : theme.withAlpha(theme.insetSurface, 0.55))
                : (mhBtn.primaryStyle
                    ? (mhBtn.down ? theme.pressed : (mhBtn.hovered ? theme.withAlpha(theme.accentFill, 0.90) : theme.accentFill))
                    : (mhBtn.tonalStyle
                        ? (mhBtn.down ? theme.withAlpha(theme.accent, 0.24) : (mhBtn.hovered ? theme.withAlpha(theme.accent, 0.18) : theme.accentSoft))
                        : (mhBtn.dangerStyle
                            ? (mhBtn.down ? theme.withAlpha(theme.danger, 0.24) : (mhBtn.hovered ? theme.withAlpha(theme.danger, 0.16) : theme.withAlpha(theme.danger, 0.10)))
                            : (mhBtn.subtleStyle
                                ? (mhBtn.down ? theme.insetSurface : (mhBtn.hovered ? theme.hover : "transparent"))
                                : (mhBtn.down ? theme.insetSurface : (mhBtn.hovered ? theme.insetSurface : theme.cardSurface))))))
            border.width: 0
            Behavior on color { ColorAnimation { duration: 90 } }
        }
    }

    component MhIconButton: Button {
        id: mhIconBtn
        property string iconName: ""
        property color iconColor: theme.text
        property real iconSize: 16
        property real size: 34
        property bool tonal: false
        property bool primaryStyle: false
        property bool dangerStyle: false
        property bool filledIcon: false
        property bool active: false
        property string tooltip: ""
        property string tooltipText: ""

        readonly property string effectiveTooltip: tooltip.length > 0 ? tooltip : tooltipText

        implicitWidth: size
        implicitHeight: size
        padding: 0
        hoverEnabled: true
        focusPolicy: Qt.NoFocus

        ToolTip.visible: hovered && effectiveTooltip.length > 0
        ToolTip.text: effectiveTooltip
        ToolTip.delay: 450

        readonly property color rawIconColor: primaryStyle
            ? theme.accentText
            : (dangerStyle
                ? theme.danger
                : (active ? theme.accent : iconColor))

        contentItem: Item {
            MhIcon {
                anchors.centerIn: parent
                name: mhIconBtn.iconName
                size: mhIconBtn.iconSize
                filled: mhIconBtn.filledIcon || mhIconBtn.active
                color: mhIconBtn.enabled
                    ? mhIconBtn.rawIconColor
                    : theme.withAlpha(mhIconBtn.rawIconColor, 0.38)
            }
        }

        background: Rectangle {
            radius: theme.rounded ? Math.floor(height / 2) : 0
            color: !mhIconBtn.enabled
                ? (mhIconBtn.tonal ? theme.withAlpha(theme.cardSurface, 0.5) : "transparent")
                : (mhIconBtn.primaryStyle
                    ? (mhIconBtn.down ? theme.pressed : (mhIconBtn.hovered ? theme.withAlpha(theme.accentFill, 0.88) : theme.accentFill))
                    : (mhIconBtn.dangerStyle
                        ? (mhIconBtn.hovered ? theme.withAlpha(theme.danger, 0.16) : "transparent")
                        : (mhIconBtn.active
                            ? theme.accentSoft
                            : (mhIconBtn.tonal
                                ? (mhIconBtn.down ? theme.insetSurface : (mhIconBtn.hovered ? theme.insetSurface : theme.surface))
                                : (mhIconBtn.down ? theme.insetSurface : (mhIconBtn.hovered ? theme.hover : "transparent"))))))
            border.width: 0
            Behavior on color { ColorAnimation { duration: 90 } }
        }
    }

    component MhIconPillGroup: Rectangle {
        id: pillGroup
        default property alias items: pillRow.data
        implicitWidth: pillRow.implicitWidth + 6
        implicitHeight: 34
        radius: theme.rounded ? 17 : 0
        color: theme.surface
        border.width: 0

        RowLayout {
            id: pillRow
            anchors.fill: parent
            anchors.leftMargin: 3
            anchors.rightMargin: 3
            spacing: 2
        }
    }

    component MhBadge: Rectangle {
        id: mhPill
        property string labelText: ""
        property color bgColor: theme.cardSurface
        property color textColor: theme.subtext
        property color dotColor: "transparent"
        property bool boldText: false
        property real pillRadius: theme.rounded ? 11 : 0
        property int horizontalPad: 9
        property int maxLabelWidth: 0
        property int badgeHeight: 22

        readonly property bool hasDot: dotColor.a > 0.01
        readonly property int dotBlockWidth: hasDot ? 11 : 0
        readonly property int measuredTextWidth: Math.ceil(pillLbl.implicitWidth) + 2
        readonly property int effectiveLabelWidth: maxLabelWidth > 0
            ? Math.min(measuredTextWidth, maxLabelWidth)
            : measuredTextWidth

        implicitWidth: effectiveLabelWidth + dotBlockWidth + horizontalPad * 2
        implicitHeight: badgeHeight
        radius: pillRadius
        color: bgColor
        border.width: 0

        Row {
            anchors.centerIn: parent
            spacing: 5

            Rectangle {
                visible: mhPill.hasDot
                width: 6
                height: 6
                radius: 3
                color: mhPill.dotColor
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                id: pillLbl
                width: mhPill.maxLabelWidth > 0 ? mhPill.effectiveLabelWidth : implicitWidth
                horizontalAlignment: Text.AlignHCenter
                text: mhPill.labelText
                color: mhPill.textColor
                font.pixelSize: theme.fontSizeCaption
                font.weight: mhPill.boldText ? Font.Bold : Font.Normal
                elide: mhPill.maxLabelWidth > 0 ? Text.ElideRight : Text.ElideNone
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    component MhSwitch: Switch {
        id: mhSw
        property bool boldLabel: false
        readonly property int trackWidth: 44
        readonly property int trackHeight: 26

        implicitWidth: leftPadding + rightPadding
            + (mhSw.text.length > 0 ? (trackWidth + spacing + switchLbl.implicitWidth) : trackWidth)
        implicitHeight: Math.max(trackHeight, switchLbl.implicitHeight)
        leftPadding: 0
        rightPadding: 0
        spacing: mhSw.text.length > 0 ? 10 : 0
        hoverEnabled: true
        focusPolicy: Qt.NoFocus

        indicator: Rectangle {
            width: mhSw.trackWidth
            height: mhSw.trackHeight
            implicitWidth: mhSw.trackWidth
            implicitHeight: mhSw.trackHeight
            x: mhSw.leftPadding
            y: Math.floor((mhSw.height - height) / 2)
            radius: theme.rounded ? Math.floor(height / 2) : 2
            color: !mhSw.enabled
                ? theme.withAlpha(mhSw.checked ? theme.accentFill : theme.insetSurface, 0.45)
                : (mhSw.checked ? theme.accentFill : theme.insetSurface)
            border.width: 0
            Behavior on color { ColorAnimation { duration: 120 } }

            Rectangle {
                width: 20
                height: 20
                y: 3
                x: mhSw.checked ? (parent.width - width - 3) : 3
                radius: theme.rounded ? 10 : 1
                color: "#FFFFFF"
                Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
            }
        }

        contentItem: Text {
            id: switchLbl
            visible: mhSw.text.length > 0
            text: mhSw.text
            color: mhSw.enabled ? theme.text : theme.withAlpha(theme.text, 0.45)
            font.pixelSize: theme.fontSizeBody
            font.weight: mhSw.boldLabel ? Font.Bold : Font.Normal
            leftPadding: mhSw.text.length > 0 ? (mhSw.trackWidth + mhSw.spacing) : 0
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        background: Item {}
    }

    component MhSegmentedBar: Rectangle {
        id: segBar
        property var options: []
        property string currentValue: ""
        property bool compact: false
        signal activated(string value)

        implicitHeight: compact ? 32 : 38
        implicitWidth: Math.max(176, segRow.implicitWidth + 8)
        radius: theme.rounded ? Math.floor(height / 2) : 0
        color: theme.cardSurface
        border.width: 0

        RowLayout {
            id: segRow
            anchors.fill: parent
            anchors.margins: 3
            spacing: 3

            Repeater {
                model: Array.isArray(segBar.options) ? segBar.options : []
                delegate: Rectangle {
                    id: segItem
                    required property var modelData
                    required property int index

                    readonly property string itemValue: (typeof modelData === "object" && modelData !== null && modelData.value !== undefined)
                        ? String(modelData.value) : String(modelData)
                    readonly property string itemLabel: (typeof modelData === "object" && modelData !== null && modelData.label !== undefined)
                        ? String(modelData.label) : String(modelData)
                    readonly property string itemIcon: (typeof modelData === "object" && modelData !== null && modelData.icon !== undefined)
                        ? String(modelData.icon) : ""
                    readonly property bool isActive: segBar.currentValue === itemValue

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitWidth: Math.max(54, segInner.implicitWidth + 20)
                    radius: theme.rounded ? Math.floor(height / 2) : 0
                    color: isActive
                        ? (segBar.enabled ? theme.accentFill : theme.withAlpha(theme.accentFill, 0.5))
                        : (segMouse.containsMouse && segBar.enabled ? theme.hover : "transparent")
                    Behavior on color { ColorAnimation { duration: 110 } }

                    Row {
                        id: segInner
                        anchors.centerIn: parent
                        spacing: 5

                        MhIcon {
                            visible: segItem.itemIcon.length > 0
                            name: segItem.itemIcon
                            size: 14
                            color: segItem.isActive ? theme.accentText : theme.subtext
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: segItem.itemLabel
                            color: segItem.isActive
                                ? theme.accentText
                                : (segBar.enabled ? theme.subtext : theme.withAlpha(theme.subtext, 0.45))
                            font.pixelSize: segBar.compact ? theme.fontSizeCaption : theme.fontSizeSmall
                            font.weight: segItem.isActive ? Font.Bold : Font.Normal
                            elide: Text.ElideRight
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: segMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: segBar.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: segBar.enabled
                        onClicked: {
                            if (segBar.currentValue !== segItem.itemValue) {
                                segBar.activated(segItem.itemValue)
                            }
                        }
                    }
                }
            }
        }
    }

    component MhSparklineCanvas: Item {
        id: sparkRoot
        property var values: []
        property color strokeColor: theme.chartDownload
        property real lineWidth: 2.0

        implicitHeight: 52
        clip: true

        function buildPaths(w, h, vals) {
            if (w <= 4 || h <= 4) return { stroke: "", fill: "" }
            const src = Array.isArray(vals) ? vals : []
            const pts = []
            let maxVal = 0
            for (let i = 0; i < src.length; ++i) {
                const v = Number(src[i])
                const safe = (isFinite(v) && v > 0) ? v : 0
                if (safe > maxVal) maxVal = safe
                pts.push(safe)
            }
            const padTop = 5
            const padBottom = 3
            const usableH = Math.max(4, h - padTop - padBottom)
            const baseY = h - padBottom

            const coords = []
            if (pts.length < 2) {
                const y0 = baseY - (maxVal > 0 ? usableH * 0.45 : 1.5)
                coords.push({ x: 0, y: y0 })
                coords.push({ x: w, y: y0 })
            } else {
                const scaleMax = maxVal > 0 ? maxVal * 1.12 : 1.0
                for (let i = 0; i < pts.length; ++i) {
                    const x = (i / (pts.length - 1)) * w
                    const ratio = maxVal > 0 ? (pts[i] / scaleMax) : 0.03
                    const y = baseY - ratio * usableH
                    coords.push({ x: x, y: y })
                }
            }

            let d = "M " + coords[0].x.toFixed(1) + " " + coords[0].y.toFixed(1)
            for (let i = 0; i < coords.length - 1; ++i) {
                const p0 = coords[i]
                const p1 = coords[i + 1]
                const mx = ((p0.x + p1.x) * 0.5).toFixed(1)
                const my = ((p0.y + p1.y) * 0.5).toFixed(1)
                if (i === 0) {
                    d += " L " + mx + " " + my
                } else {
                    d += " Q " + p0.x.toFixed(1) + " " + p0.y.toFixed(1) + " " + mx + " " + my
                }
            }
            const last = coords[coords.length - 1]
            d += " L " + last.x.toFixed(1) + " " + last.y.toFixed(1)
            const fillD = d + " L " + w.toFixed(1) + " " + h.toFixed(1) + " L 0 " + h.toFixed(1) + " Z"
            return { stroke: d, fill: fillD }
        }

        readonly property var computedPaths: buildPaths(width, height, values)

        Shape {
            anchors.fill: parent
            preferredRendererType: controller.hardwareAccelerated ? Shape.CurveRenderer : Shape.GeometryRenderer

            ShapePath {
                strokeColor: "transparent"
                strokeWidth: 0
                fillGradient: LinearGradient {
                    x1: 0; y1: 0
                    x2: 0; y2: Math.max(1, sparkRoot.height)
                    GradientStop { position: 0.0; color: theme.withAlpha(sparkRoot.strokeColor, theme.dark ? 0.30 : 0.22) }
                    GradientStop { position: 1.0; color: theme.withAlpha(sparkRoot.strokeColor, 0.0) }
                }
                PathSvg { path: sparkRoot.computedPaths.fill }
            }

            ShapePath {
                strokeColor: sparkRoot.strokeColor
                strokeWidth: sparkRoot.lineWidth
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: sparkRoot.computedPaths.stroke }
            }
        }
    }

    component MhWavyProgress: Item {
        id: wavyRoot
        property real value: 0.0
        property color activeColor: theme.accentFill
        property color trackColor: theme.insetSurface
        property real amplitude: 2.5
        property real wavelength: 14.0

        implicitHeight: 12
        implicitWidth: 160

        readonly property real clamped: Math.max(0.0, Math.min(1.0, Number(value) || 0.0))

        function buildWavePath(w, h, val) {
            if (w <= 8 || h <= 2 || val <= 0.005) return ""
            const padX = 3
            const usableW = Math.max(1, w - padX * 2)
            const splitX = padX + usableW * val
            const midY = h * 0.5
            const steps = Math.max(8, Math.ceil((splitX - padX) / 2.0))
            let d = ""
            for (let i = 0; i <= steps; ++i) {
                const x = padX + ((splitX - padX) * i) / steps
                const phase = ((x - padX) / wavyRoot.wavelength) * Math.PI * 2.0
                const y = midY + Math.sin(phase) * wavyRoot.amplitude
                d += (i === 0 ? "M " : " L ") + x.toFixed(1) + " " + y.toFixed(1)
            }
            return d
        }

        function buildTrackPath(w, h, val) {
            if (w <= 8 || h <= 2) return ""
            const padX = 3
            const usableW = Math.max(1, w - padX * 2)
            const splitX = padX + usableW * val
            const startX = val > 0.005 ? Math.min(w - padX - 6, splitX + 6) : padX
            const endX = w - padX - 5
            if (startX >= endX) return ""
            const midY = (h * 0.5).toFixed(1)
            return "M " + startX.toFixed(1) + " " + midY + " L " + endX.toFixed(1) + " " + midY
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: controller.hardwareAccelerated ? Shape.CurveRenderer : Shape.GeometryRenderer

            ShapePath {
                strokeColor: wavyRoot.trackColor
                strokeWidth: 2.6
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathSvg { path: wavyRoot.buildTrackPath(wavyRoot.width, wavyRoot.height, wavyRoot.clamped) }
            }

            ShapePath {
                strokeColor: wavyRoot.activeColor
                strokeWidth: 2.8
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: wavyRoot.buildWavePath(wavyRoot.width, wavyRoot.height, wavyRoot.clamped) }
            }
        }

        Rectangle {
            visible: wavyRoot.clamped < 0.98 && wavyRoot.width > 12
            width: 4
            height: 4
            radius: 2
            x: Math.max(0, wavyRoot.width - 6)
            y: Math.floor((wavyRoot.height - 4) / 2)
            color: wavyRoot.activeColor
        }
    }

    component MhScallopedFab: Item {
        id: scallopedFab
        property bool active: false
        property bool busy: false
        property color activeColor: theme.accentFill
        property color idleColor: theme.accentSoft
        property color activeIconColor: theme.accentText
        property color idleIconColor: theme.accent
        signal clicked()

        implicitWidth: 80
        implicitHeight: 80

        readonly property string cookie9Svg: "M 97.40 50.00 C 97.40 52.49 94.20 55.27 92.35 57.47 C 90.49 59.67 87.12 60.86 86.27 63.20 C 85.42 65.54 87.23 68.62 87.24 71.50 C 87.25 74.38 87.91 78.56 86.31 80.47 C 84.71 82.37 80.47 82.45 77.64 82.94 C 74.80 83.43 71.46 82.18 69.30 83.43 C 67.14 84.67 66.55 88.20 64.71 90.41 C 62.86 92.62 60.68 96.25 58.23 96.68 C 55.78 97.11 52.49 94.44 50.00 93.00 C 47.51 91.56 45.75 88.45 43.30 88.01 C 40.85 87.58 38.13 89.90 35.29 90.41 C 32.46 90.91 28.46 92.29 26.30 91.05 C 24.14 89.81 23.34 85.65 22.36 82.94 C 21.38 80.23 22.03 76.72 20.43 74.81 C 18.83 72.90 15.26 72.93 12.76 71.50 C 10.27 70.07 6.31 68.55 5.46 66.21 C 4.61 63.87 6.66 60.17 7.65 57.47 C 8.64 54.76 11.40 52.49 11.40 50.00 C 11.40 47.51 8.64 45.24 7.65 42.53 C 6.66 39.83 4.61 36.13 5.46 33.79 C 6.31 31.45 10.27 29.93 12.76 28.50 C 15.26 27.07 18.83 27.10 20.43 25.19 C 22.03 23.28 21.38 19.77 22.36 17.06 C 23.34 14.35 24.14 10.19 26.30 8.95 C 28.46 7.71 32.46 9.09 35.29 9.59 C 38.13 10.10 40.85 12.42 43.30 11.99 C 45.75 11.55 47.51 8.44 50.00 7.00 C 52.49 5.56 55.78 2.89 58.23 3.32 C 60.68 3.75 62.86 7.38 64.71 9.59 C 66.55 11.80 67.14 15.33 69.30 16.57 C 71.46 17.82 74.80 16.57 77.64 17.06 C 80.47 17.55 84.71 17.63 86.31 19.53 C 87.91 21.44 87.25 25.62 87.24 28.50 C 87.23 31.38 85.42 34.46 86.27 36.80 C 87.12 39.14 90.49 40.33 92.35 42.53 C 94.20 44.73 97.40 47.51 97.40 50.00 Z"

        readonly property color fillCol: !enabled
            ? theme.withAlpha(active ? activeColor : idleColor, 0.5)
            : (active
                ? (fabMouse.containsMouse ? theme.withAlpha(activeColor, 0.90) : activeColor)
                : (fabMouse.containsMouse ? theme.withAlpha(theme.accent, 0.24) : idleColor))
        readonly property color iconCol: active ? activeIconColor : idleIconColor

        Shape {
            width: 100
            height: 100
            preferredRendererType: controller.hardwareAccelerated ? Shape.CurveRenderer : Shape.GeometryRenderer
            transform: Scale {
                xScale: scallopedFab.width / 100.0
                yScale: scallopedFab.height / 100.0
            }

            ShapePath {
                strokeColor: "transparent"
                strokeWidth: 0
                fillColor: scallopedFab.fillCol
                Behavior on fillColor { ColorAnimation { duration: 120 } }
                PathSvg { path: scallopedFab.cookie9Svg }
            }
        }

        MhIcon {
            anchors.centerIn: parent
            name: scallopedFab.busy ? "more" : (scallopedFab.active ? "pause" : "play")
            filled: true
            size: Math.round(Math.min(scallopedFab.width, scallopedFab.height) * 0.34)
            color: scallopedFab.iconCol
        }

        MouseArea {
            id: fabMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: scallopedFab.enabled && !scallopedFab.busy ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: scallopedFab.enabled && !scallopedFab.busy
            onClicked: scallopedFab.clicked()
        }
    }

    component MhCheckBox: CheckBox {
        id: mhCb
        readonly property int boxSize: 18
        implicitWidth: leftPadding + rightPadding
            + (mhCb.text.length > 0 ? (boxSize + spacing + mhCbLbl.implicitWidth) : boxSize)
        implicitHeight: Math.max(24, mhCbLbl.implicitHeight)
        leftPadding: 0
        rightPadding: 0
        spacing: mhCb.text.length > 0 ? 8 : 0
        hoverEnabled: true
        focusPolicy: Qt.NoFocus

        indicator: Rectangle {
            width: mhCb.boxSize
            height: mhCb.boxSize
            implicitWidth: mhCb.boxSize
            implicitHeight: mhCb.boxSize
            x: mhCb.leftPadding
            y: Math.floor((mhCb.height - height) / 2)
            radius: theme.rounded ? 5 : 0
            color: mhCb.checked
                ? (mhCb.enabled ? theme.accentFill : theme.withAlpha(theme.accentFill, 0.45))
                : (mhCb.hovered && mhCb.enabled ? theme.insetSurface : theme.cardSurface)
            border.width: mhCb.checked ? 0 : 1
            border.color: mhCb.hovered ? theme.accent : theme.hairline
            Behavior on color { ColorAnimation { duration: 90 } }

            MhIcon {
                visible: mhCb.checked
                anchors.centerIn: parent
                name: "check"
                size: 13
                strokeWidth: 2.2
                color: theme.accentText
            }
        }

        contentItem: Text {
            id: mhCbLbl
            visible: mhCb.text.length > 0
            text: mhCb.text
            color: mhCb.enabled ? theme.text : theme.withAlpha(theme.text, 0.45)
            font.pixelSize: theme.fontSizeSmall
            font.weight: Font.Normal
            leftPadding: mhCb.text.length > 0 ? (mhCb.boxSize + mhCb.spacing) : 0
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        background: Item {}
    }

    component MhTextField: TextField {
        id: mhTf
        property bool monoFont: false
        implicitHeight: 34
        leftPadding: 11
        rightPadding: 11
        color: enabled ? theme.text : theme.withAlpha(theme.text, 0.48)
        placeholderTextColor: theme.faint
        selectedTextColor: theme.accentText
        selectionColor: theme.accentFill
        font.pixelSize: theme.fontSizeSmall
        font.weight: Font.Normal
        font.family: monoFont ? "Consolas" : Qt.application.font.family
        verticalAlignment: TextInput.AlignVCenter
        background: Rectangle {
            color: mhTf.readOnly ? theme.cardSurface : theme.surface
            radius: theme.rounded ? 10 : 0
            border.width: mhTf.activeFocus ? 1.5 : 1
            border.color: mhTf.activeFocus ? theme.accent : theme.hairline
        }
    }

    component MhTextArea: ScrollView {
        id: mhTaWrap
        property alias text: mhTa.text
        property alias placeholderText: mhTa.placeholderText
        property alias readOnly: mhTa.readOnly
        property bool monoFont: true
        property bool fieldActiveFocus: mhTa.activeFocus

        implicitHeight: 110
        contentWidth: availableWidth
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

        background: Rectangle {
            color: mhTa.readOnly ? theme.cardSurface : theme.surface
            radius: theme.rounded ? 12 : 0
            border.width: mhTa.activeFocus ? 1.5 : 1
            border.color: mhTa.activeFocus ? theme.accent : theme.hairline
        }

        TextArea {
            id: mhTa
            color: theme.text
            placeholderTextColor: theme.faint
            selectedTextColor: theme.accentText
            selectionColor: theme.accentFill
            font.pixelSize: theme.fontSizeSmall
            font.weight: Font.Normal
            font.family: mhTaWrap.monoFont ? "Consolas" : Qt.application.font.family
            wrapMode: TextEdit.Wrap
            padding: 10
            background: Item {}
        }
    }

    component MhCloseButton: MhIconButton {
        iconName: "close"
        iconSize: 15
        size: 28
        dangerStyle: true
        tooltip: "关闭"
    }
}
