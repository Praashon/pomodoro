"""Local SQLite session persistence and QML stats bridge for Pomodoro Pulse."""

from __future__ import annotations

import csv
import json
import sqlite3
from datetime import date, datetime, timedelta
from pathlib import Path
from typing import Any

from PyQt6.QtCore import QObject, pyqtProperty, pyqtSignal, pyqtSlot

from pomodoro.core.config import Config, get_data_dir

SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS sessions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    started_at TEXT NOT NULL,
    ended_at TEXT NOT NULL,
    local_date TEXT NOT NULL,
    phase TEXT NOT NULL,
    planned_sec INTEGER NOT NULL,
    actual_sec INTEGER NOT NULL,
    completed INTEGER NOT NULL DEFAULT 1,
    cycle_index INTEGER NOT NULL DEFAULT 1,
    task TEXT NOT NULL DEFAULT '',
    tag TEXT NOT NULL DEFAULT 'Focus',
    abandon_reason TEXT NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS idx_sessions_local_date ON sessions(local_date);
CREATE INDEX IF NOT EXISTS idx_sessions_phase ON sessions(phase);
"""


def _default_export_dir() -> Path:
    downloads = Path.home() / "Downloads"
    if downloads.is_dir():
        try:
            probe = downloads / ".pomodoro_write_test"
            probe.touch()
            probe.unlink()
            return downloads
        except OSError:
            pass
    fallback = get_data_dir() / "exports"
    fallback.mkdir(parents=True, exist_ok=True)
    return fallback


class Storage:
    """SQLite-backed storage for Pomodoro session history and analytics."""

    def __init__(self, db_path: Path | str | None = None) -> None:
        if db_path is None:
            resolved = get_data_dir() / "history.db"
            resolved.parent.mkdir(parents=True, exist_ok=True)
            self.db_path: Path | str = resolved
        elif str(db_path) == ":memory:":
            self.db_path = ":memory:"
        else:
            resolved = Path(db_path)
            resolved.parent.mkdir(parents=True, exist_ok=True)
            self.db_path = resolved

        self._conn = sqlite3.connect(str(self.db_path))
        self._conn.row_factory = sqlite3.Row
        if self.db_path != ":memory:":
            try:
                self._conn.execute("PRAGMA journal_mode=WAL;")
            except sqlite3.Error:
                pass
        self._conn.executescript(SCHEMA_SQL)
        self._conn.commit()

    def close(self) -> None:
        if self._conn is not None:
            self._conn.close()

    def log_session(
        self,
        *,
        phase: str,
        planned_sec: int,
        actual_sec: int,
        completed: bool = True,
        cycle_index: int = 1,
        task: str = "",
        tag: str = "Focus",
        abandon_reason: str = "",
        ended_at: datetime | None = None,
    ) -> int:
        end_dt = ended_at if ended_at is not None else datetime.now()
        safe_actual = max(0, int(actual_sec))
        safe_planned = max(0, int(planned_sec))
        start_dt = end_dt - timedelta(seconds=safe_actual)
        clean_tag = (tag or "Focus").strip() or "Focus"

        cur = self._conn.execute(
            """
            INSERT INTO sessions (
                started_at, ended_at, local_date, phase,
                planned_sec, actual_sec, completed, cycle_index,
                task, tag, abandon_reason
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                start_dt.isoformat(timespec="seconds"),
                end_dt.isoformat(timespec="seconds"),
                end_dt.date().isoformat(),
                phase,
                safe_planned,
                safe_actual,
                1 if completed else 0,
                int(cycle_index),
                (task or "").strip(),
                clean_tag,
                (abandon_reason or "").strip(),
            ),
        )
        self._conn.commit()
        return int(cur.lastrowid or 0)

    def get_all_sessions(self) -> list[dict[str, Any]]:
        rows = self._conn.execute(
            """
            SELECT id, started_at, ended_at, local_date, phase,
                   planned_sec, actual_sec, completed, cycle_index,
                   task, tag, abandon_reason
            FROM sessions
            ORDER BY ended_at DESC, id DESC
            """
        ).fetchall()
        result: list[dict[str, Any]] = []
        for r in rows:
            item = dict(r)
            item["completed"] = bool(item["completed"])
            result.append(item)
        return result

    def get_today_summary(self, today: date | None = None) -> dict[str, int]:
        ref = today if today is not None else date.today()
        row = self._conn.execute(
            """
            SELECT COUNT(*) AS cnt, COALESCE(SUM(actual_sec), 0) AS total_sec
            FROM sessions
            WHERE local_date = ? AND phase = 'focus' AND completed = 1
            """,
            (ref.isoformat(),),
        ).fetchone()
        cnt = int(row["cnt"]) if row else 0
        total_sec = int(row["total_sec"]) if row else 0
        return {
            "today_completed": cnt,
            "today_focus_minutes": int(round(total_sec / 60.0)),
        }

    def get_completion_rate(self, days: int = 30, today: date | None = None) -> int:
        ref = today if today is not None else date.today()
        start = (ref - timedelta(days=max(0, days - 1))).isoformat()
        end = ref.isoformat()
        row = self._conn.execute(
            """
            SELECT COUNT(*) AS total_cnt,
                   COALESCE(SUM(CASE WHEN completed = 1 THEN 1 ELSE 0 END), 0) AS done_cnt
            FROM sessions
            WHERE phase = 'focus' AND local_date >= ? AND local_date <= ?
            """,
            (start, end),
        ).fetchone()
        total = int(row["total_cnt"]) if row else 0
        done = int(row["done_cnt"]) if row else 0
        if total == 0:
            return 0
        return int(round((done / total) * 100.0))

    def get_streak_days(
        self, today: date | None = None, rest_grace_days: int = 1
    ) -> int:
        """Compute active focus day streak allowing up to `rest_grace_days` gap days."""
        ref = today if today is not None else date.today()
        rows = self._conn.execute(
            """
            SELECT DISTINCT local_date
            FROM sessions
            WHERE phase = 'focus' AND completed = 1 AND local_date <= ?
            ORDER BY local_date DESC
            """,
            (ref.isoformat(),),
        ).fetchall()
        if not rows:
            return 0

        active_dates = [date.fromisoformat(r["local_date"]) for r in rows]
        max_gap = 1 + max(0, rest_grace_days)

        # If the most recent active day is too far in the past, the streak has expired.
        if (ref - active_dates[0]).days > max_gap:
            return 0

        streak = 1
        prev = active_dates[0]
        for curr in active_dates[1:]:
            gap = (prev - curr).days
            if gap <= max_gap:
                streak += 1
                prev = curr
            else:
                break
        return streak

    def get_week_series(self, today: date | None = None) -> list[dict[str, Any]]:
        ref = today if today is not None else date.today()
        start_date = ref - timedelta(days=6)
        rows = self._conn.execute(
            """
            SELECT local_date,
                   COUNT(*) AS sessions,
                   COALESCE(SUM(actual_sec), 0) AS total_sec
            FROM sessions
            WHERE phase = 'focus' AND completed = 1
              AND local_date >= ? AND local_date <= ?
            GROUP BY local_date
            """,
            (start_date.isoformat(), ref.isoformat()),
        ).fetchall()
        by_day: dict[str, tuple[int, int]] = {
            r["local_date"]: (int(r["total_sec"]), int(r["sessions"])) for r in rows
        }

        series: list[dict[str, Any]] = []
        for offset in range(7):
            d = start_date + timedelta(days=offset)
            iso = d.isoformat()
            total_sec, sess_count = by_day.get(iso, (0, 0))
            series.append(
                {
                    "label": d.strftime("%a"),
                    "minutes": int(round(total_sec / 60.0)),
                    "sessions": sess_count,
                    "isToday": d == ref,
                }
            )
        return series

    def get_today_sessions(self, today: date | None = None) -> list[dict[str, Any]]:
        ref = today if today is not None else date.today()
        rows = self._conn.execute(
            """
            SELECT ended_at, phase, actual_sec, task, tag, completed
            FROM sessions
            WHERE local_date = ?
            ORDER BY ended_at DESC, id DESC
            """,
            (ref.isoformat(),),
        ).fetchall()
        items: list[dict[str, Any]] = []
        for r in rows:
            try:
                end_dt = datetime.fromisoformat(r["ended_at"])
                time_str = end_dt.strftime("%H:%M")
            except ValueError:
                time_str = str(r["ended_at"])[-8:-3]
            actual_sec = int(r["actual_sec"])
            minutes = int(round(actual_sec / 60.0)) if actual_sec > 0 else 0
            if actual_sec > 0 and minutes == 0:
                minutes = 1
            items.append(
                {
                    "time": time_str,
                    "phase": str(r["phase"]),
                    "minutes": minutes,
                    "task": str(r["task"]),
                    "tag": str(r["tag"]),
                    "completed": bool(r["completed"]),
                }
            )
        return items

    def get_tag_breakdown(
        self, days: int = 7, today: date | None = None
    ) -> list[dict[str, Any]]:
        ref = today if today is not None else date.today()
        start = (ref - timedelta(days=max(0, days - 1))).isoformat()
        rows = self._conn.execute(
            """
            SELECT tag,
                   COUNT(*) AS cnt,
                   COALESCE(SUM(actual_sec), 0) AS total_sec
            FROM sessions
            WHERE phase = 'focus' AND completed = 1
              AND local_date >= ? AND local_date <= ?
            GROUP BY tag
            ORDER BY total_sec DESC, cnt DESC, tag ASC
            """,
            (start, ref.isoformat()),
        ).fetchall()
        return [
            {
                "tag": str(r["tag"]),
                "minutes": int(round(int(r["total_sec"]) / 60.0)),
                "count": int(r["cnt"]),
            }
            for r in rows
        ]

    def export_json(self, dest_dir: Path | str | None = None) -> Path:
        out_dir = Path(dest_dir) if dest_dir is not None else _default_export_dir()
        out_dir.mkdir(parents=True, exist_ok=True)
        stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
        out_path = out_dir / f"pomodoro-sessions-{stamp}.json"
        payload = {
            "exported_at": datetime.now().isoformat(timespec="seconds"),
            "sessions": self.get_all_sessions(),
        }
        out_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
        return out_path

    def export_csv(self, dest_dir: Path | str | None = None) -> Path:
        out_dir = Path(dest_dir) if dest_dir is not None else _default_export_dir()
        out_dir.mkdir(parents=True, exist_ok=True)
        stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
        out_path = out_dir / f"pomodoro-sessions-{stamp}.csv"
        fieldnames = [
            "id",
            "started_at",
            "ended_at",
            "local_date",
            "phase",
            "planned_sec",
            "actual_sec",
            "completed",
            "cycle_index",
            "task",
            "tag",
            "abandon_reason",
        ]
        sessions = self.get_all_sessions()
        with out_path.open("w", encoding="utf-8", newline="") as handle:
            writer = csv.DictWriter(handle, fieldnames=fieldnames)
            writer.writeheader()
            for row in sessions:
                writer.writerow(row)
        return out_path


