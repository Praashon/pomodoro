import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Controls.impl

Item {
    id: root

    property url iconSource: ""
    property string iconName: ""
    property int iconSize: 18
    property int buttonSize: 40
    property real radius: buttonSize / 2
    property color bgColor: "transparent"
    property color hoverBgColor: Qt.rgba(1, 1, 1, 0.08)
    property color activeBgColor: Qt.rgba(1, 1, 1, 0.14)
    property color borderColor: "transparent"
    property color hoverBorderColor: Qt.rgba(1, 1, 1, 0.18)
    property color iconColor: "#FAF3EE"
    property color activeIconColor: iconColor
    property color tooltipBg: "#1F1818"
    property color tooltipTextColor: "#FAF3EE"
    property color tooltipBorderColor: Qt.rgba(1, 1, 1, 0.12)
    property bool active: false
    property string tooltipText: ""
    property string clickSound: "tap"
    property bool reducedMotion: false
    property bool badgeVisible: false
    property color badgeColor: "#FF5A3D"
    property string labelText: ""

    readonly property bool hovered: mouseArea.containsMouse
    readonly property bool pressed: mouseArea.pressed
    readonly property url resolvedIconSource: {
        if (root.iconSource.toString().length > 0)
            return root.iconSource
        if (root.iconName.length > 0 && typeof appCtrl !== "undefined" && appCtrl)
            return appCtrl.iconBaseUrl + root.iconName + ".svg"
        return ""
    }

    signal clicked()
    signal pressStarted()
    signal pressReleased()

    implicitWidth: root.labelText.length > 0 ? Math.max(root.buttonSize, contentRow.implicitWidth + 24) : root.buttonSize
    implicitHeight: root.buttonSize
    width: implicitWidth
    height: implicitHeight

    opacity: root.enabled ? 1.0 : 0.36
    Behavior on opacity {
        NumberAnimation { duration: root.reducedMotion ? 0 : 180 }
    }

    scale: !root.enabled ? 1.0 : (mouseArea.pressed ? 0.92 : (mouseArea.containsMouse ? 1.04 : 1.0))
    Behavior on scale {
        enabled: !root.reducedMotion
        SpringAnimation {
            spring: 5.8
            damping: 0.42
            epsilon: 0.002
        }
    }

    Rectangle {
        id: background
        anchors.fill: parent
        radius: root.radius
        clip: true
        color: {
            if (!root.enabled)
                return root.bgColor
            if (root.active)
                return root.activeBgColor
            if (mouseArea.containsMouse)
                return root.hoverBgColor
            return root.bgColor
        }
        border.width: 1
        border.color: {
            if (!root.enabled)
                return root.borderColor
            if (root.active || mouseArea.containsMouse)
                return root.hoverBorderColor
            return root.borderColor
        }

        Behavior on color {
            ColorAnimation { duration: root.reducedMotion ? 0 : 160 }
        }
        Behavior on border.color {
            ColorAnimation { duration: root.reducedMotion ? 0 : 160 }
        }

        // Subtle inner top-edge rim specular highlight (strictly inset within flat top edge)
        Rectangle {
            visible: background.width > root.radius * 2 + 8
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: root.radius
            anchors.rightMargin: root.radius
            anchors.topMargin: 1
            height: 1
            color: Qt.rgba(1, 1, 1, root.active ? 0.14 : (mouseArea.containsMouse ? 0.10 : 0.0))
            Behavior on color {
                ColorAnimation { duration: root.reducedMotion ? 0 : 160 }
            }
        }

        // Tactile radial tap ripple
        Rectangle {
            id: ripple
            property real cx: background.width / 2
            property real cy: background.height / 2
            property real maxRadius: Math.max(background.width, background.height) * 1.15
            x: cx - width / 2
            y: cy - height / 2
            width: 0
            height: width
            radius: width / 2
            color: root.active ? root.activeIconColor : root.iconColor
            opacity: 0

            ParallelAnimation {
                id: rippleAnim
                NumberAnimation {
                    target: ripple
                    property: "width"
                    from: 4
                    to: ripple.maxRadius * 2
                    duration: 320
                    easing.type: Easing.OutQuint
                }
                SequentialAnimation {
                    NumberAnimation {
                        target: ripple
                        property: "opacity"
                        from: 0.24
                        to: 0.0
                        duration: 340
                        easing.type: Easing.OutQuad
                    }
                }
            }
        }
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: root.labelText.length > 0 && root.resolvedIconSource.toString().length > 0 ? 7 : 0

        Item {
            width: root.iconSize
            height: root.iconSize
            anchors.verticalCenter: parent.verticalCenter
            visible: root.resolvedIconSource.toString().length > 0

            ColorImage {
                anchors.fill: parent
                source: root.resolvedIconSource
                sourceSize.width: root.iconSize * 2
                sourceSize.height: root.iconSize * 2
                smooth: true
                mipmap: true
                color: root.active ? root.activeIconColor : root.iconColor

                Behavior on color {
                    ColorAnimation { duration: root.reducedMotion ? 0 : 200 }
                }
            }
        }

        Text {
            visible: root.labelText.length > 0
            text: root.labelText
            anchors.verticalCenter: parent.verticalCenter
            color: root.active ? root.activeIconColor : root.iconColor
            font.pixelSize: 13
            font.weight: Font.Medium
            Behavior on color {
                ColorAnimation { duration: root.reducedMotion ? 0 : 200 }
            }
        }
    }

    // Small status badge dot (e.g. muted or active filter)
    Rectangle {
        visible: root.badgeVisible
        width: 7
        height: 7
        radius: 3.5
        color: root.badgeColor
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 5
        anchors.rightMargin: 5
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

        onPressed: function(mouse) {
            if (!root.reducedMotion) {
                ripple.cx = mouse.x
                ripple.cy = mouse.y
                rippleAnim.restart()
            }
            root.pressStarted()
        }

        onReleased: {
            root.pressReleased()
        }

        onClicked: {
            if (root.clickSound.length > 0 && typeof audio !== "undefined" && audio) {
                audio.playClick(root.clickSound)
            }
            root.clicked()
        }
    }

    ToolTip {
        visible: mouseArea.containsMouse && root.tooltipText.length > 0 && !mouseArea.pressed
        delay: 460
        timeout: 2600
        text: root.tooltipText
        y: -implicitHeight - 8

        contentItem: Text {
            text: root.tooltipText
            color: root.tooltipTextColor
            font.pixelSize: 11
            font.weight: Font.Medium
        }

        background: Rectangle {
            color: root.tooltipBg
            border.color: root.tooltipBorderColor
            border.width: 1
            radius: 7
            implicitWidth: contentItem ? contentItem.implicitWidth + 16 : 60
            implicitHeight: 26
        }
    }
}
