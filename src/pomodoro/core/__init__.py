"""Core timer engine, configuration, persistence, and themes."""

from pomodoro.core.config import Config, get_cache_dir, get_config_dir, get_data_dir
from pomodoro.core.engine import PRESETS, PomodoroEngine
from pomodoro.core.storage import StatsBridge, Storage
from pomodoro.core.themes import THEMES, VISUALIZERS, ThemeManager

__all__ = [
    "Config",
    "PRESETS",
    "PomodoroEngine",
    "StatsBridge",
    "Storage",
    "THEMES",
    "ThemeManager",
    "VISUALIZERS",
    "get_cache_dir",
    "get_config_dir",
    "get_data_dir",
]
