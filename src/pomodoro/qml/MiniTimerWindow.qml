import QtQuick
import QtQuick.Window
import QtQuick.Effects
import "components"

Window {
    id: miniWindow

    property var theme
    property bool reducedMotion: (typeof engine !== "undefined" && engine) ? engine.reducedMotion : false

    width: 240
    height: 76
    minimumWidth: 240
    maximumWidth: 240
    minimumHeight: 76
    maximumHeight: 76
    color: "transparent"
    title: "Pomodoro Pulse"
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    visible: (typeof appCtrl !== "undefined" && appCtrl) ? appCtrl.pipVisible : false

    readonly property bool isRunning: (typeof engine !== "undefined" && engine) ? engine.isRunning : false
    readonly property bool isOvertime: (typeof engine !== "undefined" && engine) ? engine.isOvertime : false
    readonly property real progressVal: (typeof engine !== "undefined" && engine) ? engine.progress : 0.0
    readonly property string displayTime: (typeof engine !== "undefined" && engine) ? engine.displayTime : "25:00"
    readonly property string phaseLabel: {
        if (typeof engine === "undefined" || !engine)
            return "Focus"
        if (engine.isOvertime)
            return "Overtime"
        if (engine.phase === "short_break")
            return "Short Break"
        if (engine.phase === "long_break")
            return "Long Break"
        return "Focus · " + engine.cycleIndex + "/" + engine.cyclesBeforeLongBreak
    }

    Rectangle {
        id: pill
        anchors.fill: parent
        anchors.margins: 2
        radius: 22
        color: theme
               ? Qt.rgba(theme.bg.r, theme.bg.g, theme.bg.b, theme.isDark ? 0.93 : 0.96)
               : Qt.rgba(0.08, 0.06, 0.06, 0.94)
        border.width: 1
        border.color: pillHover.hovered
                      ? (theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.55) : "#FF5A3D")
                      : (theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.14))

        Behavior on border.color { ColorAnimation { duration: 180 } }

        // Subtle inner top specular edge (strictly inset within rounded pill corners)
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: parent.radius
            anchors.rightMargin: parent.radius
            anchors.topMargin: 1
            height: 1
            color: theme && !theme.isDark ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(1, 1, 1, 0.14)
        }

        HoverHandler {
            id: pillHover
        }

        // Draggable surface anywhere on the pill
        MouseArea {
            id: dragArea
            anchors.fill: parent
            property point pressPos: Qt.point(0, 0)
            property bool fallbackDragging: false

            onPressed: function(mouse) {
                pressPos = Qt.point(mouse.x, mouse.y)
                if (!miniWindow.startSystemMove()) {
                    fallbackDragging = true
                }
            }

            onPositionChanged: function(mouse) {
                if (fallbackDragging && pressed) {
                    miniWindow.x += (mouse.x - pressPos.x)
                    miniWindow.y += (mouse.y - pressPos.y)
                }
            }

            onReleased: {
                fallbackDragging = false
            }

            onDoubleClicked: {
                if (typeof audio !== "undefined" && audio)
                    audio.playClick("tap")
                if (typeof appCtrl !== "undefined" && appCtrl)
                    appCtrl.showMain()
            }
        }

        // Left: Live Canvas mini progress ring + phase dot
        Item {
            id: ringBox
            anchors.left: parent.left
            anchors.leftMargin: 13
            anchors.verticalCenter: parent.verticalCenter
            width: 46
            height: 46

            Canvas {
                id: miniRing
                anchors.fill: parent
                property real prog: miniWindow.progressVal
                property color accentCol: theme ? theme.accent : "#FF5A3D"
                property color trackCol: theme ? theme.track : "#332726"

                onProgChanged: requestPaint()
                onAccentColChanged: requestPaint()
                onTrackColChanged: requestPaint()

                onPaint: {
                    if (width <= 0 || height <= 0) return
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.save()
                    var cx = width / 2
                    var cy = height / 2
                    var r = (Math.min(width, height) / 2) - 4

                    // Recessed track
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, 0, Math.PI * 2)
                    ctx.strokeStyle = trackCol
                    ctx.lineWidth = 3.6
                    ctx.stroke()

                    // Active arc
                    if (prog > 0.002) {
                        ctx.beginPath()
                        ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.min(1.0, prog))
                        ctx.strokeStyle = accentCol
                        ctx.lineWidth = 3.8
                        ctx.lineCap = "round"
                        ctx.stroke()
                    }
                    ctx.restore()
                }
            }

            // Breathing active phase dot in center of ring
            Rectangle {
                anchors.centerIn: parent
                width: 9
                height: 9
                radius: 4.5
                color: theme ? theme.accent : "#FF5A3D"
                opacity: miniWindow.isRunning ? 1.0 : 0.45

                SequentialAnimation on scale {
                    running: miniWindow.isRunning && !miniWindow.reducedMotion
                    loops: Animation.Infinite
                    NumberAnimation { from: 0.88; to: 1.18; duration: 1100; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 1.18; to: 0.88; duration: 1100; easing.type: Easing.InOutSine }
                }
            }
        }

        // Center: Crisp tabular countdown + phase label
        Column {
            anchors.left: ringBox.right
            anchors.leftMargin: 11
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            Text {
                text: miniWindow.displayTime
                color: miniWindow.isOvertime
                       ? (theme ? theme.accent : "#FF5A3D")
                       : (theme ? theme.text : "#FAF3EE")
                font.pixelSize: 22
                font.weight: Font.Medium
                font.features: ({ "tnum": 1, "lnum": 1 })
            }

            Text {
                text: miniWindow.phaseLabel
                color: theme ? theme.muted : "#A8958E"
                font.pixelSize: 11
                font.weight: Font.Medium
            }
        }

        // Right: Hover Play/Pause + Expand controls
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5
            opacity: pillHover.hovered ? 1.0 : 0.55

            Behavior on opacity {
                NumberAnimation { duration: miniWindow.reducedMotion ? 0 : 180 }
            }

            IconButton {
                iconName: miniWindow.isOvertime ? "skip" : (miniWindow.isRunning ? "pause" : "play")
                iconSize: 13
                buttonSize: 28
                radius: 14
                bgColor: theme ? theme.surface : "#1F1818"
                hoverBgColor: theme ? theme.accent : "#FF5A3D"
                borderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)
                hoverBorderColor: "transparent"
                iconColor: theme ? theme.text : "#FAF3EE"
                clickSound: ""
                reducedMotion: miniWindow.reducedMotion
                onClicked: {
                    if (typeof engine === "undefined" || !engine)
                        return
                    if (engine.isOvertime) {
                        if (typeof audio !== "undefined" && audio) audio.playClick("start")
                        engine.advanceAfterOvertime()
                    } else if (!(engine.flowMode === "strict" && engine.phase === "focus" && engine.isRunning)) {
                        if (typeof audio !== "undefined" && audio) audio.playClick(engine.isRunning ? "pause" : "start")
                        engine.toggle()
                    }
                }
            }

            IconButton {
                iconName: "pip"
                iconSize: 13
                buttonSize: 28
                radius: 14
                bgColor: theme ? theme.surface : "#1F1818"
                hoverBgColor: theme ? theme.elev : "#2A2121"
                borderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)
                hoverBorderColor: theme ? theme.accent : "#FF5A3D"
                iconColor: theme ? theme.muted : "#A8958E"
                reducedMotion: miniWindow.reducedMotion
                onClicked: {
                    if (typeof appCtrl !== "undefined" && appCtrl)
                        appCtrl.showMain()
                }
            }
        }
    }
}
