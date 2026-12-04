"""Linux desktop integration layer for Pomodoro Pulse."""

from .autostart import AutostartManager, render_desktop_entry
from .ipc import SingleInstanceIPC, default_socket_name, send_command, send_ipc_command_raw
from .notifications import NotificationService
from .tray import TrayController, render_tray_icon, render_tray_pixmap

__all__ = [
    "AutostartManager",
    "NotificationService",
    "SingleInstanceIPC",
    "TrayController",
    "default_socket_name",
    "render_desktop_entry",
    "render_tray_icon",
    "render_tray_pixmap",
    "send_command",
    "send_ipc_command_raw",
]
