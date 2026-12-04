"""Monotonic, drift-free Pomodoro timer engine with Gentle Overtime and Strict Mode."""

from __future__ import annotations

import math
import time
from typing import Any, Callable

from PyQt6.QtCore import QObject, QTimer, pyqtProperty, pyqtSignal, pyqtSlot

from pomodoro.core.config import Config

VALID_PHASES = ("focus", "short_break", "long_break")
VALID_FLOW_MODES = ("gentle_overtime", "strict")

PRESETS: dict[str, dict[str, int]] = {
    "classic": {
        "focus_minutes": 25,
        "short_break_minutes": 5,
        "long_break_minutes": 15,
        "cycles_before_long_break": 4,
    },
    "deep_work": {
        "focus_minutes": 50,
        "short_break_minutes": 10,
        "long_break_minutes": 25,
        "cycles_before_long_break": 4,
    },
    "sprint": {
        "focus_minutes": 15,
        "short_break_minutes": 3,
        "long_break_minutes": 10,
        "cycles_before_long_break": 4,
    },
}

VISIBLE_TICK_MS = 33
BACKGROUND_TICK_MS = 500


class PomodoroEngine(QObject):
    """Core state machine and monotonic timer exposed to QML, tray, and IPC."""

    stateChanged = pyqtSignal()
    phaseChanged = pyqtSignal()
    tickUpdated = pyqtSignal()
    settingsChanged = pyqtSignal()
    taskChanged = pyqtSignal()
    phaseCompleted = pyqtSignal(str, int, int, int, str)
    secondTicked = pyqtSignal(int)
    interactionPulse = pyqtSignal(str)
    sessionAbandoned = pyqtSignal(str, int, int, str, str)

    def __init__(
        self,
        config: Config | None = None,
        clock: Callable[[], float] | None = None,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._config = config
        self._clock: Callable[[], float] = clock if clock is not None else time.monotonic

        # Load persisted settings (with safe clamping)
        cfg = config
        preset = str(cfg.get("preset_name", "classic")) if cfg else "classic"
        self._preset_name: str = preset if preset in (*PRESETS, "custom") else "classic"
        self._focus_minutes: int = self._clamp(
            int(cfg.get("focus_minutes", 25)) if cfg else 25, 1, 180
        )
        self._short_break_minutes: int = self._clamp(
            int(cfg.get("short_break_minutes", 5)) if cfg else 5, 1, 60
        )
        self._long_break_minutes: int = self._clamp(
            int(cfg.get("long_break_minutes", 15)) if cfg else 15, 1, 90
        )
        self._cycles_before_long_break: int = self._clamp(
            int(cfg.get("cycles_before_long_break", 4)) if cfg else 4, 1, 12
        )

        flow = str(cfg.get("flow_mode", "gentle_overtime")) if cfg else "gentle_overtime"
        self._flow_mode: str = flow if flow in VALID_FLOW_MODES else "gentle_overtime"
        self._auto_start_break: bool = bool(cfg.get("auto_start_break", False)) if cfg else False
        self._auto_start_focus: bool = bool(cfg.get("auto_start_focus", False)) if cfg else False
        self._reduced_motion: bool = bool(cfg.get("reduced_motion", False)) if cfg else False
        self._close_to_tray: bool = bool(cfg.get("close_to_tray", True)) if cfg else True
        self._urgent_notifications: bool = (
            bool(cfg.get("urgent_notifications", True)) if cfg else True
        )
        self._daily_goal: int = self._clamp(int(cfg.get("daily_goal", 8)) if cfg else 8, 1, 32)

        self._active_task: str = str(cfg.get("active_task", "")) if cfg else ""
        self._active_tag: str = str(cfg.get("active_tag", "Focus")) if cfg else "Focus"
        if not self._active_tag.strip():
            self._active_tag = "Focus"

        # Runtime state
        self._phase: str = "focus"
        self._state: str = "idle"
        self._cycle_index: int = 1
        self._total_seconds: int = self._phase_duration_seconds(self._phase)
        self._elapsed_seconds: float = 0.0
        self._overtime_seconds: int = 0
        self._anchor_time: float = 0.0
        self._anchor_elapsed: float = 0.0
        self._completed_emitted: bool = False
        self._paused_from_overtime: bool = False
        self._last_whole_second: int = self._total_seconds
        self._last_overtime_whole: int = 0
        self._is_background: bool = False

        self._timer = QTimer(self)
        self._timer.setInterval(VISIBLE_TICK_MS)
        self._timer.timeout.connect(self._on_tick)

    @staticmethod
    def _clamp(value: int, low: int, high: int) -> int:
        return max(low, min(high, value))

    def _phase_duration_seconds(self, phase: str) -> int:
        if phase == "short_break":
            return self._short_break_minutes * 60
        if phase == "long_break":
            return self._long_break_minutes * 60
        return self._focus_minutes * 60

    # --- Properties ---

    @pyqtProperty(str, notify=phaseChanged)
    def phase(self) -> str:
        return self._phase

    @pyqtProperty(str, notify=stateChanged)
    def state(self) -> str:
        return self._state

    @pyqtProperty(bool, notify=stateChanged)
    def isRunning(self) -> bool:
        return self._state in ("running", "overtime")

    @pyqtProperty(bool, notify=stateChanged)
    def isOvertime(self) -> bool:
        return self._state == "overtime"

    @pyqtProperty(float, notify=tickUpdated)
    def progress(self) -> float:
        if self._state == "overtime" or self._total_seconds <= 0:
            return 1.0 if self._state == "overtime" else 0.0
        return max(0.0, min(1.0, self._elapsed_seconds / float(self._total_seconds)))

    @pyqtProperty(float, notify=tickUpdated)
    def remainingSeconds(self) -> float:
        if self._state == "overtime":
            return 0.0
        return max(0.0, float(self._total_seconds) - self._elapsed_seconds)

    @pyqtProperty(int, notify=tickUpdated)
    def totalSeconds(self) -> int:
        return self._total_seconds

    @pyqtProperty(int, notify=tickUpdated)
    def overtimeSeconds(self) -> int:
        return self._overtime_seconds

    @pyqtProperty(str, notify=tickUpdated)
    def displayTime(self) -> str:
        if self._state == "overtime" or (self._state == "paused" and self._paused_from_overtime):
            mins, secs = divmod(max(0, self._overtime_seconds), 60)
            return f"+{mins:02d}:{secs:02d}"
        whole = int(math.ceil(self.remainingSeconds))
        whole = max(0, min(self._total_seconds, whole))
        mins, secs = divmod(whole, 60)
        return f"{mins:02d}:{secs:02d}"

    @pyqtProperty(int, notify=phaseChanged)
    def cycleIndex(self) -> int:
        return self._cycle_index

    @pyqtProperty(int, notify=settingsChanged)
    def cyclesBeforeLongBreak(self) -> int:
        return self._cycles_before_long_break

    @pyqtProperty(str, notify=taskChanged)
    def activeTask(self) -> str:
        return self._active_task

    @pyqtProperty(str, notify=taskChanged)
    def activeTag(self) -> str:
        return self._active_tag

    @pyqtProperty(str, notify=settingsChanged)
    def presetName(self) -> str:
        return self._preset_name

    @pyqtProperty(int, notify=settingsChanged)
    def focusMinutes(self) -> int:
        return self._focus_minutes

    @pyqtProperty(int, notify=settingsChanged)
    def shortBreakMinutes(self) -> int:
        return self._short_break_minutes

    @pyqtProperty(int, notify=settingsChanged)
    def longBreakMinutes(self) -> int:
        return self._long_break_minutes

    @pyqtProperty(str, notify=settingsChanged)
    def flowMode(self) -> str:
        return self._flow_mode

    @pyqtProperty(bool, notify=settingsChanged)
    def autoStartBreak(self) -> bool:
        return self._auto_start_break

    @pyqtProperty(bool, notify=settingsChanged)
    def autoStartFocus(self) -> bool:
        return self._auto_start_focus

    @pyqtProperty(bool, notify=settingsChanged)
    def reducedMotion(self) -> bool:
        return self._reduced_motion

    @pyqtProperty(bool, notify=settingsChanged)
    def closeToTray(self) -> bool:
        return self._close_to_tray

    @pyqtProperty(bool, notify=settingsChanged)
    def urgentNotifications(self) -> bool:
        return self._urgent_notifications

    @pyqtProperty(int, notify=settingsChanged)
    def dailyGoal(self) -> int:
        return self._daily_goal

    @property
    def tickIntervalMs(self) -> int:
        """Current internal QTimer cadence (33ms visible, 500ms background)."""
        return self._timer.interval()

    # --- Internal helpers ---

    def _compute_next_phase(self) -> tuple[str, int]:
        if self._phase == "focus":
            if self._cycle_index >= self._cycles_before_long_break:
                return ("long_break", self._cycles_before_long_break)
            return ("short_break", self._cycle_index)
        if self._phase == "short_break":
            next_cycle = self._cycle_index + 1
            if next_cycle > self._cycles_before_long_break:
                next_cycle = 1
            return ("focus", next_cycle)
        # long_break -> fresh cycle 1 focus
        return ("focus", 1)

    def _load_phase_state(self, phase: str, cycle_index: int) -> None:
        self._phase = phase
        self._cycle_index = self._clamp(cycle_index, 1, self._cycles_before_long_break)
        self._total_seconds = self._phase_duration_seconds(phase)
        self._elapsed_seconds = 0.0
        self._overtime_seconds = 0
        self._anchor_elapsed = 0.0
        self._anchor_time = self._clock()
        self._completed_emitted = False
        self._paused_from_overtime = False
        self._last_whole_second = self._total_seconds
        self._last_overtime_whole = 0

    def _start_running_internal(self, emit_pulse: bool = True) -> None:
        self._anchor_time = self._clock()
        self._anchor_elapsed = self._elapsed_seconds
        target_state = "overtime" if self._paused_from_overtime else "running"
        self._paused_from_overtime = False
        self._state = target_state
        if not self._timer.isActive():
            self._timer.start(BACKGROUND_TICK_MS if self._is_background else VISIBLE_TICK_MS)
        self.stateChanged.emit()
        self.tickUpdated.emit()
        if emit_pulse:
            self.interactionPulse.emit("start")

    def _on_tick(self) -> None:
        if self._state not in ("running", "overtime"):
            return

        now = self._clock()
        elapsed = self._anchor_elapsed + max(0.0, now - self._anchor_time)
        self._elapsed_seconds = elapsed

        if self._state == "running":
            if elapsed >= float(self._total_seconds):
                self._handle_phase_reached_zero(elapsed)
                return

            whole_rem = int(math.ceil(max(0.0, float(self._total_seconds) - elapsed)))
            if whole_rem < self._last_whole_second:
                self._last_whole_second = whole_rem
                self.secondTicked.emit(whole_rem)
            self.tickUpdated.emit()
            return

        # Overtime tick
        overtime_whole = max(0, int(elapsed - float(self._total_seconds)))
        if overtime_whole > self._last_overtime_whole:
            self._overtime_seconds = overtime_whole
            self._last_overtime_whole = overtime_whole
            self.secondTicked.emit(0)
        else:
            self._overtime_seconds = overtime_whole
        self.tickUpdated.emit()

    def _handle_phase_reached_zero(self, elapsed: float) -> None:
        if self._last_whole_second > 0:
            self._last_whole_second = 0
            self.secondTicked.emit(0)

        completed_phase = self._phase
        planned_sec = self._total_seconds
        actual_sec = self._total_seconds
        completed_cycle = self._cycle_index
        completed_task = self._active_task

        should_emit_completion = not self._completed_emitted
        self._completed_emitted = True

        # Decide post-zero transition
        next_phase, next_cycle = self._compute_next_phase()
        auto_advance = (
            (completed_phase == "focus" and self._auto_start_break)
            or (completed_phase in ("short_break", "long_break") and self._auto_start_focus)
        )

        if self._flow_mode == "gentle_overtime" and not auto_advance:
            self._state = "overtime"
            self._overtime_seconds = max(0, int(elapsed - float(self._total_seconds)))
            self._last_overtime_whole = self._overtime_seconds
            self.stateChanged.emit()
            self.tickUpdated.emit()
            if should_emit_completion:
                self.phaseCompleted.emit(
                    completed_phase, planned_sec, actual_sec, completed_cycle, completed_task
                )
            return

        # Either strict mode OR auto-start enabled: advance cleanly to next phase
        self._timer.stop()
        if should_emit_completion:
            self.phaseCompleted.emit(
                completed_phase, planned_sec, actual_sec, completed_cycle, completed_task
            )

        self._load_phase_state(next_phase, next_cycle)
        if auto_advance:
            self._state = "running"
            self._anchor_time = self._clock()
            self._anchor_elapsed = 0.0
            self._timer.start(BACKGROUND_TICK_MS if self._is_background else VISIBLE_TICK_MS)
        else:
            self._state = "idle"
        self.phaseChanged.emit()
        self.stateChanged.emit()
        self.tickUpdated.emit()

    # --- Public Slots ---

    @pyqtSlot()
    def start(self) -> None:
        if self._state in ("running", "overtime"):
            return
        self._start_running_internal(emit_pulse=True)

    @pyqtSlot()
    def pause(self) -> None:
        if self._state not in ("running", "overtime"):
            return
        now = self._clock()
        self._elapsed_seconds = self._anchor_elapsed + max(0.0, now - self._anchor_time)
        self._paused_from_overtime = self._state == "overtime"
        if self._paused_from_overtime:
            self._overtime_seconds = max(0, int(self._elapsed_seconds - float(self._total_seconds)))
        self._timer.stop()
        self._state = "paused"
        self.stateChanged.emit()
        self.tickUpdated.emit()
        self.interactionPulse.emit("pause")

    @pyqtSlot()
    def toggle(self) -> None:
        if self._state in ("running", "overtime"):
            self.pause()
        else:
            self.start()

    @pyqtSlot()
    def reset(self) -> None:
        self._timer.stop()
        self._load_phase_state(self._phase, self._cycle_index)
        self._state = "idle"
        self.stateChanged.emit()
        self.tickUpdated.emit()
        self.interactionPulse.emit("reset")

    @pyqtSlot()
    def skip(self) -> None:
        self._timer.stop()
        next_phase, next_cycle = self._compute_next_phase()
        self._load_phase_state(next_phase, next_cycle)
        self._state = "idle"
        self.phaseChanged.emit()
        self.stateChanged.emit()
        self.tickUpdated.emit()
        self.interactionPulse.emit("skip")

    @pyqtSlot(str)
    def abandon(self, reason: str) -> None:
        if self._state in ("running", "overtime"):
            now = self._clock()
            self._elapsed_seconds = self._anchor_elapsed + max(0.0, now - self._anchor_time)
        actual_sec = int(round(self._elapsed_seconds))
        planned_sec = self._total_seconds
        abandoned_phase = self._phase
        abandoned_task = self._active_task

        self._timer.stop()
        self._load_phase_state(self._phase, self._cycle_index)
        self._state = "idle"
        self.stateChanged.emit()
        self.tickUpdated.emit()
        self.interactionPulse.emit("reset")
        self.sessionAbandoned.emit(
            abandoned_phase, planned_sec, actual_sec, abandoned_task, (reason or "").strip()
        )

    @pyqtSlot(int)
    def extendMinutes(self, mins: int) -> None:
        delta_sec = int(mins) * 60
        if delta_sec == 0:
            return

        if self._state in ("running", "overtime"):
            now = self._clock()
            self._elapsed_seconds = self._anchor_elapsed + max(0.0, now - self._anchor_time)
            self._anchor_time = now
            self._anchor_elapsed = self._elapsed_seconds

        if self._state == "overtime" or (self._state == "paused" and self._paused_from_overtime):
            if delta_sec > 0:
                self._total_seconds = int(math.floor(self._elapsed_seconds)) + delta_sec
                self._overtime_seconds = 0
                self._last_overtime_whole = 0
                self._completed_emitted = False
                self._last_whole_second = delta_sec
                if self._state == "overtime":
                    self._state = "running"
                else:
                    self._paused_from_overtime = False
                self.stateChanged.emit()
        else:
            self._total_seconds = max(60, self._total_seconds + delta_sec)
            self._last_whole_second = int(
                math.ceil(max(0.0, float(self._total_seconds) - self._elapsed_seconds))
            )

        self.tickUpdated.emit()
        self.interactionPulse.emit("extend")

    @pyqtSlot(str)
    def setPhase(self, phase: str) -> None:
        if phase not in VALID_PHASES:
            return
        self._timer.stop()
        self._load_phase_state(phase, self._cycle_index)
        self._state = "idle"
        self.phaseChanged.emit()
        self.stateChanged.emit()
        self.tickUpdated.emit()

    @pyqtSlot()
    def advanceAfterOvertime(self) -> None:
        self._timer.stop()
        next_phase, next_cycle = self._compute_next_phase()
        self._load_phase_state(next_phase, next_cycle)
        self.phaseChanged.emit()
        self._start_running_internal(emit_pulse=True)

    @pyqtSlot(str)
    def applyPreset(self, name: str) -> None:
        preset = PRESETS.get(name)
        if preset is None:
            return
        self._preset_name = name
        self._focus_minutes = preset["focus_minutes"]
        self._short_break_minutes = preset["short_break_minutes"]
        self._long_break_minutes = preset["long_break_minutes"]
        self._cycles_before_long_break = preset["cycles_before_long_break"]
        if self._cycle_index > self._cycles_before_long_break:
            self._cycle_index = 1
            self.phaseChanged.emit()

        if self._config is not None:
            self._config.update(
                {
                    "preset_name": self._preset_name,
                    "focus_minutes": self._focus_minutes,
                    "short_break_minutes": self._short_break_minutes,
                    "long_break_minutes": self._long_break_minutes,
                    "cycles_before_long_break": self._cycles_before_long_break,
                }
            )

        if self._state == "idle":
            self._total_seconds = self._phase_duration_seconds(self._phase)
            self._last_whole_second = self._total_seconds
            self.tickUpdated.emit()

        self.settingsChanged.emit()

    @pyqtSlot(int, int, int, int)
    def setCustomDurations(
        self, focusMin: int, shortMin: int, longMin: int, cycles: int
    ) -> None:
        self._preset_name = "custom"
        self._focus_minutes = self._clamp(int(focusMin), 1, 180)
        self._short_break_minutes = self._clamp(int(shortMin), 1, 60)
        self._long_break_minutes = self._clamp(int(longMin), 1, 90)
        self._cycles_before_long_break = self._clamp(int(cycles), 1, 12)
        if self._cycle_index > self._cycles_before_long_break:
            self._cycle_index = 1
            self.phaseChanged.emit()

        if self._config is not None:
            self._config.update(
                {
                    "preset_name": self._preset_name,
                    "focus_minutes": self._focus_minutes,
                    "short_break_minutes": self._short_break_minutes,
                    "long_break_minutes": self._long_break_minutes,
                    "cycles_before_long_break": self._cycles_before_long_break,
                }
            )

        if self._state == "idle":
            self._total_seconds = self._phase_duration_seconds(self._phase)
            self._last_whole_second = self._total_seconds
            self.tickUpdated.emit()

        self.settingsChanged.emit()

    @pyqtSlot(str, str)
    def setTask(self, task: str, tag: str) -> None:
        clean_task = (task or "").strip()
        clean_tag = (tag or "").strip() or "Focus"
        if clean_task == self._active_task and clean_tag == self._active_tag:
            return
        self._active_task = clean_task
        self._active_tag = clean_tag
        if self._config is not None:
            self._config.update(
                {
                    "active_task": self._active_task,
                    "active_tag": self._active_tag,
                }
            )
        self.taskChanged.emit()

    @pyqtSlot(str)
    def setFlowMode(self, mode: str) -> None:
        if mode not in VALID_FLOW_MODES or mode == self._flow_mode:
            return
        self._flow_mode = mode
        if self._config is not None:
            self._config.set("flow_mode", mode)
        self.settingsChanged.emit()

    @pyqtSlot(bool, bool)
    def setAutoStart(self, breakAuto: bool, focusAuto: bool) -> None:
        b = bool(breakAuto)
        f = bool(focusAuto)
        if b == self._auto_start_break and f == self._auto_start_focus:
            return
        self._auto_start_break = b
        self._auto_start_focus = f
        if self._config is not None:
            self._config.update({"auto_start_break": b, "auto_start_focus": f})
        self.settingsChanged.emit()

    @pyqtSlot(bool, bool, bool, int)
    def setPreferences(
        self, closeToTray: bool, urgentNotif: bool, reducedMotion: bool, dailyGoal: int
    ) -> None:
        ct = bool(closeToTray)
        un = bool(urgentNotif)
        rm = bool(reducedMotion)
        dg = self._clamp(int(dailyGoal), 1, 32)
        if (
            ct == self._close_to_tray
            and un == self._urgent_notifications
            and rm == self._reduced_motion
            and dg == self._daily_goal
        ):
            return
        self._close_to_tray = ct
        self._urgent_notifications = un
        self._reduced_motion = rm
        self._daily_goal = dg
        if self._config is not None:
            self._config.update(
                {
                    "close_to_tray": ct,
                    "urgent_notifications": un,
                    "reduced_motion": rm,
                    "daily_goal": dg,
                }
            )
        self.settingsChanged.emit()

    @pyqtSlot(bool)
    def setBackgroundMode(self, isHidden: bool) -> None:
        hidden = bool(isHidden)
        self._is_background = hidden
        interval = BACKGROUND_TICK_MS if hidden else VISIBLE_TICK_MS
        self._timer.setInterval(interval)
        if not hidden and self._state in ("running", "overtime"):
            # Snap immediately to exact monotonic time on window restore
            self._on_tick()

    @pyqtSlot(result="QVariantMap")
    def statusDict(self) -> dict[str, Any]:
        return {
            "phase": self._phase,
            "state": self._state,
            "isRunning": self.isRunning,
            "isOvertime": self.isOvertime,
            "progress": round(self.progress, 4),
            "remainingSeconds": round(self.remainingSeconds, 2),
            "totalSeconds": self._total_seconds,
            "overtimeSeconds": self._overtime_seconds,
            "displayTime": self.displayTime,
            "cycleIndex": self._cycle_index,
            "cyclesBeforeLongBreak": self._cycles_before_long_break,
            "activeTask": self._active_task,
            "activeTag": self._active_tag,
            "presetName": self._preset_name,
            "flowMode": self._flow_mode,
        }
