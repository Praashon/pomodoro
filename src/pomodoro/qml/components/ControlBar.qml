import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Controls.impl
import QtQuick.Effects

Item {
    id: root

    property var theme
    property bool reducedMotion: false

    readonly property bool strictFocusLocked: (typeof engine !== "undefined" && engine)
                                              ? (engine.flowMode === "strict" && engine.phase === "focus" && engine.isRunning)
                                              : false
    readonly property bool isOvertime: (typeof engine !== "undefined" && engine) ? engine.isOvertime : false
    readonly property bool isRunning: (typeof engine !== "undefined" && engine) ? engine.isRunning : false
    readonly property bool isIdleFresh: (typeof engine !== "undefined" && engine)
                                        ? (engine.state === "idle" && engine.progress <= 0.001)
                                        : true

    property bool showAbandonReasons: false
    property string hintText: ""

    implicitWidth: 340
    implicitHeight: showAbandonReasons ? 96 : 64
    width: implicitWidth
    height: implicitHeight

    Behavior on implicitHeight {
        enabled: !root.reducedMotion
        NumberAnimation { duration: 220; easing.type: Easing.OutQuint }
    }

    onStrictFocusLockedChanged: {
        if (!strictFocusLocked) {
            showAbandonReasons = false
            abandonHoldAnim.stop()
            abandonHoldProgress = 0.0
        }
    }

    // Hold-to-reset state (1.0s)
    property real resetHoldProgress: 0.0
    NumberAnimation {
        id: resetHoldAnim
        target: root
        property: "resetHoldProgress"
        to: 1.0
        duration: 1000
        easing.type: Easing.Linear
        onFinished: {
            if (resetHoldProgress >= 0.999) {
                resetHoldProgress = 0.0
                if (typeof audio !== "undefined" && audio)
                    audio.playClick("reset")
                if (typeof engine !== "undefined" && engine)
                    engine.reset()
            }
        }
    }

    NumberAnimation {
        id: resetRewindAnim
        target: root
        property: "resetHoldProgress"
        to: 0.0
        duration: 220
        easing.type: Easing.OutCubic
    }

    // Strict mode 1.5s hold-to-abandon state
    property real abandonHoldProgress: 0.0
    NumberAnimation {
        id: abandonHoldAnim
        target: root
        property: "abandonHoldProgress"
        to: 1.0
        duration: 1500
        easing.type: Easing.Linear
        onFinished: {
            if (abandonHoldProgress >= 0.999) {
                abandonHoldProgress = 0.0
                root.showAbandonReasons = true
                if (typeof audio !== "undefined" && audio)
                    audio.playClick("pause")
            }
        }
    }

    NumberAnimation {
        id: abandonRewindAnim
        target: root
        property: "abandonHoldProgress"
        to: 0.0
        duration: 240
        easing.type: Easing.OutCubic
    }

    Timer {
        id: hintTimer
        interval: 1500
        onTriggered: root.hintText = ""
    }

    function showHint(msg) {
        root.hintText = msg
        hintTimer.restart()
    }

    // Subtle floating hint pill ("Hold to reset")
    Rectangle {
        id: hintPill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: mainRow.top
        anchors.bottomMargin: 8
        width: hintLabel.implicitWidth + 18
        height: 24
        radius: 12
        color: theme ? theme.elev : "#282020"
        border.width: 1
        border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)
        opacity: root.hintText.length > 0 ? 1.0 : 0.0
        visible: opacity > 0.01

        Behavior on opacity {
            NumberAnimation { duration: root.reducedMotion ? 0 : 180 }
        }

        Text {
            id: hintLabel
            anchors.centerIn: parent
            text: root.hintText
            color: theme ? theme.text : "#FAF3EE"
            font.pixelSize: 11
            font.weight: Font.Medium
        }
    }

    // Primary control row
    Row {
        id: mainRow
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 5
        spacing: 14

        // LEFT CONTROL: Overtime "+1m" OR Hold-to-Reset button
        Item {
            width: root.isOvertime ? 58 : 48
            height: 54
            anchors.verticalCenter: parent.verticalCenter

            // Overtime +1m pill
            IconButton {
                visible: root.isOvertime
                anchors.centerIn: parent
                buttonSize: 40
                labelText: "+1m"
                radius: 20
                bgColor: theme ? theme.surface : "#1F1818"
                hoverBgColor: theme ? theme.elev : "#2B2222"
                borderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)
                hoverBorderColor: theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.5) : "#FF5A3D"
                iconColor: theme ? theme.text : "#FAF3EE"
                tooltipBg: theme ? theme.elev : "#241C1C"
                tooltipTextColor: theme ? theme.text : "#FAF3EE"
                tooltipBorderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)
                tooltipText: "Add 1 minute"
                reducedMotion: root.reducedMotion
                onClicked: {
                    if (typeof engine !== "undefined" && engine)
                        engine.extendMinutes(1)
                }
            }

            // Hold-to-Reset circular button with 1-second radial progress ring
            Item {
                id: resetWrapper
                visible: !root.isOvertime
                anchors.centerIn: parent
                width: 48
                height: 48
                opacity: (root.isIdleFresh || root.strictFocusLocked) ? 0.34 : 1.0

                Behavior on opacity {
                    NumberAnimation { duration: root.reducedMotion ? 0 : 180 }
                }

                scale: resetMouse.pressed ? 0.92 : (resetMouse.containsMouse ? 1.04 : 1.0)
                Behavior on scale {
                    enabled: !root.reducedMotion
                    SpringAnimation { spring: 5.8; damping: 0.42 }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 42
                    height: 42
                    radius: 21
                    color: resetMouse.containsMouse
                           ? (theme ? theme.elev : "#2A2121")
                           : (theme ? theme.surface : "#1F1818")
                    border.width: 1
                    border.color: resetMouse.containsMouse || root.resetHoldProgress > 0.01
                                  ? (theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.55) : "#FF5A3D")
                                  : (theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08))
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Behavior on border.color { ColorAnimation { duration: 150 } }
                }

                // 1-second hold radial progress ring
                Canvas {
                    id: resetRing
                    anchors.fill: parent
                    visible: root.resetHoldProgress > 0.005
                    onPaint: {
                        if (width <= 0 || height <= 0) return
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.save()
                        var cx = width / 2
                        var cy = height / 2
                        var r = (Math.min(width, height) / 2) - 2
                        var startAngle = -Math.PI / 2
                        var endAngle = startAngle + (Math.PI * 2 * root.resetHoldProgress)
                        ctx.beginPath()
                        ctx.arc(cx, cy, r, startAngle, endAngle, false)
                        ctx.lineWidth = 2.6
                        ctx.lineCap = "round"
                        ctx.strokeStyle = theme ? theme.accent : "#FF5A3D"
                        ctx.stroke()
                        ctx.restore()
                    }
                }

                Connections {
                    target: root
                    function onResetHoldProgressChanged() {
                        resetRing.requestPaint()
                    }
                }

                ColorImage {
                    anchors.centerIn: parent
                    width: 17
                    height: 17
                    source: (typeof appCtrl !== "undefined" && appCtrl) ? (appCtrl.iconBaseUrl + "reset.svg") : ""
                    sourceSize.width: 34
                    sourceSize.height: 34
                    smooth: true
                    color: root.resetHoldProgress > 0.05
                           ? (theme ? theme.accent : "#FF5A3D")
                           : (theme ? theme.text : "#FAF3EE")
                }

                MouseArea {
                    id: resetMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !root.isIdleFresh && !root.strictFocusLocked
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                    onPressed: {
                        resetRewindAnim.stop()
                        if (typeof audio !== "undefined" && audio)
                            audio.playClick("tap")
                        resetHoldAnim.from = root.resetHoldProgress
                        resetHoldAnim.restart()
                    }

                    onReleased: {
                        if (resetHoldAnim.running) {
                            resetHoldAnim.stop()
                            if (root.resetHoldProgress < 0.98) {
                                root.showHint("Hold to reset")
                            }
                            resetRewindAnim.restart()
                        }
                    }

                    onCanceled: {
                        resetHoldAnim.stop()
                        resetRewindAnim.restart()
                    }
                }

                ToolTip {
                    visible: resetMouse.containsMouse && !resetMouse.pressed && !root.isIdleFresh && !root.strictFocusLocked
                    delay: 480
                    text: "Hold to reset"
                    y: -implicitHeight - 8
                    contentItem: Text {
                        text: "Hold to reset"
                        color: theme ? theme.text : "#FAF3EE"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                    background: Rectangle {
                        color: theme ? theme.elev : "#241C1C"
                        border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)
                        border.width: 1
                        radius: 7
                        implicitWidth: contentItem ? contentItem.implicitWidth + 16 : 80
                        implicitHeight: 26
                    }
                }
            }
        }

        // CENTER CONTROL: Tactile Oversized Primary Play/Pause / Advance / Strict Hold CTA
        Item {
            id: primaryCta
            width: root.isOvertime ? 154 : (root.strictFocusLocked ? 156 : 148)
            height: 54
            anchors.verticalCenter: parent.verticalCenter

            Behavior on width {
                enabled: !root.reducedMotion
                NumberAnimation { duration: 220; easing.type: Easing.OutQuint }
            }

            scale: ctaMouse.pressed ? 0.93 : (ctaMouse.containsMouse ? 1.03 : 1.0)
            Behavior on scale {
                enabled: !root.reducedMotion
                SpringAnimation { spring: 5.5; damping: 0.42 }
            }

            // Ambient soft glow under CTA (subtle physical elevation shadow in light mode)
            Rectangle {
                id: ctaGlow
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: (theme && !theme.isDark) ? 3 : 0
                width: parent.width + ((theme && !theme.isDark) ? 4 : 10)
                height: parent.height + ((theme && !theme.isDark) ? 4 : 10)
                radius: height / 2
                color: (theme && !theme.isDark) ? "#181715" : (theme ? theme.accent : "#FF5A3D")
                opacity: {
                    if (theme && !theme.isDark) {
                        return root.strictFocusLocked ? 0.07 : (ctaMouse.containsMouse ? 0.16 : 0.12)
                    }
                    return root.strictFocusLocked ? 0.14 : (ctaMouse.containsMouse ? 0.30 : 0.20)
                }
                Behavior on opacity { NumberAnimation { duration: 220 } }

                SequentialAnimation on scale {
                    running: root.isOvertime && !root.reducedMotion
                    loops: Animation.Infinite
                    NumberAnimation { from: 0.98; to: 1.06; duration: 1100; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 1.06; to: 0.98; duration: 1100; easing.type: Easing.InOutSine }
                }

                layer.enabled: true
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blurMax: 24
                    blur: 0.72
                }
            }

            // Main pill body
            Rectangle {
                id: ctaBody
                anchors.fill: parent
                radius: height / 2
                clip: true
                color: root.strictFocusLocked
                       ? (theme ? theme.elev : "#2A2020")
                       : (theme ? theme.accent : "#FF5A3D")
                border.width: 1
                border.color: root.strictFocusLocked
                              ? (theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.45) : "#FF5A3D")
                              : Qt.rgba(1, 1, 1, 0.18)

                Behavior on color { ColorAnimation { duration: root.reducedMotion ? 0 : 240 } }

                // Strict mode hold fill progress
                Rectangle {
                    visible: root.strictFocusLocked && root.abandonHoldProgress > 0.005
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * root.abandonHoldProgress
                    color: theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.35) : "#55FF5A3D"
                }

                // Inner specular top edge highlight (dark mode only; matte tactile finish on light paper)
                Rectangle {
                    visible: theme ? theme.isDark : true
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: parent.radius
                    anchors.rightMargin: parent.radius
                    anchors.topMargin: 1
                    height: 1
                    color: Qt.rgba(1, 1, 1, root.strictFocusLocked ? 0.12 : 0.30)
                }

                // Radial press ripple
                Rectangle {
                    id: ctaRipple
                    property real cx: ctaBody.width / 2
                    property real cy: ctaBody.height / 2
                    x: cx - width / 2
                    y: cy - height / 2
                    width: 0
                    height: width
                    radius: width / 2
                    color: "#FFFFFF"
                    opacity: 0

                    ParallelAnimation {
                        id: ctaRippleAnim
                        NumberAnimation {
                            target: ctaRipple
                            property: "width"
                            from: 8
                            to: ctaBody.width * 2.1
                            duration: 380
                            easing.type: Easing.OutQuint
                        }
                        NumberAnimation {
                            target: ctaRipple
                            property: "opacity"
                            from: 0.28
                            to: 0.0
                            duration: 400
                            easing.type: Easing.OutQuad
                        }
                    }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 9

                    ColorImage {
                        width: 18
                        height: 18
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !root.strictFocusLocked
                        source: {
                            if (typeof appCtrl === "undefined" || !appCtrl) return ""
                            if (root.isOvertime) return appCtrl.iconBaseUrl + "skip.svg"
                            return appCtrl.iconBaseUrl + (root.isRunning ? "pause.svg" : "play.svg")
                        }
                        sourceSize.width: 36
                        sourceSize.height: 36
                        smooth: true
                        color: "#FFFFFF"
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.strictFocusLocked
                               ? (theme ? theme.text : "#FAF3EE")
                               : "#FFFFFF"
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.3
                        text: {
                            if (typeof engine === "undefined" || !engine)
                                return "Start"
                            if (root.isOvertime)
                                return engine.phase === "focus" ? "Start Break" : "Next Focus"
                            if (root.strictFocusLocked)
                                return root.abandonHoldProgress > 0.05 ? "Keep holding…" : "Hold to end"
                            if (engine.isRunning)
                                return "Pause"
                            if (engine.state === "paused")
                                return "Resume"
                            return "Start"
                        }
                    }
                }

                MouseArea {
                    id: ctaMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    onPressed: function(mouse) {
                        if (!root.reducedMotion) {
                            ctaRipple.cx = mouse.x
                            ctaRipple.cy = mouse.y
                            ctaRippleAnim.restart()
                        }
                        if (root.strictFocusLocked) {
                            abandonRewindAnim.stop()
                            if (typeof audio !== "undefined" && audio)
                                audio.playClick("tap")
                            abandonHoldAnim.from = root.abandonHoldProgress
                            abandonHoldAnim.restart()
                        }
                    }

                    onReleased: {
                        if (root.strictFocusLocked) {
                            if (abandonHoldAnim.running) {
                                abandonHoldAnim.stop()
                                if (root.abandonHoldProgress < 0.98) {
                                    root.showHint("Hold 1.5s to abandon strict session")
                                }
                                abandonRewindAnim.restart()
                            }
                        }
                    }

                    onCanceled: {
                        if (root.strictFocusLocked) {
                            abandonHoldAnim.stop()
                            abandonRewindAnim.restart()
                        }
                    }

                    onClicked: {
                        if (typeof engine === "undefined" || !engine)
                            return
                        if (root.strictFocusLocked)
                            return
                        if (root.isOvertime) {
                            if (typeof audio !== "undefined" && audio)
                                audio.playClick("start")
                            engine.advanceAfterOvertime()
                        } else {
                            if (typeof audio !== "undefined" && audio)
                                audio.playClick(engine.isRunning ? "pause" : "start")
                            engine.toggle()
                        }
                    }
                }
            }
        }

        // RIGHT CONTROL: Overtime "+5m" OR Skip button
        Item {
            width: root.isOvertime ? 58 : 48
            height: 54
            anchors.verticalCenter: parent.verticalCenter

            // Overtime +5m pill
            IconButton {
                visible: root.isOvertime
                anchors.centerIn: parent
                buttonSize: 40
                labelText: "+5m"
                radius: 20
                bgColor: theme ? theme.surface : "#1F1818"
                hoverBgColor: theme ? theme.elev : "#2B2222"
                borderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)
                hoverBorderColor: theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.5) : "#FF5A3D"
                iconColor: theme ? theme.text : "#FAF3EE"
                tooltipBg: theme ? theme.elev : "#241C1C"
                tooltipTextColor: theme ? theme.text : "#FAF3EE"
                tooltipBorderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)
                tooltipText: "Add 5 minutes"
                reducedMotion: root.reducedMotion
                onClicked: {
                    if (typeof engine !== "undefined" && engine)
                        engine.extendMinutes(5)
                }
            }

            // Skip phase button
            IconButton {
                visible: !root.isOvertime
                anchors.centerIn: parent
                iconName: "skip"
                iconSize: 17
                buttonSize: 42
                radius: 21
                enabled: !root.strictFocusLocked
                bgColor: theme ? theme.surface : "#1F1818"
                hoverBgColor: theme ? theme.elev : "#2B2222"
                borderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)
                hoverBorderColor: theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.5) : "#FF5A3D"
                iconColor: theme ? theme.text : "#FAF3EE"
                tooltipBg: theme ? theme.elev : "#241C1C"
                tooltipTextColor: theme ? theme.text : "#FAF3EE"
                tooltipBorderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)
                tooltipText: "Skip phase (S)"
                reducedMotion: root.reducedMotion
                onClicked: {
                    if (typeof engine !== "undefined" && engine)
                        engine.skip()
                }
            }
        }
    }

    // Strict Mode Distraction Reason Bar (appears after 1.5s hold)
    Rectangle {
        id: abandonBar
        visible: root.showAbandonReasons
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: abandonRow.implicitWidth + 20
        height: 32
        radius: 16
        color: theme ? theme.elev : "#261E1E"
        border.width: 1
        border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)

        Row {
            id: abandonRow
            anchors.centerIn: parent
            spacing: 6

            Text {
                text: "Reason:"
                anchors.verticalCenter: parent.verticalCenter
                color: theme ? theme.muted : "#A8958E"
                font.pixelSize: 11
                font.weight: Font.Medium
            }

            Repeater {
                model: ["Internal", "External", "Done early"]

                Rectangle {
                    id: reasonBtn
                    required property string modelData
                    width: reasonLbl.implicitWidth + 14
                    height: 22
                    radius: 11
                    anchors.verticalCenter: parent.verticalCenter
                    color: reasonMouse.containsMouse
                           ? (theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.25) : "#44FF5A3D")
                           : (theme ? theme.surface : "#1F1818")
                    border.width: 1
                    border.color: reasonMouse.containsMouse
                                  ? (theme ? theme.accent : "#FF5A3D")
                                  : (theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1))

                    Text {
                        id: reasonLbl
                        anchors.centerIn: parent
                        text: reasonBtn.modelData
                        color: theme ? theme.text : "#FAF3EE"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: reasonMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.showAbandonReasons = false
                            if (typeof audio !== "undefined" && audio)
                                audio.playClick("reset")
                            if (typeof engine !== "undefined" && engine)
                                engine.abandon(reasonBtn.modelData)
                        }
                    }
                }
            }

            IconButton {
                iconName: "close"
                iconSize: 12
                buttonSize: 22
                radius: 11
                anchors.verticalCenter: parent.verticalCenter
                iconColor: theme ? theme.muted : "#A8958E"
                hoverBgColor: theme ? theme.surface : "#1F1818"
                reducedMotion: root.reducedMotion
                onClicked: root.showAbandonReasons = false
            }
        }
    }
}
