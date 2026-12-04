"""System tray controller with dynamically painted HiDPI ring icon.

Designed for KDE Plasma 6 StatusNotifierItem (SNI) and standard Freedesktop
system trays via PyQt6 ``QSystemTrayIcon``.
"""

from __future__ import annotations

import math

from PyQt6.QtCore import QObject, QRectF, Qt, pyqtSignal
from PyQt6.QtGui import QAction, QActionGroup, QColor, QFont, QIcon, QPainter, QPen, QPixmap
from PyQt6.QtWidgets import QMenu, QSystemTrayIcon

PHASE_LABELS: dict[str, str] = {
    "focus": "Focus",
    "short_break": "Short Break",
    "long_break": "Long Break",
}

DEFAULT_PHASE_COLORS: dict[str, str] = {
    "focus": "#FF5A3D",
    "short_break": "#32D296",
    "long_break": "#4AA3FF",
}

PRESET_LABELS: list[tuple[str, str]] = [
    ("classic", "Classic (25 / 5 / 15)"),
    ("deep_work", "Deep Work (50 / 10 / 25)"),
    ("sprint", "Sprint (15 / 3 / 10)"),
]


def _center_label(state: str, remaining_seconds: float, overtime_seconds: int) -> str:
    """Compute the concise centered label for the 64x64 tray ring."""
    if state == "paused":
        return "PAUSE"
    if state == "overtime":
        mins = max(0, int(overtime_seconds // 60))
        return f"+{mins}" if mins < 100 else "+99"
    mins = int(math.ceil(max(0.0, remaining_seconds) / 60.0))
    if mins <= 0:
        return "0"
    if mins > 99:
        return "99"
    return str(mins)


def render_tray_pixmap(
    progress: float = 0.0,
    phase: str = "focus",
    state: str = "idle",
    remaining_seconds: float = 1500.0,
    overtime_seconds: int = 0,
    accent_color: str | None = None,
    size: int = 64,
) -> QPixmap:
    """Render a crisp 64x64 HiDPI tray icon with glowing ring and minute digits."""
    pixmap = QPixmap(size, size)
    pixmap.fill(Qt.GlobalColor.transparent)

    accent_hex = accent_color or DEFAULT_PHASE_COLORS.get(phase, "#FF5A3D")
    accent = QColor(accent_hex)
    if not accent.isValid():
        accent = QColor("#FF5A3D")

    clamped_progress = max(0.0, min(1.0, float(progress)))
    if state == "overtime":
        clamped_progress = 1.0

    painter = QPainter(pixmap)
    painter.setRenderHint(QPainter.RenderHint.Antialiasing, True)
    painter.setRenderHint(QPainter.RenderHint.TextAntialiasing, True)

    scale = size / 64.0

    # Subtle dark disc backdrop for crisp contrast on both dark and light panels.
    bg_rect = QRectF(3.0 * scale, 3.0 * scale, size - 6.0 * scale, size - 6.0 * scale)
    painter.setPen(Qt.PenStyle.NoPen)
    painter.setBrush(QColor(18, 15, 16, 224))
    painter.drawEllipse(bg_rect)

    # Ring geometry
    margin = 7.0 * scale
    ring_rect = QRectF(margin, margin, size - 2.0 * margin, size - 2.0 * margin)
    ring_width = 5.4 * scale

    # Recessed track ring
    track_pen = QPen(QColor(255, 255, 255, 42), ring_width)
    track_pen.setCapStyle(Qt.PenCapStyle.RoundCap)
    painter.setPen(track_pen)
    painter.setBrush(Qt.BrushStyle.NoBrush)
    painter.drawEllipse(ring_rect)

    # Active sweeping progress arc with layered soft glow
    sweep_fraction = clamped_progress if state != "idle" else 1.0
    if sweep_fraction > 0.005:
        span_angle = -int(round(sweep_fraction * 360.0 * 16.0))
        start_angle = 90 * 16

        if state == "idle":
            idle_ring = QColor(accent)
            idle_ring.setAlpha(155)
            pen = QPen(idle_ring, ring_width * 0.85)
            pen.setCapStyle(Qt.PenCapStyle.RoundCap)
            painter.setPen(pen)
            painter.drawArc(ring_rect, start_angle, span_angle)
        else:
            # Outer soft glow stroke
            glow_color = QColor(accent)
            glow_color.setAlpha(85 if state != "paused" else 50)
            glow_pen = QPen(glow_color, ring_width + 3.6 * scale)
            glow_pen.setCapStyle(Qt.PenCapStyle.RoundCap)
            painter.setPen(glow_pen)
            painter.drawArc(ring_rect, start_angle, span_angle)

            # Main crisp phase ring
            ring_color = QColor(accent)
            if state == "paused":
                ring_color.setAlpha(175)
            arc_pen = QPen(ring_color, ring_width)
            arc_pen.setCapStyle(Qt.PenCapStyle.RoundCap)
            painter.setPen(arc_pen)
            painter.drawArc(ring_rect, start_angle, span_angle)

    # Center glyph: pause bars when paused, crisp bold minute digits otherwise
    label = _center_label(state, remaining_seconds, overtime_seconds)
    if label == "PAUSE":
        bar_w = 5.2 * scale
        bar_h = 18.0 * scale
        gap = 5.2 * scale
        cx = size / 2.0
        cy = size / 2.0
        painter.setPen(Qt.PenStyle.NoPen)
        painter.setBrush(QColor(250, 245, 240, 240))
        painter.drawRoundedRect(
            QRectF(cx - gap / 2.0 - bar_w, cy - bar_h / 2.0, bar_w, bar_h),
            2.0 * scale,
            2.0 * scale,
        )
        painter.drawRoundedRect(
            QRectF(cx + gap / 2.0, cy - bar_h / 2.0, bar_w, bar_h),
            2.0 * scale,
            2.0 * scale,
        )
    else:
        font = QFont()
        font.setStyleHint(QFont.StyleHint.SansSerif)
        font.setWeight(QFont.Weight.Bold)
        if len(label) >= 3:
            font.setPixelSize(int(round(17.5 * scale)))
        elif len(label) == 2:
            font.setPixelSize(int(round(21.5 * scale)))
        else:
            font.setPixelSize(int(round(23.5 * scale)))
        painter.setFont(font)

        text_color = QColor(255, 247, 242, 248)
        if state == "overtime":
            text_color = accent.lighter(128)
        painter.setPen(text_color)
        text_rect = QRectF(0.0, 0.5 * scale, float(size), float(size))
        painter.drawText(text_rect, Qt.AlignmentFlag.AlignCenter, label)

    painter.end()
    return pixmap


def render_tray_icon(
    progress: float = 0.0,
    phase: str = "focus",
    state: str = "idle",
    remaining_seconds: float = 1500.0,
    overtime_seconds: int = 0,
    accent_color: str | None = None,
    size: int = 64,
) -> QIcon:
    """Return a QIcon backed by the dynamically rendered tray pixmap."""
    return QIcon(
        render_tray_pixmap(
            progress=progress,
            phase=phase,
            state=state,
            remaining_seconds=remaining_seconds,
            overtime_seconds=overtime_seconds,
            accent_color=accent_color,
            size=size,
        )
    )


class TrayController(QObject):
    """Manages the KDE Plasma / Freedesktop system tray icon and context menu."""

    toggleTimerRequested = pyqtSignal()
    skipRequested = pyqtSignal()
    resetRequested = pyqtSignal()
    extendRequested = pyqtSignal(int)
    presetRequested = pyqtSignal(str)
    toggleMuteRequested = pyqtSignal()
    togglePipRequested = pyqtSignal()
    toggleWindowRequested = pyqtSignal()
    quitRequested = pyqtSignal()

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._tray: QSystemTrayIcon | None = None
        self._menu: QMenu | None = None

        # Cached render state for >=2% progress throttling
        self._last_progress: float = -1.0
        self._last_label: str = ""
        self._last_state: str = ""
        self._last_phase: str = ""
        self._last_accent: str = ""

        # Menu actions
        self._status_action: QAction | None = None
        self._play_pause_action: QAction | None = None
        self._mute_action: QAction | None = None
        self._pip_action: QAction | None = None
        self._toggle_window_action: QAction | None = None
        self._preset_actions: dict[str, QAction] = {}

        self._build_tray()

    @staticmethod
    def is_available() -> bool:
        return QSystemTrayIcon.isSystemTrayAvailable()

    def _build_tray(self) -> None:
        self._menu = QMenu()

        self._status_action = QAction("Focus - 25:00", self._menu)
        self._status_action.setEnabled(False)
        self._menu.addAction(self._status_action)
        self._menu.addSeparator()

        self._play_pause_action = QAction("Start Focus", self._menu)
        self._play_pause_action.triggered.connect(self.toggleTimerRequested.emit)
        self._menu.addAction(self._play_pause_action)

        skip_action = QAction("Skip Phase", self._menu)
        skip_action.triggered.connect(self.skipRequested.emit)
        self._menu.addAction(skip_action)

        reset_action = QAction("Reset", self._menu)
        reset_action.triggered.connect(self.resetRequested.emit)
        self._menu.addAction(reset_action)

        extend_action = QAction("+5 min", self._menu)
        extend_action.triggered.connect(lambda: self.extendRequested.emit(5))
        self._menu.addAction(extend_action)

        quick_mode_menu = QMenu("Quick Mode", self._menu)
        preset_group = QActionGroup(quick_mode_menu)
        preset_group.setExclusive(True)
        for preset_id, preset_title in PRESET_LABELS:
            act = QAction(preset_title, quick_mode_menu)
            act.setCheckable(True)
            act.setChecked(preset_id == "classic")
            act.triggered.connect(lambda checked=False, pid=preset_id: self.presetRequested.emit(pid))
            preset_group.addAction(act)
            quick_mode_menu.addAction(act)
            self._preset_actions[preset_id] = act
        self._menu.addMenu(quick_mode_menu)

        self._menu.addSeparator()

        self._mute_action = QAction("Mute Ambient", self._menu)
        self._mute_action.setCheckable(True)
        self._mute_action.triggered.connect(self.toggleMuteRequested.emit)
        self._menu.addAction(self._mute_action)

        self._pip_action = QAction("Mini-Timer (PiP)", self._menu)
        self._pip_action.setCheckable(True)
        self._pip_action.triggered.connect(self.togglePipRequested.emit)
        self._menu.addAction(self._pip_action)

        self._toggle_window_action = QAction("Hide Window", self._menu)
        self._toggle_window_action.triggered.connect(self.toggleWindowRequested.emit)
        self._menu.addAction(self._toggle_window_action)

        self._menu.addSeparator()

        quit_action = QAction("Quit", self._menu)
        quit_action.triggered.connect(self.quitRequested.emit)
        self._menu.addAction(quit_action)

        self._tray = QSystemTrayIcon(self)
        self._tray.setContextMenu(self._menu)
        self._tray.activated.connect(self._on_activated)

        # Render initial icon immediately so icon is never null.
        self.update_state(
            phase="focus",
            state="idle",
            progress=0.0,
            remaining_seconds=1500.0,
            display_time="25:00",
            force=True,
        )

    def show(self) -> None:
        if self._tray is not None and self.is_available():
            self._tray.show()

    def hide(self) -> None:
        if self._tray is not None:
            self._tray.hide()

    def current_icon(self) -> QIcon:
        return self._tray.icon() if self._tray is not None else QIcon()

    def current_tooltip(self) -> str:
        return self._tray.toolTip() if self._tray is not None else ""

    def set_window_visible(self, visible: bool) -> None:
        if self._toggle_window_action is not None:
            self._toggle_window_action.setText("Hide Window" if visible else "Show Window")

    def set_muted(self, muted: bool) -> None:
        if self._mute_action is not None:
            self._mute_action.blockSignals(True)
            self._mute_action.setChecked(bool(muted))
            self._mute_action.blockSignals(False)

    def set_pip_visible(self, visible: bool) -> None:
        if self._pip_action is not None:
            self._pip_action.blockSignals(True)
            self._pip_action.setChecked(bool(visible))
            self._pip_action.blockSignals(False)

    def set_preset(self, preset_name: str) -> None:
        for pid, act in self._preset_actions.items():
            act.blockSignals(True)
            act.setChecked(pid == preset_name)
            act.blockSignals(False)

    def should_repaint(
        self,
        progress: float,
        phase: str,
        state: str,
        remaining_seconds: float,
        overtime_seconds: int,
        accent_color: str,
    ) -> bool:
        """Return True only if percentage moved by >=2% or minute/state/phase/color changed."""
        label = _center_label(state, remaining_seconds, overtime_seconds)
        if (
            label != self._last_label
            or state != self._last_state
            or phase != self._last_phase
            or accent_color != self._last_accent
            or self._last_progress < 0.0
        ):
            return True
        return abs(progress - self._last_progress) >= 0.02

    def update_state(
        self,
        phase: str,
        state: str,
        progress: float,
        remaining_seconds: float,
        overtime_seconds: int = 0,
        display_time: str = "25:00",
        active_task: str = "",
        accent_color: str | None = None,
        muted: bool | None = None,
        window_visible: bool | None = None,
        pip_visible: bool | None = None,
        preset_name: str | None = None,
        force: bool = False,
    ) -> bool:
        """Update tray tooltip, menu labels, and (when needed) repaint the ring icon.

        Returns ``True`` if the tray icon pixmap was repainted.
        """
        resolved_accent = accent_color or DEFAULT_PHASE_COLORS.get(phase, "#FF5A3D")
        phase_label = PHASE_LABELS.get(phase, "Focus")

        # Update dynamic menu state
        state_suffix = {
            "idle": "Ready",
            "running": "Running",
            "paused": "Paused",
            "overtime": "Overtime",
        }.get(state, state.title())

        if self._status_action is not None:
            self._status_action.setText(f"{phase_label} - {display_time} ({state_suffix})")

        if self._play_pause_action is not None:
            if state == "running":
                self._play_pause_action.setText("Pause")
            elif state == "paused":
                self._play_pause_action.setText("Resume")
            elif state == "overtime":
                self._play_pause_action.setText("Pause Overtime")
            else:
                self._play_pause_action.setText(f"Start {phase_label}")

        if muted is not None:
            self.set_muted(muted)
        if window_visible is not None:
            self.set_window_visible(window_visible)
        if pip_visible is not None:
            self.set_pip_visible(pip_visible)
        if preset_name is not None:
            self.set_preset(preset_name)

        # Rich tooltip
        if state == "overtime":
            tip = f"Pomodoro Pulse - {phase_label}: Overtime {display_time}"
        elif state == "paused":
            tip = f"Pomodoro Pulse - {phase_label}: Paused ({display_time})"
        elif state == "running":
            tip = f"Pomodoro Pulse - {phase_label}: {display_time} remaining"
        else:
            tip = f"Pomodoro Pulse - {phase_label}: Ready ({display_time})"
        if active_task.strip():
            tip += f"\nTask: {active_task.strip()}"

        if self._tray is not None:
            self._tray.setToolTip(tip)

        repainted = False
        if force or self.should_repaint(
            progress=progress,
            phase=phase,
            state=state,
            remaining_seconds=remaining_seconds,
            overtime_seconds=overtime_seconds,
            accent_color=resolved_accent,
        ):
            icon = render_tray_icon(
                progress=progress,
                phase=phase,
                state=state,
                remaining_seconds=remaining_seconds,
                overtime_seconds=overtime_seconds,
                accent_color=resolved_accent,
            )
            if self._tray is not None:
                self._tray.setIcon(icon)
            self._last_progress = float(progress)
            self._last_label = _center_label(state, remaining_seconds, overtime_seconds)
            self._last_state = state
            self._last_phase = phase
            self._last_accent = resolved_accent
            repainted = True

        return repainted

    def _on_activated(self, reason: QSystemTrayIcon.ActivationReason) -> None:
        if reason == QSystemTrayIcon.ActivationReason.Trigger:
            self.toggleWindowRequested.emit()
        elif reason == QSystemTrayIcon.ActivationReason.MiddleClick:
            self.toggleTimerRequested.emit()
