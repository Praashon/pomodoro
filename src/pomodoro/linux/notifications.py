"""Freedesktop D-Bus notification service with interactive action buttons.

Calls ``org.freedesktop.Notifications.Notify`` via ``PyQt6.QtDBus`` with
replaceable notification IDs, urgency levels, app icon path, and action
buttons wired to ``ActionInvoked(uint, string)``. Degrades gracefully when no
D-Bus session daemon is available (e.g., headless CI or offscreen tests).
"""

from __future__ import annotations

from pathlib import Path

from PyQt6.QtCore import QMetaType, QObject, pyqtSignal, pyqtSlot
from PyQt6.QtDBus import (
    QDBusArgument,
    QDBusConnection,
    QDBusMessage,
)

DBUS_SERVICE = "org.freedesktop.Notifications"
DBUS_PATH = "/org/freedesktop/Notifications"
DBUS_INTERFACE = "org.freedesktop.Notifications"

URGENCY_MAP: dict[str, int] = {
    "low": 0,
    "normal": 1,
    "critical": 2,
}


def default_app_icon_path() -> str:
    """Resolve the bundled 256x256 PNG icon path, falling back to icon theme name."""
    candidate = Path(__file__).resolve().parent.parent / "assets" / "icons" / "pomodoro-pulse.png"
    if candidate.is_file():
        return str(candidate)
    return "pomodoro-pulse"


def _dbus_uint(value: int) -> QDBusArgument:
    arg = QDBusArgument()
    arg.add(max(0, int(value)), QMetaType.Type.UInt.value)
    return arg


