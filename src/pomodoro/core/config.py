"""Persistent configuration and XDG path helpers for Pomodoro Pulse."""

from __future__ import annotations

import json
import os
import tempfile
from pathlib import Path
from typing import Any


def get_config_dir() -> Path:
    base = os.environ.get("XDG_CONFIG_HOME")
    root = Path(base) if base else Path.home() / ".config"
    return root / "pomodoro"


def get_data_dir() -> Path:
    base = os.environ.get("XDG_DATA_HOME")
    root = Path(base) if base else Path.home() / ".local" / "share"
    return root / "pomodoro"


def get_cache_dir() -> Path:
    base = os.environ.get("XDG_CACHE_HOME")
    root = Path(base) if base else Path.home() / ".cache"
    return root / "pomodoro"


DEFAULT_CONFIG: dict[str, Any] = {
    # Timer
    "preset_name": "classic",
    "focus_minutes": 25,
    "short_break_minutes": 5,
    "long_break_minutes": 15,
    "cycles_before_long_break": 4,
    "flow_mode": "gentle_overtime",
    "auto_start_break": False,
    "auto_start_focus": False,
    "active_task": "",
    "active_tag": "Focus",
    # Preferences
    "reduced_motion": False,
    "close_to_tray": True,
    "urgent_notifications": True,
    "daily_goal": 8,
    # Theme & visualizer
    "theme_id": "studio_paper",
    "visualizer_id": "radiant_halo",
    # Audio
    "chime_id": "tibetan_bowl",
    "muted": False,
    "sfx_enabled": True,
    "tick_enabled": False,
    "tick_volume": 0.35,
    "chime_volume": 0.75,
    "auto_mute_on_break": True,
    "brown_volume": 0.0,
    "rain_volume": 0.0,
    "lofi_volume": 0.0,
    "fire_volume": 0.0,
}


class Config:
    """JSON-backed configuration store with atomic writes and safe defaults."""

    def __init__(self, path: Path | str | None = None) -> None:
        self.path: Path = Path(path) if path is not None else get_config_dir() / "config.json"
        self._data: dict[str, Any] = dict(DEFAULT_CONFIG)
        self.load()

    def load(self) -> None:
        if not self.path.exists():
            return
        try:
            raw = json.loads(self.path.read_text(encoding="utf-8"))
            if isinstance(raw, dict):
                for key, default_val in DEFAULT_CONFIG.items():
                    if key in raw and raw[key] is not None:
                        self._data[key] = raw[key]
        except (OSError, ValueError, TypeError):
            # Fall back gracefully to defaults if file is corrupt or unreadable
            self._data = dict(DEFAULT_CONFIG)

    def save(self) -> bool:
        try:
            self.path.parent.mkdir(parents=True, exist_ok=True)
            fd, tmp_name = tempfile.mkstemp(
                prefix=".config-", suffix=".tmp", dir=str(self.path.parent)
            )
            try:
                with os.fdopen(fd, "w", encoding="utf-8") as handle:
                    json.dump(self._data, handle, indent=2, sort_keys=True)
                    handle.write("\n")
                os.replace(tmp_name, self.path)
            except Exception:
                try:
                    os.unlink(tmp_name)
                except OSError:
                    pass
                raise
            return True
        except OSError:
            return False

    def get(self, key: str, default: Any = None) -> Any:
        if default is None and key in DEFAULT_CONFIG:
            default = DEFAULT_CONFIG[key]
        return self._data.get(key, default)

    def set(self, key: str, value: Any, *, save: bool = True) -> None:
        if self._data.get(key) == value:
            return
        self._data[key] = value
        if save:
            self.save()

    def update(self, values: dict[str, Any], *, save: bool = True) -> None:
        changed = False
        for key, value in values.items():
            if self._data.get(key) != value:
                self._data[key] = value
                changed = True
        if changed and save:
            self.save()

    def as_dict(self) -> dict[str, Any]:
        return dict(self._data)
