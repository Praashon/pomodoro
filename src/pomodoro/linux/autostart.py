"""Freedesktop XDG autostart manager for Pomodoro Pulse."""

from __future__ import annotations

import os
import shutil
import sys
from pathlib import Path

DESKTOP_FILENAME = "pomodoro-pulse.desktop"


def default_autostart_dir() -> Path:
    """Return ``$XDG_CONFIG_HOME/autostart`` (defaults to ``~/.config/autostart``)."""
    xdg_config = os.environ.get("XDG_CONFIG_HOME")
    if xdg_config:
        return Path(xdg_config) / "autostart"
    return Path.home() / ".config" / "autostart"


def resolve_exec_command() -> str:
    """Resolve the best executable command for launching Pomodoro Pulse."""
    found = shutil.which("pomodoro")
    if found:
        return found

    local_bin = Path.home() / ".local" / "bin" / "pomodoro"
    if local_bin.is_file() and os.access(local_bin, os.X_OK):
        return str(local_bin)

    repo_bin = Path(__file__).resolve().parents[3] / "bin" / "pomodoro"
    if repo_bin.is_file() and os.access(repo_bin, os.X_OK):
        return str(repo_bin)

    return f"{sys.executable} -m pomodoro.main"


def render_desktop_entry(
    exec_cmd: str,
    icon: str = "pomodoro-pulse",
    background: bool = False,
    comment: str = "Native Linux Pomodoro focus timer with ambient soundscapes",
    include_actions: bool = False,
) -> str:
    """Render a Freedesktop ``.desktop`` entry for Pomodoro Pulse."""
    full_exec = f"{exec_cmd} --background" if background else exec_cmd
    lines = [
        "[Desktop Entry]",
        "Type=Application",
        "Version=1.0",
        "Name=Pomodoro Pulse",
        "GenericName=Focus Timer",
        f"Comment={comment}",
        f"Exec={full_exec}",
        f"Icon={icon}",
        "Terminal=false",
        "Categories=Utility;Office;Clock;",
        "Keywords=pomodoro;timer;focus;productivity;break;",
        "StartupWMClass=pomodoro-pulse",
        "StartupNotify=true",
    ]
    if background:
        lines.extend(
            [
                "X-GNOME-Autostart-enabled=true",
                "X-KDE-autostart-after=panel",
            ]
        )
    if include_actions:
        lines.extend(
            [
                "Actions=Toggle;Background;",
                "",
                "[Desktop Action Toggle]",
                "Name=Play / Pause Timer",
                f"Exec={exec_cmd} toggle",
                "",
                "[Desktop Action Background]",
                "Name=Start in System Tray",
                f"Exec={exec_cmd} --background",
            ]
        )
    return "\n".join(lines) + "\n"


class AutostartManager:
    """Manage ``~/.config/autostart/pomodoro-pulse.desktop``."""

    def __init__(
        self,
        autostart_dir: Path | None = None,
        exec_cmd: str | None = None,
        icon: str = "pomodoro-pulse",
    ) -> None:
        self._dir = Path(autostart_dir) if autostart_dir is not None else default_autostart_dir()
        self._exec_cmd = exec_cmd
        self._icon = icon

    @property
    def desktop_path(self) -> Path:
        return self._dir / DESKTOP_FILENAME

    def is_enabled(self) -> bool:
        """Return True if the autostart desktop entry exists and is active."""
        path = self.desktop_path
        if not path.is_file():
            return False
        try:
            content = path.read_text(encoding="utf-8")
        except OSError:
            return False
        for raw_line in content.splitlines():
            line = raw_line.strip()
            if line.lower() == "hidden=true":
                return False
            if line.lower() == "x-gnome-autostart-enabled=false":
                return False
        return True

    def enable(self) -> Path:
        """Write the autostart desktop entry configured with ``--background``."""
        self._dir.mkdir(parents=True, exist_ok=True)
        cmd = self._exec_cmd or resolve_exec_command()
        content = render_desktop_entry(
            exec_cmd=cmd,
            icon=self._icon,
            background=True,
        )
        self.desktop_path.write_text(content, encoding="utf-8")
        return self.desktop_path

    def disable(self) -> None:
        """Remove the autostart desktop entry if it exists."""
        if self.desktop_path.exists():
            self.desktop_path.unlink()

    def set_enabled(self, enabled: bool) -> bool:
        """Enable or disable autostart and return the resulting state."""
        if enabled:
            self.enable()
            return True
        self.disable()
        return False