class NotificationService(QObject):
    """Freedesktop D-Bus notification client with action callbacks."""

    actionInvoked = pyqtSignal(str)
    notificationClosed = pyqtSignal(int, int)

    def __init__(
        self,
        app_name: str = "Pomodoro Pulse",
        desktop_entry: str = "pomodoro-pulse",
        icon_path: str | None = None,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._app_name = app_name
        self._desktop_entry = desktop_entry
        self._icon_path = icon_path or default_app_icon_path()
        self._last_notification_id: int = 0
        self._connected: bool = False
        self._bus = QDBusConnection.sessionBus()

        if self._bus.isConnected():
            self._connected = True
            self._bus.connect(
                DBUS_SERVICE,
                DBUS_PATH,
                DBUS_INTERFACE,
                "ActionInvoked",
                self._on_dbus_action_invoked,
            )
            self._bus.connect(
                DBUS_SERVICE,
                DBUS_PATH,
                DBUS_INTERFACE,
                "NotificationClosed",
                self._on_dbus_notification_closed,
            )

    @property
    def last_notification_id(self) -> int:
        return self._last_notification_id

    def is_available(self) -> bool:
        """Return True if a D-Bus session bus is connected."""
        return self._connected and self._bus.isConnected()

    def build_notify_payload(
        self,
        title: str,
        body: str,
        actions: list[tuple[str, str]] | None = None,
        urgency: str = "normal",
        timeout_ms: int = 8000,
        icon: str | None = None,
        replaces_id: int | None = None,
    ) -> dict[str, object]:
        """Build the structured notification payload prior to D-Bus marshaling."""
        flat_actions: list[str] = []
        for action_id, label in actions or []:
            flat_actions.append(str(action_id))
            flat_actions.append(str(label))

        urgency_level = URGENCY_MAP.get(urgency.lower(), 1)
        hints = {
            "urgency": urgency_level,
            "desktop-entry": self._desktop_entry,
            "category": "x-pomodoro.session",
        }
        replace_target = self._last_notification_id if replaces_id is None else max(0, int(replaces_id))

        return {
            "app_name": self._app_name,
            "replaces_id": replace_target,
            "icon": icon or self._icon_path,
            "title": title,
            "body": body,
            "actions": flat_actions,
            "hints": hints,
            "timeout_ms": int(timeout_ms),
        }

    def build_notify_message(
        self,
        title: str,
        body: str,
        actions: list[tuple[str, str]] | None = None,
        urgency: str = "normal",
        timeout_ms: int = 8000,
        icon: str | None = None,
        replaces_id: int | None = None,
    ) -> QDBusMessage:
        """Build a spec-compliant ``Notify(susssasa{sv}i)`` D-Bus message."""
        payload = self.build_notify_payload(
            title=title,
            body=body,
            actions=actions,
            urgency=urgency,
            timeout_ms=timeout_ms,
            icon=icon,
            replaces_id=replaces_id,
        )
        msg = QDBusMessage.createMethodCall(DBUS_SERVICE, DBUS_PATH, DBUS_INTERFACE, "Notify")
        msg.setArguments(
            [
                payload["app_name"],
                _dbus_uint(int(payload["replaces_id"])),
                payload["icon"],
                payload["title"],
                payload["body"],
                payload["actions"],
                payload["hints"],
                payload["timeout_ms"],
            ]
        )
        return msg

    def notify(
        self,
        title: str,
        body: str,
        actions: list[tuple[str, str]] | None = None,
        urgency: str = "normal",
        timeout_ms: int = 8000,
        icon: str | None = None,
        replaces_id: int | None = None,
    ) -> int:
        """Send a desktop notification. Returns the assigned notification ID (0 if unavailable)."""
        if not self.is_available():
            return 0

        msg = self.build_notify_message(
            title=title,
            body=body,
            actions=actions,
            urgency=urgency,
            timeout_ms=timeout_ms,
            icon=icon,
            replaces_id=replaces_id,
        )
        reply = self._bus.call(msg)
        if reply.type() == QDBusMessage.MessageType.ReplyMessage and reply.arguments():
            try:
                nid = int(reply.arguments()[0])
                self._last_notification_id = nid
                return nid
            except (TypeError, ValueError):
                return 0
        return 0

    def notify_phase_complete(
        self,
        phase: str,
        next_phase: str = "short_break",
        task: str = "",
        urgent: bool = False,
    ) -> int:
        """Send a context-aware phase completion notification with interactive actions."""
        urgency = "critical" if urgent else "normal"
        clean_task = task.strip()

        if phase == "focus":
            break_label = "Long Break" if next_phase == "long_break" else "Short Break"
            title = "Focus session complete"
            body = (
                f"Finished \"{clean_task}\". Ready for a {break_label.lower()}."
                if clean_task
                else f"Nice work. Ready for a {break_label.lower()}."
            )
            actions = [
                ("start_break", f"Start {break_label}"),
                ("overtime_5", "+5 min"),
                ("skip", "Skip"),
            ]
        else:
            phase_name = "Long break" if phase == "long_break" else "Short break"
            title = f"{phase_name} complete"
            body = (
                f"Ready to return to \"{clean_task}\"."
                if clean_task
                else "Ready for your next focus session."
            )
            actions = [
                ("start_focus", "Start Focus"),
                ("snooze_2", "+2 min"),
            ]

        return self.notify(
            title=title,
            body=body,
            actions=actions,
            urgency=urgency,
            timeout_ms=0 if urgent else 10000,
        )

    def close_current(self) -> None:
        """Close the currently active notification if one exists."""
        if not self.is_available() or self._last_notification_id <= 0:
            return
        msg = QDBusMessage.createMethodCall(
            DBUS_SERVICE, DBUS_PATH, DBUS_INTERFACE, "CloseNotification"
        )
        msg.setArguments([_dbus_uint(self._last_notification_id)])
        self._bus.call(msg)
        self._last_notification_id = 0

    @pyqtSlot(int, str)
    def _on_dbus_action_invoked(self, notification_id: int, action_key: str) -> None:
        if self._last_notification_id and notification_id != self._last_notification_id:
            return
        self.actionInvoked.emit(str(action_key))

    @pyqtSlot(int, int)
    def _on_dbus_notification_closed(self, notification_id: int, reason: int) -> None:
        if notification_id == self._last_notification_id:
            self._last_notification_id = 0
        self.notificationClosed.emit(int(notification_id), int(reason))
