import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Controls.impl

Item {
    id: root

    property var theme
    property string taskText: ""
    property string tagText: "Focus"
    property bool reducedMotion: false
    property bool editing: false

    readonly property var tagOptions: ["Focus", "Code", "Write", "Study", "Design", "Admin"]
    property string draftTag: tagText

    signal taskSubmitted(string task, string tag)

    implicitWidth: editing ? 344 : Math.min(344, Math.max(190, displayRow.implicitWidth + 28))
    implicitHeight: editing ? 78 : 34
    width: implicitWidth
    height: implicitHeight

    Behavior on implicitWidth {
        enabled: !root.reducedMotion
        NumberAnimation { duration: 240; easing.type: Easing.OutQuint }
    }
    Behavior on implicitHeight {
        enabled: !root.reducedMotion
        NumberAnimation { duration: 240; easing.type: Easing.OutQuint }
    }

    function beginEdit() {
        draftTag = root.tagText && root.tagText.length > 0 ? root.tagText : "Focus"
        taskInput.text = root.taskText
        editing = true
        taskInput.forceActiveFocus()
        taskInput.selectAll()
        if (typeof audio !== "undefined" && audio)
            audio.playClick("tap")
    }

    function commitEdit() {
        var cleaned = taskInput.text.trim()
        editing = false
        taskInput.focus = false
        root.taskSubmitted(cleaned, draftTag)
        if (typeof audio !== "undefined" && audio)
            audio.playClick("tap")
    }

    function cancelEdit() {
        editing = false
        taskInput.focus = false
    }

    Rectangle {
        id: container
        anchors.fill: parent
        radius: root.editing ? 16 : 17
        color: root.editing
               ? (theme ? theme.elev : "#282020")
               : (displayMouse.containsMouse
                  ? (theme ? theme.elev : "#282020")
                  : (theme ? Qt.rgba(theme.surface.r, theme.surface.g, theme.surface.b, 0.72) : "#1F1818"))
        border.width: 1
        border.color: root.editing
                      ? (theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.55) : "#FF5A3D")
                      : (displayMouse.containsMouse
                         ? (theme ? Qt.rgba(theme.text.r, theme.text.g, theme.text.b, 0.16) : "#444")
                         : (theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.08)))

        Behavior on color { ColorAnimation { duration: root.reducedMotion ? 0 : 180 } }
        Behavior on border.color { ColorAnimation { duration: root.reducedMotion ? 0 : 180 } }

        // Display state
        Item {
            anchors.fill: parent
            visible: !root.editing

            Row {
                id: displayRow
                anchors.centerIn: parent
                spacing: 8

                Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme ? theme.accent : "#FF5A3D"
                    opacity: root.taskText.length > 0 ? 1.0 : 0.45
                }

                Text {
                    visible: root.taskText.length > 0 && root.tagText.length > 0
                    text: root.tagText
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme ? theme.muted : "#A8958E"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.4
                }

                Rectangle {
                    visible: root.taskText.length > 0 && root.tagText.length > 0
                    width: 1
                    height: 11
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.12)
                }

                Text {
                    id: taskLabel
                    text: root.taskText.length > 0 ? root.taskText : "Add a focus intention"
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.taskText.length > 0
                           ? (theme ? theme.text : "#FAF3EE")
                           : (theme ? theme.muted : "#A8958E")
                    font.pixelSize: 13
                    font.weight: root.taskText.length > 0 ? Font.Medium : Font.Normal
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    width: Math.min(implicitWidth, 224)
                }
            }

            MouseArea {
                id: displayMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.beginEdit()
            }
        }

        // Inline edit state
        Column {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            anchors.topMargin: 7
            anchors.bottomMargin: 7
            spacing: 7
            visible: root.editing

            Row {
                width: parent.width
                height: 28
                spacing: 6

                ColorImage {
                    width: 14
                    height: 14
                    anchors.verticalCenter: parent.verticalCenter
                    source: (typeof appCtrl !== "undefined" && appCtrl) ? (appCtrl.iconBaseUrl + "task.svg") : ""
                    sourceSize.width: 28
                    sourceSize.height: 28
                    smooth: true
                    color: theme ? theme.accent : "#FF5A3D"
                }

                TextInput {
                    id: taskInput
                    width: parent.width - 54
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme ? theme.text : "#FAF3EE"
                    selectionColor: theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.35) : "#44FF5A3D"
                    selectedTextColor: theme ? theme.text : "#FAF3EE"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    clip: true
                    maximumLength: 72
                    selectByMouse: true

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "What are you working on?"
                        color: theme ? theme.muted : "#A8958E"
                        font.pixelSize: 13
                        opacity: 0.65
                        visible: taskInput.text.length === 0
                    }

                    Keys.onReturnPressed: root.commitEdit()
                    Keys.onEnterPressed: root.commitEdit()
                    Keys.onEscapePressed: function(event) {
                        event.accepted = true
                        root.cancelEdit()
                    }
                }

                IconButton {
                    iconName: "check"
                    iconSize: 14
                    buttonSize: 26
                    radius: 13
                    anchors.verticalCenter: parent.verticalCenter
                    bgColor: theme ? theme.accent : "#FF5A3D"
                    hoverBgColor: theme ? Qt.lighter(theme.accent, 1.08) : "#FF7055"
                    borderColor: "transparent"
                    hoverBorderColor: "transparent"
                    iconColor: "#FFFFFF"
                    clickSound: ""
                    reducedMotion: root.reducedMotion
                    onClicked: root.commitEdit()
                }
            }

            // Quick tag chips row
            Row {
                width: parent.width
                spacing: 5

                Repeater {
                    model: root.tagOptions

                    Rectangle {
                        id: tagChip
                        required property string modelData
                        readonly property bool selected: root.draftTag === modelData
                        width: chipText.implicitWidth + 14
                        height: 22
                        radius: 11
                        color: selected
                               ? (theme ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.22) : "#33FF5A3D")
                               : "transparent"
                        border.width: 1
                        border.color: selected
                                      ? (theme ? theme.accent : "#FF5A3D")
                                      : (theme ? theme.hairline : Qt.rgba(1, 1, 1, 0.1))

                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            text: tagChip.modelData
                            font.pixelSize: 11
                            font.weight: tagChip.selected ? Font.DemiBold : Font.Normal
                            color: tagChip.selected
                                   ? (theme ? theme.text : "#FAF3EE")
                                   : (theme ? theme.muted : "#A8958E")
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.draftTag = tagChip.modelData
                                if (typeof audio !== "undefined" && audio)
                                    audio.playClick("tap")
                                taskInput.forceActiveFocus()
                            }
                        }
                    }
                }
            }
        }
    }
}
