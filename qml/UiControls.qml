import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    component MhCard: Rectangle {
        id: mhCard
        property bool highlighted: false
        property bool tonal: false
        property bool interactive: false
        property bool hovered: false
        property real customRadius: -1

        radius: customRadius >= 0
            ? (theme.rounded ? customRadius : 0)
            : (theme.rounded ? Math.max(theme.cardRadius, 14) : 0)
        color: highlighted
            ? theme.activeCardBg
            : (tonal
                ? theme.tonalContainer
                : (interactive && hovered ? theme.hover : theme.surface))
        border.width: highlighted ? 1.5 : 1
        border.color: highlighted
            ? theme.activeCardBorder
            : (interactive && hovered ? theme.accent : theme.softBorder)

        Behavior on color { ColorAnimation { duration: 110 } }
        Behavior on border.color { ColorAnimation { duration: 110 } }
    }

    component MhButton: Button {
        id: mhBtn
        property bool primaryStyle: false
        property bool tonalStyle: false
        property bool dangerStyle: false
        property bool successStyle: false
        property bool subtleStyle: false
        property bool compact: false
        property bool pill: false

        implicitHeight: compact ? 28 : 34
        leftPadding: compact ? 10 : 14
        rightPadding: compact ? 10 : 14
        hoverEnabled: true
        focusPolicy: Qt.NoFocus
        opacity: enabled ? 1.0 : 0.48

        contentItem: Text {
            text: mhBtn.text
            color: mhBtn.primaryStyle
                ? theme.accentText
                : (mhBtn.tonalStyle
                    ? theme.accent
                    : (mhBtn.successStyle
                        ? theme.successText
                        : (mhBtn.dangerStyle ? theme.danger : theme.text)))
            font.pixelSize: mhBtn.compact ? theme.fontSizeCaption : theme.fontSizeSmall
            font.weight: (mhBtn.primaryStyle || mhBtn.tonalStyle || mhBtn.successStyle)
                ? Font.DemiBold : Font.Normal
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        background: Rectangle {
            radius: theme.rounded
                ? (mhBtn.pill ? height / 2 : (mhBtn.primaryStyle || mhBtn.tonalStyle
                    ? Math.max(theme.controlRadius, 10)
                    : Math.max(theme.controlRadius, 8)))
                : 0
            color: mhBtn.primaryStyle
                ? (mhBtn.down ? theme.pressed : (mhBtn.hovered ? theme.accent : theme.accentFill))
                : (mhBtn.tonalStyle
                    ? (mhBtn.down
                        ? theme.withAlpha(theme.accentFill, theme.dark ? 0.35 : 0.24)
                        : (mhBtn.hovered
                            ? theme.withAlpha(theme.accentFill, theme.dark ? 0.26 : 0.18)
                            : theme.tonalContainer))
                    : (mhBtn.successStyle
                        ? (mhBtn.down ? theme.pressed : (mhBtn.hovered ? theme.withAlpha(theme.successBg, 0.85) : theme.successBg))
                        : (mhBtn.dangerStyle
                            ? (mhBtn.down
                                ? theme.withAlpha(theme.danger, 0.24)
                                : (mhBtn.hovered ? theme.withAlpha(theme.danger, 0.14) : theme.control))
                            : (mhBtn.subtleStyle
                                ? (mhBtn.down ? theme.pressed : (mhBtn.hovered ? theme.hover : "transparent"))
                                : (mhBtn.down ? theme.pressed : (mhBtn.hovered ? theme.controlHover : theme.control))))))
            border.width: (mhBtn.primaryStyle || mhBtn.tonalStyle || mhBtn.subtleStyle) ? 0 : 1
            border.color: mhBtn.successStyle
                ? theme.successBorder
                : (mhBtn.dangerStyle
                    ? (mhBtn.hovered ? theme.danger : theme.withAlpha(theme.danger, 0.45))
                    : theme.controlBorder)
            Behavior on color { ColorAnimation { duration: 95 } }
        }
    }

    component MhBadge: Rectangle {
        id: mhPill
        property string labelText: ""
        property color bgColor: theme.badgeNeutralBg
        property color borderColor: theme.softBorder
        property color textColor: theme.badgeNeutralText
        property color dotColor: "transparent"
        property bool hasBorder: false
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
        border.width: hasBorder ? 1 : 0
        border.color: borderColor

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
                font.weight: mhPill.boldText ? Font.DemiBold : Font.Normal
                elide: mhPill.maxLabelWidth > 0 ? Text.ElideRight : Text.ElideNone
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    component MhSwitch: Switch {
        id: mhSw
        property bool boldLabel: false
        readonly property int trackWidth: 44
        readonly property int trackHeight: 24

        implicitWidth: leftPadding + rightPadding
            + (mhSw.text.length > 0 ? (trackWidth + spacing + switchLbl.implicitWidth) : trackWidth)
        implicitHeight: Math.max(trackHeight + 2, switchLbl.implicitHeight)
        leftPadding: 0
        rightPadding: 0
        spacing: mhSw.text.length > 0 ? 8 : 0
        hoverEnabled: true
        focusPolicy: Qt.NoFocus
        opacity: enabled ? 1.0 : 0.48

        indicator: Rectangle {
            width: mhSw.trackWidth
            height: mhSw.trackHeight
            implicitWidth: mhSw.trackWidth
            implicitHeight: mhSw.trackHeight
            x: mhSw.leftPadding
            y: (mhSw.height - height) / 2
            radius: theme.rounded ? (height / 2) : 2
            color: mhSw.checked
                ? (mhSw.hovered ? theme.accent : theme.accentFill)
                : (mhSw.hovered ? theme.controlHover : theme.control)
            border.width: mhSw.checked ? 0 : 1.5
            border.color: mhSw.hovered ? theme.accent : theme.controlBorder
            Behavior on color { ColorAnimation { duration: 120 } }

            Rectangle {
                readonly property int knobSize: mhSw.checked ? 18 : 14
                width: knobSize
                height: knobSize
                y: (parent.height - height) / 2
                x: mhSw.checked ? (parent.width - width - 3) : 5
                radius: theme.rounded ? (knobSize / 2) : 1
                color: mhSw.checked ? theme.accentText : theme.subtext
                Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: 110 } }
                Behavior on height { NumberAnimation { duration: 110 } }
            }
        }

        contentItem: Text {
            id: switchLbl
            visible: mhSw.text.length > 0
            text: mhSw.text
            color: theme.text
            font.pixelSize: theme.fontSizeBody
            font.weight: mhSw.boldLabel ? Font.DemiBold : Font.Normal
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

        implicitHeight: compact ? 30 : 36
        implicitWidth: Math.max(180, segRow.implicitWidth + 8)
        radius: theme.rounded ? (height / 2) : 0
        color: theme.cardSurface
        border.width: 1
        border.color: theme.softBorder
        opacity: enabled ? 1.0 : 0.55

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
                        ? String(modelData.value)
                        : String(modelData)
                    readonly property string itemLabel: (typeof modelData === "object" && modelData !== null && modelData.label !== undefined)
                        ? String(modelData.label)
                        : String(modelData)
                    readonly property bool isActive: segBar.currentValue === itemValue

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitWidth: Math.max(56, segText.implicitWidth + 20)
                    radius: theme.rounded ? (height / 2) : 0
                    color: isActive
                        ? theme.accentFill
                        : (segMouse.containsMouse ? theme.hover : "transparent")
                    Behavior on color { ColorAnimation { duration: 110 } }

                    Text {
                        id: segText
                        anchors.centerIn: parent
                        text: segItem.itemLabel
                        color: segItem.isActive ? theme.accentText : theme.subtext
                        font.pixelSize: segBar.compact ? theme.fontSizeCaption : theme.fontSizeSmall
                        font.weight: segItem.isActive ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: segMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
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

    component MhSparklineCanvas: Canvas {
        id: sparkCanvas
        property var values: []
        property color strokeColor: theme.chartDownload
        property real lineWidth: 2.0
        property real fillOpacityTop: theme.dark ? 0.34 : 0.24
        property real fillOpacityBottom: 0.02

        implicitHeight: 48
        antialiasing: true

        onValuesChanged: requestPaint()
        onStrokeColorChanged: requestPaint()
        onFillOpacityTopChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Component.onCompleted: requestPaint()

        onPaint: {
            if (width <= 2 || height <= 2) return
            const ctx = getContext("2d")
            if (!ctx) return
            ctx.reset()

            const c = strokeColor
            const r = Math.round(c.r * 255)
            const g = Math.round(c.g * 255)
            const b = Math.round(c.b * 255)

            const src = Array.isArray(values) ? values : []
            const pts = []
            const count = src.length
            let maxVal = 0
            for (let i = 0; i < count; ++i) {
                const v = Number(src[i])
                const safeV = (isFinite(v) && v > 0) ? v : 0
                if (safeV > maxVal) maxVal = safeV
                pts.push(safeV)
            }

            const padTop = 5
            const padBottom = 3
            const usableH = Math.max(4, height - padTop - padBottom)
            const baseY = height - padBottom

            // Build normalized coordinates (at least 2 points)
            const coords = []
            if (pts.length < 2) {
                const y0 = baseY - (maxVal > 0 ? usableH * 0.5 : 1)
                coords.push({ x: 0, y: y0 })
                coords.push({ x: width, y: y0 })
            } else {
                const scaleMax = maxVal > 0 ? maxVal * 1.12 : 1.0
                for (let i = 0; i < pts.length; ++i) {
                    const x = (i / (pts.length - 1)) * width
                    const ratio = maxVal > 0 ? (pts[i] / scaleMax) : 0.03
                    const y = baseY - ratio * usableH
                    coords.push({ x: x, y: y })
                }
            }

            // Smooth bezier path
            ctx.beginPath()
            ctx.moveTo(coords[0].x, coords[0].y)
            for (let i = 0; i < coords.length - 1; ++i) {
                const p0 = coords[i]
                const p1 = coords[i + 1]
                const midX = (p0.x + p1.x) * 0.5
                const midY = (p0.y + p1.y) * 0.5
                if (i === 0) {
                    ctx.lineTo(midX, midY)
                } else {
                    ctx.quadraticCurveTo(p0.x, p0.y, midX, midY)
                }
            }
            const last = coords[coords.length - 1]
            ctx.lineTo(last.x, last.y)

            // Stroke line first, then close for gradient fill
            ctx.save()
            ctx.lineTo(width, height)
            ctx.lineTo(0, height)
            ctx.closePath()
            const grad = ctx.createLinearGradient(0, padTop, 0, height)
            grad.addColorStop(0.0, "rgba(" + r + "," + g + "," + b + "," + fillOpacityTop + ")")
            grad.addColorStop(1.0, "rgba(" + r + "," + g + "," + b + "," + fillOpacityBottom + ")")
            ctx.fillStyle = grad
            ctx.fill()
            ctx.restore()

            ctx.strokeStyle = "rgba(" + r + "," + g + "," + b + ",0.95)"
            ctx.lineWidth = lineWidth
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            ctx.stroke()
        }
    }

    component MhWavyProgressBar: Canvas {
        id: wavyBar
        property real value: 0.0
        property color activeColor: theme.accentFill
        property color trackColor: theme.softBorder
        property real amplitude: 2.6
        property real wavelength: 14.0

        implicitHeight: 12
        implicitWidth: 160
        antialiasing: true

        onValueChanged: requestPaint()
        onActiveColorChanged: requestPaint()
        onTrackColorChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Component.onCompleted: requestPaint()

        onPaint: {
            if (width <= 6 || height <= 2) return
            const ctx = getContext("2d")
            if (!ctx) return
            ctx.reset()

            const clamped = Math.max(0.0, Math.min(1.0, Number(value) || 0.0))
            const midY = height * 0.5
            const padX = 3
            const usableW = Math.max(1, width - padX * 2)
            const splitX = padX + usableW * clamped

            const ac = activeColor
            const tc = trackColor
            const activeCss = "rgba(" + Math.round(ac.r * 255) + "," + Math.round(ac.g * 255) + "," + Math.round(ac.b * 255) + "," + ac.a + ")"
            const trackCss = "rgba(" + Math.round(tc.r * 255) + "," + Math.round(tc.g * 255) + "," + Math.round(tc.b * 255) + "," + tc.a + ")"

            // Active wavy segment
            if (clamped > 0.005) {
                ctx.beginPath()
                const steps = Math.max(8, Math.ceil((splitX - padX) / 1.5))
                for (let i = 0; i <= steps; ++i) {
                    const x = padX + ((splitX - padX) * i) / steps
                    const phase = ((x - padX) / wavelength) * Math.PI * 2.0
                    const y = midY + Math.sin(phase) * amplitude
                    if (i === 0) ctx.moveTo(x, y)
                    else ctx.lineTo(x, y)
                }
                ctx.strokeStyle = activeCss
                ctx.lineWidth = 2.8
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.stroke()
            }

            // Remaining straight track + end dot
            const trackStart = clamped > 0.005 ? Math.min(width - padX, splitX + 5) : padX
            if (trackStart < width - padX - 4) {
                ctx.beginPath()
                ctx.moveTo(trackStart, midY)
                ctx.lineTo(width - padX - 4, midY)
                ctx.strokeStyle = trackCss
                ctx.lineWidth = 2.6
                ctx.lineCap = "round"
                ctx.stroke()
            }

            // Subtle trailing end cap dot (Material 3 Expressive stop indicator)
            if (clamped < 0.98) {
                ctx.beginPath()
                ctx.arc(width - padX, midY, 2.0, 0, Math.PI * 2)
                ctx.fillStyle = activeCss
                ctx.fill()
            }
        }
    }

    component MhScallopedFab: Item {
        id: scallopedFab
        property bool active: false
        property bool busy: false
        property color activeColor: theme.accentFill
        property color idleColor: theme.tonalContainer
        property color activeIconColor: theme.accentText
        property color idleIconColor: theme.accent
        property int lobes: 10
        signal clicked()

        implicitWidth: 64
        implicitHeight: 64
        opacity: enabled ? 1.0 : 0.55

        scale: fabMouse.pressed ? 0.92 : (fabMouse.containsMouse ? 1.05 : 1.0)
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        Canvas {
            id: fabCanvas
            anchors.fill: parent
            antialiasing: true

            readonly property color fillCol: scallopedFab.active
                ? (fabMouse.containsMouse ? theme.accent : scallopedFab.activeColor)
                : (fabMouse.containsMouse
                    ? theme.withAlpha(theme.accentFill, theme.dark ? 0.30 : 0.22)
                    : scallopedFab.idleColor)
            readonly property color iconCol: scallopedFab.active
                ? scallopedFab.activeIconColor
                : scallopedFab.idleIconColor
            readonly property bool isActive: scallopedFab.active
            readonly property bool isBusy: scallopedFab.busy

            onFillColChanged: requestPaint()
            onIconColChanged: requestPaint()
            onIsActiveChanged: requestPaint()
            onIsBusyChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            Component.onCompleted: requestPaint()

            onPaint: {
                if (width <= 4 || height <= 4) return
                const ctx = getContext("2d")
                if (!ctx) return
                ctx.reset()

                const cx = width * 0.5
                const cy = height * 0.5
                const maxR = Math.min(width, height) * 0.48
                const baseR = maxR * 0.89
                const ampR = maxR * 0.085
                const nLobes = Math.max(8, scallopedFab.lobes)

                // Draw smooth scalloped cookie shape
                const samples = 144
                ctx.beginPath()
                for (let i = 0; i <= samples; ++i) {
                    const theta = (i / samples) * Math.PI * 2.0
                    const rad = baseR + ampR * Math.cos(nLobes * theta)
                    const px = cx + rad * Math.cos(theta)
                    const py = cy + rad * Math.sin(theta)
                    if (i === 0) ctx.moveTo(px, py)
                    else ctx.lineTo(px, py)
                }
                ctx.closePath()

                const fc = fillCol
                ctx.fillStyle = "rgba(" + Math.round(fc.r * 255) + "," + Math.round(fc.g * 255) + "," + Math.round(fc.b * 255) + "," + fc.a + ")"
                ctx.fill()

                // Icon color
                const ic = iconCol
                const iconCss = "rgba(" + Math.round(ic.r * 255) + "," + Math.round(ic.g * 255) + "," + Math.round(ic.b * 255) + "," + ic.a + ")"
                ctx.fillStyle = iconCss
                ctx.strokeStyle = iconCss

                if (isBusy) {
                    const dotR = Math.max(2.2, maxR * 0.085)
                    const gap = maxR * 0.28
                    for (let d = -1; d <= 1; ++d) {
                        ctx.beginPath()
                        ctx.arc(cx + d * gap, cy, dotR, 0, Math.PI * 2)
                        ctx.fill()
                    }
                } else if (isActive) {
                    // Crisp rounded pause bars
                    const barW = maxR * 0.17
                    const barH = maxR * 0.56
                    const offset = maxR * 0.17
                    ctx.lineWidth = barW
                    ctx.lineCap = "round"
                    ctx.beginPath()
                    ctx.moveTo(cx - offset, cy - barH * 0.42)
                    ctx.lineTo(cx - offset, cy + barH * 0.42)
                    ctx.moveTo(cx + offset, cy - barH * 0.42)
                    ctx.lineTo(cx + offset, cy + barH * 0.42)
                    ctx.stroke()
                } else {
                    // Crisp play triangle (slightly shifted right for optical centering)
                    const triR = maxR * 0.34
                    const shiftX = maxR * 0.05
                    ctx.beginPath()
                    ctx.moveTo(cx - triR * 0.72 + shiftX, cy - triR * 0.88)
                    ctx.lineTo(cx + triR * 0.95 + shiftX, cy)
                    ctx.lineTo(cx - triR * 0.72 + shiftX, cy + triR * 0.88)
                    ctx.closePath()
                    ctx.lineJoin = "round"
                    ctx.lineWidth = 2.0
                    ctx.stroke()
                    ctx.fill()
                }
            }
        }

        MouseArea {
            id: fabMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            enabled: scallopedFab.enabled && !scallopedFab.busy
            onClicked: scallopedFab.clicked()
        }
    }

    component MhCheckBox: CheckBox {
        id: mhCb
        readonly property int boxSize: 16
        implicitWidth: leftPadding + rightPadding
            + (mhCb.text.length > 0 ? (boxSize + spacing + mhCbLbl.implicitWidth) : boxSize)
        implicitHeight: Math.max(24, mhCbLbl.implicitHeight)
        leftPadding: 0
        rightPadding: 0
        spacing: mhCb.text.length > 0 ? 7 : 0
        hoverEnabled: true
        focusPolicy: Qt.NoFocus
        opacity: enabled ? 1.0 : 0.50

        indicator: Rectangle {
            width: mhCb.boxSize
            height: mhCb.boxSize
            implicitWidth: mhCb.boxSize
            implicitHeight: mhCb.boxSize
            x: mhCb.leftPadding
            y: (mhCb.height - height) / 2
            radius: Math.min(theme.controlRadius, 4)
            color: mhCb.checked
                ? (mhCb.hovered ? theme.accent : theme.accentFill)
                : (mhCb.hovered ? theme.controlHover : theme.control)
            border.width: mhCb.checked ? 0 : 1
            border.color: mhCb.hovered ? theme.accent : theme.controlBorder
            Behavior on color { ColorAnimation { duration: 90 } }

            Canvas {
                visible: mhCb.checked
                anchors.fill: parent
                property color checkColor: theme.accentText
                onCheckColorChanged: requestPaint()
                onVisibleChanged: if (visible) requestPaint()
                onWidthChanged: if (visible) requestPaint()
                onHeightChanged: if (visible) requestPaint()
                onPaint: {
                    if (width <= 0 || height <= 0) return
                    const ctx = getContext("2d")
                    if (!ctx) return
                    ctx.reset()
                    const c = checkColor
                    ctx.strokeStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a + ")"
                    ctx.lineWidth = 1.8
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"
                    ctx.beginPath()
                    ctx.moveTo(4.0, 8.2)
                    ctx.lineTo(6.8, 11.0)
                    ctx.lineTo(12.2, 5.2)
                    ctx.stroke()
                }
            }
        }

        contentItem: Text {
            id: mhCbLbl
            visible: mhCb.text.length > 0
            text: mhCb.text
            color: theme.text
            font.pixelSize: theme.fontSizeSmall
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
        color: theme.text
        placeholderTextColor: theme.faint
        selectedTextColor: theme.accentText
        selectionColor: theme.accentFill
        font.pixelSize: theme.fontSizeBody
        font.family: monoFont ? "Consolas" : Qt.application.font.family
        verticalAlignment: TextInput.AlignVCenter
        opacity: enabled ? 1.0 : 0.60
        background: Rectangle {
            color: mhTf.readOnly ? theme.cardSurface : theme.control
            radius: theme.rounded ? Math.max(theme.controlRadius, 8) : 0
            border.width: mhTf.activeFocus ? 1.5 : 1
            border.color: mhTf.activeFocus ? theme.inputFocused : theme.controlBorder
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
            color: mhTa.readOnly ? theme.cardSurface : theme.control
            radius: theme.rounded ? Math.max(theme.controlRadius, 8) : 0
            border.width: mhTa.activeFocus ? 1.5 : 1
            border.color: mhTa.activeFocus ? theme.inputFocused : theme.controlBorder
        }

        TextArea {
            id: mhTa
            color: theme.text
            placeholderTextColor: theme.faint
            selectedTextColor: theme.accentText
            selectionColor: theme.accentFill
            font.pixelSize: theme.fontSizeSmall
            font.family: mhTaWrap.monoFont ? "Consolas" : Qt.application.font.family
            wrapMode: TextEdit.Wrap
            padding: 10
            background: Item {}
        }
    }

    component MhComboBox: ComboBox {
        id: mhCombo
        property var optionLabels: []
        implicitHeight: 34
        implicitWidth: 180
        leftPadding: 11
        rightPadding: 28
        hoverEnabled: true
        focusPolicy: Qt.NoFocus
        opacity: enabled ? 1.0 : 0.55

        function labelAt(idx) {
            if (idx < 0) return ""
            if (optionLabels && idx < optionLabels.length) {
                return String(optionLabels[idx])
            }
            if (model && idx < model.length) {
                return String(model[idx])
            }
            return ""
        }

        contentItem: Text {
            text: mhCombo.currentIndex >= 0 ? mhCombo.labelAt(mhCombo.currentIndex) : mhCombo.displayText
            color: theme.text
            font.pixelSize: theme.fontSizeSmall
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            leftPadding: 0
            rightPadding: 4
        }

        indicator: Canvas {
            x: mhCombo.width - width - 10
            y: (mhCombo.height - height) / 2
            width: 10
            height: 6
            property color arrowColor: mhCombo.hovered ? theme.text : theme.subtext
            onArrowColorChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                if (width <= 0 || height <= 0) return
                const ctx = getContext("2d")
                if (!ctx) return
                ctx.reset()
                const c = arrowColor
                ctx.strokeStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a + ")"
                ctx.lineWidth = 1.6
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.beginPath()
                ctx.moveTo(1.5, 1.2)
                ctx.lineTo(5.0, 4.8)
                ctx.lineTo(8.5, 1.2)
                ctx.stroke()
            }
        }

        background: Rectangle {
            color: mhCombo.hovered ? theme.controlHover : theme.control
            radius: theme.rounded ? Math.max(theme.controlRadius, 8) : 0
            border.width: 1
            border.color: (mhCombo.popup && mhCombo.popup.visible) ? theme.inputFocused : theme.controlBorder
        }

        delegate: ItemDelegate {
            id: comboDel
            width: ListView.view ? ListView.view.width : mhCombo.width
            implicitHeight: 32
            highlighted: mhCombo.highlightedIndex === index
            hoverEnabled: true
            contentItem: Text {
                text: mhCombo.labelAt(index)
                color: comboDel.highlighted ? theme.accentText : theme.text
                font.pixelSize: theme.fontSizeSmall
                font.weight: mhCombo.currentIndex === index ? Font.DemiBold : Font.Normal
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
            background: Rectangle {
                radius: theme.rounded ? Math.min(theme.controlRadius, 6) : 0
                color: comboDel.highlighted
                    ? theme.accentFill
                    : (comboDel.hovered ? theme.menuHover : "transparent")
            }
        }

        popup: Popup {
            y: mhCombo.height + 3
            width: mhCombo.width
            implicitHeight: Math.min(comboListView.contentHeight + 8, 240)
            padding: 4
            contentItem: ListView {
                id: comboListView
                clip: true
                implicitHeight: contentHeight
                model: mhCombo.popup.visible ? mhCombo.delegateModel : null
                currentIndex: mhCombo.highlightedIndex
                ScrollIndicator.vertical: ScrollIndicator {}
            }
            background: Rectangle {
                color: theme.menuBackground
                border.width: 1
                border.color: theme.softBorder
                radius: theme.rounded ? Math.max(theme.controlRadius, 10) : 0
            }
        }
    }

    component MhCloseButton: Button {
        id: mhCloseBtn
        implicitWidth: 28
        implicitHeight: 28
        padding: 0
        hoverEnabled: true
        focusPolicy: Qt.NoFocus
        contentItem: Canvas {
            property color strokeColor: mhCloseBtn.hovered ? "#FFFFFF" : theme.subtext
            onStrokeColorChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                if (width <= 0 || height <= 0) return
                const ctx = getContext("2d")
                if (!ctx) return
                ctx.reset()
                const c = strokeColor
                ctx.strokeStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a + ")"
                ctx.lineWidth = 1.5
                ctx.lineCap = "round"
                const cx = width / 2
                const cy = height / 2
                const r = 4.2
                ctx.beginPath()
                ctx.moveTo(cx - r, cy - r)
                ctx.lineTo(cx + r, cy + r)
                ctx.moveTo(cx + r, cy - r)
                ctx.lineTo(cx - r, cy + r)
                ctx.stroke()
            }
        }
        background: Rectangle {
            color: mhCloseBtn.hovered ? theme.danger : "transparent"
            radius: theme.rounded ? Math.min(theme.controlRadius, 8) : 0
        }
    }
}