class StatsBridge(QObject):
    """QObject exposing SQLite focus metrics and export actions to QML."""

    statsChanged = pyqtSignal()

    def __init__(
        self,
        storage: Storage | None = None,
        config: Config | None = None,
        export_dir: Path | str | None = None,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._storage = storage if storage is not None else Storage()
        self._config = config
        self._export_dir = Path(export_dir) if export_dir is not None else None
        self._daily_goal = int(config.get("daily_goal", 8)) if config is not None else 8
        self._today_completed = 0
        self._today_focus_minutes = 0
        self._streak_days = 0
        self._completion_rate = 0
        self._week_series: list[dict[str, Any]] = []
        self._today_sessions: list[dict[str, Any]] = []
        self._tag_breakdown: list[dict[str, Any]] = []
        self.refresh()

    @property
    def storage(self) -> Storage:
        return self._storage

    @pyqtProperty(int, notify=statsChanged)
    def todayCompleted(self) -> int:
        return self._today_completed

    @pyqtProperty(int, notify=statsChanged)
    def todayFocusMinutes(self) -> int:
        return self._today_focus_minutes

    @pyqtProperty(int, notify=statsChanged)
    def streakDays(self) -> int:
        return self._streak_days

    @pyqtProperty(int, notify=statsChanged)
    def completionRate(self) -> int:
        return self._completion_rate

    @pyqtProperty(int, notify=statsChanged)
    def dailyGoal(self) -> int:
        return self._daily_goal

    @pyqtProperty("QVariantList", notify=statsChanged)
    def weekSeries(self) -> list[dict[str, Any]]:
        return list(self._week_series)

    @pyqtProperty("QVariantList", notify=statsChanged)
    def todaySessions(self) -> list[dict[str, Any]]:
        return list(self._today_sessions)

    @pyqtProperty("QVariantList", notify=statsChanged)
    def tagBreakdown(self) -> list[dict[str, Any]]:
        return list(self._tag_breakdown)

    @pyqtSlot(int)
    def setDailyGoal(self, goal: int) -> None:
        clamped = max(1, min(32, int(goal)))
        if clamped != self._daily_goal:
            self._daily_goal = clamped
            if self._config is not None:
                self._config.set("daily_goal", clamped)
            self.statsChanged.emit()

    @pyqtSlot()
    def refresh(self) -> None:
        if self._config is not None:
            self._daily_goal = max(1, min(32, int(self._config.get("daily_goal", self._daily_goal))))
        summary = self._storage.get_today_summary()
        self._today_completed = summary["today_completed"]
        self._today_focus_minutes = summary["today_focus_minutes"]
        self._streak_days = self._storage.get_streak_days()
        self._completion_rate = self._storage.get_completion_rate()
        self._week_series = self._storage.get_week_series()
        self._today_sessions = self._storage.get_today_sessions()
        self._tag_breakdown = self._storage.get_tag_breakdown()
        self.statsChanged.emit()

    def record_session(
        self,
        *,
        phase: str,
        planned_sec: int,
        actual_sec: int,
        completed: bool = True,
        cycle_index: int = 1,
        task: str = "",
        tag: str = "Focus",
        abandon_reason: str = "",
    ) -> int:
        row_id = self._storage.log_session(
            phase=phase,
            planned_sec=planned_sec,
            actual_sec=actual_sec,
            completed=completed,
            cycle_index=cycle_index,
            task=task,
            tag=tag,
            abandon_reason=abandon_reason,
        )
        self.refresh()
        return row_id

    @pyqtSlot(str, result=str)
    def exportData(self, fmt: str) -> str:
        normalized = (fmt or "").strip().lower()
        try:
            if normalized == "json":
                return str(self._storage.export_json(self._export_dir))
            if normalized == "csv":
                return str(self._storage.export_csv(self._export_dir))
        except OSError:
            return ""
        return ""
