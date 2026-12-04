import QtQuick
import QtQuick.Effects
import QtQuick.Particles

Item {
    id: overlay

    anchors.fill: parent
    z: 100
    enabled: false
    clip: true

    property color accentColor: "#FF5A3D"
    property color secondaryColor: "#34D399"
    property color surfaceColor: "#1F1818"
    property color textColor: "#FAF3EE"
    property bool reducedMotion: false

    // Active celebration state
    property bool _active: false
    property string _title: ""
    property string _subtitle: ""
    property color burstAccent: accentColor
    property real _cx: width * 0.5
    property real _cy: height * 0.46
    property real _maxRingSize: Math.max(width, height) * 0.96

    visible: _active

    function celebrate(title, subtitle, accent) {
        _title = (title !== undefined && title !== null && String(title).length > 0)
                 ? String(title)
                 : "Session complete"
        _subtitle = (subtitle !== undefined && subtitle !== null)
                    ? String(subtitle)
                    : ""
        if (accent !== undefined && accent !== null && String(accent).length > 0) {
            burstAccent = Qt.color(accent)
        } else {
            burstAccent = accentColor
        }

        _active = true
        sleepTimer.stop()

        // Reset and fire shockwaves
        ring1Anim.stop()
        ring2Anim.stop()
        ring3Anim.stop()
        flashAnim.stop()
        pillSequence.stop()

        ring1.resetRing()
        ring2.resetRing()
        ring3.resetRing()
        ambientFlash.opacity = 0

        flashAnim.start()
        ring1Anim.start()
        if (!reducedMotion) {
            ring2Anim.start()
            ring3Anim.start()
        }

        // Trigger GPU particle bursts
        particleSystem.running = true
        particleSystem.reset()
        if (reducedMotion) {
            sparkEmitter.burst(16)
        } else {
            confettiEmitter.burst(38)
            petalEmitter.burst(26)
            sparkEmitter.burst(28)
            secondaryBurstTimer.restart()
        }

        // Launch spring-animated floating achievement pill
        pillSequence.start()
        sleepTimer.restart()
    }

    // Secondary micro-burst 140ms later for layered firework depth
    Timer {
        id: secondaryBurstTimer
        interval: 140
        repeat: false
        onTriggered: {
            if (!overlay._active || overlay.reducedMotion) return
            confettiEmitter.burst(20)
            sparkEmitter.burst(18)
        }
    }

    // Power down particle system & overlay cleanly once animation completes (~3.65s)
    Timer {
        id: sleepTimer
        interval: 3650
        repeat: false
        onTriggered: {
            particleSystem.running = false
            overlay._active = false
        }
    }

    // Subtle radial ambient luminous flash on completion
    Rectangle {
        id: ambientFlash
        x: overlay._cx - width * 0.5
        y: overlay._cy - height * 0.5
        width: Math.min(overlay.width, overlay.height) * 0.88
        height: width
        radius: width * 0.5
        opacity: 0
        color: "transparent"

        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.55
            height: width
            radius: width * 0.5
            color: overlay.burstAccent
            opacity: 0.45
        }

        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 1.0
            blurMax: 64
            autoPaddingEnabled: true
        }
    }

    SequentialAnimation {
        id: flashAnim
        NumberAnimation {
            target: ambientFlash
            property: "opacity"
            from: 0.0
            to: overlay.reducedMotion ? 0.22 : 0.48
            duration: 180
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: ambientFlash
            property: "opacity"
            to: 0.0
            duration: 920
            easing.type: Easing.OutExpo
        }
    }

    // Staggered Shockwave Ring Component
    component ShockwaveRing: Rectangle {
        property real progress: 0.0
        property real maxBorder: 3.5
        property color ringColor: overlay.burstAccent

        function resetRing() {
            progress = 0.0
            opacity = 0.0
        }

        x: overlay._cx - width * 0.5
        y: overlay._cy - height * 0.5
        width: 44 + progress * (overlay._maxRingSize - 44)
        height: width
        radius: width * 0.5
        color: "transparent"
        border.color: ringColor
        border.width: Math.max(1.0, maxBorder * (1.0 - progress * 0.78))
        opacity: progress <= 0.001 ? 0.0 : Math.pow(Math.max(0.0, 1.0 - progress), 1.45) * 0.85
        antialiasing: true
    }

    ShockwaveRing {
        id: ring1
        maxBorder: 4.0
        ringColor: overlay.burstAccent
    }

    ShockwaveRing {
        id: ring2
        maxBorder: 2.6
        ringColor: Qt.lighter(overlay.burstAccent, 1.25)
    }

    ShockwaveRing {
        id: ring3
        maxBorder: 1.8
        ringColor: overlay.secondaryColor
    }

    SequentialAnimation {
        id: ring1Anim
        NumberAnimation {
            target: ring1
            property: "progress"
            from: 0.0
            to: 1.0
            duration: overlay.reducedMotion ? 850 : 1180
            easing.type: Easing.OutExpo
        }
    }

    SequentialAnimation {
        id: ring2Anim
        PauseAnimation { duration: 130 }
        NumberAnimation {
            target: ring2
            property: "progress"
            from: 0.0
            to: 1.0
            duration: 1240
            easing.type: Easing.OutExpo
        }
    }

    SequentialAnimation {
        id: ring3Anim
        PauseAnimation { duration: 270 }
        NumberAnimation {
            target: ring3
            property: "progress"
            from: 0.0
            to: 1.0
            duration: 1320
            easing.type: Easing.OutExpo
        }
    }

    // High-energy 60fps GPU ParticleSystem burst (zero external image assets)
    ParticleSystem {
        id: particleSystem
        anchors.fill: parent
        running: false

        // Primary accent confetti ribbons
        Emitter {
            id: confettiEmitter
            system: particleSystem
            group: "confetti"
            x: overlay._cx - 4
            y: overlay._cy - 4
            width: 8
            height: 8
            emitRate: 0
            lifeSpan: 2250
            lifeSpanVariation: 550
            size: 10
            sizeVariation: 4
            velocity: AngleDirection {
                angle: -90
                angleVariation: 180
                magnitude: 330
                magnitudeVariation: 170
            }
        }

        // Secondary accent petals / diamond pips
        Emitter {
            id: petalEmitter
            system: particleSystem
            group: "petals"
            x: overlay._cx - 4
            y: overlay._cy - 4
            width: 8
            height: 8
            emitRate: 0
            lifeSpan: 2150
            lifeSpanVariation: 500
            size: 8
            sizeVariation: 3
            velocity: AngleDirection {
                angle: -90
                angleVariation: 180
                magnitude: 270
                magnitudeVariation: 150
            }
        }

        // Warm ivory luminous sparks
        Emitter {
            id: sparkEmitter
            system: particleSystem
            group: "sparks"
            x: overlay._cx - 3
            y: overlay._cy - 3
            width: 6
            height: 6
            emitRate: 0
            lifeSpan: overlay.reducedMotion ? 1150 : 1750
            lifeSpanVariation: 450
            size: 5
            sizeVariation: 2
            velocity: AngleDirection {
                angle: -90
                angleVariation: 180
                magnitude: overlay.reducedMotion ? 120 : 390
                magnitudeVariation: overlay.reducedMotion ? 50 : 180
            }
        }

        // Physically grounded gravity & air drag
        Gravity {
            system: particleSystem
            groups: ["confetti", "petals"]
            angle: 90
            magnitude: 250
        }

        Gravity {
            system: particleSystem
            groups: ["sparks"]
            angle: 90
            magnitude: 140
        }

        Friction {
            system: particleSystem
            groups: ["confetti", "petals", "sparks"]
            factor: 0.72
            threshold: 18
        }

        Wander {
            system: particleSystem
            groups: ["confetti", "petals"]
            affectedParameter: Wander.Velocity
            pace: 40
            xVariance: 65
            yVariance: 22
        }

        ItemParticle {
            system: particleSystem
            groups: ["confetti"]
            fade: true
            delegate: Rectangle {
                width: 9
                height: 4.5
                radius: 2
                color: overlay.burstAccent
                antialiasing: true
                rotation: Math.random() * 360

                NumberAnimation on rotation {
                    from: 0
                    to: (Math.random() > 0.5 ? 1 : -1) * (360 + Math.random() * 240)
                    duration: 1400 + Math.random() * 900
                    loops: Animation.Infinite
                }
            }
        }

        ItemParticle {
            system: particleSystem
            groups: ["petals"]
            fade: true
            delegate: Rectangle {
                width: 6.5
                height: 6.5
                radius: 2.2
                color: overlay.secondaryColor
                antialiasing: true
                rotation: 45

                NumberAnimation on rotation {
                    from: 45
                    to: 405
                    duration: 1800
                    loops: Animation.Infinite
                }
            }
        }

        ItemParticle {
            system: particleSystem
            groups: ["sparks"]
            fade: true
            delegate: Rectangle {
                width: 4.5
                height: 4.5
                radius: 2.25
                color: "#FFF7ED"
                antialiasing: true
            }
        }
    }

    // Spring-animated floating achievement pill (top-center)
    Item {
        id: pillWrapper
        anchors.horizontalCenter: parent.horizontalCenter
        y: -28
        width: Math.min(parent.width - 40, Math.max(220, pillRow.implicitWidth + 36))
        height: 58
        opacity: 0
        scale: 0.84

        // Soft multi-pass ambient drop shadow behind pill (works crisply on both GPU and software renderers)
        Rectangle {
            anchors.horizontalCenter: pillBg.horizontalCenter
            anchors.verticalCenter: pillBg.verticalCenter
            anchors.verticalCenterOffset: 5
            width: pillBg.width + 6
            height: pillBg.height + 6
            radius: height * 0.5
            color: Qt.rgba(0, 0, 0, 0.24)
            antialiasing: true
        }
        Rectangle {
            anchors.horizontalCenter: pillBg.horizontalCenter
            anchors.verticalCenter: pillBg.verticalCenter
            anchors.verticalCenterOffset: 9
            width: pillBg.width + 12
            height: pillBg.height + 12
            radius: height * 0.5
            color: Qt.rgba(0, 0, 0, 0.12)
            antialiasing: true
        }

        // Sleek studio pill surface (never shader-gated so it renders 100% crisply on GPU & software)
        Rectangle {
            id: pillBg
            anchors.fill: parent
            radius: height * 0.5
            color: Qt.rgba(overlay.surfaceColor.r, overlay.surfaceColor.g, overlay.surfaceColor.b, 0.96)
            border.width: 1
            border.color: Qt.rgba(overlay.burstAccent.r, overlay.burstAccent.g, overlay.burstAccent.b, 0.52)
            antialiasing: true

            // Crisp studio inner top specular hairline
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: parent.radius * 0.65
                anchors.rightMargin: parent.radius * 0.65
                anchors.topMargin: 1
                height: 1
                color: Qt.rgba(1, 1, 1, 0.16)
            }
        }

        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 12

            // Luminous accent emblem ring
            Item {
                width: 28
                height: 28
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    anchors.fill: parent
                    radius: width * 0.5
                    color: Qt.rgba(overlay.burstAccent.r, overlay.burstAccent.g, overlay.burstAccent.b, 0.18)
                    border.width: 1.5
                    border.color: overlay.burstAccent
                    antialiasing: true
                }

                // Crisp vector check mark via Canvas
                Canvas {
                    id: checkCanvas
                    anchors.fill: parent
                    antialiasing: true
                    onPaint: {
                        if (width <= 0 || height <= 0) return
                        var ctx = getContext("2d")
                        ctx.save()
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = overlay.burstAccent
                        ctx.lineWidth = 2.1
                        ctx.lineCap = "round"
                        ctx.lineJoin = "round"
                        ctx.beginPath()
                        ctx.moveTo(width * 0.30, height * 0.52)
                        ctx.lineTo(width * 0.44, height * 0.66)
                        ctx.lineTo(width * 0.71, height * 0.36)
                        ctx.stroke()
                        ctx.restore()
                    }
                    Connections {
                        target: overlay
                        function onBurstAccentChanged() { checkCanvas.requestPaint() }
                    }
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Text {
                    text: overlay._title
                    color: overlay.textColor
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.1
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Text {
                    visible: overlay._subtitle.length > 0
                    text: overlay._subtitle
                    color: Qt.rgba(overlay.textColor.r, overlay.textColor.g, overlay.textColor.b, 0.72)
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }
        }
    }

    SequentialAnimation {
        id: pillSequence

        // Spring pop-in (~520ms)
        ParallelAnimation {
            NumberAnimation {
                target: pillWrapper
                property: "y"
                from: overlay.reducedMotion ? 16 : -26
                to: 24
                duration: overlay.reducedMotion ? 260 : 520
                easing.type: overlay.reducedMotion ? Easing.OutCubic : Easing.OutBack
                easing.overshoot: 1.35
            }
            NumberAnimation {
                target: pillWrapper
                property: "scale"
                from: overlay.reducedMotion ? 0.96 : 0.82
                to: 1.0
                duration: overlay.reducedMotion ? 260 : 500
                easing.type: overlay.reducedMotion ? Easing.OutCubic : Easing.OutBack
                easing.overshoot: 1.4
            }
            NumberAnimation {
                target: pillWrapper
                property: "opacity"
                from: 0.0
                to: 1.0
                duration: 240
                easing.type: Easing.OutCubic
            }
        }

        // Calm hold
        PauseAnimation { duration: 2420 }

        // Graceful exit (~460ms -> total ~3.4s)
        ParallelAnimation {
            NumberAnimation {
                target: pillWrapper
                property: "y"
                to: overlay.reducedMotion ? 16 : 6
                duration: 460
                easing.type: Easing.InOutCubic
            }
            NumberAnimation {
                target: pillWrapper
                property: "scale"
                to: 0.94
                duration: 460
                easing.type: Easing.InOutCubic
            }
            NumberAnimation {
                target: pillWrapper
                property: "opacity"
                to: 0.0
                duration: 440
                easing.type: Easing.InCubic
            }
        }
    }
}
