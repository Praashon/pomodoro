"""End-to-end Qt Quick / QML smoke test & visual screenshot harness for Pomodoro Pulse.

Boots the real ``Main.qml`` (520x690) and ``MiniTimerWindow.qml`` (240x76) wired to
real ``PomodoroEngine``, ``ThemeManager``, ``AudioMixer``, ``StatsBridge`` (seeded
with 7 days of realistic SQLite sessions in a temporary database), and ``AppController``.
Fails on any QML error, undefined binding, missing icon, ReferenceError, or TypeError.
"""

from __future__ import annotations

import os
import sys
import tempfile
import time
import unittest
from datetime import datetime, timedelta
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "src"
if str(SRC) not in sys.path:
    sys.path.insert(0, str(SRC))

from PyQt6.QtCore import QEventLoop, QTimer, QtMsgType, QUrl, qInstallMessageHandler
from PyQt6.QtQml import QQmlApplicationEngine
from PyQt6.QtQuick import QQuickWindow
from PyQt6.QtQuickControls2 import QQuickStyle
from PyQt6.QtWidgets import QApplication

from pomodoro.audio.mixer import AudioMixer
from pomodoro.core.config import Config
from pomodoro.core.engine import PomodoroEngine
from pomodoro.core.storage import StatsBridge, Storage
from pomodoro.core.themes import ThemeManager
from pomodoro.linux.autostart import AutostartManager
from pomodoro.main import AppController, QML_MAIN_PATH


# Strictly fail on any QML/JS/resource/binding diagnostic
FATAL_MESSAGE_SUBSTRINGS = (
    "TypeError",
    "ReferenceError",
    "SyntaxError",
    "Unable to assign",
    "Cannot assign",
    "Cannot read property",
    "Cannot read properties",
    "Binding loop",
    "QML Image: Cannot open",
    "Error opening",
    "is not a function",
    "is not defined",
    "No such file or directory",
    "Cannot load library",
    "module \"",
    "QQmlApplicationEngine failed",
)


class _ManualClock:
    """Deterministic monotonic clock for driving PomodoroEngine progress cleanly."""

    def __init__(self, start: float = 1000.0) -> None:
        self.now = float(start)

    def __call__(self) -> float:
        return self.now

    def advance(self, seconds: float) -> None:
        self.now += float(seconds)


def _pump_ms(app: QApplication, ms: int, step_ms: int = 16) -> None:
    """Pump the Qt event loop for ``ms`` real milliseconds so animations & Canvas paint."""
    deadline = time.monotonic() + (ms / 1000.0)
    while True:
        app.processEvents(QEventLoop.ProcessEventsFlag.AllEvents, step_ms)
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            break
        loop = QEventLoop()
        QTimer.singleShot(min(step_ms, max(1, int(remaining * 1000))), loop.quit)
        loop.exec()
    app.processEvents(QEventLoop.ProcessEventsFlag.AllEvents, 20)


def _seed_seven_day_sessions(storage: Storage) -> None:
    """Seed 7 realistic days of focus & break sessions in SQLite for StatsDrawer."""
    now = datetime.now().replace(minute=0, second=0, microsecond=0)
    plan = [
        # (days_ago, [(hour_offset, minutes, task, tag, completed), ...])
        (6, [(9, 25, "Architecture outline", "Design", True), (10, 25, "Schema draft", "Deep Work", True)]),
        (5, [(9, 25, "Engine clock tests", "Deep Work", True), (11, 25, "Audio synth curves", "Deep Work", True), (14, 25, "CLI protocol spec", "Writing", True)]),
        (4, [(10, 25, "Tray icon ring polish", "Design", True), (11, 25, "D-Bus notifications", "Deep Work", True)]),
        (3, [(9, 50, "Visualizer shaders", "Design", True), (13, 25, "Keyboard navigation", "Focus", True), (15, 25, "SQLite WAL tuning", "Deep Work", True), (16, 25, "Buffer cleanup", "Focus", False)]),
        (2, [(9, 25, "Liquid vessel wave math", "Design", True), (10, 25, "Horological chapter ring", "Design", True), (14, 25, "Release packaging", "Deep Work", True)]),
        (1, [(9, 25, "Ambient noise loops", "Deep Work", True), (11, 25, "Theme contrast review", "Design", True), (14, 25, "README and manpage", "Writing", True), (16, 25, "Smoke test harness", "Deep Work", True)]),
        (0, [(9, 25, "Finalize QML layout", "Design", True), (10, 25, "Verify Debian archive", "Deep Work", True), (11, 25, "Polish soundscape mix", "Focus", True), (13, 25, "Draft release notes", "Writing", True), (14, 25, "Visual QA walkthrough", "Design", True)]),
    ]
    for days_ago, entries in plan:
        day_base = (now - timedelta(days=days_ago)).replace(hour=0, minute=0, second=0)
        for idx, (hour, mins, task, tag, completed) in enumerate(entries, start=1):
            end_dt = day_base.replace(hour=min(23, hour), minute=(idx * 7) % 55)
            # Keep today's entries in the past relative to now if needed
            if days_ago == 0 and end_dt > datetime.now():
                end_dt = datetime.now() - timedelta(minutes=15 * (len(entries) - idx + 1))
            storage.log_session(
                phase="focus",
                planned_sec=mins * 60,
                actual_sec=(mins * 60) if completed else int(mins * 60 * 0.4),
                completed=completed,
                cycle_index=((idx - 1) % 4) + 1,
                task=task,
                tag=tag,
                abandon_reason="" if completed else "External",
                ended_at=end_dt,
            )


