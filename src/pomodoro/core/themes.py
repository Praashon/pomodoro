"""Curated color themes and visualizer definitions for Pomodoro Pulse."""

from __future__ import annotations

from typing import Any

from PyQt6.QtCore import QObject, pyqtProperty, pyqtSignal, pyqtSlot

from pomodoro.core.config import Config

THEMES: list[dict[str, Any]] = [
    {
        "id": "studio_paper",
        "name": "Studio Paper",
        "tagline": "Warm drafting paper and Braun vermilion",
        "isDark": False,
        "bg": "#F6F4EF",
        "surface": "#FFFFFF",
        "elev": "#ECE8DF",
        "text": "#181715",
        "muted": "#6B675E",
        "focus": "#D64527",
        "focusGlow": "#40D64527",
        "shortBreak": "#2A8465",
        "longBreak": "#2C63B8",
        "track": "#DDD8CE",
    },
    {
        "id": "tomato_ember",
        "name": "Tomato Ember",
        "tagline": "Warm espresso and kiln-fired vermilion",
        "isDark": True,
        "bg": "#141010",
        "surface": "#1E1717",
        "elev": "#2A2020",
        "text": "#FAF3EE",
        "muted": "#A5928B",
        "focus": "#FF5A3D",
        "focusGlow": "#6BFF5A3D",
        "shortBreak": "#4CC38A",
        "longBreak": "#5EA8FF",
        "track": "#332726",
    },
    {
        "id": "matcha_zen",
        "name": "Matcha Zen",
        "tagline": "Warm washi paper and ceremonial matcha",
        "isDark": False,
        "bg": "#F4F1EA",
        "surface": "#FAF8F3",
        "elev": "#EAE5D9",
        "text": "#1E261F",
        "muted": "#5E6B5E",
        "focus": "#3D7A52",
        "focusGlow": "#593D7A52",
        "shortBreak": "#2E8B7D",
        "longBreak": "#B87A3D",
        "track": "#DDD7C8",
    },
    {
        "id": "midnight_neon",
        "name": "Midnight Studio",
        "tagline": "Deep obsidian with crisp electric cobalt",
        "isDark": True,
        "bg": "#0B0E17",
        "surface": "#131826",
        "elev": "#1C2438",
        "text": "#EEF3FF",
        "muted": "#8B99B8",
        "focus": "#3B9EFF",
        "focusGlow": "#6B3B9EFF",
        "shortBreak": "#2EE5B5",
        "longBreak": "#B47CFF",
        "track": "#222C42",
    },
    {
        "id": "catppuccin_mocha",
        "name": "Catppuccin Mocha",
        "tagline": "Velvet charcoal and pastel peach",
        "isDark": True,
        "bg": "#1E1E2E",
        "surface": "#262638",
        "elev": "#313244",
        "text": "#CDD6F4",
        "muted": "#9399B2",
        "focus": "#FAB387",
        "focusGlow": "#6BFAB387",
        "shortBreak": "#A6E3A1",
        "longBreak": "#89B4FA",
        "track": "#3B3D54",
    },
    {
        "id": "sunset_amber",
        "name": "Sunset Amber",
        "tagline": "Smoked walnut and late-afternoon brass",
        "isDark": True,
        "bg": "#17120E",
        "surface": "#221A14",
        "elev": "#2F241B",
        "text": "#FDF5EC",
        "muted": "#B09A86",
        "focus": "#F59E3F",
        "focusGlow": "#6BF59E3F",
        "shortBreak": "#65C49E",
        "longBreak": "#E87A90",
        "track": "#3A2D22",
    },
    {
        "id": "frost_minimal",
        "name": "Frost Minimal",
        "tagline": "Matte porcelain with Braun signal orange",
        "isDark": False,
        "bg": "#F4F5F7",
        "surface": "#FFFFFF",
        "elev": "#EAECEF",
        "text": "#17191E",
        "muted": "#6B7280",
        "focus": "#E84D2E",
        "focusGlow": "#59E84D2E",
        "shortBreak": "#1E9E6E",
        "longBreak": "#2F74D0",
        "track": "#DCE0E6",
    },
]

VISUALIZERS: list[dict[str, str]] = [
    {
        "id": "radiant_halo",
        "name": "Radiant Halo",
        "description": "Orbital progress ring with trailing ember",
    },
    {
        "id": "liquid_vessel",
        "name": "Liquid Vessel",
        "description": "Frosted glass sphere that drains as you work",
    },
    {
        "id": "tomato_bloom",
        "name": "Tomato Bloom",
        "description": "Botanical heirloom dial that ripens to completion",
    },
    {
        "id": "horological_dial",
        "name": "Horological Dial",
        "description": "60-minute chronograph with sweeping hand",
    },
]

_THEME_BY_ID: dict[str, dict[str, Any]] = {t["id"]: t for t in THEMES}
_VISUALIZER_IDS: set[str] = {v["id"] for v in VISUALIZERS}


class ThemeManager(QObject):
    """Manages active color theme and centerpiece visualizer selection."""

    themeChanged = pyqtSignal()
    visualizerChanged = pyqtSignal()

    def __init__(self, config: Config | None = None, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._config = config
        initial_theme = str(config.get("theme_id", "studio_paper")) if config else "studio_paper"
        initial_vis = (
            str(config.get("visualizer_id", "radiant_halo")) if config else "radiant_halo"
        )
        self._theme_id = initial_theme if initial_theme in _THEME_BY_ID else "studio_paper"
        self._visualizer_id = initial_vis if initial_vis in _VISUALIZER_IDS else "radiant_halo"

    @pyqtProperty(str, notify=themeChanged)
    def themeId(self) -> str:
        return self._theme_id

    @pyqtProperty(str, notify=visualizerChanged)
    def visualizerId(self) -> str:
        return self._visualizer_id

    @pyqtProperty("QVariantList", constant=True)
    def themes(self) -> list[dict[str, Any]]:
        return [dict(t) for t in THEMES]

    @pyqtProperty("QVariantMap", notify=themeChanged)
    def currentTheme(self) -> dict[str, Any]:
        return dict(_THEME_BY_ID[self._theme_id])

    @pyqtProperty("QVariantList", constant=True)
    def visualizers(self) -> list[dict[str, str]]:
        return [dict(v) for v in VISUALIZERS]

    @pyqtSlot(str)
    def setTheme(self, themeId: str) -> None:
        if themeId not in _THEME_BY_ID or themeId == self._theme_id:
            return
        self._theme_id = themeId
        if self._config is not None:
            self._config.set("theme_id", themeId)
        self.themeChanged.emit()

    @pyqtSlot(int)
    def setThemeByIndex(self, idx: int) -> None:
        if 0 <= idx < len(THEMES):
            self.setTheme(THEMES[idx]["id"])

    @pyqtSlot(str)
    def setVisualizer(self, visualizerId: str) -> None:
        if visualizerId not in _VISUALIZER_IDS or visualizerId == self._visualizer_id:
            return
        self._visualizer_id = visualizerId
        if self._config is not None:
            self._config.set("visualizer_id", visualizerId)
        self.visualizerChanged.emit()
