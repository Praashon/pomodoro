import QtQuick
import QtQuick.Controls.Basic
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

    // Inline tactile switch
    component SettingsSwitch: Item {
        id: sw
        property bool checked: false
        signal toggled(bool value)

        implicitWidth: 42
        implicitHeight: 24
        width: implicitWidth
        height: implicitHeight

        Rectangle {
            anchors.fill: parent
            radius: 12
            color: sw.checked
                   ? (theme ? theme.accent : "#FF5A3D")
                   : (theme ? theme.track : "#332726")
            border.width: 1
            border.color: sw.checked ? "transparent" : (theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1))

            Behavior on color { ColorAnimation { duration: root.reducedMotion ? 0 : 180 } }

            Rectangle {
                width: 18
                height: 18
                radius: 9
                y: 3
                x: sw.checked ? (parent.width - width - 3) : 3
                color: "#FFFFFF"

                Behavior on x {
                    enabled: !root.reducedMotion
                    SpringAnimation { spring: 6.2; damping: 0.48 }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (typeof audio !== "undefined" && audio)
                    audio.playClick("toggle")
                sw.toggled(!sw.checked)
            }
        }
    }

    // Inline numeric stepper row
    component StepperRow: RowLayout {
        id: stp
        property string label: ""
        property string unit: "min"
        property int value: 25
        property int minVal: 1
        property int maxVal: 120
        property int step: 1
        signal valueEdited(int newValue)

        Layout.fillWidth: true
        spacing: 8

        Text {
            text: stp.label
            color: theme ? theme.text : "#FAF3EE"
            font.pixelSize: 13
            font.weight: Font.Medium
        }

        Item { Layout.fillWidth: true }

        Row {
            spacing: 6

            Rectangle {
                width: 28
                height: 28
                radius: 8
                color: decMouse.containsMouse
                       ? (theme ? theme.elev : "#2C2323")
                       : (theme ? theme.bg : "#141010")
                border.width: 1
                border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)
                opacity: stp.value > stp.minVal ? 1.0 : 0.35

                Text {
                    anchors.centerIn: parent
                    text: "−"
                    color: theme ? theme.text : "#FAF3EE"
                    font.pixelSize: 15
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: decMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: stp.value > stp.minVal
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (typeof audio !== "undefined" && audio)
                            audio.playClick("tap")
                        stp.valueEdited(Math.max(stp.minVal, stp.value - stp.step))
                    }
                }
            }

            Item {
                width: 56
                height: 28
                Text {
                    anchors.centerIn: parent
                    text: stp.unit.length > 0 ? (stp.value + " " + stp.unit) : String(stp.value)
                    color: theme ? theme.text : "#FAF3EE"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
            }

            Rectangle {
                width: 28
                height: 28
                radius: 8
                color: incMouse.containsMouse
                       ? (theme ? theme.elev : "#2C2323")
                       : (theme ? theme.bg : "#141010")
                border.width: 1
                border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)
                opacity: stp.value < stp.maxVal ? 1.0 : 0.35

                Text {
                    anchors.centerIn: parent
                    text: "+"
                    color: theme ? theme.text : "#FAF3EE"
                    font.pixelSize: 15
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: incMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: stp.value < stp.maxVal
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (typeof audio !== "undefined" && audio)
                            audio.playClick("tap")
                        stp.valueEdited(Math.min(stp.maxVal, stp.value + stp.step))
                    }
                }
            }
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
                            text: "Settings"
                            color: theme ? theme.text : "#FAF3EE"
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: "Cadence, flow & desktop behavior"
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
                    spacing: 20

                    // Section 1: Presets
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "PRESETS"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Repeater {
                                model: [
                                    { id: "classic", name: "Classic", meta: "25 / 5 / 15" },
                                    { id: "deep_work", name: "Deep Work", meta: "50 / 10 / 25" },
                                    { id: "sprint", name: "Sprint", meta: "15 / 3 / 10" }
                                ]

                                Rectangle {
                                    id: presetBtn
                                    required property var modelData
                                    readonly property bool selected: (typeof engine !== "undefined" && engine) && engine.presetName === modelData.id

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 54
                                    radius: 12
                                    color: selected
                                           ? (theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16) : "#28FF5A3D")
                                           : (theme ? theme.surface : "#1F1818")
                                    border.width: selected ? 1.5 : 1
                                    border.color: selected
                                                  ? (theme ? theme.accent : "#FF5A3D")
                                                  : (theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08))

                                    scale: presetMouse.pressed ? 0.96 : 1.0
                                    Behavior on scale {
                                        enabled: !root.reducedMotion
                                        SpringAnimation { spring: 6.0; damping: 0.45 }
                                    }

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 2
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: presetBtn.modelData.name
                                            color: theme ? theme.text : "#FAF3EE"
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: presetBtn.modelData.meta
                                            color: theme ? theme.muted : "#A8958E"
                                            font.pixelSize: 11
                                            font.features: ({ "tnum": 1 })
                                        }
                                    }

                                    MouseArea {
                                        id: presetMouse
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (typeof audio !== "undefined" && audio)
                                                audio.playClick("toggle")
                                            if (typeof engine !== "undefined" && engine)
                                                engine.applyPreset(presetBtn.modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Section 2: Custom Durations & Goal
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "DURATIONS & CYCLE"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: durCol.implicitHeight + 28
                            radius: 14
                            color: theme ? theme.surface : "#1F1818"
                            border.width: 1
                            border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                            ColumnLayout {
                                id: durCol
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 11

                                StepperRow {
                                    label: "Focus"
                                    value: (typeof engine !== "undefined" && engine) ? engine.focusMinutes : 25
                                    minVal: 1
                                    maxVal: 180
                                    onValueEdited: function(v) {
                                        if (typeof engine !== "undefined" && engine)
                                            engine.setCustomDurations(v, engine.shortBreakMinutes, engine.longBreakMinutes, engine.cyclesBeforeLongBreak)
                                    }
                                }

                                StepperRow {
                                    label: "Short Break"
                                    value: (typeof engine !== "undefined" && engine) ? engine.shortBreakMinutes : 5
                                    minVal: 1
                                    maxVal: 60
                                    onValueEdited: function(v) {
                                        if (typeof engine !== "undefined" && engine)
                                            engine.setCustomDurations(engine.focusMinutes, v, engine.longBreakMinutes, engine.cyclesBeforeLongBreak)
                                    }
                                }

                                StepperRow {
                                    label: "Long Break"
                                    value: (typeof engine !== "undefined" && engine) ? engine.longBreakMinutes : 15
                                    minVal: 1
                                    maxVal: 90
                                    onValueEdited: function(v) {
                                        if (typeof engine !== "undefined" && engine)
                                            engine.setCustomDurations(engine.focusMinutes, engine.shortBreakMinutes, v, engine.cyclesBeforeLongBreak)
                                    }
                                }

                                StepperRow {
                                    label: "Long break every"
                                    unit: "runs"
                                    value: (typeof engine !== "undefined" && engine) ? engine.cyclesBeforeLongBreak : 4
                                    minVal: 2
                                    maxVal: 8
                                    onValueEdited: function(v) {
                                        if (typeof engine !== "undefined" && engine)
                                            engine.setCustomDurations(engine.focusMinutes, engine.shortBreakMinutes, engine.longBreakMinutes, v)
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 1
                                    color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.06)
                                }

                                StepperRow {
                                    label: "Daily goal"
                                    unit: "runs"
                                    value: (typeof engine !== "undefined" && engine) ? engine.dailyGoal : 8
                                    minVal: 1
                                    maxVal: 24
                                    onValueEdited: function(v) {
                                        if (typeof engine !== "undefined" && engine)
                                            engine.setPreferences(engine.closeToTray, engine.urgentNotifications, engine.reducedMotion, v)
                                    }
                                }
                            }
                        }
                    }

                    // Section 3: Flow Mode
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 9

                        Text {
                            text: "FLOW MODE"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 40
                            radius: 11
                            color: theme ? theme.surface : "#1F1818"
                            border.width: 1
                            border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                            property bool isStrict: (typeof engine !== "undefined" && engine) && engine.flowMode === "strict"

                            Rectangle {
                                y: 3
                                width: (parent.width - 6) / 2
                                height: parent.height - 6
                                radius: 8
                                x: parent.isStrict ? (parent.width / 2) : 3
                                color: theme ? theme.accent : "#FF5A3D"

                                Behavior on x {
                                    enabled: !root.reducedMotion
                                    SpringAnimation { spring: 5.8; damping: 0.46 }
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                spacing: 0

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Text {
                                        anchors.centerIn: parent
                                        text: "Gentle Overtime"
                                        color: !parent.parent.parent.isStrict ? "#FFFFFF" : (theme ? theme.muted : "#A8958E")
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (typeof audio !== "undefined" && audio)
                                                audio.playClick("toggle")
                                            if (typeof engine !== "undefined" && engine)
                                                engine.setFlowMode("gentle_overtime")
                                        }
                                    }
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Text {
                                        anchors.centerIn: parent
                                        text: "Strict"
                                        color: parent.parent.parent.isStrict ? "#FFFFFF" : (theme ? theme.muted : "#A8958E")
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (typeof audio !== "undefined" && audio)
                                                audio.playClick("toggle")
                                            if (typeof engine !== "undefined" && engine)
                                                engine.setFlowMode("strict")
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 12
                            text: ((typeof engine !== "undefined" && engine) && engine.flowMode === "strict")
                                  ? "Locks pause and skip during focus. Hold 1.5s to abandon and log why."
                                  : "Counts softly past 00:00 so you can finish a thought before breaking."
                        }
                    }

                    // Section 4: Behavior & System
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "BEHAVIOR & DESKTOP"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: behavCol.implicitHeight + 28
                            radius: 14
                            color: theme ? theme.surface : "#1F1818"
                            border.width: 1
                            border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                            ColumnLayout {
                                id: behavCol
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 12

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: "Auto-start breaks"
                                        color: theme ? theme.text : "#FAF3EE"
                                        font.pixelSize: 13
                                    }
                                    Item { Layout.fillWidth: true }
                                    SettingsSwitch {
                                        checked: (typeof engine !== "undefined" && engine) ? engine.autoStartBreak : false
                                        onToggled: function(v) {
                                            if (typeof engine !== "undefined" && engine)
                                                engine.setAutoStart(v, engine.autoStartFocus)
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: "Auto-start focus"
                                        color: theme ? theme.text : "#FAF3EE"
                                        font.pixelSize: 13
                                    }
                                    Item { Layout.fillWidth: true }
                                    SettingsSwitch {
                                        checked: (typeof engine !== "undefined" && engine) ? engine.autoStartFocus : false
                                        onToggled: function(v) {
                                            if (typeof engine !== "undefined" && engine)
                                                engine.setAutoStart(engine.autoStartBreak, v)
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 1
                                    color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.06)
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: "Close to system tray"
                                        color: theme ? theme.text : "#FAF3EE"
                                        font.pixelSize: 13
                                    }
                                    Item { Layout.fillWidth: true }
                                    SettingsSwitch {
                                        checked: (typeof engine !== "undefined" && engine) ? engine.closeToTray : true
                                        onToggled: function(v) {
                                            if (typeof engine !== "undefined" && engine)
                                                engine.setPreferences(v, engine.urgentNotifications, engine.reducedMotion, engine.dailyGoal)
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: "Urgent notifications"
                                        color: theme ? theme.text : "#FAF3EE"
                                        font.pixelSize: 13
                                    }
                                    Item { Layout.fillWidth: true }
                                    SettingsSwitch {
                                        checked: (typeof engine !== "undefined" && engine) ? engine.urgentNotifications : false
                                        onToggled: function(v) {
                                            if (typeof engine !== "undefined" && engine)
                                                engine.setPreferences(engine.closeToTray, v, engine.reducedMotion, engine.dailyGoal)
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: "Reduced motion"
                                        color: theme ? theme.text : "#FAF3EE"
                                        font.pixelSize: 13
                                    }
                                    Item { Layout.fillWidth: true }
                                    SettingsSwitch {
                                        checked: (typeof engine !== "undefined" && engine) ? engine.reducedMotion : false
                                        onToggled: function(v) {
                                            if (typeof engine !== "undefined" && engine)
                                                engine.setPreferences(engine.closeToTray, engine.urgentNotifications, v, engine.dailyGoal)
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 1
                                    color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.06)
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Column {
                                        spacing: 1
                                        Text {
                                            text: "Launch on login"
                                            color: theme ? theme.text : "#FAF3EE"
                                            font.pixelSize: 13
                                        }
                                        Text {
                                            text: "Start quietly in the system tray"
                                            color: theme ? theme.muted : "#A8958E"
                                            font.pixelSize: 11
                                        }
                                    }
                                    Item { Layout.fillWidth: true }
                                    SettingsSwitch {
                                        checked: (typeof appCtrl !== "undefined" && appCtrl) ? appCtrl.autostartEnabled : false
                                        onToggled: function(v) {
                                            if (typeof appCtrl !== "undefined" && appCtrl)
                                                appCtrl.setAutostart(v)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Section 5: Keyboard shortcuts legend
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 9

                        Text {
                            text: "SHORTCUTS"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: keyGrid.implicitHeight + 24
                            radius: 14
                            color: theme ? theme.surface : "#1F1818"
                            border.width: 1
                            border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                            GridLayout {
                                id: keyGrid
                                anchors.fill: parent
                                anchors.margins: 12
                                columns: 2
                                columnSpacing: 14
                                rowSpacing: 8

                                Repeater {
                                    model: [
                                        { k: "Space", d: "Start / Pause" },
                                        { k: "S", d: "Skip phase" },
                                        { k: "R", d: "Reset (idle)" },
                                        { k: "M", d: "Mute audio" },
                                        { k: "Z", d: "Zen mode" },
                                        { k: "P", d: "Mini-timer" },
                                        { k: "1-7", d: "Switch theme" },
                                        { k: "Esc", d: "Close / Exit" }
                                    ]

                                    RowLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 7

                                        Rectangle {
                                            Layout.preferredWidth: Math.max(26, kLbl.implicitWidth + 12)
                                            Layout.preferredHeight: 22
                                            radius: 6
                                            color: theme ? theme.bg : "#141010"
                                            border.width: 1
                                            border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.12)

                                            Text {
                                                id: kLbl
                                                anchors.centerIn: parent
                                                text: modelData.k
                                                color: theme ? theme.text : "#FAF3EE"
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                            }
                                        }

                                        Text {
                                            text: modelData.d
                                            color: theme ? theme.muted : "#A8958E"
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Subtle celebration preview action
                    IconButton {
                        Layout.fillWidth: true
                        buttonSize: 36
                        radius: 11
                        iconName: "sparkle"
                        iconSize: 14
                        labelText: "Preview celebration"
                        bgColor: "transparent"
                        hoverBgColor: theme ? theme.surface : "#1F1818"
                        borderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)
                        hoverBorderColor: theme ? theme.accent : "#FF5A3D"
                        iconColor: theme ? theme.muted : "#A8958E"
                        reducedMotion: root.reducedMotion
                        onClicked: {
                            root.closeRequested()
                            if (typeof appCtrl !== "undefined" && appCtrl)
                                appCtrl.triggerTestCelebration()
                        }
                    }
                }
            }
        }
    }
}