class TestQmlSmoke(unittest.TestCase):
    """Full QML boot, interactive state matrix, warning audit, and screenshot capture."""

    def _resolve_screenshot_dir(self, fallback_tmp: Path) -> Path:
        env_dir = os.environ.get("POMODORO_SCREENSHOT_DIR")
        if env_dir:
            out = Path(env_dir)
            out.mkdir(parents=True, exist_ok=True)
            return out
        fallback_tmp.mkdir(parents=True, exist_ok=True)
        return fallback_tmp

    def test_full_qml_smoke_and_screenshots(self) -> None:
        app = QApplication.instance()
        if app is None:
            QQuickStyle.setStyle("Basic")
            app = QApplication(["pomodoro-qml-smoke"])
        else:
            QQuickStyle.setStyle("Basic")

        captured_messages: list[tuple[QtMsgType, str]] = []

        def _msg_handler(msg_type: QtMsgType, _context, message: str) -> None:
            captured_messages.append((msg_type, str(message)))

        previous_handler = qInstallMessageHandler(_msg_handler)

        tmp_obj = tempfile.TemporaryDirectory(prefix="pomodoro_qml_smoke_")
        tmp_dir = Path(tmp_obj.name)
        shot_dir = self._resolve_screenshot_dir(tmp_dir / "screenshots")

        qml_engine: QQmlApplicationEngine | None = None
        storage: Storage | None = None
        audio: AudioMixer | None = None

        try:
            config = Config(path=tmp_dir / "config.json")
            storage = Storage(db_path=tmp_dir / "history.db")
            _seed_seven_day_sessions(storage)

            clock = _ManualClock(5000.0)
            engine = PomodoroEngine(config=config, clock=clock, parent=app)
            engine.setPreferences(True, True, False, 8)
            engine.setTask("Refine horological dial", "Design")

            stats = StatsBridge(storage=storage, config=config, parent=app)
            stats.setDailyGoal(8)
            stats.refresh()

            theme_mgr = ThemeManager(config=config, parent=app)
            audio = AudioMixer(config=config, parent=app)
            audio.setMuted(False)
            audio.setAmbientVolume("rain", 0.62)
            audio.setAmbientVolume("lofi", 0.35)
            audio.setAmbientVolume("brown", 0.18)
            audio.setAmbientVolume("fire", 0.0)

            autostart = AutostartManager(autostart_dir=tmp_dir / "autostart")
            app_ctrl = AppController(
                engine=engine,
                audio=audio,
                autostart=autostart,
                tray=None,
                tray_available=True,
                start_hidden=False,
                parent=app,
            )

            qml_engine = QQmlApplicationEngine()
            ctx = qml_engine.rootContext()
            ctx.setContextProperty("engine", engine)
            ctx.setContextProperty("themeMgr", theme_mgr)
            ctx.setContextProperty("audio", audio)
            ctx.setContextProperty("stats", stats)
            ctx.setContextProperty("appCtrl", app_ctrl)

            qml_engine.load(QUrl.fromLocalFile(str(QML_MAIN_PATH)))
            roots = qml_engine.rootObjects()
            self.assertTrue(roots, "Main.qml failed to load any root object")
            main_win = roots[0]
            self.assertIsInstance(main_win, QQuickWindow)
            main_win.resize(520, 690)
            main_win.show()
            _pump_ms(app, 280)

            def set_running_progress(fraction: float) -> None:
                engine.reset()
                engine.start()
                target_elapsed = engine.totalSeconds * fraction
                clock.advance(target_elapsed)
                engine._on_tick()
                main_win.setProperty("pointerRecentlyActive", True)
                _pump_ms(app, 120)

            def grab_window(win: QQuickWindow, filename: str) -> Path:
                _pump_ms(app, 120)
                img = win.grabWindow()
                self.assertFalse(img.isNull(), f"grabWindow returned null image for {filename}")
                out_path = shot_dir / filename
                ok = img.save(str(out_path), "PNG")
                self.assertTrue(ok, f"Failed to save screenshot {out_path}")
                self.assertGreater(out_path.stat().st_size, 2048, f"Screenshot too small: {out_path}")
                return out_path

            # ------------------------------------------------------------------
            # 1. Studio Paper (default light) + Horological Dial (~35% progress)
            # ------------------------------------------------------------------
            self.assertEqual(theme_mgr.themeId, "studio_paper")
            theme_mgr.setTheme("studio_paper")
            theme_mgr.setVisualizer("horological_dial")
            engine.setPhase("focus")
            engine.setTask("Refine horological dial", "Design")
            set_running_progress(0.35)
            _pump_ms(app, 820)
            main_win.setProperty("pointerRecentlyActive", True)
            grab_window(main_win, "01_studio_paper_horological.png")

            # ------------------------------------------------------------------
            # 2. Studio Paper (default light) + Radiant Halo (~38% progress)
            # ------------------------------------------------------------------
            theme_mgr.setTheme("studio_paper")
            theme_mgr.setVisualizer("radiant_halo")
            engine.setTask("Review architecture spec", "Focus")
            set_running_progress(0.38)
            _pump_ms(app, 820)
            main_win.setProperty("pointerRecentlyActive", True)
            grab_window(main_win, "02_studio_paper_radiant_halo.png")

            # ------------------------------------------------------------------
            # 3. Matcha Zen (warm light theme) + Liquid Vessel (~45% progress)
            # ------------------------------------------------------------------
            theme_mgr.setTheme("matcha_zen")
            theme_mgr.setVisualizer("liquid_vessel")
            engine.setTask("Draft quarterly roadmap", "Writing")
            set_running_progress(0.45)
            _pump_ms(app, 820)
            main_win.setProperty("pointerRecentlyActive", True)
            grab_window(main_win, "03_matcha_zen_liquid_vessel.png")

            # ------------------------------------------------------------------
            # 4. Tomato Ember (dark theme) + Radiant Halo (~35% progress)
            # ------------------------------------------------------------------
            theme_mgr.setTheme("tomato_ember")
            theme_mgr.setVisualizer("radiant_halo")
            engine.setTask("Audit audio fade curves", "Deep Work")
            set_running_progress(0.35)
            _pump_ms(app, 820)
            main_win.setProperty("pointerRecentlyActive", True)
            grab_window(main_win, "04_tomato_ember_radiant_halo.png")

            # ------------------------------------------------------------------
            # 5. Catppuccin Mocha + Tomato Bloom (~75% progress)
            # ------------------------------------------------------------------
            theme_mgr.setTheme("catppuccin_mocha")
            theme_mgr.setVisualizer("tomato_bloom")
            engine.setTask("Polish botanical canvas", "Design")
            set_running_progress(0.75)
            _pump_ms(app, 820)
            main_win.setProperty("pointerRecentlyActive", True)
            grab_window(main_win, "05_catppuccin_tomato_bloom.png")

            # ------------------------------------------------------------------
            # 6. Midnight Studio (OLED dark) + mid-celebration burst
            # ------------------------------------------------------------------
            theme_mgr.setTheme("midnight_neon")
            theme_mgr.setVisualizer("radiant_halo")
            engine.setTask("Ship Pomodoro Pulse 1.0", "Deep Work")
            set_running_progress(0.92)
            _pump_ms(app, 820)
            main_win.setProperty("pointerRecentlyActive", True)
            app_ctrl.triggerTestCelebration()
            _pump_ms(app, 420)
            grab_window(main_win, "06_midnight_neon_celebration.png")

            # Wait out remaining celebration overlay (~3.5s) before clean drawer shots
            theme_mgr.setTheme("studio_paper")
            theme_mgr.setVisualizer("horological_dial")
            engine.setTask("Refine horological dial", "Design")
            set_running_progress(0.35)
            _pump_ms(app, 3400)
            main_win.setProperty("pointerRecentlyActive", True)

            # ------------------------------------------------------------------
            # 7. Studio Paper + StatsDrawer open (7-day chart & daily goal ring)
            # ------------------------------------------------------------------
            main_win.setProperty("activeDrawer", "stats")
            _pump_ms(app, 480)
            grab_window(main_win, "07_stats_drawer.png")

            # ------------------------------------------------------------------
            # 8. Studio Paper + ThemeDrawer open (7 theme swatches + 4 visualizers)
            # ------------------------------------------------------------------
            main_win.setProperty("activeDrawer", "theme")
            _pump_ms(app, 480)
            grab_window(main_win, "08_theme_drawer.png")

            # ------------------------------------------------------------------
            # 9. Studio Paper + SoundDrawer open (chimes & 4 ambient sliders)
            # ------------------------------------------------------------------
            main_win.setProperty("activeDrawer", "sound")
            _pump_ms(app, 480)
            grab_window(main_win, "09_sound_drawer.png")

            # Exercise SettingsDrawer, Sunset Amber, and Frost Minimal light theme
            main_win.setProperty("activeDrawer", "settings")
            _pump_ms(app, 420)
            theme_mgr.setTheme("sunset_amber")
            _pump_ms(app, 420)
            theme_mgr.setTheme("frost_minimal")
            _pump_ms(app, 420)
            main_win.setProperty("activeDrawer", "")
            _pump_ms(app, 320)

            # ------------------------------------------------------------------
            # 10. Studio Paper floating MiniTimerWindow PiP pill (240x76)
            # ------------------------------------------------------------------
            theme_mgr.setTheme("studio_paper")
            set_running_progress(0.38)
            _pump_ms(app, 780)
            app_ctrl.togglePip()
            self.assertTrue(app_ctrl.pipVisible)
            _pump_ms(app, 280)

            pip_win: QQuickWindow | None = None
            for w in app.allWindows():
                if isinstance(w, QQuickWindow) and w is not main_win and w.width() == 240 and w.height() == 76:
                    pip_win = w
                    break
            self.assertIsNotNone(pip_win, "MiniTimerWindow (240x76) was not found among QQuickWindows")
            assert pip_win is not None
            self.assertTrue(pip_win.isVisible(), "MiniTimerWindow should be visible when pipVisible is True")
            grab_window(pip_win, "10_mini_pip.png")

            # ------------------------------------------------------------------
            # Exercise remaining states: short_break, long_break, overtime, strict, zen
            # ------------------------------------------------------------------
            engine.setPhase("short_break")
            engine.start()
            clock.advance(90)
            engine._on_tick()
            _pump_ms(app, 180)
            self.assertEqual(engine.phase, "short_break")

            engine.setPhase("long_break")
            engine.start()
            clock.advance(120)
            engine._on_tick()
            _pump_ms(app, 180)
            self.assertEqual(engine.phase, "long_break")

            # Gentle Overtime transition (+01:15)
            engine.setPhase("focus")
            engine.setFlowMode("gentle_overtime")
            engine.start()
            clock.advance(engine.totalSeconds + 75)
            engine._on_tick()
            _pump_ms(app, 220)
            self.assertTrue(engine.isOvertime)
            self.assertTrue(engine.displayTime.startswith("+"))
            engine.advanceAfterOvertime()
            _pump_ms(app, 160)
            self.assertFalse(engine.isOvertime)

            # Strict mode + abandon
            engine.setPhase("focus")
            engine.setFlowMode("strict")
            engine.start()
            clock.advance(120)
            engine._on_tick()
            _pump_ms(app, 160)
            engine.abandon("External")
            _pump_ms(app, 160)
            self.assertEqual(engine.state, "idle")

            # Zen mode toggle
            main_win.setProperty("zenMode", True)
            _pump_ms(app, 220)
            self.assertTrue(main_win.property("zenMode"))
            main_win.setProperty("zenMode", False)
            _pump_ms(app, 180)

            # Toggle PiP off cleanly
            app_ctrl.togglePip()
            _pump_ms(app, 140)
            self.assertFalse(app_ctrl.pipVisible)

            # Cleanly shut down QML objects before checking warnings
            main_win.setProperty("quitting", True)
            main_win.close()
            _pump_ms(app, 100)

        finally:
            if qml_engine is not None:
                del qml_engine
            if audio is not None:
                audio.shutdown()
            if storage is not None:
                storage.close()
            app.processEvents()
            qInstallMessageHandler(previous_handler)
            tmp_obj.cleanup()

        # Inspect captured Qt/QML messages
        qml_problems: list[str] = []
        for msg_type, text in captured_messages:
            is_bad_level = msg_type in (
                QtMsgType.QtWarningMsg,
                QtMsgType.QtCriticalMsg,
                QtMsgType.QtFatalMsg,
            )
            has_qml_err = any(tok in text for tok in FATAL_MESSAGE_SUBSTRINGS)
            # Ignore known benign offscreen QPA / headless audio backend notices
            benign_offscreen = (
                "This plugin does not support propagateSizeHints" in text
                or "This plugin does not support" in text
                or "No QtMultimedia backends found" in text
                or "QStandardPaths: XDG_RUNTIME_DIR not set" in text
                or "Unable to find a suitable audio device" in text
                or "AudioOutput" in text and "device" in text.lower()
            )
            if has_qml_err or (is_bad_level and not benign_offscreen):
                qml_problems.append(f"[{msg_type.name}] {text}")

        self.assertEqual(
            qml_problems,
            [],
            "Unexpected QML/Qt warnings or errors:\n" + "\n".join(qml_problems),
        )


if __name__ == "__main__":
    unittest.main()
