"""Application bootstrap, QML context wiring, and Linux desktop integration for Pomodoro Pulse."""

from __future__ import annotations

import argparse
import os
import signal
import sys
from pathlib import Path
from typing import Any

from PyQt6.QtCore import QObject, QTimer, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QGuiApplication, QIcon
from PyQt6.QtQml import QQmlApplicationEngine
from PyQt6.QtQuickControls2 import QQuickStyle
from PyQt6.QtWidgets import QApplication

from pomodoro.audio.mixer import AudioMixer
from pomodoro.core.config import Config
from pomodoro.core.engine import PomodoroEngine
from pomodoro.core.storage import StatsBridge, Storage
from pomodoro.core.themes import ThemeManager
from pomodoro.linux.autostart import AutostartManager
from pomodoro.linux.ipc import SingleInstanceIPC, send_command
from pomodoro.linux.notifications import NotificationService
from pomodoro.linux.tray import TrayController

APP_NAME = "Pomodoro Pulse"
APP_VERSION = "1.0.0"
DESKTOP_FILE_NAME = "pomodoro-pulse"

PACKAGE_DIR = Path(__file__).resolve().parent
ASSETS_ICONS_DIR = PACKAGE_DIR / "assets" / "icons"
QML_MAIN_PATH = PACKAGE_DIR / "qml" / "Main.qml"


