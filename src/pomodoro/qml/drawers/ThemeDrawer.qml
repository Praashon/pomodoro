import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Controls.impl
import QtQuick.Layouts
import "../components"

Item {
    id: root

    property var theme
    property bool isOpen: false
    property bool reducedMotion: false

    signal closeRequested()

    readonly property real panelWidth: Math.min(parent ? parent.width - 28 : 376, 376)

    anchors.fill: parent
    visible: isOpen || panelSlide.running || scrimFade.running
    z: 60

    // Dimmed backdrop scrim
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: theme && !theme.isDark ? Qt.rgba(0, 0, 0, 0.22) : Qt.rgba(0, 0, 0, 0.50)
        opacity: root.isOpen ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                id: scrimFade
                duration: root.reducedMotion ? 0 : 260
                easing.type: Easing.OutQuad
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.isOpen
            onClicked: {
                if (typeof audio !== "undefined" && audio)
                    audio.playClick("tap")
                root.closeRequested()
            }
        }
    }

    // Slide-over sheet
    Rectangle {
        id: panel
        width: root.panelWidth
        height: parent.height
        x: root.isOpen ? (parent.width - width) : parent.width
        color: theme ? theme.bg : "#141010"

        Behavior on x {
            NumberAnimation {
                id: panelSlide
                duration: root.reducedMotion ? 0 : 320
                easing.type: Easing.OutQuint
            }
        }

        // Prevent clicks inside drawer from hitting scrim
        MouseArea { anchors.fill: parent }

        // Crisp 1px left edge hairline
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 1
            color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Header
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 62

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 22
                    anchors.rightMargin: 16

                    Column {
                        spacing: 2
                        Text {
                            text: "Appearance"
                            color: theme ? theme.text : "#FAF3EE"
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: "Themes & centerpiece visualizers"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 12
                        }
                    }

                    Item { Layout.fillWidth: true }

                    IconButton {
                        iconName: "close"
                        iconSize: 16
                        buttonSize: 34
                        radius: 17
                        iconColor: theme ? theme.muted : "#A8958E"
                        hoverBgColor: theme ? theme.surface : "#1F1818"
                        hoverBorderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)
                        reducedMotion: root.reducedMotion
                        onClicked: root.closeRequested()
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)
                }
            }

            // Scrollable body
            Flickable {
                id: flick
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: bodyCol.implicitHeight + 36
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    contentItem: Rectangle {
                        implicitWidth: 4
                        radius: 2
                        color: theme ? Qt.rgba(theme.muted.r, theme.muted.g, theme.muted.b, 0.35) : "#44FFFFFF"
                    }
                }

                ColumnLayout {
                    id: bodyCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 20
                    spacing: 22

                    // Section 1: Themes
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 11

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "THEMES"
                                color: theme ? theme.muted : "#A8958E"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                font.letterSpacing: 1.4
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: "Keys 1-7"
                                color: theme ? theme.muted : "#A8958E"
                                font.pixelSize: 11
                                opacity: 0.72
                            }
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 10
                            rowSpacing: 10

                            Repeater {
                                model: (typeof themeMgr !== "undefined" && themeMgr) ? themeMgr.themes : []

                                Rectangle {
                                    id: themeCard
                                    required property var modelData
                                    required property int index
                                    readonly property bool selected: (typeof themeMgr !== "undefined" && themeMgr) && themeMgr.themeId === modelData.id

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 118
                                    radius: 14
                                    color: theme ? theme.surface : "#1F1818"
                                    border.width: selected ? 1.5 : 1
                                    border.color: selected
                                                  ? (theme ? theme.accent : "#FF5A3D")
                                                  : (cardMouse.containsMouse
                                                     ? (theme ? Qt.rgba(theme.text.r, theme.text.g, theme.text.b, 0.22) : "#555")
                                                     : (theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)))

                                    scale: cardMouse.pressed ? 0.96 : 1.0
                                    Behavior on scale {
                                        enabled: !root.reducedMotion
                                        SpringAnimation { spring: 6.0; damping: 0.45 }
                                    }
                                    Behavior on border.color { ColorAnimation { duration: 180 } }

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 9
                                        spacing: 7

                                        // Mini theme swatch stage
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 40
                                            radius: 9
                                            color: themeCard.modelData.bg || "#141010"
                                            border.width: 1
                                            border.color: themeCard.modelData.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)

                                            // Subtle inner surface bar
                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.leftMargin: 8
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 68
                                                height: 22
                                                radius: 11
                                                color: themeCard.modelData.surface || "#1F1818"

                                                Row {
                                                    anchors.centerIn: parent
                                                    spacing: 6

                                                    Rectangle {
                                                        width: 10; height: 10; radius: 5
                                                        color: themeCard.modelData.focus || "#FF5A3D"
                                                    }
                                                    Rectangle {
                                                        width: 10; height: 10; radius: 5
                                                        color: themeCard.modelData.shortBreak || "#4CC9A6"
                                                    }
                                                    Rectangle {
                                                        width: 10; height: 10; radius: 5
                                                        color: themeCard.modelData.longBreak || "#7B8CFF"
                                                    }
                                                }
                                            }

                                            // Selected check badge or shortcut number
                                            Rectangle {
                                                anchors.right: parent.right
                                                anchors.rightMargin: 8
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 18
                                                height: 18
                                                radius: 9
                                                color: themeCard.selected
                                                       ? (themeCard.modelData.focus || "#FF5A3D")
                                                       : (themeCard.modelData.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07))

                                                ColorImage {
                                                    visible: themeCard.selected
                                                    anchors.centerIn: parent
                                                    width: 11
                                                    height: 11
                                                    source: (typeof appCtrl !== "undefined" && appCtrl) ? (appCtrl.iconBaseUrl + "check.svg") : ""
                                                    sourceSize.width: 22
                                                    sourceSize.height: 22
                                                    smooth: true
                                                    color: "#FFFFFF"
                                                }

                                                Text {
                                                    visible: !themeCard.selected
                                                    anchors.centerIn: parent
                                                    text: String(themeCard.index + 1)
                                                    font.pixelSize: 10
                                                    font.weight: Font.DemiBold
                                                    color: themeCard.modelData.muted || "#A8958E"
                                                }
                                            }
                                        }

                                        Column {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            spacing: 2
                                            Text {
                                                width: parent.width
                                                text: themeCard.modelData.name || ""
                                                color: theme ? theme.text : "#FAF3EE"
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                text: themeCard.modelData.tagline || ""
                                                color: theme ? theme.muted : "#A8958E"
                                                font.pixelSize: 11
                                                wrapMode: Text.WordWrap
                                                maximumLineCount: 2
                                                lineHeight: 1.18
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: cardMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (typeof audio !== "undefined" && audio)
                                                audio.playClick("tap")
                                            if (typeof themeMgr !== "undefined" && themeMgr)
                                                themeMgr.setTheme(themeCard.modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Hairline divider
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)
                    }

                    // Section 2: Visualizers
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "VISUALIZER"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        Repeater {
                            model: (typeof themeMgr !== "undefined" && themeMgr) ? themeMgr.visualizers : []

                            Rectangle {
                                id: visCard
                                required property var modelData
                                readonly property bool selected: (typeof themeMgr !== "undefined" && themeMgr) && themeMgr.visualizerId === modelData.id

                                Layout.fillWidth: true
                                Layout.preferredHeight: 62
                                radius: 13
                                color: selected
                                       ? (theme ? theme.elev : "#271F1F")
                                       : (visMouse.containsMouse
                                          ? (theme ? theme.elev : "#231B1B")
                                          : (theme ? theme.surface : "#1F1818"))
                                border.width: selected ? 1.5 : 1
                                border.color: selected
                                              ? (theme ? theme.accent : "#FF5A3D")
                                              : (theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08))

                                scale: visMouse.pressed ? 0.98 : 1.0
                                Behavior on scale {
                                    enabled: !root.reducedMotion
                                    SpringAnimation { spring: 6.0; damping: 0.45 }
                                }
                                Behavior on border.color { ColorAnimation { duration: 180 } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 14
                                    spacing: 12

                                    // Custom mini geometric emblem per visualizer
                                    Canvas {
                                        id: emblem
                                        Layout.preferredWidth: 36
                                        Layout.preferredHeight: 36
                                        property string visId: visCard.modelData.id || ""
                                        property color accentCol: theme ? theme.accent : "#FF5A3D"
                                        property color mutedCol: theme ? theme.muted : "#A8958E"
                                        onAccentColChanged: requestPaint()
                                        onMutedColChanged: requestPaint()
                                        onVisIdChanged: requestPaint()

                                        onPaint: {
                                            if (width <= 0 || height <= 0) return
                                            var ctx = getContext("2d")
                                            ctx.clearRect(0, 0, width, height)
                                            ctx.save()
                                            var cx = width / 2
                                            var cy = height / 2
                                            var r = 13

                                            if (visId === "radiant_halo") {
                                                ctx.beginPath()
                                                ctx.arc(cx, cy, r, 0, Math.PI * 2)
                                                ctx.strokeStyle = Qt.rgba(mutedCol.r, mutedCol.g, mutedCol.b, 0.35)
                                                ctx.lineWidth = 2.2
                                                ctx.stroke()

                                                ctx.beginPath()
                                                ctx.arc(cx, cy, r, -Math.PI / 2, Math.PI * 0.85)
                                                ctx.strokeStyle = accentCol
                                                ctx.lineWidth = 2.6
                                                ctx.lineCap = "round"
                                                ctx.stroke()

                                                var bx = cx + Math.cos(Math.PI * 0.85) * r
                                                var by = cy + Math.sin(Math.PI * 0.85) * r
                                                ctx.beginPath()
                                                ctx.arc(bx, by, 3, 0, Math.PI * 2)
                                                ctx.fillStyle = accentCol
                                                ctx.fill()
                                            } else if (visId === "liquid_vessel") {
                                                ctx.beginPath()
                                                ctx.arc(cx, cy, r, 0, Math.PI * 2)
                                                ctx.clip()

                                                ctx.fillStyle = Qt.rgba(accentCol.r, accentCol.g, accentCol.b, 0.38)
                                                ctx.beginPath()
                                                ctx.moveTo(0, cy + 1)
                                                ctx.quadraticCurveTo(cx - 5, cy - 4, cx, cy + 1)
                                                ctx.quadraticCurveTo(cx + 6, cy + 5, width, cy)
                                                ctx.lineTo(width, height)
                                                ctx.lineTo(0, height)
                                                ctx.closePath()
                                                ctx.fill()

                                                ctx.restore()
                                                ctx.save()
                                                ctx.beginPath()
                                                ctx.arc(cx, cy, r, 0, Math.PI * 2)
                                                ctx.strokeStyle = accentCol
                                                ctx.lineWidth = 1.8
                                                ctx.stroke()
                                            } else if (visId === "tomato_bloom") {
                                                ctx.beginPath()
                                                ctx.ellipse(cx - 9, cy - 6, 18, 16)
                                                ctx.fillStyle = Qt.rgba(accentCol.r, accentCol.g, accentCol.b, 0.28)
                                                ctx.fill()
                                                ctx.strokeStyle = accentCol
                                                ctx.lineWidth = 1.8
                                                ctx.stroke()

                                                // Botanical twin leaf calyx
                                                ctx.beginPath()
                                                ctx.moveTo(cx, cy - 6)
                                                ctx.quadraticCurveTo(cx - 6, cy - 13, cx - 8, cy - 8)
                                                ctx.moveTo(cx, cy - 6)
                                                ctx.quadraticCurveTo(cx + 6, cy - 13, cx + 8, cy - 8)
                                                ctx.strokeStyle = accentCol
                                                ctx.lineWidth = 1.6
                                                ctx.lineCap = "round"
                                                ctx.stroke()
                                            } else {
                                                // horological_dial
                                                ctx.beginPath()
                                                ctx.arc(cx, cy, r, 0, Math.PI * 2)
                                                ctx.strokeStyle = Qt.rgba(mutedCol.r, mutedCol.g, mutedCol.b, 0.45)
                                                ctx.lineWidth = 1.6
                                                ctx.stroke()

                                                for (var i = 0; i < 12; i++) {
                                                    var ang = (i / 12) * Math.PI * 2
                                                    var inner = (i % 3 === 0) ? r - 4 : r - 2.4
                                                    ctx.beginPath()
                                                    ctx.moveTo(cx + Math.cos(ang) * inner, cy + Math.sin(ang) * inner)
                                                    ctx.lineTo(cx + Math.cos(ang) * r, cy + Math.sin(ang) * r)
                                                    ctx.strokeStyle = (i % 3 === 0) ? accentCol : mutedCol
                                                    ctx.lineWidth = (i % 3 === 0) ? 1.6 : 1.0
                                                    ctx.stroke()
                                                }

                                                ctx.beginPath()
                                                ctx.moveTo(cx, cy)
                                                ctx.lineTo(cx + 6, cy - 6)
                                                ctx.strokeStyle = accentCol
                                                ctx.lineWidth = 2.0
                                                ctx.lineCap = "round"
                                                ctx.stroke()
                                            }
                                            ctx.restore()
                                        }
                                    }

                                    Column {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Text {
                                            text: visCard.modelData.name || ""
                                            color: theme ? theme.text : "#FAF3EE"
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            width: parent.width
                                            text: visCard.modelData.description || ""
                                            color: theme ? theme.muted : "#A8958E"
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 16
                                        Layout.preferredHeight: 16
                                        radius: 8
                                        color: visCard.selected ? (theme ? theme.accent : "#FF5A3D") : "transparent"
                                        border.width: visCard.selected ? 0 : 1.5
                                        border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.2)

                                        Rectangle {
                                            visible: visCard.selected
                                            anchors.centerIn: parent
                                            width: 6
                                            height: 6
                                            radius: 3
                                            color: "#FFFFFF"
                                        }
                                    }
                                }

                                MouseArea {
                                    id: visMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (typeof audio !== "undefined" && audio)
                                            audio.playClick("toggle")
                                        if (typeof themeMgr !== "undefined" && themeMgr)
                                            themeMgr.setVisualizer(visCard.modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
