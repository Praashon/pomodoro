import QtQuick
import QtQuick.Effects
import QtQuick.Particles
import QtQuick.Shapes

Item {
    id: root

    implicitWidth: 348
    implicitHeight: 348

    // Canonical Visualizer Interface
    property real progress: 0.0
    property real remainingSeconds: 1500
    property int totalSeconds: 1500
    property bool isRunning: false
    property bool isOvertime: false
    property string phase: "focus"
    property color accentColor: "#FF5A3D"
    property color glowColor: "#6BFF5A3D"
    property color trackColor: "#332726"
    property color surfaceColor: "#1F1818"
    property color textColor: "#FAF3EE"
    property color mutedColor: "#A8958E"
    property bool isDark: true
    property bool reducedMotion: false

    // Smooth interpolated progress for 60fps sweeps
    property real displayProgress: Math.max(0.0, Math.min(1.0, progress))
    Behavior on displayProgress {
        enabled: !root.reducedMotion
        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
    }

    // Core geometry derived cleanly from stage size
    readonly property real stageSize: Math.min(width, height)
    readonly property real cx: width * 0.5
    readonly property real cy: height * 0.5
    readonly property real outerTickRadius: stageSize * 0.464
    readonly property real ringRadius: stageSize * 0.386
    readonly property real trackWidth: Math.max(7.5, stageSize * 0.036)
    readonly property real innerCavityRadius: Math.max(20, ringRadius - trackWidth * 1.28)

    readonly property bool isBreakPhase: phase === "short_break" || phase === "long_break"
    readonly property real clampedProgress: Math.max(0.0, Math.min(1.0, displayProgress))
    readonly property real sweepDeg: isOvertime ? 359.85 : clampedProgress * 360.0

    // Physics & breathing state driven by FrameAnimation
    property real breathPhase: 0.0
    property real overtimeAngleDeg: -90.0
    property real breathValue: 0.0
    property real kickScale: 1.0

    // Active comet tip coordinates (in root item space)
    readonly property real activeHeadDeg: isOvertime ? overtimeAngleDeg : (-90.0 + sweepDeg)
    readonly property real activeHeadRad: activeHeadDeg * Math.PI / 180.0
    readonly property real headX: cx + Math.cos(activeHeadRad) * ringRadius
    readonly property real headY: cy + Math.sin(activeHeadRad) * ringRadius

    function triggerImpulse(kind) {
        if (reducedMotion) {
            ripple1Anim.stop()
            ripple1.progress = 0.0
            ripple1Anim.start()
            return
        }

        // Scale spring kick
        kickAnim.stop()
        if (kind === "start" || kind === "extend" || kind === "complete") {
            kickAnim.peakScale = kind === "complete" ? 1.045 : 1.028
        } else if (kind === "reset") {
            kickAnim.peakScale = 0.976
        } else {
            kickAnim.peakScale = 1.014
        }
        kickAnim.start()

        // Expanding energy ripples
        ripple1Anim.stop()
        ripple1.progress = 0.0
        ripple1Anim.start()

        if (kind === "start" || kind === "extend" || kind === "complete") {
            ripple2Anim.stop()
            ripple2.progress = 0.0
            ripple2Anim.start()
            emberEmitter.burst(kind === "complete" ? 28 : 16)
        }
    }

    // VSync-locked 60fps breathing & overtime shimmer clock (sleeps when idle/hidden)
    FrameAnimation {
        id: motionClock
        running: root.visible && !root.reducedMotion && (root.isRunning || root.isOvertime)
        onTriggered: {
            var dt = Math.min(0.05, frameTime)
            root.breathPhase += dt
            if (root.isOvertime) {
                root.overtimeAngleDeg = (root.overtimeAngleDeg + dt * 126.0) % 360.0
                root.breathValue = 0.5 + 0.5 * Math.sin(root.breathPhase * Math.PI * 1.15)
            } else if (root.isBreakPhase) {
                // Deep 4s inhale / 4s exhale restorative breath (8s cycle)
                root.breathValue = 0.5 - 0.5 * Math.cos(root.breathPhase * Math.PI * 0.25)
            } else {
                // Calm 0.25Hz focus breath (4s cycle)
                root.breathValue = 0.5 + 0.5 * Math.sin(root.breathPhase * Math.PI * 0.5)
            }
        }
    }

    // Gentle settle of breathValue when paused
    Behavior on breathValue {
        enabled: !motionClock.running
        NumberAnimation { duration: 600; easing.type: Easing.OutCubic }
    }

    onIsRunningChanged: {
        if (!isRunning && !isOvertime) {
            breathValue = 0.2
        }
    }

    // Subtle tactile scale spring kick
    SequentialAnimation {
        id: kickAnim
        property real peakScale: 1.028
        NumberAnimation {
            target: haloStage
            property: "scale"
            to: kickAnim.peakScale
            duration: 130
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: haloStage
            property: "scale"
            to: 1.0
            duration: 420
            easing.type: Easing.OutBack
            easing.overshoot: 1.2
        }
    }

    // 1. Calm Breathing Outer Aura (behind orbital geometry)
    Rectangle {
        id: auraSource
        visible: root.stageSize > 0
        x: root.cx - width * 0.5
        y: root.cy - height * 0.5
        width: root.ringRadius * 2.12
        height: width
        radius: width * 0.5
        color: "transparent"
        border.width: root.trackWidth * 2.4
        border.color: root.accentColor
        scale: root.reducedMotion
               ? 1.0
               : (root.isBreakPhase
                  ? (0.965 + root.breathValue * 0.085)
                  : (0.985 + root.breathValue * 0.048))
        opacity: {
            var base = root.isDark ? 0.24 : 0.035
            var delta = root.isRunning || root.isOvertime
                        ? (root.isBreakPhase ? (root.isDark ? 0.26 : 0.045) : (root.isDark ? 0.18 : 0.035))
                        : (root.isDark ? 0.05 : 0.01)
            return base + root.breathValue * delta
        }
        antialiasing: true

        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 1.0
            blurMax: 56
            autoPaddingEnabled: true
        }
    }

    // 2. Impulse Energy Ripples (expanding outward from halo radius)
    component EnergyRipple: Rectangle {
        property real progress: 0.0
        x: root.cx - width * 0.5
        y: root.cy - height * 0.5
        width: root.ringRadius * 2.0 + progress * (root.stageSize * 0.30)
        height: width
        radius: width * 0.5
        color: "transparent"
        border.color: root.accentColor
        border.width: Math.max(1.0, 2.8 * (1.0 - progress * 0.72))
        opacity: (progress <= 0.001 || progress >= 0.999)
                 ? 0.0
                 : Math.pow(1.0 - progress, 1.55) * (root.isDark ? 0.78 : 0.60)
        antialiasing: true
    }

    EnergyRipple { id: ripple1 }
    EnergyRipple { id: ripple2; border.color: Qt.lighter(root.accentColor, 1.25) }

    NumberAnimation {
        id: ripple1Anim
        target: ripple1
        property: "progress"
        from: 0.0
        to: 1.0
        duration: root.reducedMotion ? 520 : 880
        easing.type: Easing.OutExpo
    }

    SequentialAnimation {
        id: ripple2Anim
        PauseAnimation { duration: 110 }
        NumberAnimation {
            target: ripple2
            property: "progress"
            from: 0.0
            to: 1.0
            duration: 940
            easing.type: Easing.OutExpo
        }
    }

    // Main scaled stage assembly
    Item {
        id: haloStage
        anchors.fill: parent
        transformOrigin: Item.Center

        // 3. Static Precision Orbital Geometry: 60 outer ticks, recessed track, clean center cavity
        Canvas {
            id: frameCanvas
            anchors.fill: parent
            antialiasing: true
            smooth: true

            function repaint() {
                if (width > 0 && height > 0) requestPaint()
            }

            onWidthChanged: repaint()
            onHeightChanged: repaint()

            onPaint: {
                if (width <= 0 || height <= 0) return
                var ctx = getContext("2d")
                ctx.save()
                ctx.clearRect(0, 0, width, height)

                var cx = root.cx
                var cy = root.cy
                var rRing = root.ringRadius
                var rOuter = root.outerTickRadius
                var tW = root.trackWidth
                var rInner = root.innerCavityRadius

                var hairAlpha = root.isDark ? 0.11 : 0.15
                var hairColor = root.isDark
                                ? "rgba(255, 255, 255, " + hairAlpha + ")"
                                : "rgba(24, 23, 21, " + hairAlpha + ")"

                // Subtle outer perimeter reference hairline
                ctx.beginPath()
                ctx.arc(cx, cy, rOuter + 3.5, 0, Math.PI * 2)
                ctx.strokeStyle = root.isDark ? "rgba(255,255,255,0.05)" : "rgba(24,23,21,0.09)"
                ctx.lineWidth = 1.0
                ctx.stroke()

                // 60 precision hairline outer index ticks
                for (var i = 0; i < 60; i++) {
                    var angle = -Math.PI * 0.5 + (i / 60.0) * Math.PI * 2.0
                    var isCardinal = (i % 15 === 0)
                    var isMajor = (i % 5 === 0)
                    var tickLen = isCardinal ? 8.5 : (isMajor ? 6.0 : 3.4)
                    var r0 = rOuter - tickLen
                    var r1 = rOuter

                    ctx.beginPath()
                    ctx.moveTo(cx + Math.cos(angle) * r0, cy + Math.sin(angle) * r0)
                    ctx.lineTo(cx + Math.cos(angle) * r1, cy + Math.sin(angle) * r1)
                    if (isCardinal) {
                        ctx.strokeStyle = root.isDark
                                          ? "rgba(255, 255, 255, 0.34)"
                                          : "rgba(24, 23, 21, 0.42)"
                        ctx.lineWidth = 1.6
                    } else if (isMajor) {
                        ctx.strokeStyle = root.isDark
                                          ? "rgba(255, 255, 255, 0.22)"
                                          : "rgba(24, 23, 21, 0.28)"
                        ctx.lineWidth = 1.25
                    } else {
                        ctx.strokeStyle = hairColor
                        ctx.lineWidth = 0.9
                    }
                    ctx.lineCap = "round"
                    ctx.stroke()
                }

                // Deep recessed track groove
                ctx.beginPath()
                ctx.arc(cx, cy, rRing, 0, Math.PI * 2)
                ctx.strokeStyle = root.trackColor
                ctx.lineWidth = tW + 2.0
                ctx.stroke()

                // Recessed inner track shadow bevel (top/inner rim depth)
                ctx.beginPath()
                ctx.arc(cx, cy, rRing + tW * 0.5 + 1.0, 0, Math.PI * 2)
                ctx.strokeStyle = root.isDark ? "rgba(0,0,0,0.42)" : "rgba(0,0,0,0.08)"
                ctx.lineWidth = 1.2
                ctx.stroke()

                ctx.beginPath()
                ctx.arc(cx, cy, rRing - tW * 0.5 - 1.0, 0, Math.PI * 2)
                ctx.strokeStyle = root.isDark ? "rgba(255,255,255,0.07)" : "rgba(255,255,255,0.65)"
                ctx.lineWidth = 1.0
                ctx.stroke()

                // Clean center cavity recess (guarantees crisp legibility for central readout)
                var cavityGrad = ctx.createRadialGradient(cx, cy - rInner * 0.12, rInner * 0.05,
                                                          cx, cy, rInner)
                var s = root.surfaceColor
                var sr = Math.round(s.r * 255)
                var sg = Math.round(s.g * 255)
                var sb = Math.round(s.b * 255)
                if (root.isDark) {
                    cavityGrad.addColorStop(0.0, "rgba(" + sr + "," + sg + "," + sb + ",0.84)")
                    cavityGrad.addColorStop(0.82, "rgba(" + sr + "," + sg + "," + sb + ",0.62)")
                    cavityGrad.addColorStop(1.0, "rgba(" + sr + "," + sg + "," + sb + ",0.28)")
                } else {
                    cavityGrad.addColorStop(0.0, "rgba(" + sr + "," + sg + "," + sb + ",0.90)")
                    cavityGrad.addColorStop(0.85, "rgba(" + sr + "," + sg + "," + sb + ",0.68)")
                    cavityGrad.addColorStop(1.0, "rgba(" + sr + "," + sg + "," + sb + ",0.30)")
                }
                ctx.beginPath()
                ctx.arc(cx, cy, rInner, 0, Math.PI * 2)
                ctx.fillStyle = cavityGrad
                ctx.fill()

                // Hair-thin inner concentric calibration ring
                ctx.beginPath()
                ctx.arc(cx, cy, rInner - 4.0, 0, Math.PI * 2)
                ctx.strokeStyle = root.isDark ? "rgba(255,255,255,0.06)" : "rgba(0,0,0,0.06)"
                ctx.lineWidth = 1.0
                ctx.stroke()

                ctx.restore()
            }
        }

        Connections {
            target: root
            function onTrackColorChanged() { frameCanvas.repaint() }
            function onSurfaceColorChanged() { frameCanvas.repaint() }
            function onIsDarkChanged() { frameCanvas.repaint() }
            function onAccentColorChanged() { frameCanvas.repaint() }
        }

        // 4. Sweeping Luminous Progress Arc (Bloom Layer + Razor-Sharp Vector Core)
        Item {
            id: bloomArcSource
            anchors.fill: parent
            visible: root.sweepDeg > 0.15
            opacity: root.isDark ? 0.72 : 0.14

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.accentColor
                    strokeWidth: root.trackWidth * 1.55
                    capStyle: ShapePath.RoundCap

                    PathAngleArc {
                        centerX: root.cx
                        centerY: root.cy
                        radiusX: root.ringRadius
                        radiusY: root.ringRadius
                        startAngle: -90
                        sweepAngle: root.sweepDeg
                    }
                }
            }

            layer.enabled: true
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: 0.96
                blurMax: 42
                autoPaddingEnabled: true
            }
        }

        // Crisp main progress arc + optical filament highlight
        Shape {
            anchors.fill: parent
            visible: root.sweepDeg > 0.15
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Primary luminous stroke
            ShapePath {
                fillColor: "transparent"
                strokeColor: root.accentColor
                strokeWidth: root.trackWidth
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: root.cx
                    centerY: root.cy
                    radiusX: root.ringRadius
                    radiusY: root.ringRadius
                    startAngle: -90
                    sweepAngle: root.sweepDeg
                }
            }

            // Inner specular optical filament
            ShapePath {
                fillColor: "transparent"
                strokeColor: root.isDark ? Qt.lighter(root.accentColor, 1.42) : Qt.rgba(1, 1, 1, 0.32)
                strokeWidth: Math.max(1.8, root.trackWidth * 0.24)
                capStyle: ShapePath.RoundCap
                strokeStyle: ShapePath.SolidLine

                PathAngleArc {
                    centerX: root.cx
                    centerY: root.cy
                    radiusX: root.ringRadius
                    radiusY: root.ringRadius
                    startAngle: -90
                    sweepAngle: root.sweepDeg
                }
            }
        }

        // Overtime orbiting luminous shimmer segment
        Shape {
            anchors.fill: parent
            visible: root.isOvertime
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: "transparent"
                strokeColor: "#FFF6EB"
                strokeWidth: Math.max(2.6, root.trackWidth * 0.36)
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: root.cx
                    centerY: root.cy
                    radiusX: root.ringRadius
                    radiusY: root.ringRadius
                    startAngle: root.overtimeAngleDeg - 48
                    sweepAngle: 48
                }
            }
        }

        // 5. GPU ParticleSystem: trailing warm embers anchored at the comet head
        ParticleSystem {
            id: emberSystem
            anchors.fill: parent
            running: root.visible && !root.reducedMotion

            Emitter {
                id: emberEmitter
                system: emberSystem
                x: root.headX - 3
                y: root.headY - 3
                width: 6
                height: 6
                emitRate: (root.isRunning || root.isOvertime) && !root.reducedMotion
                          ? (root.isOvertime ? 24 : 15)
                          : 0
                lifeSpan: 820
                lifeSpanVariation: 320
                size: 5
                sizeVariation: 2
                velocity: AngleDirection {
                    // Tangential backward drift behind clockwise progress sweep
                    angle: root.activeHeadDeg - 90
                    angleVariation: 36
                    magnitude: 28
                    magnitudeVariation: 18
                }
            }

            Friction {
                system: emberSystem
                factor: 0.45
                threshold: 4
            }

            ItemParticle {
                system: emberSystem
                fade: true
                delegate: Rectangle {
                    width: 4.2
                    height: 4.2
                    radius: 2.1
                    color: Math.random() > 0.38 ? root.accentColor : "#FFF4E6"
                    antialiasing: true
                }
            }
        }

        // 6. Bright Orbiting Comet Bead at Progress Head
        Item {
            id: cometHead
            visible: root.stageSize > 0
            x: root.headX - width * 0.5
            y: root.headY - height * 0.5
            width: root.trackWidth * 2.7
            height: width
            scale: (root.isRunning || root.isOvertime)
                   ? (0.94 + root.breathValue * 0.16)
                   : 0.88

            // Outer optical corona
            Rectangle {
                id: cometHalo
                anchors.centerIn: parent
                width: parent.width * 0.92
                height: width
                radius: width * 0.5
                color: root.accentColor
                opacity: root.isDark ? 0.68 : 0.18
                antialiasing: true

                layer.enabled: true
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: 0.96
                    blurMax: 26
                    autoPaddingEnabled: true
                }
            }

            // Crisp accent collar
            Rectangle {
                anchors.centerIn: parent
                width: Math.round(root.trackWidth * 1.24)
                height: width
                radius: width * 0.5
                color: root.accentColor
                antialiasing: true
            }

            // White-hot luminous core
            Rectangle {
                anchors.centerIn: parent
                width: Math.round(root.trackWidth * 0.60)
                height: width
                radius: width * 0.5
                color: "#FFFDF9"
                antialiasing: true
            }
        }
    }
}