class AppController(QObject):
    """QML-facing application controller bridging window visibility, PiP, tray, and autostart."""

    autostartChanged = pyqtSignal()
    pipVisibleChanged = pyqtSignal()
    trayAvailableChanged = pyqtSignal()

    windowShowRequested = pyqtSignal()
    windowHideRequested = pyqtSignal()
    quitRequested = pyqtSignal()
    testCelebrationRequested = pyqtSignal()

    def __init__(
        self,
        *,
        engine: PomodoroEngine,
        audio: AudioMixer,
        autostart: AutostartManager,
        tray: TrayController | None,
        tray_available: bool,
        start_hidden: bool = False,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._engine = engine
        self._audio = audio
        self._autostart = autostart
        self._tray = tray
        self._tray_available = bool(tray_available)
        self._autostart_enabled = bool(autostart.is_enabled())
        self._pip_visible = False
        self._main_visible = not start_hidden

        icons_url = QUrl.fromLocalFile(str(ASSETS_ICONS_DIR)).toString()
        if not icons_url.endswith("/"):
            icons_url += "/"
        self._icon_base_url = icons_url

    @pyqtProperty(bool, notify=autostartChanged)
    def autostartEnabled(self) -> bool:
        return self._autostart_enabled

    @pyqtProperty(bool, notify=pipVisibleChanged)
    def pipVisible(self) -> bool:
        return self._pip_visible

    @pyqtProperty(bool, notify=trayAvailableChanged)
    def trayAvailable(self) -> bool:
        return self._tray_available

    @pyqtProperty(str, constant=True)
    def iconBaseUrl(self) -> str:
        return self._icon_base_url

    @property
    def is_main_visible(self) -> bool:
        return self._main_visible

    def _sync_background_mode(self) -> None:
        is_hidden = not (self._main_visible or self._pip_visible)
        self._engine.setBackgroundMode(is_hidden)
        if self._tray is not None:
            self._tray.set_window_visible(self._main_visible)
            self._tray.set_pip_visible(self._pip_visible)

    @pyqtSlot(bool)
    def setAutostart(self, enabled: bool) -> None:
        target = bool(enabled)
        result = self._autostart.set_enabled(target)
        if result != self._autostart_enabled:
            self._autostart_enabled = result
            self.autostartChanged.emit()

    @pyqtSlot()
    def togglePip(self) -> None:
        self._pip_visible = not self._pip_visible
        self.pipVisibleChanged.emit()
        self._sync_background_mode()

    @pyqtSlot()
    def showMain(self) -> None:
        self._main_visible = True
        self._sync_background_mode()
        self.windowShowRequested.emit()

    @pyqtSlot()
    def hideToTray(self) -> None:
        self._main_visible = False
        self._sync_background_mode()
        self.windowHideRequested.emit()

    @pyqtSlot()
    def toggleMainWindow(self) -> None:
        if self._main_visible:
            self.hideToTray()
        else:
            self.showMain()

    @pyqtSlot(bool)
    def onMainVisibilityChanged(self, visible: bool) -> None:
        self._main_visible = bool(visible)
        self._sync_background_mode()

    @pyqtSlot()
    def quitApp(self) -> None:
        self.quitRequested.emit()
        app = QApplication.instance()
        if app is not None:
            QTimer.singleShot(0, app.quit)

    @pyqtSlot()
    def triggerTestCelebration(self) -> None:
        self._audio.playChime("")
        self.testCelebrationRequested.emit()


def _resolve_app_icon() -> QIcon:
    png_icon = ASSETS_ICONS_DIR / "pomodoro-pulse.png"
    if png_icon.is_file():
        return QIcon(str(png_icon))
    svg_icon = ASSETS_ICONS_DIR / "pomodoro-pulse.svg"
    if svg_icon.is_file():
        return QIcon(str(svg_icon))
    return QIcon.fromTheme(DESKTOP_FILE_NAME)


def _phase_accent_color(theme_mgr: ThemeManager, phase: str) -> str:
    theme = theme_mgr.currentTheme
    if phase == "short_break":
        return str(theme.get("shortBreak", "#4CC38A"))
    if phase == "long_break":
        return str(theme.get("longBreak", "#5EA8FF"))
    return str(theme.get("focus", "#FF5A3D"))


def _parse_args(argv: list[str]) -> tuple[argparse.Namespace, list[str]]:
    parser = argparse.ArgumentParser(
        prog="pomodoro",
        description="Pomodoro Pulse - native Linux focus timer",
        add_help=True,
    )
    parser.add_argument(
        "--background",
        "-b",
        action="store_true",
        help="Start hidden in the system tray without showing the main window.",
    )
    parser.add_argument(
        "--socket",
        default=None,
        help=argparse.SUPPRESS,
    )
    return parser.parse_known_args(argv)


def run(argv: list[str] | None = None) -> int:
    """Launch Pomodoro Pulse and enter the Qt event loop."""
    raw_argv = list(sys.argv[1:] if argv is None else argv)
    ns, qt_extra = _parse_args(raw_argv)

    # Ensure crisp, warning-free custom styling across KDE Plasma 6 / GNOME / Hyprland
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    QQuickStyle.setStyle("Basic")

    qt_argv = [sys.argv[0] if sys.argv else "pomodoro", *qt_extra]
    app = QApplication(qt_argv)
    app.setApplicationName(APP_NAME)
    app.setApplicationDisplayName(APP_NAME)
    app.setOrganizationName("PomodoroPulse")
    app.setApplicationVersion(APP_VERSION)
    QGuiApplication.setDesktopFileName(DESKTOP_FILE_NAME)

    app_icon = _resolve_app_icon()
    if not app_icon.isNull():
        app.setWindowIcon(app_icon)

    # Single-instance IPC lock: forward "show" to existing instance and exit cleanly
    ipc = SingleInstanceIPC(socket_name=ns.socket, parent=app)
    if not ipc.try_start():
        if not ns.background:
            send_command("show", socket_name=ns.socket)
        return 0

    # Core services
    config = Config()
    storage = Storage()
    engine = PomodoroEngine(config=config, parent=app)
    stats = StatsBridge(storage=storage, config=config, parent=app)
    theme_mgr = ThemeManager(config=config, parent=app)
    audio = AudioMixer(config=config, parent=app)
    autostart = AutostartManager()
    notifications = NotificationService(parent=app)

    tray_available = TrayController.is_available()
    tray = TrayController(parent=app)

    start_hidden = bool(ns.background and tray_available)
    app_ctrl = AppController(
        engine=engine,
        audio=audio,
        autostart=autostart,
        tray=tray,
        tray_available=tray_available,
        start_hidden=start_hidden,
        parent=app,
    )

    def sync_quit_policy() -> None:
        app.setQuitOnLastWindowClosed(not (tray_available and engine.closeToTray))

    def sync_tray(force: bool = False) -> None:
        accent = _phase_accent_color(theme_mgr, engine.phase)
        tray.update_state(
            phase=engine.phase,
            state=engine.state,
            progress=engine.progress,
            remaining_seconds=engine.remainingSeconds,
            overtime_seconds=engine.overtimeSeconds,
            display_time=engine.displayTime,
            active_task=engine.activeTask,
            accent_color=accent,
            muted=audio.muted,
            window_visible=app_ctrl.is_main_visible,
            pip_visible=app_ctrl.pipVisible,
            preset_name=engine.presetName,
            force=force,
        )

    def on_engine_state_or_phase() -> None:
        audio.syncWithTimer(engine.isRunning, engine.phase)
        sync_tray()

    def on_second_ticked(remaining_sec: int) -> None:
        if engine.isRunning and not engine.isOvertime:
            audio.playTick(remaining_sec % 60 == 0)
        sync_tray()

    def on_phase_completed(
        phase: str,
        planned_sec: int,
        actual_sec: int,
        cycle_index: int,
        task: str,
    ) -> None:
        stats.record_session(
            phase=phase,
            planned_sec=planned_sec,
            actual_sec=actual_sec,
            completed=True,
            cycle_index=cycle_index,
            task=task,
            tag=engine.activeTag,
        )
        audio.playChime("")
        if phase == "focus":
            next_phase = "long_break" if cycle_index >= engine.cyclesBeforeLongBreak else "short_break"
        else:
            next_phase = "focus"
        notifications.notify_phase_complete(
            phase=phase,
            next_phase=next_phase,
            task=task,
            urgent=engine.urgentNotifications,
        )
        sync_tray(force=True)

    def on_session_abandoned(
        phase: str,
        planned_sec: int,
        actual_sec: int,
        reason: str,
        task: str,
    ) -> None:
        stats.record_session(
            phase=phase,
            planned_sec=planned_sec,
            actual_sec=actual_sec,
            completed=False,
            cycle_index=engine.cycleIndex,
            task=task,
            tag=engine.activeTag,
            abandon_reason=reason,
        )
        sync_tray(force=True)

    def on_settings_changed() -> None:
        stats.setDailyGoal(engine.dailyGoal)
        sync_quit_policy()
        sync_tray()

    def on_notification_action(action_key: str) -> None:
        if action_key in ("start_break", "start_focus"):
            if engine.isOvertime:
                engine.advanceAfterOvertime()
            else:
                engine.start()
        elif action_key == "overtime_5":
            engine.extendMinutes(5)
        elif action_key == "snooze_2":
            engine.extendMinutes(2)
        elif action_key == "skip":
            engine.skip()

    def handle_ipc_command(cmd: str, _args: dict[str, Any]) -> dict[str, Any]:
        if cmd == "ping":
            return {"ok": True, "data": {"pong": True}}
        if cmd == "status":
            return {"ok": True, "data": engine.statusDict()}
        if cmd == "show":
            app_ctrl.showMain()
            return {"ok": True, "data": {"visible": True}}
        if cmd == "hide":
            app_ctrl.hideToTray()
            return {"ok": True, "data": {"visible": False}}
        if cmd == "toggle":
            if engine.isOvertime:
                engine.advanceAfterOvertime()
            else:
                engine.toggle()
            return {"ok": True, "data": engine.statusDict()}
        if cmd == "start":
            if engine.isOvertime:
                engine.advanceAfterOvertime()
            else:
                engine.start()
            return {"ok": True, "data": engine.statusDict()}
        if cmd == "pause":
            engine.pause()
            return {"ok": True, "data": engine.statusDict()}
        if cmd == "skip":
            engine.skip()
            return {"ok": True, "data": engine.statusDict()}
        if cmd == "reset":
            engine.reset()
            return {"ok": True, "data": engine.statusDict()}
        if cmd == "pip":
            app_ctrl.togglePip()
            return {"ok": True, "data": {"pipVisible": app_ctrl.pipVisible}}
        if cmd == "quit":
            app_ctrl.quitApp()
            return {"ok": True, "data": {"quitting": True}}
        return {"ok": False, "error": f"unknown_command:{cmd}"}

    # Wire signals
    engine.stateChanged.connect(on_engine_state_or_phase)
    engine.phaseChanged.connect(on_engine_state_or_phase)
    engine.secondTicked.connect(on_second_ticked)
    engine.phaseCompleted.connect(on_phase_completed)
    engine.sessionAbandoned.connect(on_session_abandoned)
    engine.settingsChanged.connect(on_settings_changed)
    engine.taskChanged.connect(lambda: sync_tray())

    theme_mgr.themeChanged.connect(lambda: sync_tray(force=True))
    audio.settingsChanged.connect(lambda: sync_tray())

    notifications.actionInvoked.connect(on_notification_action)

    tray.toggleTimerRequested.connect(
        lambda: engine.advanceAfterOvertime() if engine.isOvertime else engine.toggle()
    )
    tray.skipRequested.connect(engine.skip)
    tray.resetRequested.connect(engine.reset)
    tray.extendRequested.connect(engine.extendMinutes)
    tray.presetRequested.connect(engine.applyPreset)
    tray.toggleMuteRequested.connect(audio.toggleMute)
    tray.togglePipRequested.connect(app_ctrl.togglePip)
    tray.toggleWindowRequested.connect(app_ctrl.toggleMainWindow)
    tray.quitRequested.connect(app_ctrl.quitApp)

    ipc.set_handler(handle_ipc_command)

    sync_quit_policy()
    sync_tray(force=True)
    if tray_available:
        tray.show()

    # Bootstrap QML engine
    qml_engine = QQmlApplicationEngine()
    root_ctx = qml_engine.rootContext()
    root_ctx.setContextProperty("engine", engine)
    root_ctx.setContextProperty("themeMgr", theme_mgr)
    root_ctx.setContextProperty("audio", audio)
    root_ctx.setContextProperty("stats", stats)
    root_ctx.setContextProperty("appCtrl", app_ctrl)

    qml_engine.load(QUrl.fromLocalFile(str(QML_MAIN_PATH)))
    root_objects = qml_engine.rootObjects()
    if not root_objects:
        del qml_engine
        ipc.stop()
        tray.hide()
        storage.close()
        return 1

    main_window = root_objects[0]
    if start_hidden:
        main_window.setProperty("visible", False)
        engine.setBackgroundMode(True)
    else:
        main_window.setProperty("visible", True)
        engine.setBackgroundMode(False)

    # Graceful shutdown on Ctrl+C / SIGTERM
    cleaned_up = False

    def _cleanup() -> None:
        nonlocal cleaned_up
        if cleaned_up:
            return
        cleaned_up = True
        audio.shutdown()
        ipc.stop()
        tray.hide()
        storage.close()

    app.aboutToQuit.connect(_cleanup)

    def _handle_sig(_signum: int, _frame: Any) -> None:
        app_ctrl.quitApp()

    try:
        signal.signal(signal.SIGINT, _handle_sig)
        signal.signal(signal.SIGTERM, _handle_sig)
    except (ValueError, OSError):
        pass

    # Lightweight Python signal pump so Ctrl+C wakes the Qt loop promptly
    sig_timer = QTimer(app)
    sig_timer.setInterval(400)
    sig_timer.timeout.connect(lambda: None)
    sig_timer.start()

    rc = int(app.exec())

    # Tear down QML objects & engine cleanly before QApplication is destroyed
    sig_timer.stop()
    _cleanup()
    del main_window
    root_objects.clear()
    del qml_engine
    app.processEvents()
    return rc


if __name__ == "__main__":
    raise SystemExit(run())
