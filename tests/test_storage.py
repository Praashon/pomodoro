"""Unit tests for SQLite Storage and StatsBridge."""

from __future__ import annotations

import csv
import json
import os
import sys
import tempfile
import unittest
from datetime import date, datetime, timedelta
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

from PyQt6.QtWidgets import QApplication

from pomodoro.core.config import Config
from pomodoro.core.storage import StatsBridge, Storage


class TestStorageAndStats(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls._app = QApplication.instance() or QApplication(sys.argv)

    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.db_path = Path(self._tmp.name) / "history.db"
        self.storage = Storage(db_path=self.db_path)

    def tearDown(self) -> None:
        self.storage.close()
        self._tmp.cleanup()

    def test_today_summary_sessions_and_tags(self) -> None:
        today = date(2026, 6, 15)
        self.storage.log_session(
            phase="focus",
            planned_sec=1500,
            actual_sec=1500,
            completed=True,
            cycle_index=1,
            task="Implement storage",
            tag="Code",
            ended_at=datetime(2026, 6, 15, 9, 30, 0),
        )
        self.storage.log_session(
            phase="short_break",
            planned_sec=300,
            actual_sec=300,
            completed=True,
            cycle_index=1,
            task="",
            tag="Code",
            ended_at=datetime(2026, 6, 15, 9, 35, 0),
        )
        self.storage.log_session(
            phase="focus",
            planned_sec=1500,
            actual_sec=1800,
            completed=True,
            cycle_index=2,
            task="Review spec",
            tag="Design",
            ended_at=datetime(2026, 6, 15, 10, 15, 0),
        )
        self.storage.log_session(
            phase="focus",
            planned_sec=1500,
            actual_sec=420,
            completed=False,
            cycle_index=3,
            task="Interrupted work",
            tag="Code",
            abandon_reason="External",
            ended_at=datetime(2026, 6, 15, 10, 45, 0),
        )

        summary = self.storage.get_today_summary(today=today)
        self.assertEqual(summary["today_completed"], 2)
        self.assertEqual(summary["today_focus_minutes"], 55)  # 25 + 30

        # 2 completed out of 3 focus sessions = 67%
        self.assertEqual(self.storage.get_completion_rate(today=today), 67)

        sessions = self.storage.get_today_sessions(today=today)
        self.assertEqual(len(sessions), 4)
        self.assertEqual(sessions[0]["time"], "10:45")
        self.assertFalse(sessions[0]["completed"])
        self.assertEqual(sessions[1]["task"], "Review spec")
        self.assertEqual(sessions[1]["minutes"], 30)

        tags = self.storage.get_tag_breakdown(today=today)
        self.assertEqual(
            tags,
            [
                {"tag": "Design", "minutes": 30, "count": 1},
                {"tag": "Code", "minutes": 25, "count": 1},
            ],
        )

    def test_week_series_shape_and_values(self) -> None:
        today = date(2026, 6, 15)
        for offset, mins in [(6, 50), (3, 25), (0, 75)]:
            d = today - timedelta(days=offset)
            self.storage.log_session(
                phase="focus",
                planned_sec=mins * 60,
                actual_sec=mins * 60,
                completed=True,
                ended_at=datetime(d.year, d.month, d.day, 14, 0, 0),
            )

        series = self.storage.get_week_series(today=today)
        self.assertEqual(len(series), 7)
        self.assertTrue(series[-1]["isToday"])
        self.assertFalse(any(item["isToday"] for item in series[:-1]))
        self.assertEqual(series[0]["minutes"], 50)
        self.assertEqual(series[3]["minutes"], 25)
        self.assertEqual(series[6]["minutes"], 75)
        self.assertEqual(series[1]["minutes"], 0)

    def test_streak_with_one_day_rest_grace(self) -> None:
        today = date(2026, 6, 20)
        # Empty DB -> 0
        self.assertEqual(self.storage.get_streak_days(today=today), 0)

        def add_day(d: date) -> None:
            self.storage.log_session(
                phase="focus",
                planned_sec=1500,
                actual_sec=1500,
                completed=True,
                ended_at=datetime(d.year, d.month, d.day, 12, 0, 0),
            )

        # Active on 14, (rest 15), active on 16, 17, (rest 18), active on 19 (yesterday)
        # Today is 20 (haven't finished today yet) -> streak should be 4 active days!
        for day_num in (14, 16, 17, 19):
            add_day(date(2026, 6, day_num))
        self.assertEqual(self.storage.get_streak_days(today=today), 4)

        # Adding an older day separated by 2 rest days (11 -> 14 gap=3) should NOT extend streak
        add_day(date(2026, 6, 11))
        self.assertEqual(self.storage.get_streak_days(today=today), 4)

        # If today is 21 (rested 20, haven't worked 21 yet), gap from 19 to 21 is 2 <= 2 -> still alive!
        self.assertEqual(self.storage.get_streak_days(today=date(2026, 6, 21)), 4)

        # If today is 22 (missed 20 AND 21), gap from 19 to 22 is 3 > 2 -> streak broken!
        self.assertEqual(self.storage.get_streak_days(today=date(2026, 6, 22)), 0)

    def test_stats_bridge_and_exports(self) -> None:
        cfg = Config(Path(self._tmp.name) / "config.json")
        export_dir = Path(self._tmp.name) / "exports"
        bridge = StatsBridge(storage=self.storage, config=cfg, export_dir=export_dir)

        signals = []
        bridge.statsChanged.connect(lambda: signals.append(True))

        bridge.record_session(
            phase="focus",
            planned_sec=1500,
            actual_sec=1500,
            completed=True,
            task="Polish UI",
            tag="UI",
        )
        self.assertGreaterEqual(len(signals), 1)
        self.assertEqual(bridge.todayCompleted, 1)
        self.assertEqual(bridge.todayFocusMinutes, 25)
        self.assertEqual(bridge.streakDays, 1)
        self.assertEqual(bridge.completionRate, 100)
        self.assertEqual(len(bridge.weekSeries), 7)
        self.assertEqual(len(bridge.todaySessions), 1)
        self.assertEqual(bridge.tagBreakdown[0]["tag"], "UI")

        bridge.setDailyGoal(10)
        self.assertEqual(bridge.dailyGoal, 10)

        json_path = Path(bridge.exportData("json"))
        self.assertTrue(json_path.is_file())
        parsed = json.loads(json_path.read_text(encoding="utf-8"))
        self.assertEqual(len(parsed["sessions"]), 1)
        self.assertEqual(parsed["sessions"][0]["task"], "Polish UI")

        csv_path = Path(bridge.exportData("csv"))
        self.assertTrue(csv_path.is_file())
        with csv_path.open("r", encoding="utf-8", newline="") as handle:
            rows = list(csv.DictReader(handle))
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["tag"], "UI")

        self.assertEqual(bridge.exportData("invalid"), "")


if __name__ == "__main__":
    unittest.main()
