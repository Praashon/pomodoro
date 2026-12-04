import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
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

    // Inline reusable tactile switch component
    component StudioSwitch: Item {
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

    // Inline custom slim studio slider component
    component StudioSliderRow: ColumnLayout {
        id: sRow
        property string title: ""
        property string subtitle: ""
        property real value: 0.0
        property bool showActiveDot: true
        signal moved(real newValue)

        Layout.fillWidth: true
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                visible: sRow.showActiveDot
                width: 6
                height: 6
                radius: 3
                color: sRow.value > 0.01
                       ? (theme ? theme.accent : "#FF5A3D")
                       : (theme ? theme.track : "#332726")
                Behavior on color { ColorAnimation { duration: 160 } }
            }

            Text {
                text: sRow.title
                color: theme ? theme.text : "#FAF3EE"
                font.pixelSize: 13
                font.weight: Font.Medium
            }

            Text {
                visible: sRow.subtitle.length > 0
                text: sRow.subtitle
                color: theme ? theme.muted : "#A8958E"
                font.pixelSize: 11
            }

            Item { Layout.fillWidth: true }

            Text {
                text: Math.round(sRow.value * 100) + "%"
                color: sRow.value > 0.01
                       ? (theme ? theme.text : "#FAF3EE")
                       : (theme ? theme.muted : "#A8958E")
                font.pixelSize: 12
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
            }
        }

        Slider {
            id: sliderCtrl
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            from: 0.0
            to: 1.0
            stepSize: 0.01
            value: sRow.value
            onMoved: sRow.moved(value)

            background: Item {
                x: sliderCtrl.leftPadding
                y: sliderCtrl.topPadding + sliderCtrl.availableHeight / 2 - 2.5
                width: sliderCtrl.availableWidth
                height: 5

                Rectangle {
                    anchors.fill: parent
                    radius: 2.5
                    color: theme ? theme.track : "#332726"
                }

                Rectangle {
                    width: sliderCtrl.visualPosition * parent.width
                    height: parent.height
                    radius: 2.5
                    color: theme ? theme.accent : "#FF5A3D"
                }
            }

            handle: Rectangle {
                x: sliderCtrl.leftPadding + sliderCtrl.visualPosition * (sliderCtrl.availableWidth - width)
                y: sliderCtrl.topPadding + sliderCtrl.availableHeight / 2 - height / 2
                width: 15
                height: 15
                radius: 7.5
                color: "#FFFFFF"
                border.width: 2
                border.color: sliderCtrl.value > 0.01
                              ? (theme ? theme.accent : "#FF5A3D")
                              : (theme ? theme.muted : "#A8958E")
                scale: sliderCtrl.pressed ? 1.18 : (sliderCtrl.hovered ? 1.08 : 1.0)
                Behavior on scale {
                    enabled: !root.reducedMotion
                    SpringAnimation { spring: 6.0; damping: 0.45 }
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
                            text: "Soundscape"
                            color: theme ? theme.text : "#FAF3EE"
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: "Chimes, clicks & focus ambience"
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

                    // Master controls card
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: masterCol.implicitHeight + 24
                        radius: 14
                        color: theme ? theme.surface : "#1F1818"
                        border.width: 1
                        border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                        ColumnLayout {
                            id: masterCol
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 12

                            RowLayout {
                                Layout.fillWidth: true
                                Column {
                                    spacing: 1
                                    Text {
                                        text: "Master Mute"
                                        color: theme ? theme.text : "#FAF3EE"
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }
                                    Text {
                                        text: "Silence all audio (shortcut M)"
                                        color: theme ? theme.muted : "#A8958E"
                                        font.pixelSize: 11
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                StudioSwitch {
                                    checked: (typeof audio !== "undefined" && audio) ? audio.muted : false
                                    onToggled: function(val) {
                                        if (typeof audio !== "undefined" && audio)
                                            audio.setMuted(val)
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
                                        text: "Auto-mute on break"
                                        color: theme ? theme.text : "#FAF3EE"
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }
                                    Text {
                                        text: "Fade ambient noise out during rests"
                                        color: theme ? theme.muted : "#A8958E"
                                        font.pixelSize: 11
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                StudioSwitch {
                                    checked: (typeof audio !== "undefined" && audio) ? audio.autoMuteOnBreak : true
                                    onToggled: function(val) {
                                        if (typeof audio !== "undefined" && audio)
                                            audio.setAutoMuteOnBreak(val)
                                    }
                                }
                            }
                        }
                    }

                    // Section 1: Ambient Soundscapes
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        opacity: ((typeof audio !== "undefined" && audio) && audio.muted) ? 0.45 : 1.0
                        Behavior on opacity { NumberAnimation { duration: 180 } }

                        Text {
                            text: "AMBIENT MIXER"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: ambientCol.implicitHeight + 28
                            radius: 14
                            color: theme ? theme.surface : "#1F1818"
                            border.width: 1
                            border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                            ColumnLayout {
                                id: ambientCol
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 12

                                StudioSliderRow {
                                    title: "Brown Noise"
                                    value: (typeof audio !== "undefined" && audio) ? audio.brownVolume : 0.0
                                    onMoved: function(v) {
                                        if (typeof audio !== "undefined" && audio)
                                            audio.setAmbientVolume("brown", v)
                                    }
                                }

                                StudioSliderRow {
                                    title: "Gentle Rain"
                                    value: (typeof audio !== "undefined" && audio) ? audio.rainVolume : 0.0
                                    onMoved: function(v) {
                                        if (typeof audio !== "undefined" && audio)
                                            audio.setAmbientVolume("rain", v)
                                    }
                                }

                                StudioSliderRow {
                                    title: "Warm Lo-Fi Hum"
                                    value: (typeof audio !== "undefined" && audio) ? audio.lofiVolume : 0.0
                                    onMoved: function(v) {
                                        if (typeof audio !== "undefined" && audio)
                                            audio.setAmbientVolume("lofi", v)
                                    }
                                }

                                StudioSliderRow {
                                    title: "Fireplace Crackle"
                                    value: (typeof audio !== "undefined" && audio) ? audio.fireVolume : 0.0
                                    onMoved: function(v) {
                                        if (typeof audio !== "undefined" && audio)
                                            audio.setAmbientVolume("fire", v)
                                    }
                                }
                            }
                        }
                    }

                    // Section 2: Completion Chime
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "COMPLETION CHIME"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 7

                            Repeater {
                                model: (typeof audio !== "undefined" && audio) ? audio.chimes : []

                                Rectangle {
                                    id: chimeRow
                                    required property var modelData
                                    readonly property bool selected: (typeof audio !== "undefined" && audio) && audio.chimeId === modelData.id

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 44
                                    radius: 12
                                    color: selected
                                           ? (theme ? theme.elev : "#271F1F")
                                           : (theme ? theme.surface : "#1F1818")
                                    border.width: selected ? 1.5 : 1
                                    border.color: selected
                                                  ? (theme ? theme.accent : "#FF5A3D")
                                                  : (theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08))

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (typeof audio !== "undefined" && audio) {
                                                audio.playClick("tap")
                                                audio.setChime(chimeRow.modelData.id)
                                            }
                                        }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 8
                                        spacing: 10

                                        Rectangle {
                                            width: 8
                                            height: 8
                                            radius: 4
                                            color: chimeRow.selected
                                                   ? (theme ? theme.accent : "#FF5A3D")
                                                   : (theme ? theme.track : "#332726")
                                        }

                                        Text {
                                            text: chimeRow.modelData.name || ""
                                            color: theme ? theme.text : "#FAF3EE"
                                            font.pixelSize: 13
                                            font.weight: chimeRow.selected ? Font.DemiBold : Font.Normal
                                        }

                                        Item { Layout.fillWidth: true }

                                        IconButton {
                                            iconName: "play"
                                            iconSize: 13
                                            buttonSize: 30
                                            radius: 15
                                            bgColor: theme ? theme.bg : "#141010"
                                            hoverBgColor: theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.22) : "#33FF5A3D"
                                            borderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)
                                            hoverBorderColor: theme ? theme.accent : "#FF5A3D"
                                            iconColor: theme ? theme.text : "#FAF3EE"
                                            tooltipBg: theme ? theme.elev : "#241C1C"
                                            tooltipTextColor: theme ? theme.text : "#FAF3EE"
                                            tooltipBorderColor: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1)
                                            tooltipText: "Preview"
                                            clickSound: ""
                                            reducedMotion: root.reducedMotion
                                            onClicked: {
                                                if (typeof audio !== "undefined" && audio)
                                                    audio.playChime(chimeRow.modelData.id)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: chimeVolCol.implicitHeight + 22
                            radius: 12
                            color: theme ? theme.surface : "#1F1818"
                            border.width: 1
                            border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                            ColumnLayout {
                                id: chimeVolCol
                                anchors.fill: parent
                                anchors.margins: 12
                                StudioSliderRow {
                                    title: "Chime Volume"
                                    showActiveDot: false
                                    value: (typeof audio !== "undefined" && audio) ? audio.chimeVolume : 0.8
                                    onMoved: function(v) {
                                        if (typeof audio !== "undefined" && audio)
                                            audio.setChimeVolume(v)
                                    }
                                }
                            }
                        }
                    }

                    // Section 3: Tactile Feedback & Escapement
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "TACTILE & CLOCKWORK"
                            color: theme ? theme.muted : "#A8958E"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: tactileCol.implicitHeight + 26
                            radius: 14
                            color: theme ? theme.surface : "#1F1818"
                            border.width: 1
                            border.color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)

                            ColumnLayout {
                                id: tactileCol
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 12

                                RowLayout {
                                    Layout.fillWidth: true
                                    Column {
                                        spacing: 1
                                        Text {
                                            text: "Interface clicks"
                                            color: theme ? theme.text : "#FAF3EE"
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                        }
                                        Text {
                                            text: "Subtle acoustic feedback on controls"
                                            color: theme ? theme.muted : "#A8958E"
                                            font.pixelSize: 11
                                        }
                                    }
                                    Item { Layout.fillWidth: true }
                                    StudioSwitch {
                                        checked: (typeof audio !== "undefined" && audio) ? audio.sfxEnabled : true
                                        onToggled: function(val) {
                                            if (typeof audio !== "undefined" && audio)
                                                audio.setSfxEnabled(val)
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
                                            text: "Escapement tick"
                                            color: theme ? theme.text : "#FAF3EE"
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                        }
                                        Text {
                                            text: "Soft mechanical pulse every second"
                                            color: theme ? theme.muted : "#A8958E"
                                            font.pixelSize: 11
                                        }
                                    }
                                    Item { Layout.fillWidth: true }
                                    StudioSwitch {
                                        checked: (typeof audio !== "undefined" && audio) ? audio.tickEnabled : false
                                        onToggled: function(val) {
                                            if (typeof audio !== "undefined" && audio)
                                                audio.setTickEnabled(val)
                                        }
                                    }
                                }

                                StudioSliderRow {
                                    visible: (typeof audio !== "undefined" && audio) ? audio.tickEnabled : false
                                    title: "Tick Volume"
                                    showActiveDot: false
                                    value: (typeof audio !== "undefined" && audio) ? audio.tickVolume : 0.35
                                    onMoved: function(v) {
                                        if (typeof audio !== "undefined" && audio)
                                            audio.setTickVolume(v)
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
