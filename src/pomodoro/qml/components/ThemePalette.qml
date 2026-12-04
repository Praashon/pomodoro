import QtQuick

QtObject {
    id: palette

    // Internal safe accessors for root context objects (themeMgr, engine)
    readonly property var _theme: (typeof themeMgr !== "undefined" && themeMgr && themeMgr.currentTheme)
                                  ? themeMgr.currentTheme
                                  : ({})
    readonly property string _phase: (typeof engine !== "undefined" && engine && engine.phase)
                                     ? engine.phase
                                     : "focus"
    readonly property bool _reducedMotion: (typeof engine !== "undefined" && engine && engine.reducedMotion)
                                           ? true
                                           : false
    readonly property int _transitionDuration: _reducedMotion ? 160 : 680

    function _pickColor(key, fallback) {
        if (_theme && _theme[key] !== undefined && _theme[key] !== null && _theme[key] !== "") {
            return _theme[key]
        }
        return fallback
    }

    function _withAlpha(col, alpha) {
        var c = Qt.color(col)
        return Qt.rgba(c.r, c.g, c.b, alpha)
    }

    readonly property bool isDark: (_theme && _theme.isDark !== undefined)
                                   ? Boolean(_theme.isDark)
                                   : true

    // Phase-specific canonical palette colors
    property color focusColor: _pickColor("focus", "#FF5A3D")
    Behavior on focusColor {
        ColorAnimation { duration: palette._transitionDuration; easing.type: Easing.InOutCubic }
    }

    property color shortBreakColor: _pickColor("shortBreak", "#34D399")
    Behavior on shortBreakColor {
        ColorAnimation { duration: palette._transitionDuration; easing.type: Easing.InOutCubic }
    }

    property color longBreakColor: _pickColor("longBreak", "#60A5FA")
    Behavior on longBreakColor {
        ColorAnimation { duration: palette._transitionDuration; easing.type: Easing.InOutCubic }
    }

    // Core architectural surfaces & typography
    property color bg: _pickColor("bg", "#141010")
    Behavior on bg {
        ColorAnimation { duration: palette._transitionDuration; easing.type: Easing.InOutCubic }
    }

    property color surface: _pickColor("surface", "#1F1818")
    Behavior on surface {
        ColorAnimation { duration: palette._transitionDuration; easing.type: Easing.InOutCubic }
    }

    property color elev: _pickColor("elev", "#2B2120")
    Behavior on elev {
        ColorAnimation { duration: palette._transitionDuration; easing.type: Easing.InOutCubic }
    }

    property color text: _pickColor("text", "#FAF3EE")
    Behavior on text {
        ColorAnimation { duration: palette._transitionDuration; easing.type: Easing.InOutCubic }
    }

    property color muted: _pickColor("muted", "#A8958E")
    Behavior on muted {
        ColorAnimation { duration: palette._transitionDuration; easing.type: Easing.InOutCubic }
    }

    property color track: _pickColor("track", "#332726")
    Behavior on track {
        ColorAnimation { duration: palette._transitionDuration; easing.type: Easing.InOutCubic }
    }

    property color hairline: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.10)
    Behavior on hairline {
        ColorAnimation { duration: palette._transitionDuration; easing.type: Easing.InOutCubic }
    }

    // Active phase-reactive accent & optical glow
    property color accent: {
        if (_phase === "short_break") return _pickColor("shortBreak", "#34D399")
        if (_phase === "long_break") return _pickColor("longBreak", "#60A5FA")
        return _pickColor("focus", "#FF5A3D")
    }
    Behavior on accent {
        ColorAnimation { duration: palette._transitionDuration; easing.type: Easing.InOutCubic }
    }

    property color accentGlow: {
        if (_phase === "short_break") {
            return _withAlpha(_pickColor("shortBreak", "#34D399"), isDark ? 0.42 : 0.28)
        }
        if (_phase === "long_break") {
            return _withAlpha(_pickColor("longBreak", "#60A5FA"), isDark ? 0.42 : 0.28)
        }
        var explicitGlow = _theme ? _theme["focusGlow"] : null
        if (explicitGlow !== undefined && explicitGlow !== null && explicitGlow !== "") {
            return explicitGlow
        }
        return _withAlpha(_pickColor("focus", "#FF5A3D"), isDark ? 0.42 : 0.28)
    }
    Behavior on accentGlow {
        ColorAnimation { duration: palette._transitionDuration; easing.type: Easing.InOutCubic }
    }
}
