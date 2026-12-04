"""Unit tests for PomodoroEngine, Config, and ThemeManager."""

from __future__ import annotations

import os
import sys
import tempfile
import unittest
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

from PyQt6.QtWidgets import QApplication

from pomodoro.core.config import Config
from pomodoro.core.engine import BACKGROUND_TICK_MS, VISIBLE_TICK_MS, PomodoroEngine
from pomodoro.core.themes import THEMES, VISUALIZERS, ThemeManager


class FakeClock:
    def __init__(self, start: float = 1000.0) -> None:
        self.now = start

    def __call__(self) -> float:
        return self.now

    def advance(self, seconds: float) -> None:
        self.now += seconds


class TestPomodoroEngine(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls._app = QApplication.instance() or QApplication(sys.argv)

    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.cfg_path = Path(self._tmp.name) / "config.json"
        self.config = Config(self.cfg_path)
        self.clock = FakeClock()
        self.engine = PomodoroEngine(config=self.config, clock=self.clock)

    def tearDown(self) -> None:
        self.engine.reset()
        self._tmp.cleanup()

    def test_defaults_and_presets(self) -> None:
        self.assertEqual(self.engine.phase, "focus")
        self.assertEqual(self.engine.state, "idle")
        self.assertFalse(self.engine.isRunning)
        self.assertFalse(self.engine.isOvertime)
        self.assertEqual(self.engine.displayTime, "25:00")
        self.assertEqual(self.engine.totalSeconds, 1500)
        self.assertEqual(self.engine.cycleIndex, 1)
        self.assertEqual(self.engine.cyclesBeforeLongBreak, 4)
        self.assertEqual(self.engine.presetName, "classic")

        self.engine.applyPreset("deep_work")
        self.assertEqual(self.engine.presetName, "deep_work")
        self.assertEqual(self.engine.focusMinutes, 50)
        self.assertEqual(self.engine.shortBreakMinutes, 10)
        self.assertEqual(self.engine.longBreakMinutes, 25)
        self.assertEqual(self.engine.displayTime, "50:00")

        self.engine.applyPreset("sprint")
        self.assertEqual(self.engine.presetName, "sprint")
        self.assertEqual(self.engine.focusMinutes, 15)
        self.assertEqual(self.engine.shortBreakMinutes, 3)
        self.assertEqual(self.engine.longBreakMinutes, 10)
        self.assertEqual(self.engine.displayTime, "15:00")

        self.engine.setCustomDurations(30, 7, 20, 3)
        self.assertEqual(self.engine.presetName, "custom")
        self.assertEqual(self.engine.focusMinutes, 30)
        self.assertEqual(self.engine.shortBreakMinutes, 7)
        self.assertEqual(self.engine.longBreakMinutes, 20)
        self.assertEqual(self.engine.cyclesBeforeLongBreak, 3)
        self.assertEqual(self.engine.displayTime, "30:00")

    def test_monotonic_zero_drift_and_background_cadence(self) -> None:
        pulses: list[str] = []
        ticks: list[int] = []
        self.engine.interactionPulse.connect(pulses.append)
        self.engine.secondTicked.connect(ticks.append)

        self.assertEqual(self.engine.tickIntervalMs, VISIBLE_TICK_MS)
        self.engine.start()
        self.assertEqual(self.engine.state, "running")
        self.assertTrue(self.engine.isRunning)
        self.assertEqual(pulses, ["start"])

        # Simulate hiding window -> switches to 500ms tick interval
        self.engine.setBackgroundMode(True)
        self.assertEqual(self.engine.tickIntervalMs, BACKGROUND_TICK_MS)

        # Jump forward 10 minutes with zero ticks in between (like system sleep / hidden)
        self.clock.advance(600.0)
        self.engine.setBackgroundMode(False)
        self.assertEqual(self.engine.tickIntervalMs, VISIBLE_TICK_MS)
        # On restoring visible mode, engine snaps immediately with zero drift
        self.assertAlmostEqual(self.engine.remainingSeconds, 900.0, places=3)
        self.assertAlmostEqual(self.engine.progress, 0.4, places=3)
        self.assertEqual(self.engine.displayTime, "15:00")
        self.assertEqual(ticks[-1], 900)

        # Pause freezes elapsed time cleanly
        self.engine.pause()
        self.assertEqual(self.engine.state, "paused")
        self.assertFalse(self.engine.isRunning)
        self.clock.advance(120.0)
        self.engine._on_tick()
        self.assertAlmostEqual(self.engine.remainingSeconds, 900.0, places=3)

        # Resume via toggle continues from exact frozen point
        self.engine.toggle()
        self.assertEqual(self.engine.state, "running")
        self.clock.advance(1.5)
        self.engine._on_tick()
        self.assertAlmostEqual(self.engine.remainingSeconds, 898.5, places=3)
        self.assertEqual(self.engine.displayTime, "14:59")

    def test_gentle_overtime_emits_completion_once_and_advances(self) -> None:
        completions: list[tuple] = []
        self.engine.phaseCompleted.connect(
            lambda p, pl, ac, cy, t: completions.append((p, pl, ac, cy, t))
        )
        self.engine.setCustomDurations(1, 1, 2, 2)
        self.engine.setTask("Write architecture notes", "Writing")
        self.engine.start()

        # Advance exactly to 00:00
        self.clock.advance(60.0)
        self.engine._on_tick()

        self.assertEqual(len(completions), 1)
        self.assertEqual(completions[0], ("focus", 60, 60, 1, "Write architecture notes"))
        self.assertEqual(self.engine.state, "overtime")
        self.assertTrue(self.engine.isOvertime)
        self.assertTrue(self.engine.isRunning)
        self.assertEqual(self.engine.progress, 1.0)
        self.assertEqual(self.engine.overtimeSeconds, 0)
        self.assertEqual(self.engine.displayTime, "+00:00")

        # Count up 72 seconds in overtime; phaseCompleted must NOT fire again
        self.clock.advance(72.0)
        self.engine._on_tick()
        self.assertEqual(len(completions), 1)
        self.assertEqual(self.engine.overtimeSeconds, 72)
        self.assertEqual(self.engine.displayTime, "+01:12")

        # Advance cleanly to short_break and start it
        self.engine.advanceAfterOvertime()
        self.assertEqual(self.engine.phase, "short_break")
        self.assertEqual(self.engine.state, "running")
        self.assertFalse(self.engine.isOvertime)
        self.assertEqual(self.engine.displayTime, "01:00")

    def test_extend_minutes_running_and_overtime(self) -> None:
        pulses: list[str] = []
        self.engine.interactionPulse.connect(pulses.append)
        self.engine.setCustomDurations(1, 1, 2, 4)
        self.engine.start()

        self.clock.advance(30.0)
        self.engine._on_tick()
        self.engine.extendMinutes(1)
        self.assertEqual(self.engine.totalSeconds, 120)
        self.assertAlmostEqual(self.engine.remainingSeconds, 90.0, places=3)
        self.assertEqual(pulses[-1], "extend")

        # Run into overtime, then extend +2m (snooze)
        self.clock.advance(95.0)
        self.engine._on_tick()
        self.assertEqual(self.engine.state, "overtime")

        self.engine.extendMinutes(2)
        self.assertEqual(self.engine.state, "running")
        self.assertFalse(self.engine.isOvertime)
        self.assertAlmostEqual(self.engine.remainingSeconds, 120.0, places=1)
        self.assertEqual(self.engine.displayTime, "02:00")

    def test_strict_mode_and_abandon(self) -> None:
        completions: list[tuple] = []
        abandoned: list[tuple] = []
        self.engine.phaseCompleted.connect(
            lambda p, pl, ac, cy, t: completions.append((p, pl, ac, cy, t))
        )
        self.engine.sessionAbandoned.connect(
            lambda p, pl, ac, t, r: abandoned.append((p, pl, ac, t, r))
        )
        self.engine.setFlowMode("strict")
        self.engine.setCustomDurations(1, 1, 2, 2)
        self.engine.setTask("Deep debug", "Code")
        self.engine.start()

        self.clock.advance(25.0)
        self.engine._on_tick()
        self.engine.abandon("External")
        self.assertEqual(self.engine.state, "idle")
        self.assertEqual(self.engine.displayTime, "01:00")
        self.assertEqual(len(abandoned), 1)
        self.assertEqual(abandoned[0], ("focus", 60, 25, "Deep debug", "External"))

        # Complete full focus in strict mode -> never enters overtime, advances to short_break idle
        self.engine.start()
        self.clock.advance(60.0)
        self.engine._on_tick()
        self.assertEqual(len(completions), 1)
        self.assertEqual(self.engine.phase, "short_break")
        self.assertEqual(self.engine.state, "idle")
        self.assertFalse(self.engine.isOvertime)

    def test_full_cycle_progression_and_autostart(self) -> None:
        self.engine.setCustomDurations(1, 1, 2, 2)
        self.engine.setAutoStart(True, True)
        self.engine.start()

        # Cycle 1 focus -> auto-starts short_break (cycle 1)
        self.clock.advance(60.0)
        self.engine._on_tick()
        self.assertEqual(self.engine.phase, "short_break")
        self.assertEqual(self.engine.cycleIndex, 1)
        self.assertEqual(self.engine.state, "running")

        # Short break -> auto-starts focus (cycle 2)
        self.clock.advance(60.0)
        self.engine._on_tick()
        self.assertEqual(self.engine.phase, "focus")
        self.assertEqual(self.engine.cycleIndex, 2)
        self.assertEqual(self.engine.state, "running")

        # Cycle 2 focus -> auto-starts long_break (cycle 2)
        self.clock.advance(60.0)
        self.engine._on_tick()
        self.assertEqual(self.engine.phase, "long_break")
        self.assertEqual(self.engine.cycleIndex, 2)
        self.assertEqual(self.engine.state, "running")

        # Long break -> auto-starts focus (cycle 1)
        self.clock.advance(120.0)
        self.engine._on_tick()
        self.assertEqual(self.engine.phase, "focus")
        self.assertEqual(self.engine.cycleIndex, 1)
        self.assertEqual(self.engine.state, "running")

    def test_persistence_preferences_and_status_dict(self) -> None:
        self.engine.setTask("Draft RFC", "Design")
        self.engine.setPreferences(False, False, True, 10)
        self.engine.applyPreset("deep_work")

        reloaded_cfg = Config(self.cfg_path)
        reloaded = PomodoroEngine(config=reloaded_cfg, clock=self.clock)
        self.assertEqual(reloaded.activeTask, "Draft RFC")
        self.assertEqual(reloaded.activeTag, "Design")
        self.assertFalse(reloaded.closeToTray)
        self.assertFalse(reloaded.urgentNotifications)
        self.assertTrue(reloaded.reducedMotion)
        self.assertEqual(reloaded.dailyGoal, 10)
        self.assertEqual(reloaded.presetName, "deep_work")

        status = reloaded.statusDict()
        for key in (
            "phase",
            "state",
            "isRunning",
            "isOvertime",
            "progress",
            "remainingSeconds",
            "totalSeconds",
            "overtimeSeconds",
            "displayTime",
            "cycleIndex",
            "cyclesBeforeLongBreak",
            "activeTask",
            "activeTag",
        ):
            self.assertIn(key, status)


class TestThemeManager(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls._app = QApplication.instance() or QApplication(sys.argv)

    def test_all_themes_and_visualizers_contract(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            cfg = Config(Path(td) / "config.json")
            mgr = ThemeManager(config=cfg)

            self.assertEqual(len(THEMES), 7)
            self.assertEqual(len(VISUALIZERS), 4)
            self.assertEqual(mgr.themeId, "studio_paper")
            self.assertFalse(mgr.currentTheme["isDark"])
            self.assertEqual(mgr.visualizerId, "radiant_halo")

            required_keys = {
                "id",
                "name",
                "tagline",
                "isDark",
                "bg",
                "surface",
                "elev",
                "text",
                "muted",
                "focus",
                "focusGlow",
                "shortBreak",
                "longBreak",
                "track",
            }
            for t in mgr.themes:
                self.assertEqual(required_keys, set(t.keys()))

            mgr.setThemeByIndex(1)
            self.assertEqual(mgr.themeId, "tomato_ember")
            self.assertTrue(mgr.currentTheme["isDark"])

            mgr.setThemeByIndex(2)
            self.assertEqual(mgr.themeId, "matcha_zen")
            self.assertFalse(mgr.currentTheme["isDark"])

            mgr.setThemeByIndex(6)
            self.assertEqual(mgr.themeId, "frost_minimal")
            self.assertFalse(mgr.currentTheme["isDark"])

            mgr.setVisualizer("horological_dial")
            self.assertEqual(mgr.visualizerId, "horological_dial")

            # Verify persistence
            mgr2 = ThemeManager(config=Config(Path(td) / "config.json"))
            self.assertEqual(mgr2.themeId, "frost_minimal")
            self.assertEqual(mgr2.visualizerId, "horological_dial")


if __name__ == "__main__":
    unittest.main()
