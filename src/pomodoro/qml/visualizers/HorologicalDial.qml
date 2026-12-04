import QtQuick
import QtQuick.Effects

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
    readonly property real bezelRadius: stageSize * 0.464
    readonly property real chapterOuter: stageSize * 0.422
    readonly property real chapterInner: stageSize * 0.378
    readonly property real cavityRadius: stageSize * 0.288

    property real displayProgress: Math.max(0.0, Math.min(1.0, progress))
    Behavior on displayProgress {
        enabled: !root.reducedMotion
        NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
    }

    // Mechanical escapement micro-tick bounce & chronograph pusher impulse state
    property int lastWholeSecond: Math.floor(remainingSeconds)
    property real bounceAmp: 0.0
    property real bounceElapsed: 0.0
    property real bounceOffsetRad: 0.0
    property real pusherFlash: 0.0
    property real overtimeVernierAngle: -Math.PI * 0.5

    // Watch whole-second crossings to trigger authentic mechanical escapement micro-tick recoil
    onRemainingSecondsChanged: {
        var whole = Math.floor(remainingSeconds)
        if (whole !== lastWholeSecond) {
            lastWholeSecond = whole
            if (isRunning && !reducedMotion && visible) {
                bounceAmp = 0.0135
                bounceElapsed = 0.0
            }
            sweepCanvas.repaint()
        }
    }

    function triggerImpulse(kind) {
        if (reducedMotion) {
            sweepCanvas.repaint()
            return
        }
        if (kind === "start") {
            bounceAmp = 0.042
            bounceElapsed = 0.0
            pusherFlash = 0.95
        } else if (kind === "pause") {
            bounceAmp = -0.028
            bounceElapsed = 0.0
            pusherFlash = 0.55
        } else if (kind === "reset") {
            bounceAmp = -0.055
            bounceElapsed = 0.0
            pusherFlash = 0.72
        } else if (kind === "extend" || kind === "complete") {
            bounceAmp = 0.036
            bounceElapsed = 0.0
            pusherFlash = 1.0
        } else {
            bounceAmp = 0.022
            bounceElapsed = 0.0
            pusherFlash = 0.5
        }
        pusherKickAnim.stop()
        pusherKickAnim.start()
        sweepCanvas.repaint()
    }

    SequentialAnimation {
        id: pusherKickAnim
        NumberAnimation {
            target: dialStage
            property: "scale"
            to: 1.016
            duration: 95
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: dialStage
            property: "scale"
            to: 1.0
            duration: 340
            easing.type: Easing.OutBack
            easing.overshoot: 1.15
        }
    }

    // High-precision escapement physics clock (auto-sleeps when mechanical oscillations settle)
    FrameAnimation {
        id: escapementClock
        running: root.visible && !root.reducedMotion && (Math.abs(root.bounceAmp) > 0.0004 || root.pusherFlash > 0.004 || root.isOvertime)
        onTriggered: {
            var dt = Math.min(0.05, frameTime)
            if (Math.abs(root.bounceAmp) > 0.0004) {
                root.bounceElapsed += dt
                var decay = Math.exp(-21.0 * root.bounceElapsed)
                root.bounceOffsetRad = root.bounceAmp * decay * Math.cos(46.0 * root.bounceElapsed)
                if (decay < 0.015) {
                    root.bounceAmp = 0.0
                    root.bounceOffsetRad = 0.0
                }
            }
            if (root.pusherFlash > 0.004) {
                root.pusherFlash *= Math.exp(-5.8 * dt)
                if (root.pusherFlash < 0.005) root.pusherFlash = 0.0
            }
            if (root.isOvertime) {
                root.overtimeVernierAngle += dt * (Math.PI * 2.0 / 60.0) * 6.0
            }
            sweepCanvas.requestPaint()
        }
    }

    onDisplayProgressChanged: sweepCanvas.repaint()
    onAccentColorChanged: {
        dialFaceCanvas.repaint()
        sweepCanvas.repaint()
    }
    onSurfaceColorChanged: dialFaceCanvas.repaint()
    onTrackColorChanged: dialFaceCanvas.repaint()
    onTextColorChanged: dialFaceCanvas.repaint()
    onMutedColorChanged: dialFaceCanvas.repaint()
    onIsDarkChanged: {
        dialFaceCanvas.repaint()
        sweepCanvas.repaint()
    }
    onIsOvertimeChanged: sweepCanvas.repaint()

    // Subtle precision ambient glow (dark) or soft architectural drop shadow (light) beneath bezel
    Rectangle {
        id: bezelAura
        x: root.cx - width * 0.5
        y: root.cy - height * 0.5 + (root.isDark ? 0 : 5)
        width: root.bezelRadius * (root.isDark ? 1.94 : 1.98)
        height: width
        radius: width * 0.5
        color: root.isDark ? root.accentColor : "#1A1815"
        opacity: root.isDark ? (0.14 + root.displayProgress * 0.10 + root.pusherFlash * 0.18)
                             : (0.09 + root.pusherFlash * 0.05)
        antialiasing: true

        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 0.95
            blurMax: 44
            autoPaddingEnabled: true
        }
    }

    Item {
        id: dialStage
        anchors.fill: parent
        transformOrigin: Item.Center

        // 1. Static Machined Bezel, Instrument Dial Face & 60-Minute Chapter Ring
        Canvas {
            id: dialFaceCanvas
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
                var rBezel = root.bezelRadius
                var rChapOut = root.chapterOuter
                var rChapIn = root.chapterInner
                var rCav = root.cavityRadius
                if (rBezel <= 20) {
                    ctx.restore()
                    return
                }

                var surf = root.surfaceColor
                var sr = Math.round(surf.r * 255)
                var sg = Math.round(surf.g * 255)
                var sb = Math.round(surf.b * 255)

                var mut = root.mutedColor
                var mr = Math.round(mut.r * 255)
                var mg = Math.round(mut.g * 255)
                var mb = Math.round(mut.b * 255)

                var txt = root.textColor
                var tr = Math.round(txt.r * 255)
                var tg = Math.round(txt.g * 255)
                var tb = Math.round(txt.b * 255)

                // A. Machined Metallic Outer Bezel Ring
                var bezelGrad = ctx.createLinearGradient(cx - rBezel, cy - rBezel, cx + rBezel, cy + rBezel)
                if (root.isDark) {
                    bezelGrad.addColorStop(0.0, "rgba(255, 255, 255, 0.22)")
                    bezelGrad.addColorStop(0.35, "rgba(255, 255, 255, 0.06)")
                    bezelGrad.addColorStop(0.68, "rgba(0, 0, 0, 0.45)")
                    bezelGrad.addColorStop(1.0, "rgba(255, 255, 255, 0.14)")
                } else {
                    bezelGrad.addColorStop(0.0, "rgba(255, 255, 255, 0.98)")
                    bezelGrad.addColorStop(0.40, "rgba(222, 218, 210, 0.85)")
                    bezelGrad.addColorStop(0.76, "rgba(182, 177, 167, 0.62)")
                    bezelGrad.addColorStop(1.0, "rgba(248, 246, 242, 0.94)")
                }

                ctx.beginPath()
                ctx.arc(cx, cy, rBezel, 0, Math.PI * 2)
                ctx.fillStyle = bezelGrad
                ctx.fill()

                // Recessed chamfer outer ring edge
                ctx.strokeStyle = root.isDark ? "rgba(255,255,255,0.14)" : "rgba(24,23,21,0.16)"
                ctx.lineWidth = 1.1
                ctx.stroke()

                // B. Matte Horological Instrument Dial Face
                var dialR = rBezel - Math.max(5.5, root.stageSize * 0.018)
                var dialGrad = ctx.createRadialGradient(cx, cy - dialR * 0.22, dialR * 0.08,
                                                        cx, cy, dialR)
                if (root.isDark) {
                    dialGrad.addColorStop(0.0, "rgba(" + Math.min(255, sr + 10) + "," + Math.min(255, sg + 10) + "," + Math.min(255, sb + 10) + ",0.98)")
                    dialGrad.addColorStop(0.82, "rgba(" + sr + "," + sg + "," + sb + ",0.98)")
                    dialGrad.addColorStop(1.0, "rgba(" + Math.max(0, sr - 12) + "," + Math.max(0, sg - 12) + "," + Math.max(0, sb - 12) + ",1.0)")
                } else {
                    dialGrad.addColorStop(0.0, "rgba(255, 255, 255, 0.98)")
                    dialGrad.addColorStop(0.84, "rgba(" + sr + "," + sg + "," + sb + ",0.98)")
                    dialGrad.addColorStop(1.0, "rgba(" + Math.max(0, sr - 14) + "," + Math.max(0, sg - 14) + "," + Math.max(0, sb - 14) + ",1.0)")
                }

                ctx.beginPath()
                ctx.arc(cx, cy, dialR, 0, Math.PI * 2)
                ctx.fillStyle = dialGrad
                ctx.fill()

                // Inner bezel shadow groove
                ctx.strokeStyle = root.isDark ? "rgba(0,0,0,0.58)" : "rgba(0,0,0,0.12)"
                ctx.lineWidth = 1.6
                ctx.stroke()

                // Subtle recessed instrument track annulus
                ctx.beginPath()
                ctx.arc(cx, cy, (rChapOut + rCav) * 0.5, 0, Math.PI * 2)
                ctx.strokeStyle = root.isDark ? "rgba(255,255,255,0.03)" : "rgba(0,0,0,0.025)"
                ctx.lineWidth = (rChapOut - rCav)
                ctx.stroke()

                // Outer & inner precision railroad chapter hairlines
                ctx.beginPath()
                ctx.arc(cx, cy, rChapOut, 0, Math.PI * 2)
                ctx.strokeStyle = root.isDark ? "rgba(255,255,255,0.12)" : "rgba(0,0,0,0.12)"
                ctx.lineWidth = 0.9
                ctx.stroke()

                ctx.beginPath()
                ctx.arc(cx, cy, rCav, 0, Math.PI * 2)
                ctx.strokeStyle = root.isDark ? "rgba(255,255,255,0.10)" : "rgba(0,0,0,0.10)"
                ctx.lineWidth = 1.0
                ctx.stroke()

                // C. 60-Minute Precision Chapter Ring with Weighted 5-Minute & Cardinal Batons
                for (var i = 0; i < 60; i++) {
                    var angle = -Math.PI * 0.5 + (i / 60.0) * Math.PI * 2.0
                    var isZero = (i === 0)
                    var isCardinal = (i % 15 === 0)
                    var isFive = (i % 5 === 0)

                    var rEnd = rChapOut - 1.5
                    var rStart = isCardinal ? (rChapIn - 3.5)
                                            : (isFive ? (rChapIn - 0.5) : (rChapOut - (rChapOut - rChapIn) * 0.52))

                    ctx.beginPath()
                    ctx.moveTo(cx + Math.cos(angle) * rStart, cy + Math.sin(angle) * rStart)
                    ctx.lineTo(cx + Math.cos(angle) * rEnd, cy + Math.sin(angle) * rEnd)

                    if (isZero) {
                        // Dieter Rams signature accent datum index at 12 o'clock
                        ctx.strokeStyle = root.accentColor
                        ctx.lineWidth = 2.8
                    } else if (isCardinal) {
                        ctx.strokeStyle = "rgba(" + tr + "," + tg + "," + tb + ",0.84)"
                        ctx.lineWidth = 2.2
                    } else if (isFive) {
                        ctx.strokeStyle = "rgba(" + tr + "," + tg + "," + tb + "," + (root.isDark ? "0.58" : "0.66") + ")"
                        ctx.lineWidth = 1.65
                    } else {
                        ctx.strokeStyle = "rgba(" + mr + "," + mg + "," + mb + "," + (root.isDark ? "0.38" : "0.48") + ")"
                        ctx.lineWidth = 0.95
                    }
                    ctx.lineCap = "butt"
                    ctx.stroke()
                }

                // D. Crisp Horological Cardinal Micro-Numerals (60, 15, 30, 45) tucked cleanly inside chapter ring
                ctx.font = "600 " + Math.max(8, Math.round(root.stageSize * 0.027)) + "px sans-serif"
                ctx.textAlign = "center"
                ctx.textBaseline = "middle"
                ctx.fillStyle = "rgba(" + mr + "," + mg + "," + mb + ",0.76)"

                var labelR = rCav + (rChapIn - rCav) * 0.42
                var cardinals = [
                    { text: "60", angle: -Math.PI * 0.5 },
                    { text: "15", angle: 0.0 },
                    { text: "30", angle: Math.PI * 0.5 },
                    { text: "45", angle: Math.PI }
                ]
                for (var c = 0; c < cardinals.length; c++) {
                    var ca = cardinals[c].angle
                    ctx.fillText(cardinals[c].text,
                                 cx + Math.cos(ca) * labelR,
                                 cy + Math.sin(ca) * labelR + 0.5)
                }

                ctx.restore()
            }
        }

        // 2. Dynamic Layer: Luminous Elapsed Sector Wedge + Sweeping Needle with Counterweight + Mechanical Micro-Tick Vernier
        Canvas {
            id: sweepCanvas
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
                var rChapOut = root.chapterOuter
                var rCav = root.cavityRadius
                if (rChapOut <= 20) {
                    ctx.restore()
                    return
                }

                var acc = root.accentColor
                var ar = Math.round(acc.r * 255)
                var ag = Math.round(acc.g * 255)
                var ab = Math.round(acc.b * 255)

                var accHi = Qt.lighter(acc, 1.32)
                var ahr = Math.round(accHi.r * 255)
                var ahg = Math.round(accHi.g * 255)
                var ahb = Math.round(accHi.b * 255)

                var startRad = -Math.PI * 0.5
                var clampedP = Math.max(0.0, Math.min(1.0, root.displayProgress))
                var sweepRad = root.isOvertime ? (Math.PI * 2.0) : (clampedP * Math.PI * 2.0)
                var needleRad = startRad + sweepRad + root.bounceOffsetRad

                // A. Luminous Translucent Elapsed Sector Annulus Wedge (leaves central readout cavity 100% crisp!)
                if (sweepRad > 0.004) {
                    ctx.beginPath()
                    ctx.arc(cx, cy, rChapOut - 1.0, startRad, startRad + sweepRad, false)
                    ctx.arc(cx, cy, rCav + 1.0, startRad + sweepRad, startRad, true)
                    ctx.closePath()

                    var wedgeGrad = ctx.createRadialGradient(cx, cy, rCav, cx, cy, rChapOut)
                    if (root.isDark) {
                        wedgeGrad.addColorStop(0.0, "rgba(" + ar + "," + ag + "," + ab + ",0.08)")
                        wedgeGrad.addColorStop(0.75, "rgba(" + ar + "," + ag + "," + ab + ",0.22)")
                        wedgeGrad.addColorStop(1.0, "rgba(" + ahr + "," + ahg + "," + ahb + ",0.34)")
                    } else {
                        wedgeGrad.addColorStop(0.0, "rgba(" + ar + "," + ag + "," + ab + ",0.06)")
                        wedgeGrad.addColorStop(0.75, "rgba(" + ar + "," + ag + "," + ab + ",0.16)")
                        wedgeGrad.addColorStop(1.0, "rgba(" + ar + "," + ag + "," + ab + ",0.26)")
                    }
                    ctx.fillStyle = wedgeGrad
                    ctx.fill()

                    // Crisp luminous outer chapter arc along elapsed sector
                    ctx.beginPath()
                    ctx.arc(cx, cy, rChapOut - 0.5, startRad, startRad + sweepRad, false)
                    ctx.strokeStyle = "rgba(" + ar + "," + ag + "," + ab + ",0.92)"
                    ctx.lineWidth = 2.6
                    ctx.lineCap = "round"
                    ctx.stroke()
                }

                // Pusher impulse luminous bezel flash ring
                if (root.pusherFlash > 0.01) {
                    ctx.beginPath()
                    ctx.arc(cx, cy, rChapOut + 2.0, 0, Math.PI * 2)
                    ctx.strokeStyle = "rgba(" + ahr + "," + ahg + "," + ahb + "," + (root.pusherFlash * 0.58).toFixed(3) + ")"
                    ctx.lineWidth = 2.2
                    ctx.stroke()
                }

                // B. 60-Second Mechanical Escapement Perimeter Vernier Pip (steps crisply each second)
                var secIndex = ((60 - (Math.floor(root.remainingSeconds) % 60)) % 60)
                var vernierAngle = root.isOvertime
                                   ? root.overtimeVernierAngle
                                   : (-Math.PI * 0.5 + (secIndex / 60.0) * Math.PI * 2.0 + root.bounceOffsetRad * 1.4)
                var vernierR = rChapOut + 6.8
                ctx.beginPath()
                ctx.arc(cx + Math.cos(vernierAngle) * vernierR,
                        cy + Math.sin(vernierAngle) * vernierR,
                        root.isRunning || root.isOvertime ? 2.6 : 1.9,
                        0, Math.PI * 2)
                ctx.fillStyle = root.accentColor
                ctx.fill()

                // C. Braun / Dieter Rams Precision Sweeping Chronograph Needle with Counterweight
                ctx.save()
                ctx.translate(cx, cy)
                ctx.rotate(needleRad)

                // Subtle mechanical axis sightline behind center cavity (dark mode only; keeps light enamel spotless)
                if (root.isDark) {
                    ctx.beginPath()
                    ctx.moveTo(-rCav * 0.28, 0)
                    ctx.lineTo(rCav - 4, 0)
                    ctx.strokeStyle = "rgba(" + ar + "," + ag + "," + ab + ",0.10)"
                    ctx.lineWidth = 1.0
                    ctx.stroke()
                }

                // Subtle drop shadow under active needle blade
                ctx.save()
                ctx.translate(1.5, 2.0)
                ctx.beginPath()
                ctx.moveTo(rCav - 14, -2.0)
                ctx.lineTo(rChapOut + 4, -0.7)
                ctx.lineTo(rChapOut + 4, 0.7)
                ctx.lineTo(rCav - 14, 2.0)
                ctx.closePath()
                ctx.fillStyle = root.isDark ? "rgba(0, 0, 0, 0.28)" : "rgba(24, 23, 21, 0.16)"
                ctx.fill()
                ctx.restore()

                // Main tapered lance/baton pointer spanning the instrument track
                ctx.beginPath()
                ctx.moveTo(rCav - 4, -2.4)
                ctx.lineTo(rChapOut + 4.5, -0.8)
                ctx.lineTo(rChapOut + 6.0, 0.0)
                ctx.lineTo(rChapOut + 4.5, 0.8)
                ctx.lineTo(rCav - 4, 2.4)
                ctx.closePath()
                ctx.fillStyle = root.accentColor
                ctx.fill()

                // Crisp specular spine along needle blade
                ctx.beginPath()
                ctx.moveTo(rCav, 0)
                ctx.lineTo(rChapOut + 2.5, 0)
                ctx.strokeStyle = "rgba(255, 252, 248, 0.55)"
                ctx.lineWidth = 0.85
                ctx.stroke()

                // Machined open-ring counterweight tail tucked cleanly at inner cavity rim
                var cwCenter = rCav - 9.5
                ctx.beginPath()
                ctx.arc(cwCenter, 0, 5.2, 0, Math.PI * 2)
                ctx.fillStyle = root.surfaceColor
                ctx.fill()
                ctx.strokeStyle = root.accentColor
                ctx.lineWidth = 2.0
                ctx.stroke()

                // Tiny inner metallic pivot pin inside counterweight ring
                ctx.beginPath()
                ctx.arc(cwCenter, 0, 1.6, 0, Math.PI * 2)
                ctx.fillStyle = root.isDark ? "#FAF3EE" : "#222020"
                ctx.fill()

                ctx.restore() // needle transform
                ctx.restore() // master canvas
            }
        }
    }
}
