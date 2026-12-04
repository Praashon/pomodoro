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

    readonly property real stageSize: Math.min(width, height)
    readonly property real cx: width * 0.5
    readonly property real cy: height * 0.5
    readonly property real outerRingRadius: stageSize * 0.456
    readonly property real medallionRadius: stageSize * 0.342
    readonly property real innerCavityRadius: stageSize * 0.254
    readonly property bool isBreakPhase: phase === "short_break" || phase === "long_break"

    property real displayProgress: Math.max(0.0, Math.min(1.0, progress))
    Behavior on displayProgress {
        enabled: !root.reducedMotion
        NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
    }

    // Botanical petal unfurl factor (0 = tucked bud, 1 = full radiant bloom)
    property bool completeBloomActive: false
    readonly property real targetBloom: {
        if (isOvertime || completeBloomActive) return 1.0
        if (!isBreakPhase && displayProgress > 0.85) {
            return ((displayProgress - 0.85) / 0.15) * 0.22
        }
        return 0.0
    }

    property real bloomAmount: targetBloom
    Behavior on bloomAmount {
        enabled: !root.reducedMotion
        NumberAnimation {
            duration: 780
            easing.type: Easing.OutBack
            easing.overshoot: 1.35
        }
    }

    // Organic leafy calyx sway & spring impulse physics
    property real swayTime: 0.0
    property real calyxAngle: 0.0
    property real calyxImpulseAmp: 0.0
    property real calyxImpulsePhase: 0.0
    property real breathScale: 1.0

    Timer {
        id: bloomHoldTimer
        interval: 2800
        repeat: false
        onTriggered: root.completeBloomActive = false
    }

    function triggerImpulse(kind) {
        if (kind === "complete") {
            completeBloomActive = true
            bloomHoldTimer.restart()
            if (!reducedMotion) {
                calyxImpulseAmp = 0.22
                calyxImpulsePhase = 0.0
                bloomRippleAnim.stop()
                bloomRipple.progress = 0.0
                bloomRippleAnim.start()
                pollenSystem.running = true
                pollenEmitter.burst(24)
                pollenSleepTimer.restart()
            }
        } else if (kind === "start" || kind === "extend") {
            if (!reducedMotion) {
                calyxImpulseAmp = Math.min(0.24, calyxImpulseAmp + 0.16)
                calyxImpulsePhase = 0.0
                bloomRippleAnim.stop()
                bloomRipple.progress = 0.0
                bloomRippleAnim.start()
            }
        } else if (kind === "reset") {
            completeBloomActive = false
            bloomHoldTimer.stop()
            if (!reducedMotion) {
                calyxImpulseAmp = 0.11
                calyxImpulsePhase = Math.PI
            }
        } else {
            if (!reducedMotion) {
                calyxImpulseAmp = 0.08
                calyxImpulsePhase = 0.0
            }
        }

        if (!reducedMotion) {
            stagePulseAnim.stop()
            stagePulseAnim.peakScale = (kind === "complete") ? 1.045 : 1.022
            stagePulseAnim.start()
        }
        botanicalCanvas.repaint()
    }

    Timer {
        id: pollenSleepTimer
        interval: 2400
        repeat: false
        onTriggered: pollenSystem.running = false
    }

    SequentialAnimation {
        id: stagePulseAnim
        property real peakScale: 1.022
        NumberAnimation {
            target: bloomStage
            property: "scale"
            to: stagePulseAnim.peakScale
            duration: 140
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: bloomStage
            property: "scale"
            to: 1.0
            duration: 460
            easing.type: Easing.OutBack
            easing.overshoot: 1.25
        }
    }

    // 60fps organic sway & breathing loop (auto-parks when idle/settled)
    FrameAnimation {
        id: botanicalClock
        running: root.visible && !root.reducedMotion && (root.isRunning || root.isOvertime || root.calyxImpulseAmp > 0.002)
        onTriggered: {
            var dt = Math.min(0.05, frameTime)
            root.swayTime += dt
            var baseSway = (root.isRunning || root.isOvertime)
                           ? Math.sin(root.swayTime * 2.1) * 0.062
                           : 0.0
            var kick = 0.0
            if (root.calyxImpulseAmp > 0.001) {
                root.calyxImpulsePhase += dt * 11.5
                root.calyxImpulseAmp *= Math.exp(-3.4 * dt)
                kick = Math.sin(root.calyxImpulsePhase) * root.calyxImpulseAmp
                if (root.calyxImpulseAmp < 0.002) root.calyxImpulseAmp = 0.0
            }
            root.calyxAngle = baseSway + kick
            root.breathScale = (root.isRunning || root.isOvertime)
                               ? (1.0 + Math.sin(root.swayTime * 1.45) * 0.009)
                               : 1.0
            botanicalCanvas.requestPaint()
        }
    }

    onDisplayProgressChanged: botanicalCanvas.repaint()
    onBloomAmountChanged: botanicalCanvas.repaint()
    onAccentColorChanged: botanicalCanvas.repaint()
    onSurfaceColorChanged: botanicalCanvas.repaint()
    onTrackColorChanged: botanicalCanvas.repaint()
    onMutedColorChanged: botanicalCanvas.repaint()
    onIsDarkChanged: botanicalCanvas.repaint()
    onPhaseChanged: botanicalCanvas.repaint()
    onIsOvertimeChanged: botanicalCanvas.repaint()

    // Warm ambient botanical halo behind medallion
    Rectangle {
        id: botanicalAura
        x: root.cx - width * 0.5
        y: root.cy - height * 0.5
        width: root.medallionRadius * (1.92 + root.bloomAmount * 0.24)
        height: width
        radius: width * 0.5
        color: root.accentColor
        opacity: root.isDark
                 ? (0.20 + root.displayProgress * 0.16 + root.bloomAmount * 0.14)
                 : (0.10 + root.displayProgress * 0.10 + root.bloomAmount * 0.08)
        antialiasing: true

        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 1.0
            blurMax: 52
            autoPaddingEnabled: true
        }
    }

    // Subtle botanical impulse halo ring
    Rectangle {
        id: bloomRipple
        property real progress: 0.0
        x: root.cx - width * 0.5
        y: root.cy - height * 0.5
        width: root.medallionRadius * 2.0 + progress * (root.stageSize * 0.34)
        height: width
        radius: width * 0.5
        color: "transparent"
        border.color: root.accentColor
        border.width: Math.max(1.0, 2.4 * (1.0 - progress * 0.72))
        opacity: (progress <= 0.001 || progress >= 0.999) ? 0.0 : Math.pow(1.0 - progress, 1.5) * 0.72
        antialiasing: true
    }

    NumberAnimation {
        id: bloomRippleAnim
        target: bloomRipple
        property: "progress"
        from: 0.0
        to: 1.0
        duration: 900
        easing.type: Easing.OutExpo
    }

    Item {
        id: bloomStage
        anchors.fill: parent
        transformOrigin: Item.Center

        // 1. Clean Outer Precision Progress Ring
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Recessed track
            ShapePath {
                fillColor: "transparent"
                strokeColor: root.trackColor
                strokeWidth: Math.max(4.5, root.stageSize * 0.015)

                PathAngleArc {
                    centerX: root.cx
                    centerY: root.cy
                    radiusX: root.outerRingRadius
                    radiusY: root.outerRingRadius
                    startAngle: 0
                    sweepAngle: 360
                }
            }

            // Sweeping accent progress arc
            ShapePath {
                fillColor: "transparent"
                strokeColor: root.accentColor
                strokeWidth: Math.max(4.5, root.stageSize * 0.015)
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: root.cx
                    centerY: root.cy
                    radiusX: root.outerRingRadius
                    radiusY: root.outerRingRadius
                    startAngle: -90
                    sweepAngle: root.isOvertime ? 359.85 : (root.displayProgress * 360.0)
                }
            }
        }

        // 2. Sculptural Botanical Heirloom Medallion, Unfurling Petals & Leafy Calyx Crown
        Canvas {
            id: botanicalCanvas
            anchors.fill: parent
            antialiasing: true
            smooth: true

            function repaint() {
                if (width > 0 && height > 0) requestPaint()
            }

            onWidthChanged: repaint()
            onHeightChanged: repaint()

            function mixRgb(c1, c2, t) {
                var k = Math.max(0.0, Math.min(1.0, t))
                return {
                    r: Math.round((c1.r + (c2.r - c1.r) * k) * 255),
                    g: Math.round((c1.g + (c2.g - c1.g) * k) * 255),
                    b: Math.round((c1.b + (c2.b - c1.b) * k) * 255)
                }
            }

            onPaint: {
                if (width <= 0 || height <= 0) return
                var ctx = getContext("2d")
                ctx.save()
                ctx.clearRect(0, 0, width, height)

                var cx = root.cx
                var cy = root.cy
                var R = root.medallionRadius * root.breathScale
                var rInner = root.innerCavityRadius
                var rOuter = root.outerRingRadius
                if (R <= 12) {
                    ctx.restore()
                    return
                }

                var acc = root.accentColor
                var surf = root.surfaceColor
                var ripeness = root.isBreakPhase ? 0.85 : (0.34 + root.displayProgress * 0.66)

                // Editorial ripening palette: fresh warm sage-terracotta bud -> deep saturated heirloom accent
                var earlyTone = root.isDark ? Qt.color("#6E7B68") : Qt.color("#96A48C")
                var bodyRgb = mixRgb(earlyTone, acc, ripeness)
                var deepRgb = mixRgb(Qt.darker(earlyTone, 1.45), Qt.darker(acc, 1.48), ripeness)
                var lightRgb = mixRgb(Qt.lighter(earlyTone, 1.25), Qt.lighter(acc, 1.28), ripeness)

                var sr = Math.round(surf.r * 255)
                var sg = Math.round(surf.g * 255)
                var sb = Math.round(surf.b * 255)

                // Subtle 12-hour architectural perimeter dots outside ring
                for (var h = 0; h < 12; h++) {
                    var ha = -Math.PI * 0.5 + (h / 12.0) * Math.PI * 2.0
                    var rDot = rOuter + 7.5
                    ctx.beginPath()
                    ctx.arc(cx + Math.cos(ha) * rDot, cy + Math.sin(ha) * rDot,
                            (h % 3 === 0) ? 1.7 : 1.0, 0, Math.PI * 2)
                    ctx.fillStyle = root.isDark ? "rgba(255,255,255,0.22)" : "rgba(0,0,0,0.20)"
                    ctx.fill()
                }

                // A. Radial Botanical Petals unfurling around the medallion rim (leaving clean 12-o'clock space for the calyx crown)
                if (root.bloomAmount > 0.005) {
                    var bAmt = Math.max(0.0, Math.min(1.25, root.bloomAmount))
                    var petalCount = 12
                    for (var p = 0; p < petalCount; p++) {
                        // Skip the immediate 12 o'clock slot so the leafy calyx crown breathes cleanly
                        if (p === 0) continue
                        var pAngle = -Math.PI * 0.5 + (p / petalCount) * Math.PI * 2.0
                        ctx.save()
                        ctx.translate(cx, cy)
                        ctx.rotate(pAngle)

                        var pBase = R * 0.88
                        var pReach = R * (0.95 + bAmt * 0.27)
                        var pSpread = R * (0.072 + bAmt * 0.052)
                        var pAlpha = Math.min(0.84, bAmt * (root.isDark ? 0.72 : 0.62))

                        ctx.beginPath()
                        ctx.moveTo(0, -pBase)
                        ctx.bezierCurveTo(-pSpread, -(pBase + (pReach - pBase) * 0.42),
                                          -pSpread * 0.62, -(pBase + (pReach - pBase) * 0.86),
                                          0, -pReach)
                        ctx.bezierCurveTo(pSpread * 0.62, -(pBase + (pReach - pBase) * 0.86),
                                          pSpread, -(pBase + (pReach - pBase) * 0.42),
                                          0, -pBase)
                        ctx.closePath()

                        var pGrad = ctx.createLinearGradient(0, -pBase, 0, -pReach)
                        pGrad.addColorStop(0.0, "rgba(" + bodyRgb.r + "," + bodyRgb.g + "," + bodyRgb.b + "," + (pAlpha * 0.52).toFixed(3) + ")")
                        pGrad.addColorStop(1.0, "rgba(" + lightRgb.r + "," + lightRgb.g + "," + lightRgb.b + "," + pAlpha.toFixed(3) + ")")
                        ctx.fillStyle = pGrad
                        ctx.fill()

                        ctx.strokeStyle = "rgba(255, 250, 245, " + (pAlpha * 0.38).toFixed(3) + ")"
                        ctx.lineWidth = 0.85
                        ctx.stroke()

                        // Fine central botanical petal vein
                        ctx.beginPath()
                        ctx.moveTo(0, -pBase - 2)
                        ctx.lineTo(0, -(pBase + (pReach - pBase) * 0.78))
                        ctx.strokeStyle = "rgba(255, 252, 248, " + (pAlpha * 0.28).toFixed(3) + ")"
                        ctx.lineWidth = 0.7
                        ctx.stroke()

                        ctx.restore()
                    }
                }

                // B. Sculptural Heirloom Medallion Silhouette (6 organic symmetrical botanical lobes)
                ctx.beginPath()
                var lobeSteps = 144
                for (var s = 0; s <= lobeSteps; s++) {
                    var theta = (s / lobeSteps) * Math.PI * 2.0
                    // Subtle sculptural heirloom scallop (6 gentle ribs, slightly fuller lower cheeks)
                    var lobeMod = 1.0
                                  + 0.036 * Math.cos(6.0 * (theta - Math.PI * 0.5))
                                  + 0.012 * Math.sin(theta)
                    var rr = R * lobeMod
                    var px = cx + Math.cos(theta) * rr
                    var py = cy + Math.sin(theta) * rr
                    if (s === 0) ctx.moveTo(px, py)
                    else ctx.lineTo(px, py)
                }
                ctx.closePath()

                // Deep satin botanical gradient (gloss & saturation intensify with ripeness)
                var medGrad = ctx.createRadialGradient(cx - R * 0.28, cy - R * 0.30, R * 0.12,
                                                       cx, cy, R * 1.08)
                medGrad.addColorStop(0.0, "rgba(" + lightRgb.r + "," + lightRgb.g + "," + lightRgb.b + ",0.95)")
                medGrad.addColorStop(0.56, "rgba(" + bodyRgb.r + "," + bodyRgb.g + "," + bodyRgb.b + ",0.92)")
                medGrad.addColorStop(1.0, "rgba(" + deepRgb.r + "," + deepRgb.g + "," + deepRgb.b + ",0.96)")
                ctx.fillStyle = medGrad
                ctx.fill()

                // Subtle embossed specular ceramic edge rim
                ctx.strokeStyle = "rgba(" + lightRgb.r + "," + lightRgb.g + "," + lightRgb.b + "," + (0.35 + ripeness * 0.35).toFixed(3) + ")"
                ctx.lineWidth = 1.35
                ctx.stroke()

                // C. Subtle Editorial Heirloom Lobe Ribs (framing between inner cavity and outer rim)
                for (var lb = 0; lb < 6; lb++) {
                    var la = -Math.PI * 0.5 + (lb / 6.0) * Math.PI * 2.0 + Math.PI / 6.0
                    var rStart = rInner + 4
                    var rEnd = R * 0.965
                    ctx.beginPath()
                    ctx.moveTo(cx + Math.cos(la) * rStart, cy + Math.sin(la) * rStart)
                    ctx.lineTo(cx + Math.cos(la) * rEnd, cy + Math.sin(la) * rEnd)
                    ctx.strokeStyle = root.isDark ? "rgba(0,0,0,0.22)" : "rgba(0,0,0,0.12)"
                    ctx.lineWidth = 1.3
                    ctx.stroke()

                    // Hairline adjacent specular highlight along rib shoulder
                    var laHi = la + 0.045
                    ctx.beginPath()
                    ctx.moveTo(cx + Math.cos(laHi) * (rStart + 2), cy + Math.sin(laHi) * (rStart + 2))
                    ctx.lineTo(cx + Math.cos(laHi) * (rEnd - 3), cy + Math.sin(laHi) * (rEnd - 3))
                    ctx.strokeStyle = "rgba(255,255,255," + (0.10 + ripeness * 0.14).toFixed(3) + ")"
                    ctx.lineWidth = 0.9
                    ctx.stroke()
                }

                // Top-left heirloom ceramic gloss crescent (deepens as session ripens)
                ctx.beginPath()
                ctx.arc(cx, cy, R * 0.86, -Math.PI * 0.86, -Math.PI * 0.56)
                ctx.strokeStyle = "rgba(255, 253, 249, " + (0.14 + ripeness * 0.24).toFixed(3) + ")"
                ctx.lineWidth = 4.0
                ctx.lineCap = "round"
                ctx.stroke()

                // D. Recessed Enameled Center Medallion Cavity (100% crisp contrast for 25:00 text)
                ctx.beginPath()
                ctx.arc(cx, cy, rInner, 0, Math.PI * 2)
                var cavGrad = ctx.createRadialGradient(cx, cy - rInner * 0.15, rInner * 0.08,
                                                       cx, cy, rInner)
                cavGrad.addColorStop(0.0, "rgba(" + sr + "," + sg + "," + sb + ",0.96)")
                cavGrad.addColorStop(0.84, "rgba(" + sr + "," + sg + "," + sb + ",0.92)")
                cavGrad.addColorStop(1.0, "rgba(" + sr + "," + sg + "," + sb + ",0.86)")
                ctx.fillStyle = cavGrad
                ctx.fill()

                // Crisp inner bezel hairline around center cavity
                ctx.strokeStyle = root.isDark
                                  ? "rgba(255, 255, 255, 0.14)"
                                  : "rgba(0, 0, 0, 0.12)"
                ctx.lineWidth = 1.25
                ctx.stroke()

                ctx.beginPath()
                ctx.arc(cx, cy, rInner - 4.5, 0, Math.PI * 2)
                ctx.strokeStyle = "rgba(" + lightRgb.r + "," + lightRgb.g + "," + lightRgb.b + ",0.24)"
                ctx.lineWidth = 0.9
                ctx.stroke()

                // E. Architectural Leafy Botanical Calyx Crown (at 12 o'clock, gently swaying)
                ctx.save()
                var calyxBaseY = cy - R * 0.955
                ctx.translate(cx, calyxBaseY)
                ctx.rotate(root.calyxAngle)

                var leafDark = root.isDark ? "#236B4B" : "#246B49"
                var leafLight = root.isDark ? "#4ADE80" : "#34A86B"
                var stemColor = root.isDark ? "#6EE7B7" : "#2D8A5B"

                function drawSepal(angleDeg, len, halfW) {
                    ctx.save()
                    ctx.rotate(angleDeg * Math.PI / 180.0)
                    ctx.beginPath()
                    ctx.moveTo(0, 2)
                    ctx.bezierCurveTo(-halfW, -len * 0.25, -halfW * 0.65, -len * 0.82, 0, -len)
                    ctx.bezierCurveTo(halfW * 0.65, -len * 0.82, halfW, -len * 0.25, 0, 2)
                    ctx.closePath()
                    var lg = ctx.createLinearGradient(0, 2, 0, -len)
                    lg.addColorStop(0.0, leafDark)
                    lg.addColorStop(1.0, leafLight)
                    ctx.fillStyle = lg
                    ctx.fill()

                    // Fine central botanical vein
                    ctx.beginPath()
                    ctx.moveTo(0, 0)
                    ctx.lineTo(0, -len * 0.78)
                    ctx.strokeStyle = "rgba(255,255,255,0.28)"
                    ctx.lineWidth = 0.8
                    ctx.stroke()
                    ctx.restore()
                }

                // 5 symmetrical sculptural sepals fanning gracefully along the crown rim
                drawSepal(-68, R * 0.27, R * 0.056)
                drawSepal(68, R * 0.27, R * 0.056)
                drawSepal(-34, R * 0.22, R * 0.048)
                drawSepal(34, R * 0.22, R * 0.048)

                // Graceful slender botanical stem arching gently at apex
                ctx.beginPath()
                ctx.moveTo(0, 2)
                ctx.quadraticCurveTo(R * 0.025, -R * 0.14, R * 0.075, -R * 0.21)
                ctx.strokeStyle = stemColor
                ctx.lineWidth = 2.4
                ctx.lineCap = "round"
                ctx.stroke()

                // Small central calyx hub pip
                ctx.beginPath()
                ctx.arc(0, 1.5, 3.2, 0, Math.PI * 2)
                ctx.fillStyle = leafLight
                ctx.fill()

                ctx.restore() // calyx transform
                ctx.restore() // master canvas
            }
        }

        // 3. Delicate Botanical Pollen / Petal Sparks radiating from medallion rim on Complete Impulse
        ParticleSystem {
            id: pollenSystem
            anchors.fill: parent
            running: false

            Emitter {
                id: pollenEmitter
                system: pollenSystem
                x: root.cx - root.medallionRadius
                y: root.cy - root.medallionRadius
                width: root.medallionRadius * 2.0
                height: root.medallionRadius * 2.0
                shape: EllipseShape { fill: false }
                emitRate: 0
                lifeSpan: 1450
                lifeSpanVariation: 400
                size: 5
                sizeVariation: 2
                velocity: CumulativeDirection {
                    AngleDirection {
                        angle: -90
                        angleVariation: 180
                        magnitude: 72
                        magnitudeVariation: 36
                    }
                }
            }

            Friction {
                system: pollenSystem
                factor: 0.65
                threshold: 6
            }

            ItemParticle {
                system: pollenSystem
                fade: true
                delegate: Rectangle {
                    width: 5.5
                    height: 5.5
                    radius: 2.75
                    color: Math.random() > 0.45 ? root.accentColor : "#FDE68A"
                    antialiasing: true
                }
            }
        }
    }
}
