import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Window
import "components"
import "drawers"

Window {
    id: rootWindow

    width: 520
    height: 690
    minimumWidth: 440
    minimumHeight: 580
    color: appTheme.bg
    title: ((typeof engine !== "undefined" && engine) ? (engine.displayTime + " · ") : "") + "Pomodoro Pulse"

    property bool quitting: false
    property bool zenMode: false
    property string activeDrawer: "" // "", "theme", "sound", "stats", "settings"
    property bool pointerRecentlyActive: true

    readonly property bool reducedMotion: (typeof engine !== "undefined" && engine) ? engine.reducedMotion : false
    readonly property bool isRunning: (typeof engine !== "undefined" && engine) ? engine.isRunning : false
    readonly property bool isOvertime: (typeof engine !== "undefined" && engine) ? engine.isOvertime : false
    readonly property bool chromeDimmed: rootWindow.isRunning
                                         && !rootWindow.zenMode
                                         && rootWindow.activeDrawer === ""
                                         && !taskPill.editing
                                         && !rootWindow.pointerRecentlyActive
    readonly property real chromeOpacity: rootWindow.zenMode ? 0.0 : (rootWindow.chromeDimmed ? 0.30 : 1.0)
    readonly property real heroSize: Math.max(256, Math.min(rootWindow.width - 72, rootWindow.height - 304, 348))

    onClosing: function(close) {
        if (!rootWindow.quitting
                && typeof engine !== "undefined" && engine && engine.closeToTray
                && typeof appCtrl !== "undefined" && appCtrl && appCtrl.trayAvailable) {
            close.accepted = false
            appCtrl.hideToTray()
        }
    }

    onVisibleChanged: {
        if (typeof appCtrl !== "undefined" && appCtrl) {
            appCtrl.onMainVisibilityChanged(rootWindow.visible)
        }
    }

    function openDrawer(name) {
        if (rootWindow.activeDrawer === name) {
            rootWindow.activeDrawer = ""
        } else {
            rootWindow.zenMode = false
            rootWindow.activeDrawer = name
        }
    }

    function wakeChrome() {
        rootWindow.pointerRecentlyActive = true
        if (rootWindow.isRunning) {
            chromeIdleTimer.restart()
        } else {
            chromeIdleTimer.stop()
        }
    }

    onIsRunningChanged: {
        if (isRunning) {
            chromeIdleTimer.restart()
        } else {
            chromeIdleTimer.stop()
            rootWindow.pointerRecentlyActive = true
        }
    }

    Timer {
        id: chromeIdleTimer
        interval: 3200
        onTriggered: {
            if (rootWindow.isRunning && rootWindow.activeDrawer === "" && !taskPill.editing) {
                rootWindow.pointerRecentlyActive = false
            }
        }
    }

    // Animated theme palette
    ThemePalette {
        id: appTheme
    }

    // Floating Picture-in-Picture mini timer window
    MiniTimerWindow {
        id: miniTimerWindow
        theme: appTheme
        reducedMotion: rootWindow.reducedMotion
    }

    // Engine signals -> CelebrationOverlay & active visualizer impulse
    Connections {
        target: (typeof engine !== "undefined" && engine) ? engine : null

        function onPhaseCompleted(phase, plannedSec, actualSec, cycleIndex, task) {
            var mins = Math.max(1, Math.round(plannedSec / 60))
            var titleText = "Session complete"
            var subText = mins + " min focused"
            if (phase === "focus") {
                if (cycleIndex >= engine.cyclesBeforeLongBreak) {
                    titleText = "Cycle complete"
                }
                if (task && task.length > 0) {
                    subText = mins + " min · " + task
                }
            } else if (phase === "long_break") {
                titleText = "Long break complete"
                subText = "Fresh cycle ready"
            } else {
                titleText = "Break complete"
                subText = "Ready for your next focus"
            }
            celebration.celebrate(titleText, subText, appTheme.accent)
            if (visLoader.item && typeof visLoader.item.triggerImpulse === "function") {
                visLoader.item.triggerImpulse("complete")
            }
        }

        function onInteractionPulse(kind) {
            if (visLoader.item && typeof visLoader.item.triggerImpulse === "function") {
                visLoader.item.triggerImpulse(kind)
            }
        }
    }

    // AppController signals (IPC / tray / test celebration)
    Connections {
        target: (typeof appCtrl !== "undefined" && appCtrl) ? appCtrl : null

        function onWindowShowRequested() {
            rootWindow.show()
            rootWindow.raise()
            rootWindow.requestActivate()
        }

        function onWindowHideRequested() {
            rootWindow.hide()
        }

        function onQuitRequested() {
            rootWindow.quitting = true
            miniTimerWindow.close()
            rootWindow.close()
        }

        function onTestCelebrationRequested() {
            celebration.celebrate("Session complete", "25 min focused · Deep work", appTheme.accent)
            if (visLoader.item && typeof visLoader.item.triggerImpulse === "function") {
                visLoader.item.triggerImpulse("complete")
            }
        }
    }

    // Subtle ambient radial glow tied to phase color
    Canvas {
        id: ambientBackdrop
        anchors.fill: parent
        property color glowCol: appTheme.accent
        property bool darkMode: appTheme.isDark

        onGlowColChanged: requestPaint()
        onDarkModeChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            if (width <= 0 || height <= 0) return
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.save()
            var cx = width / 2
            var cy = height * 0.43
            var rad = Math.max(width, height) * 0.52
            var grad = ctx.createRadialGradient(cx, cy, 8, cx, cy, rad)
            var peakAlpha = darkMode ? 0.11 : 0.025
            grad.addColorStop(0.0, Qt.rgba(glowCol.r, glowCol.g, glowCol.b, peakAlpha))
            grad.addColorStop(0.55, Qt.rgba(glowCol.r, glowCol.g, glowCol.b, peakAlpha * 0.25))
            grad.addColorStop(1.0, Qt.rgba(glowCol.r, glowCol.g, glowCol.b, 0.0))
            ctx.fillStyle = grad
            ctx.fillRect(0, 0, width, height)
            ctx.restore()
        }
    }

    // Root keyboard & pointer activity container
    Item {
        id: rootFocusScope
        anchors.fill: parent
        focus: true

        HoverHandler {
            onPointChanged: rootWindow.wakeChrome()
        }

        Keys.onPressed: function(event) {
            if (taskPill.editing)
                return

            rootWindow.wakeChrome()

            if (event.key === Qt.Key_Escape) {
                if (rootWindow.activeDrawer !== "") {
                    rootWindow.activeDrawer = ""
                    if (typeof audio !== "undefined" && audio) audio.playClick("tap")
                    event.accepted = true
                } else if (rootWindow.zenMode) {
                    rootWindow.zenMode = false
                    if (typeof audio !== "undefined" && audio) audio.playClick("tap")
                    event.accepted = true
                }
                return
            }

            if (rootWindow.activeDrawer !== "")
                return

            if (event.key === Qt.Key_Space) {
                if (typeof engine !== "undefined" && engine) {
                    var strictLocked = (engine.flowMode === "strict" && engine.phase === "focus" && engine.isRunning)
                    if (engine.isOvertime) {
                        if (typeof audio !== "undefined" && audio) audio.playClick("start")
                        engine.advanceAfterOvertime()
                    } else if (!strictLocked) {
                        if (typeof audio !== "undefined" && audio) audio.playClick(engine.isRunning ? "pause" : "start")
                        engine.toggle()
                    }
                }
                event.accepted = true
            } else if (event.key === Qt.Key_S) {
                if (typeof engine !== "undefined" && engine) {
                    var lockedSkip = (engine.flowMode === "strict" && engine.phase === "focus" && engine.isRunning)
                    if (!lockedSkip) {
                        if (typeof audio !== "undefined" && audio) audio.playClick("tap")
                        engine.skip()
                    }
                }
                event.accepted = true
            } else if (event.key === Qt.Key_R) {
                if (typeof engine !== "undefined" && engine && !engine.isRunning) {
                    if (typeof audio !== "undefined" && audio) audio.playClick("reset")
                    engine.reset()
                }
                event.accepted = true
            } else if (event.key === Qt.Key_M) {
                if (typeof audio !== "undefined" && audio) {
                    audio.playClick("toggle")
                    audio.toggleMute()
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Z) {
                if (typeof audio !== "undefined" && audio) audio.playClick("toggle")
                rootWindow.zenMode = !rootWindow.zenMode
                event.accepted = true
            } else if (event.key === Qt.Key_P) {
                if (typeof audio !== "undefined" && audio) audio.playClick("toggle")
                if (typeof appCtrl !== "undefined" && appCtrl) appCtrl.togglePip()
                event.accepted = true
            } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_7) {
                if (typeof audio !== "undefined" && audio) audio.playClick("tap")
                if (typeof themeMgr !== "undefined" && themeMgr) {
                    themeMgr.setThemeByIndex(event.key - Qt.Key_1)
                }
                event.accepted = true
            }
        }

        // ============================================================
        // TOP BAR: Segmented Phase Selector + Right Utility Controls
        // ============================================================
        Item {
            id: topBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 22
            anchors.rightMargin: 18
            anchors.topMargin: 18
            height: 40
            opacity: rootWindow.chromeOpacity
            enabled: !rootWindow.zenMode

            Behavior on opacity {
                NumberAnimation { duration: rootWindow.reducedMotion ? 0 : 450; easing.type: Easing.InOutCubic }
            }

            // Phase segmented pill (Focus / Short / Long)
            Rectangle {
                id: phaseSegment
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 246
                height: 36
                radius: 18
                color: appTheme.surface
                border.width: 1
                border.color: appTheme.hairline

                readonly property int activeIndex: {
                    if (typeof engine === "undefined" || !engine) return 0
                    if (engine.phase === "short_break") return 1
                    if (engine.phase === "long_break") return 2
                    return 0
                }

                // Sliding active pill
                Rectangle {
                    y: 3
                    width: (phaseSegment.width - 6) / 3
                    height: phaseSegment.height - 6
                    radius: 15
                    x: 3 + phaseSegment.activeIndex * width
                    color: appTheme.elev
                    border.width: 1
                    border.color: Qt.rgba(appTheme.accent.r, appTheme.accent.g, appTheme.accent.b, 0.42)

                    Behavior on x {
                        enabled: !rootWindow.reducedMotion
                        SpringAnimation { spring: 5.5; damping: 0.45 }
                    }
                    Behavior on border.color { ColorAnimation { duration: 240 } }
                }

                Row {
                    anchors.fill: parent
                    anchors.margins: 3

                    Repeater {
                        model: [
                            { id: "focus", label: "Focus" },
                            { id: "short_break", label: "Short" },
                            { id: "long_break", label: "Long" }
                        ]

                        Item {
                            id: segItem
                            required property var modelData
                            required property int index
                            readonly property bool isSelected: phaseSegment.activeIndex === index
                            width: (phaseSegment.width - 6) / 3
                            height: parent.height

                            Text {
                                anchors.centerIn: parent
                                text: segItem.modelData.label
                                color: segItem.isSelected ? appTheme.text : appTheme.muted
                                font.pixelSize: 12
                                font.weight: segItem.isSelected ? Font.DemiBold : Font.Medium
                                Behavior on color { ColorAnimation { duration: 180 } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (typeof audio !== "undefined" && audio)
                                        audio.playClick("toggle")
                                    if (typeof engine !== "undefined" && engine)
                                        engine.setPhase(segItem.modelData.id)
                                }
                            }
                        }
                    }
                }
            }

            // Right utility icon cluster (PiP, Zen, Hide to Tray)
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                IconButton {
                    iconName: "pip"
                    iconSize: 16
                    buttonSize: 34
                    radius: 17
                    active: (typeof appCtrl !== "undefined" && appCtrl) ? appCtrl.pipVisible : false
                    iconColor: appTheme.muted
                    activeIconColor: appTheme.accent
                    hoverBgColor: appTheme.surface
                    activeBgColor: Qt.rgba(appTheme.accent.r, appTheme.accent.g, appTheme.accent.b, 0.14)
                    hoverBorderColor: appTheme.hairline
                    tooltipBg: appTheme.elev
                    tooltipTextColor: appTheme.text
                    tooltipBorderColor: appTheme.hairline
                    tooltipText: "Mini-timer (P)"
                    clickSound: "toggle"
                    reducedMotion: rootWindow.reducedMotion
                    onClicked: {
                        if (typeof appCtrl !== "undefined" && appCtrl)
                            appCtrl.togglePip()
                    }
                }

                IconButton {
                    iconName: "zen"
                    iconSize: 16
                    buttonSize: 34
                    radius: 17
                    active: rootWindow.zenMode
                    iconColor: appTheme.muted
                    activeIconColor: appTheme.accent
                    hoverBgColor: appTheme.surface
                    hoverBorderColor: appTheme.hairline
                    tooltipBg: appTheme.elev
                    tooltipTextColor: appTheme.text
                    tooltipBorderColor: appTheme.hairline
                    tooltipText: "Zen mode (Z)"
                    clickSound: "toggle"
                    reducedMotion: rootWindow.reducedMotion
                    onClicked: rootWindow.zenMode = !rootWindow.zenMode
                }

                IconButton {
                    visible: (typeof appCtrl !== "undefined" && appCtrl) ? appCtrl.trayAvailable : false
                    iconName: "tray"
                    iconSize: 16
                    buttonSize: 34
                    radius: 17
                    iconColor: appTheme.muted
                    hoverBgColor: appTheme.surface
                    hoverBorderColor: appTheme.hairline
                    tooltipBg: appTheme.elev
                    tooltipTextColor: appTheme.text
                    tooltipBorderColor: appTheme.hairline
                    tooltipText: "Hide to tray"
                    reducedMotion: rootWindow.reducedMotion
                    onClicked: {
                        if (typeof appCtrl !== "undefined" && appCtrl)
                            appCtrl.hideToTray()
                    }
                }
            }
        }

        // ============================================================
        // HERO STAGE: Dynamic Visualizer + Crisp Tabular Readout
        // ============================================================
        Item {
            id: heroStage
            width: rootWindow.heroSize
            height: rootWindow.heroSize
            anchors.horizontalCenter: parent.horizontalCenter
            y: rootWindow.zenMode
               ? Math.round((parent.height - height) / 2)
               : Math.round(topBar.y + topBar.height + Math.max(14, (bottomArea.y - (topBar.y + topBar.height) - height - 62) * 0.42))

            Behavior on y {
                enabled: !rootWindow.reducedMotion
                NumberAnimation { duration: 420; easing.type: Easing.OutQuint }
            }

            // Visualizer dynamic loader with smooth 320ms crossfade
            Item {
                id: visContainer
                anchors.fill: parent
                property string pendingVisId: (typeof themeMgr !== "undefined" && themeMgr) ? themeMgr.visualizerId : "radiant_halo"
                property string loadedVisId: pendingVisId

                function visPathFor(visId) {
                    if (visId === "liquid_vessel") return "visualizers/LiquidVessel.qml"
                    if (visId === "tomato_bloom") return "visualizers/TomatoBloom.qml"
                    if (visId === "horological_dial") return "visualizers/HorologicalDial.qml"
                    return "visualizers/RadiantHalo.qml"
                }

                onPendingVisIdChanged: {
                    if (pendingVisId === loadedVisId)
                        return
                    if (rootWindow.reducedMotion) {
                        loadedVisId = pendingVisId
                    } else {
                        visCrossfade.restart()
                    }
                }

                SequentialAnimation {
                    id: visCrossfade
                    NumberAnimation {
                        target: visLoader
                        property: "opacity"
                        to: 0.0
                        duration: 140
                        easing.type: Easing.InQuad
                    }
                    ScriptAction {
                        script: visContainer.loadedVisId = visContainer.pendingVisId
                    }
                    NumberAnimation {
                        target: visLoader
                        property: "opacity"
                        to: 1.0
                        duration: 180
                        easing.type: Easing.OutQuad
                    }
                }

                Loader {
                    id: visLoader
                    anchors.fill: parent
                    source: visContainer.visPathFor(visContainer.loadedVisId)

                    onLoaded: {
                        if (!item) return
                        item.progress = Qt.binding(function() { return (typeof engine !== "undefined" && engine) ? engine.progress : 0.0 })
                        item.remainingSeconds = Qt.binding(function() { return (typeof engine !== "undefined" && engine) ? engine.remainingSeconds : 1500 })
                        item.totalSeconds = Qt.binding(function() { return (typeof engine !== "undefined" && engine) ? engine.totalSeconds : 1500 })
                        item.isRunning = Qt.binding(function() { return (typeof engine !== "undefined" && engine) ? engine.isRunning : false })
                        item.isOvertime = Qt.binding(function() { return (typeof engine !== "undefined" && engine) ? engine.isOvertime : false })
                        item.phase = Qt.binding(function() { return (typeof engine !== "undefined" && engine) ? engine.phase : "focus" })
                        item.accentColor = Qt.binding(function() { return appTheme.accent })
                        item.glowColor = Qt.binding(function() { return appTheme.accentGlow })
                        item.trackColor = Qt.binding(function() { return appTheme.track })
                        item.surfaceColor = Qt.binding(function() { return appTheme.surface })
                        item.textColor = Qt.binding(function() { return appTheme.text })
                        item.mutedColor = Qt.binding(function() { return appTheme.muted })
                        item.isDark = Qt.binding(function() { return appTheme.isDark })
                        item.reducedMotion = Qt.binding(function() { return rootWindow.reducedMotion })
                    }
                }
            }

            // Centered bold tabular countdown readout
            Column {
                anchors.centerIn: parent
                spacing: 4

                // Phase / Overtime micro-label
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: {
                        if (typeof engine === "undefined" || !engine) return "FOCUS"
                        if (engine.isOvertime) return "OVERTIME"
                        if (engine.phase === "short_break") return "SHORT BREAK"
                        if (engine.phase === "long_break") return "LONG BREAK"
                        return "FOCUS"
                    }
                    color: rootWindow.isOvertime ? appTheme.accent : appTheme.muted
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.letterSpacing: 2.4
                }

                // Precision tabular time display
                Text {
                    id: timeReadout
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: (typeof engine !== "undefined" && engine) ? engine.displayTime : "25:00"
                    color: rootWindow.isOvertime ? appTheme.accent : appTheme.text
                    font.pixelSize: Math.round(rootWindow.heroSize * 0.19)
                    font.weight: Font.Light
                    font.letterSpacing: -1.2
                    font.features: ({ "tnum": 1, "lnum": 1 })

                    Behavior on color { ColorAnimation { duration: 240 } }

                    SequentialAnimation on opacity {
                        running: rootWindow.isOvertime && !rootWindow.reducedMotion
                        loops: Animation.Infinite
                        NumberAnimation { from: 1.0; to: 0.68; duration: 1100; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.68; to: 1.0; duration: 1100; easing.type: Easing.InOutSine }
                    }
                }

                // Subtle state caption (Paused / Strict / Cycle fraction)
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: {
                        if (typeof engine === "undefined" || !engine) return ""
                        if (engine.state === "paused") return "Paused"
                        if (engine.isOvertime) return "Tap to advance"
                        if (engine.flowMode === "strict" && engine.phase === "focus" && engine.isRunning)
                            return "Strict focus"
                        return "Session " + engine.cycleIndex + " of " + engine.cyclesBeforeLongBreak
                    }
                    color: appTheme.muted
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    opacity: 0.85
                }
            }
        }

        // ============================================================
        // TASK PILL & CYCLE PROGRESS STRIP (below hero)
        // ============================================================
        Column {
            id: taskCycleGroup
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: heroStage.bottom
            anchors.topMargin: 10
            spacing: 12
            opacity: rootWindow.chromeOpacity
            enabled: !rootWindow.zenMode

            Behavior on opacity {
                NumberAnimation { duration: rootWindow.reducedMotion ? 0 : 450; easing.type: Easing.InOutCubic }
            }

            TaskPill {
                id: taskPill
                anchors.horizontalCenter: parent.horizontalCenter
                theme: appTheme
                taskText: (typeof engine !== "undefined" && engine) ? engine.activeTask : ""
                tagText: (typeof engine !== "undefined" && engine) ? engine.activeTag : "Focus"
                reducedMotion: rootWindow.reducedMotion
                onTaskSubmitted: function(task, tag) {
                    if (typeof engine !== "undefined" && engine)
                        engine.setTask(task, tag)
                    rootFocusScope.forceActiveFocus()
                }
                onEditingChanged: {
                    if (!editing)
                        rootFocusScope.forceActiveFocus()
                }
            }

            // 4-dot (or N-dot) cycle progress strip
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8

                Repeater {
                    model: (typeof engine !== "undefined" && engine) ? engine.cyclesBeforeLongBreak : 4

                    Rectangle {
                        required property int index
                        readonly property int curIdx: (typeof engine !== "undefined" && engine) ? (engine.cycleIndex - 1) : 0
                        readonly property bool isCurrent: index === curIdx
                        readonly property bool isDone: index < curIdx

                        width: isCurrent ? 20 : 7
                        height: 7
                        radius: 3.5
                        color: (isCurrent || isDone) ? appTheme.accent : appTheme.track
                        opacity: isDone ? 0.55 : (isCurrent ? 1.0 : 0.85)

                        Behavior on width {
                            enabled: !rootWindow.reducedMotion
                            SpringAnimation { spring: 5.5; damping: 0.48 }
                        }
                        Behavior on color { ColorAnimation { duration: 280 } }
                    }
                }
            }
        }

        // ============================================================
        // BOTTOM AREA: Tactile ControlBar + Drawer Icon Dock
        // ============================================================
        Column {
            id: bottomArea
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 22
            spacing: 18
            opacity: rootWindow.zenMode ? 0.0 : 1.0
            enabled: !rootWindow.zenMode

            Behavior on opacity {
                NumberAnimation { duration: rootWindow.reducedMotion ? 0 : 380; easing.type: Easing.InOutCubic }
            }

            // Control bar stays crisp even when chrome dims gently
            ControlBar {
                id: controlBar
                anchors.horizontalCenter: parent.horizontalCenter
                theme: appTheme
                reducedMotion: rootWindow.reducedMotion
                opacity: rootWindow.chromeDimmed ? 0.72 : 1.0
                Behavior on opacity {
                    NumberAnimation { duration: rootWindow.reducedMotion ? 0 : 450 }
                }
            }

            // Refined 4-drawer icon dock
            Rectangle {
                id: drawerDock
                anchors.horizontalCenter: parent.horizontalCenter
                width: dockRow.implicitWidth + 20
                height: 46
                radius: 23
                color: Qt.rgba(appTheme.surface.r, appTheme.surface.g, appTheme.surface.b, 0.84)
                border.width: 1
                border.color: appTheme.hairline
                opacity: rootWindow.chromeDimmed ? 0.30 : 1.0

                Behavior on opacity {
                    NumberAnimation { duration: rootWindow.reducedMotion ? 0 : 450; easing.type: Easing.InOutCubic }
                }

                Row {
                    id: dockRow
                    anchors.centerIn: parent
                    spacing: 8

                    IconButton {
                        iconName: "palette"
                        iconSize: 18
                        buttonSize: 36
                        radius: 18
                        active: rootWindow.activeDrawer === "theme"
                        iconColor: appTheme.muted
                        activeIconColor: appTheme.accent
                        hoverBgColor: appTheme.elev
                        activeBgColor: Qt.rgba(appTheme.accent.r, appTheme.accent.g, appTheme.accent.b, 0.14)
                        hoverBorderColor: appTheme.hairline
                        tooltipBg: appTheme.elev
                        tooltipTextColor: appTheme.text
                        tooltipBorderColor: appTheme.hairline
                        tooltipText: "Themes & Visualizers"
                        reducedMotion: rootWindow.reducedMotion
                        onClicked: rootWindow.openDrawer("theme")
                    }

                    IconButton {
                        iconName: ((typeof audio !== "undefined" && audio) && audio.muted) ? "mute" : "sound"
                        iconSize: 18
                        buttonSize: 36
                        radius: 18
                        active: rootWindow.activeDrawer === "sound"
                        badgeVisible: (typeof audio !== "undefined" && audio)
                                      && !audio.muted
                                      && (audio.brownVolume > 0.01 || audio.rainVolume > 0.01 || audio.lofiVolume > 0.01 || audio.fireVolume > 0.01)
                        badgeColor: appTheme.accent
                        iconColor: ((typeof audio !== "undefined" && audio) && audio.muted) ? appTheme.accent : appTheme.muted
                        activeIconColor: appTheme.accent
                        hoverBgColor: appTheme.elev
                        activeBgColor: Qt.rgba(appTheme.accent.r, appTheme.accent.g, appTheme.accent.b, 0.14)
                        hoverBorderColor: appTheme.hairline
                        tooltipBg: appTheme.elev
                        tooltipTextColor: appTheme.text
                        tooltipBorderColor: appTheme.hairline
                        tooltipText: "Soundscape"
                        reducedMotion: rootWindow.reducedMotion
                        onClicked: rootWindow.openDrawer("sound")
                    }

                    IconButton {
                        iconName: "stats"
                        iconSize: 18
                        buttonSize: 36
                        radius: 18
                        active: rootWindow.activeDrawer === "stats"
                        iconColor: appTheme.muted
                        activeIconColor: appTheme.accent
                        hoverBgColor: appTheme.elev
                        activeBgColor: Qt.rgba(appTheme.accent.r, appTheme.accent.g, appTheme.accent.b, 0.14)
                        hoverBorderColor: appTheme.hairline
                        tooltipBg: appTheme.elev
                        tooltipTextColor: appTheme.text
                        tooltipBorderColor: appTheme.hairline
                        tooltipText: "Statistics"
                        reducedMotion: rootWindow.reducedMotion
                        onClicked: rootWindow.openDrawer("stats")
                    }

                    IconButton {
                        iconName: "settings"
                        iconSize: 18
                        buttonSize: 36
                        radius: 18
                        active: rootWindow.activeDrawer === "settings"
                        iconColor: appTheme.muted
                        activeIconColor: appTheme.accent
                        hoverBgColor: appTheme.elev
                        activeBgColor: Qt.rgba(appTheme.accent.r, appTheme.accent.g, appTheme.accent.b, 0.14)
                        hoverBorderColor: appTheme.hairline
                        tooltipBg: appTheme.elev
                        tooltipTextColor: appTheme.text
                        tooltipBorderColor: appTheme.hairline
                        tooltipText: "Settings"
                        reducedMotion: rootWindow.reducedMotion
                        onClicked: rootWindow.openDrawer("settings")
                    }
                }
            }
        }

        // Whisper-quiet Zen exit button (appears on hover while in Zen Mode)
        Rectangle {
            visible: rootWindow.zenMode
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24
            width: zenExitLbl.implicitWidth + 24
            height: 30
            radius: 15
            color: appTheme.surface
            border.width: 1
            border.color: appTheme.hairline
            opacity: rootWindow.pointerRecentlyActive || zenExitMouse.containsMouse ? 0.82 : 0.0

            Behavior on opacity {
                NumberAnimation { duration: rootWindow.reducedMotion ? 0 : 320 }
            }

            Text {
                id: zenExitLbl
                anchors.centerIn: parent
                text: "Exit Zen  ·  Esc"
                color: appTheme.muted
                font.pixelSize: 12
                font.weight: Font.Medium
            }

            MouseArea {
                id: zenExitMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (typeof audio !== "undefined" && audio)
                        audio.playClick("toggle")
                    rootWindow.zenMode = false
                }
            }
        }
    }

    // ============================================================
    // 4 SLIDE-OVER DRAWERS
    // ============================================================
    ThemeDrawer {
        theme: appTheme
        isOpen: rootWindow.activeDrawer === "theme"
        reducedMotion: rootWindow.reducedMotion
        onCloseRequested: rootWindow.activeDrawer = ""
    }

    SoundDrawer {
        theme: appTheme
        isOpen: rootWindow.activeDrawer === "sound"
        reducedMotion: rootWindow.reducedMotion
        onCloseRequested: rootWindow.activeDrawer = ""
    }

    StatsDrawer {
        theme: appTheme
        isOpen: rootWindow.activeDrawer === "stats"
        reducedMotion: rootWindow.reducedMotion
        onCloseRequested: rootWindow.activeDrawer = ""
    }

    SettingsDrawer {
        theme: appTheme
        isOpen: rootWindow.activeDrawer === "settings"
        reducedMotion: rootWindow.reducedMotion
        onCloseRequested: rootWindow.activeDrawer = ""
    }

    // ============================================================
    // FULL-CANVAS CELEBRATION OVERLAY
    // ============================================================
    CelebrationOverlay {
        id: celebration
        anchors.fill: parent
        z: 100
        accentColor: appTheme.accent
        secondaryColor: appTheme.shortBreakColor
        surfaceColor: appTheme.surface
        textColor: appTheme.text
        reducedMotion: rootWindow.reducedMotion
    }
}
