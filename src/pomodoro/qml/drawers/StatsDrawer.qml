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

    property string exportStatus: ""

    signal closeRequested()

    readonly property real panelWidth: Math.min(parent ? parent.width - 28 : 376, 376)

    anchors.fill: parent
    visible: isOpen || panelSlide.running || scrimFade.running
    z: 60

    onIsOpenChanged: {
        if (isOpen) {
            if (typeof stats !== "undefined" && stats)
                stats.refresh()
            goalRing.requestPaint()
            weekChart.requestPaint()
        }
    }

    Timer {
        id: exportToastTimer
        interval: 4200
        onTriggered: root.exportStatus = ""
    }

    function runExport(fmt) {
        if (typeof audio !== "undefined" && audio)
            audio.playClick("tap")
        if (typeof stats !== "undefined" && stats) {
            var path = stats.exportData(fmt)
            if (path && path.length > 0) {
                var parts = path.split("/")
                var fname = parts[parts.length - 1]
                root.exportStatus = "Saved " + fname
            } else {
                root.exportStatus = "Export failed"
            }
            exportToastTimer.restart()
        }
    }

    // Dimmed backdrop scrim
    Rectangle {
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

        MouseArea { anchors.fill: parent }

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
                            text: "Statistics"
                            color: theme ? theme.text : "#FAF3EE"
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: "Daily rhythm & focus log"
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

            Flickable {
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
                    spacing: 18

                    // Hero summary card: Daily Goal Ring + Streak / Minutes / Completion
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 118
                        radius: 15
                        color: theme ? theme.surface : "#1F1818"
                        border.width: 1
                        border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 18

                            // Daily goal progress ring
                            Item {
                                Layout.preferredWidth: 86
                                Layout.preferredHeight: 86

                                Canvas {
                                    id: goalRing
                                    anchors.fill: parent
                                    property int completed: (typeof stats !== "undefined" && stats) ? stats.todayCompleted : 0
                                    property int goal: (typeof stats !== "undefined" && stats) ? Math.max(1, stats.dailyGoal) : 8
                                    property color accentCol: theme ? theme.accent : "#FF5A3D"
                                    property color trackCol: theme ? theme.track : "#332726"

                                    onCompletedChanged: requestPaint()
                                    onGoalChanged: requestPaint()
                                    onAccentColChanged: requestPaint()
                                    onTrackColChanged: requestPaint()

                                    onPaint: {
                                        if (width <= 0 || height <= 0) return
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        ctx.save()
                                        var cx = width / 2
                                        var cy = height / 2
                                        var r = (Math.min(width, height) / 2) - 6
                                        var frac = Math.min(1.0, completed / Math.max(1, goal))

                                        // Track ring
                                        ctx.beginPath()
                                        ctx.arc(cx, cy, r, 0, Math.PI * 2)
                                        ctx.strokeStyle = trackCol
                                        ctx.lineWidth = 6
                                        ctx.stroke()

                                        // Progress arc
                                        if (frac > 0.005) {
                                            ctx.beginPath()
                                            ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * frac)
                                            ctx.strokeStyle = accentCol
                                            ctx.lineWidth = 6
                                            ctx.lineCap = "round"
                                            ctx.stroke()
                                        }
                                        ctx.restore()
                                    }
                                }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: -1
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: ((typeof stats !== "undefined" && stats) ? stats.todayCompleted : 0) + "/" + ((typeof stats !== "undefined" && stats) ? stats.dailyGoal : 8)
                                        color: theme ? theme.text : "#FAF3EE"
                                        font.pixelSize: 16
                                        font.weight: Font.DemiBold
                                        font.features: ({ "tnum": 1 })
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: "goal"
                                        color: theme ? theme.muted : "#A8958E"
                                        font.pixelSize: 10
                                    }
                                }
                            }

                            // Right metrics stack
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 7

                                // Streak
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    ColorImage {
                                        width: 15
                                        height: 15
                                        source: (typeof appCtrl !== "undefined" && appCtrl) ? (appCtrl.iconBaseUrl + "flame.svg") : ""
                                        sourceSize.width: 30
                                        sourceSize.height: 30
                                        smooth: true
                                        color: theme ? theme.accent : "#FF5A3D"
                                    }

                                    Text {
                                        text: "Streak"
                                        color: theme ? theme.muted : "#A8958E"
                                        font.pixelSize: 12
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        property int days: (typeof stats !== "undefined" && stats) ? stats.streakDays : 0
                                        text: days + (days === 1 ? " day" : " days")
                                        color: theme ? theme.text : "#FAF3EE"
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        font.features: ({ "tnum": 1 })
                                    }
                                }

                                // Focus time today
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: "Focused today"
                                        color: theme ? theme.muted : "#A8958E"
                                        font.pixelSize: 12
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        property int mins: (typeof stats !== "undefined" && stats) ? stats.todayFocusMinutes : 0
                                        text: mins >= 60 ? (Math.floor(mins / 60) + "h " + (mins % 60) + "m") : (mins + "m")
                                        color: theme ? theme.text : "#FAF3EE"
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        font.features: ({ "tnum": 1 })
                                    }
                                }

                                // Completion rate
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: "Completion"
                                        color: theme ? theme.muted : "#A8958E"
                                        font.pixelSize: 12
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: ((typeof stats !== "undefined" && stats) ? stats.completionRate : 0) + "%"
                                        color: theme ? theme.text : "#FAF3EE"
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        font.features: ({ "tnum": 1 })
                                    }
                                }
                            }
                        }
                    }

                    // 7-Day Focus Minutes Chart
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 9

                        Text {
                            text: "PAST 7 DAYS"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 160
                            radius: 14
                            color: theme ? theme.surface : "#1F1818"
                            border.width: 1
                            border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                            Canvas {
                                id: weekChart
                                anchors.fill: parent
                                anchors.margins: 14

                                property var series: (typeof stats !== "undefined" && stats) ? stats.weekSeries : []
                                property color accentCol: theme ? theme.accent : "#FF5A3D"
                                property color trackCol: theme ? theme.track : "#332726"
                                property color textCol: theme ? theme.text : "#FAF3EE"
                                property color mutedCol: theme ? theme.muted : "#A8958E"
                                property color hairlineCol: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                                onSeriesChanged: requestPaint()
                                onAccentColChanged: requestPaint()
                                onTrackColChanged: requestPaint()
                                onTextColChanged: requestPaint()

                                onPaint: {
                                    if (width <= 0 || height <= 0) return
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    ctx.save()

                                    var items = series && series.length > 0 ? series : []
                                    var count = Math.max(7, items.length)
                                    var maxMins = 25
                                    for (var i = 0; i < items.length; i++) {
                                        var m = items[i].minutes || 0
                                        if (m > maxMins) maxMins = m
                                    }

                                    var topPad = 18
                                    var bottomPad = 24
                                    var chartH = Math.max(20, height - topPad - bottomPad)
                                    var baseY = topPad + chartH

                                    // Subtle mid & baseline guides
                                    ctx.strokeStyle = hairlineCol
                                    ctx.lineWidth = 1
                                    ctx.beginPath()
                                    ctx.moveTo(0, baseY)
                                    ctx.lineTo(width, baseY)
                                    ctx.stroke()

                                    var slotW = width / count
                                    var barW = Math.min(24, Math.max(12, slotW * 0.46))

                                    for (var j = 0; j < items.length; j++) {
                                        var item = items[j]
                                        var mins = item.minutes || 0
                                        var isToday = !!item.isToday
                                        var label = item.label || ""

                                        var cx = j * slotW + slotW / 2
                                        var bx = cx - barW / 2
                                        var bh = mins > 0 ? Math.max(8, (mins / maxMins) * chartH) : 4
                                        var by = baseY - bh
                                        var r = Math.min(barW / 2, bh / 2, 6)

                                        // Rounded top bar
                                        ctx.beginPath()
                                        ctx.moveTo(bx, baseY)
                                        ctx.lineTo(bx, by + r)
                                        ctx.quadraticCurveTo(bx, by, bx + r, by)
                                        ctx.lineTo(bx + barW - r, by)
                                        ctx.quadraticCurveTo(bx + barW, by, bx + barW, by + r)
                                        ctx.lineTo(bx + barW, baseY)
                                        ctx.closePath()

                                        if (mins <= 0) {
                                            ctx.fillStyle = trackCol
                                        } else if (isToday) {
                                            ctx.fillStyle = accentCol
                                        } else {
                                            ctx.fillStyle = Qt.rgba(accentCol.r, accentCol.g, accentCol.b, 0.42)
                                        }
                                        ctx.fill()

                                        // Minute value above bar
                                        if (mins > 0) {
                                            ctx.fillStyle = isToday ? textCol : mutedCol
                                            ctx.font = "600 10px sans-serif"
                                            ctx.textAlign = "center"
                                            ctx.fillText(String(mins), cx, by - 5)
                                        }

                                        // Day label below baseline
                                        ctx.fillStyle = isToday ? textCol : mutedCol
                                        ctx.font = (isToday ? "600 " : "400 ") + "10.5px sans-serif"
                                        ctx.textAlign = "center"
                                        ctx.fillText(label, cx, height - 4)
                                    }

                                    ctx.restore()
                                }
                            }
                        }
                    }

                    // Tag breakdown (only shown when tags exist)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 9
                        visible: (typeof stats !== "undefined" && stats) && stats.tagBreakdown && stats.tagBreakdown.length > 0

                        Text {
                            text: "BY TAG"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 7

                            Repeater {
                                model: (typeof stats !== "undefined" && stats) ? stats.tagBreakdown : []

                                Rectangle {
                                    required property var modelData
                                    width: tagFlowRow.implicitWidth + 18
                                    height: 28
                                    radius: 14
                                    color: theme ? theme.surface : "#1F1818"
                                    border.width: 1
                                    border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                                    Row {
                                        id: tagFlowRow
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Rectangle {
                                            width: 6; height: 6; radius: 3
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: theme ? theme.accent : "#FF5A3D"
                                        }
                                        Text {
                                            text: modelData.tag || "Focus"
                                            color: theme ? theme.text : "#FAF3EE"
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }
                                        Text {
                                            text: (modelData.minutes || 0) + "m"
                                            color: theme ? theme.muted : "#A8958E"
                                            font.pixelSize: 11
                                            font.features: ({ "tnum": 1 })
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Today's sessions timeline
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 9

                        Text {
                            text: "TODAY'S SESSIONS"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: sessionsCol.implicitHeight + 20
                            radius: 14
                            color: theme ? theme.surface : "#1F1818"
                            border.width: 1
                            border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                            ColumnLayout {
                                id: sessionsCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 12
                                spacing: 8

                                Text {
                                    visible: !((typeof stats !== "undefined" && stats) && stats.todaySessions && stats.todaySessions.length > 0)
                                    text: "No sessions logged today yet."
                                    color: theme ? theme.muted : "#A8958E"
                                    font.pixelSize: 12
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 8
                                    Layout.bottomMargin: 8
                                }

                                Repeater {
                                    model: (typeof stats !== "undefined" && stats) ? stats.todaySessions : []

                                    RowLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 10
                                        opacity: modelData.completed ? 1.0 : 0.55

                                        Text {
                                            text: modelData.time || ""
                                            color: theme ? theme.muted : "#A8958E"
                                            font.pixelSize: 11
                                            font.features: ({ "tnum": 1 })
                                            Layout.preferredWidth: 38
                                        }

                                        Rectangle {
                                            width: 7
                                            height: 7
                                            radius: 3.5
                                            color: {
                                                if (!modelData.completed)
                                                    return theme ? theme.muted : "#A8958E"
                                                if (modelData.phase === "short_break")
                                                    return theme ? theme.shortBreakColor : "#4CC9A6"
                                                if (modelData.phase === "long_break")
                                                    return theme ? theme.longBreakColor : "#7B8CFF"
                                                return theme ? theme.focusColor : "#FF5A3D"
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: {
                                                if (modelData.task && modelData.task.length > 0)
                                                    return modelData.task
                                                if (modelData.phase === "short_break") return "Short Break"
                                                if (modelData.phase === "long_break") return "Long Break"
                                                return "Focus session"
                                            }
                                            color: theme ? theme.text : "#FAF3EE"
                                            font.pixelSize: 13
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: (modelData.minutes || 0) + "m"
                                            color: theme ? theme.muted : "#A8958E"
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            font.features: ({ "tnum": 1 })
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Export history actions
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 9

                        Text {
                            text: "EXPORT"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            IconButton {
                                Layout.fillWidth: true
                                buttonSize: 38
                                radius: 11
                                labelText: "Export JSON"
                                bgColor: theme ? theme.surface : "#1F1818"
                                hoverBgColor: theme ? theme.elev : "#292020"
                                borderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)
                                hoverBorderColor: theme ? theme.accent : "#FF5A3D"
                                iconColor: theme ? theme.text : "#FAF3EE"
                                clickSound: ""
                                reducedMotion: root.reducedMotion
                                onClicked: root.runExport("json")
                            }

                            IconButton {
                                Layout.fillWidth: true
                                buttonSize: 38
                                radius: 11
                                labelText: "Export CSV"
                                bgColor: theme ? theme.surface : "#1F1818"
                                hoverBgColor: theme ? theme.elev : "#292020"
                                borderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)
                                hoverBorderColor: theme ? theme.accent : "#FF5A3D"
                                iconColor: theme ? theme.text : "#FAF3EE"
                                clickSound: ""
                                reducedMotion: root.reducedMotion
                                onClicked: root.runExport("csv")
                            }
                        }

                        // Inline export confirmation toast
                        Rectangle {
                            visible: root.exportStatus.length > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 9
                            color: theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16) : "#22FF5A3D"
                            border.width: 1
                            border.color: theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.42) : "#66FF5A3D"

                            Text {
                                anchors.centerIn: parent
                                text: root.exportStatus
                                color: theme ? theme.text : "#FAF3EE"
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                elide: Text.ElideMiddle
                                width: parent.width - 20
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }
                }
            }
        }
    }
}
