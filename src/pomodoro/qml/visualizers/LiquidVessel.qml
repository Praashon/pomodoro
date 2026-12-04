import QtQuick
import QtQuick.Effects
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

    readonly property real stageSize: Math.min(width, height)
    readonly property real cx: width * 0.5
    readonly property real cy: height * 0.5
    readonly property real sphereRadius: stageSize * 0.392
    readonly property real outerRingRadius: stageSize * 0.448
    readonly property bool isBreakPhase: phase === "short_break" || phase === "long_break"

    // Drains 92% -> 8% during Focus; refills 8% -> 92% during Breaks
    readonly property real clampedProgress: Math.max(0.0, Math.min(1.0, progress))
    readonly property real targetLevel: {
        if (isBreakPhase) {
            return isOvertime ? 0.92 : (0.08 + clampedProgress * 0.84)
        }
        return isOvertime ? 0.09 : (0.92 - clampedProgress * 0.84)
    }

    property real displayLevel: targetLevel
    Behavior on displayLevel {
        enabled: !root.reducedMotion
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }

    property real displayProgress: clampedProgress
    Behavior on displayProgress {
        enabled: !root.reducedMotion
        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
    }

    // 60fps fluid wave & damped spring slosh state
    property real waveTime: 0.0
    property real sloshEnergy: 0.0
    property real sloshPhase: 0.0
    property real sloshDirection: 1.0
    property var bubbles: []

    Component.onCompleted: {
        var list = []
        for (var i = 0; i < 20; i++) {
            list.push({
                xNorm: ((i * 37 + 13) % 100) / 100.0 * 1.66 - 0.83,
                yNorm: ((i * 53 + 7) % 100) / 100.0,
                r: 1.6 + ((i * 19) % 10) * 0.24,
                speed: 0.065 + ((i * 29) % 10) * 0.014,
                wobblePhase: i * 1.37,
                wobbleAmp: 0.015 + ((i * 11) % 6) * 0.005
            })
        }
        bubbles = list
        liquidCanvas.repaint()
    }

    function triggerImpulse(kind) {
        if (reducedMotion) {
            liquidCanvas.repaint()
            return
        }
        if (kind === "start") {
            sloshEnergy = Math.min(1.35, sloshEnergy + 0.92)
            sloshDirection = 1.0
        } else if (kind === "extend") {
            sloshEnergy = Math.min(1.35, sloshEnergy + 1.05)
            sloshDirection = -1.0
        } else if (kind === "reset") {
            sloshEnergy = Math.min(1.35, sloshEnergy + 0.85)
            sloshDirection = -1.0
        } else if (kind === "complete") {
            sloshEnergy = 1.35
            sloshDirection = 1.0
        } else {
            // pause / skip
            sloshEnergy = Math.min(1.0, sloshEnergy + 0.45)
        }
        vesselKickAnim.stop()
        vesselKickAnim.start()
        liquidCanvas.repaint()
    }

    SequentialAnimation {
        id: vesselKickAnim
        NumberAnimation {
            target: vesselStage
            property: "scale"
            to: 1.022
            duration: 120
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: vesselStage
            property: "scale"
            to: 1.0
            duration: 460
            easing.type: Easing.OutBack
            easing.overshoot: 1.35
        }
    }

    // 60fps fluid simulation loop (parks automatically when idle & settled)
    FrameAnimation {
        id: fluidClock
        running: root.visible && !root.reducedMotion && (root.isRunning || root.isOvertime || root.sloshEnergy > 0.005)
        onTriggered: {
            var dt = Math.min(0.05, frameTime)
            var speedMult = root.isRunning ? 1.0 : (root.isOvertime ? 0.85 : 0.45)
            root.waveTime += dt * (2.15 * speedMult + root.sloshEnergy * 2.4)
            if (root.sloshEnergy > 0.001) {
                root.sloshPhase += dt * 7.8
                root.sloshEnergy *= Math.exp(-2.05 * dt)
                if (root.sloshEnergy < 0.004) root.sloshEnergy = 0.0
            }

            // Advance rising micro-bubbles inside the liquid column
            if ((root.isRunning || root.sloshEnergy > 0.08) && root.bubbles.length > 0) {
                var boost = 1.0 + root.sloshEnergy * 1.8
                for (var i = 0; i < root.bubbles.length; i++) {
                    var b = root.bubbles[i]
                    b.yNorm += b.speed * dt * boost
                    b.wobblePhase += dt * 2.4
                    if (b.yNorm >= 1.0) {
                        b.yNorm = 0.0
                        b.xNorm = ((Math.sin(root.waveTime * 3.1 + i * 2.7) * 0.82))
                    }
                }
            }
            liquidCanvas.requestPaint()
        }
    }

    // Repaint when static properties change (even if paused or reducedMotion)
    onDisplayLevelChanged: liquidCanvas.repaint()
    onAccentColorChanged: liquidCanvas.repaint()
    onSurfaceColorChanged: liquidCanvas.repaint()
    onTrackColorChanged: liquidCanvas.repaint()
    onIsDarkChanged: liquidCanvas.repaint()
    onPhaseChanged: liquidCanvas.repaint()
    onIsRunningChanged: liquidCanvas.repaint()

    // Soft ambient glow behind the glass sphere
    Rectangle {
        id: sphereAura
        x: root.cx - width * 0.5
        y: root.cy - height * 0.5
        width: root.sphereRadius * 1.92
        height: width
        radius: width * 0.5
        color: root.accentColor
        opacity: root.isDark ? (0.18 + root.displayLevel * 0.16) : (0.10 + root.displayLevel * 0.10)
        antialiasing: true

        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 1.0
            blurMax: 52
            autoPaddingEnabled: true
        }
    }

    Item {
        id: vesselStage
        anchors.fill: parent
        transformOrigin: Item.Center

        // Subtle precision hairline perimeter progress ring hugging the glass sphere
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: "transparent"
                strokeColor: root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)
                strokeWidth: 2.0

                PathAngleArc {
                    centerX: root.cx
                    centerY: root.cy
                    radiusX: root.outerRingRadius
                    radiusY: root.outerRingRadius
                    startAngle: 0
                    sweepAngle: 360
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.78)
                strokeWidth: 2.6
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: root.cx
                    centerY: root.cy
                    radiusX: root.outerRingRadius
                    radiusY: root.outerRingRadius
                    startAngle: -90
                    sweepAngle: root.isOvertime ? 359.8 : (root.displayProgress * 360.0)
                }
            }
        }

        // Precision Frosted Glass Sphere + Dual Multi-Sine Clipped Liquid
        Canvas {
            id: liquidCanvas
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
                var R = root.sphereRadius
                if (R <= 10) {
                    ctx.restore()
                    return
                }

                var acc = root.accentColor
                var ar = Math.round(acc.r * 255)
                var ag = Math.round(acc.g * 255)
                var ab = Math.round(acc.b * 255)

                var accLight = Qt.lighter(acc, 1.24)
                var alr = Math.round(accLight.r * 255)
                var alg = Math.round(accLight.g * 255)
                var alb = Math.round(accLight.b * 255)

                var accDeep = Qt.darker(acc, 1.48)
                var adr = Math.round(accDeep.r * 255)
                var adg = Math.round(accDeep.g * 255)
                var adb = Math.round(accDeep.b * 255)

                var surf = root.surfaceColor
                var sr = Math.round(surf.r * 255)
                var sg = Math.round(surf.g * 255)
                var sb = Math.round(surf.b * 255)

                // 1. Glass chamber interior backing
                ctx.save()
                ctx.beginPath()
                ctx.arc(cx, cy, R, 0, Math.PI * 2)
                ctx.clip()

                var bgGrad = ctx.createRadialGradient(cx - R * 0.25, cy - R * 0.28, R * 0.1,
                                                      cx, cy, R * 1.05)
                if (root.isDark) {
                    bgGrad.addColorStop(0.0, "rgba(" + Math.min(255, sr + 16) + "," + Math.min(255, sg + 16) + "," + Math.min(255, sb + 16) + ",0.92)")
                    bgGrad.addColorStop(0.75, "rgba(" + sr + "," + sg + "," + sb + ",0.96)")
                    bgGrad.addColorStop(1.0, "rgba(0,0,0,0.65)")
                } else {
                    bgGrad.addColorStop(0.0, "rgba(255,255,255,0.92)")
                    bgGrad.addColorStop(0.75, "rgba(" + sr + "," + sg + "," + sb + ",0.90)")
                    bgGrad.addColorStop(1.0, "rgba(0,0,0,0.08)")
                }
                ctx.fillStyle = bgGrad
                ctx.fillRect(cx - R, cy - R, R * 2, R * 2)

                // Subtle graduated volumetric measurement marks inside the glass wall (left & right)
                ctx.strokeStyle = root.isDark ? "rgba(255,255,255,0.11)" : "rgba(0,0,0,0.10)"
                ctx.lineWidth = 1.0
                for (var m = 1; m <= 7; m++) {
                    var frac = m / 8.0
                    var my = (cy + R) - frac * (R * 2)
                    var dy = my - cy
                    var chord = Math.sqrt(Math.max(0, R * R - dy * dy))
                    var tickW = (m % 2 === 0) ? 10 : 5.5
                    if (chord > 22) {
                        ctx.beginPath()
                        ctx.moveTo(cx - chord + 6, my)
                        ctx.lineTo(cx - chord + 6 + tickW, my)
                        ctx.moveTo(cx + chord - 6, my)
                        ctx.lineTo(cx + chord - 6 - tickW, my)
                        ctx.stroke()
                    }
                }

                // 2. Dual Layered Multi-Sine Liquid Waves
                var level = Math.max(0.04, Math.min(0.96, root.displayLevel))
                var baseLineY = (cy + R) - level * (R * 2.0)
                var sloshTilt = Math.sin(root.sloshPhase) * root.sloshEnergy * R * 0.14 * root.sloshDirection
                var activeMotion = root.reducedMotion ? 0.0 : (root.isRunning ? 1.0 : (root.isOvertime ? 0.75 : 0.30))
                var baseAmp = R * (0.022 * activeMotion + 0.048 * root.sloshEnergy)
                var t = root.waveTime
                var steps = 56

                // Back translucent counter-wave
                ctx.beginPath()
                for (var i = 0; i <= steps; i++) {
                    var u = i / steps
                    var x = (cx - R - 4) + u * (R * 2 + 8)
                    var nx = (x - cx) / R
                    var yBack = baseLineY - 2.5
                                - nx * sloshTilt * 0.65
                                + Math.sin(nx * 3.8 - t * 1.15 + 1.1) * baseAmp * 0.85
                                + Math.sin(nx * 6.5 + t * 0.85) * baseAmp * 0.35
                    if (i === 0) ctx.moveTo(x, yBack)
                    else ctx.lineTo(x, yBack)
                }
                ctx.lineTo(cx + R + 4, cy + R + 4)
                ctx.lineTo(cx - R - 4, cy + R + 4)
                ctx.closePath()
                ctx.fillStyle = "rgba(" + ar + "," + ag + "," + ab + "," + (root.isDark ? "0.34" : "0.26") + ")"
                ctx.fill()

                // Primary front wave + specular meniscus crest
                var crestPoints = []
                ctx.beginPath()
                for (var j = 0; j <= steps; j++) {
                    var u2 = j / steps
                    var x2 = (cx - R - 4) + u2 * (R * 2 + 8)
                    var nx2 = (x2 - cx) / R
                    var yFront = baseLineY
                                 + nx2 * sloshTilt
                                 + Math.sin(nx2 * 3.2 + t * 1.45) * baseAmp
                                 + Math.sin(nx2 * 5.8 - t * 1.05 + 0.7) * baseAmp * 0.42
                    crestPoints.push({ x: x2, y: yFront })
                    if (j === 0) ctx.moveTo(x2, yFront)
                    else ctx.lineTo(x2, yFront)
                }
                ctx.lineTo(cx + R + 4, cy + R + 4)
                ctx.lineTo(cx - R - 4, cy + R + 4)
                ctx.closePath()

                var liqGrad = ctx.createLinearGradient(cx, Math.max(cy - R, baseLineY - baseAmp * 2), cx, cy + R)
                if (root.isDark) {
                    liqGrad.addColorStop(0.0, "rgba(" + alr + "," + alg + "," + alb + ",0.84)")
                    liqGrad.addColorStop(0.28, "rgba(" + ar + "," + ag + "," + ab + ",0.76)")
                    liqGrad.addColorStop(1.0, "rgba(" + adr + "," + adg + "," + adb + ",0.88)")
                } else {
                    liqGrad.addColorStop(0.0, "rgba(" + alr + "," + alg + "," + alb + ",0.72)")
                    liqGrad.addColorStop(0.32, "rgba(" + ar + "," + ag + "," + ab + ",0.64)")
                    liqGrad.addColorStop(1.0, "rgba(" + adr + "," + adg + "," + adb + ",0.76)")
                }
                ctx.fillStyle = liqGrad
                ctx.fill()

                // Crisp luminous meniscus rim line along the primary wave crest
                ctx.beginPath()
                for (var k = 0; k < crestPoints.length; k++) {
                    if (k === 0) ctx.moveTo(crestPoints[k].x, crestPoints[k].y)
                    else ctx.lineTo(crestPoints[k].x, crestPoints[k].y)
                }
                ctx.strokeStyle = "rgba(255, 252, 246, " + (root.isDark ? "0.52" : "0.68") + ")"
                ctx.lineWidth = 1.65
                ctx.stroke()

                // 3. Rising Micro-Bubbles inside liquid column
                if (!root.reducedMotion && (root.isRunning || root.sloshEnergy > 0.08) && root.bubbles.length > 0) {
                    var liqHeight = (cy + R) - baseLineY
                    if (liqHeight > 18) {
                        for (var bi = 0; bi < root.bubbles.length; bi++) {
                            var b = root.bubbles[bi]
                            var by = (cy + R - 8) - b.yNorm * (liqHeight - 12)
                            var bx = cx + (b.xNorm + Math.sin(b.wobblePhase) * b.wobbleAmp) * R
                            var distSq = (bx - cx) * (bx - cx) + (by - cy) * (by - cy)
                            if (distSq < (R - 10) * (R - 10) && by > baseLineY + 6) {
                                // Fade softly near spawn and near surface
                                var edgeFade = Math.min(1.0, b.yNorm * 4.5, (1.0 - b.yNorm) * 4.0)
                                ctx.beginPath()
                                ctx.arc(bx, by, b.r, 0, Math.PI * 2)
                                ctx.fillStyle = "rgba(255, 250, 244, " + (0.34 * edgeFade).toFixed(3) + ")"
                                ctx.fill()
                            }
                        }
                    }
                }

                // 4. Frosted Center Optical Lens Backing (guarantees razor-sharp legibility for central 25:00 text across all fill levels!)
                var lensR = R * 0.74
                var lensGrad = ctx.createRadialGradient(cx, cy, lensR * 0.12, cx, cy, lensR)
                if (root.isDark) {
                    lensGrad.addColorStop(0.0, "rgba(" + sr + "," + sg + "," + sb + ",0.58)")
                    lensGrad.addColorStop(0.58, "rgba(" + sr + "," + sg + "," + sb + ",0.34)")
                    lensGrad.addColorStop(1.0, "rgba(" + sr + "," + sg + "," + sb + ",0.0)")
                } else {
                    lensGrad.addColorStop(0.0, "rgba(" + sr + "," + sg + "," + sb + ",0.68)")
                    lensGrad.addColorStop(0.58, "rgba(" + sr + "," + sg + "," + sb + ",0.40)")
                    lensGrad.addColorStop(1.0, "rgba(" + sr + "," + sg + "," + sb + ",0.0)")
                }
                ctx.beginPath()
                ctx.arc(cx, cy, lensR, 0, Math.PI * 2)
                ctx.fillStyle = lensGrad
                ctx.fill()

                // 5. Frosted Glass Inner Rim Shadow & Bottom Caustic Bounce
                var innerShadow = ctx.createRadialGradient(cx, cy, R * 0.78, cx, cy, R)
                innerShadow.addColorStop(0.0, "rgba(0,0,0,0.0)")
                innerShadow.addColorStop(0.84, root.isDark ? "rgba(0,0,0,0.22)" : "rgba(0,0,0,0.06)")
                innerShadow.addColorStop(1.0, root.isDark ? "rgba(0,0,0,0.52)" : "rgba(0,0,0,0.16)")
                ctx.fillStyle = innerShadow
                ctx.fillRect(cx - R, cy - R, R * 2, R * 2)

                // Top-left curved specular glass crescent reflection
                ctx.beginPath()
                ctx.arc(cx, cy, R - 7.5, -Math.PI * 0.86, -Math.PI * 0.42)
                var specGrad = ctx.createLinearGradient(cx - R * 0.8, cy - R * 0.8, cx, cy - R * 0.9)
                specGrad.addColorStop(0.0, "rgba(255,255,255,0.0)")
                specGrad.addColorStop(0.45, root.isDark ? "rgba(255,255,255,0.28)" : "rgba(255,255,255,0.72)")
                specGrad.addColorStop(1.0, "rgba(255,255,255,0.0)")
                ctx.strokeStyle = specGrad
                ctx.lineWidth = 4.2
                ctx.lineCap = "round"
                ctx.stroke()

                // Subtle bottom-right caustic rim reflection
                ctx.beginPath()
                ctx.arc(cx, cy, R - 7.0, Math.PI * 0.16, Math.PI * 0.44)
                ctx.strokeStyle = "rgba(" + alr + "," + alg + "," + alb + "," + (root.isDark ? "0.28" : "0.22") + ")"
                ctx.lineWidth = 2.4
                ctx.lineCap = "round"
                ctx.stroke()

                ctx.restore() // release circular clip

                // 6. Precision Exterior Glass Rim Bezel
                ctx.beginPath()
                ctx.arc(cx, cy, R, 0, Math.PI * 2)
                ctx.strokeStyle = root.isDark ? "rgba(255,255,255,0.18)" : "rgba(0,0,0,0.14)"
                ctx.lineWidth = 1.5
                ctx.stroke()

                ctx.beginPath()
                ctx.arc(cx, cy, R + 1.5, 0, Math.PI * 2)
                ctx.strokeStyle = root.isDark ? "rgba(0,0,0,0.35)" : "rgba(255,255,255,0.65)"
                ctx.lineWidth = 1.0
                ctx.stroke()

                ctx.restore()
            }
        }
    }
}
