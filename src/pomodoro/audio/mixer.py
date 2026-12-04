"""QtMultimedia audio mixer with tactile UI clicks, chimes, ticks, and ambient fades."""

from __future__ import annotations

import os
from pathlib import Path
from typing import Any

from PyQt6.QtCore import QCoreApplication, QObject, QTimer, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
from PyQt6.QtMultimedia import QAudioOutput, QMediaDevices, QMediaPlayer, QSoundEffect

from pomodoro.audio.synth import AMBIENT_CHANNELS, CHIME_DEFS, CLICK_KINDS, AudioSynth
from pomodoro.core.config import Config

_VALID_CHIMES = {c["id"] for c in CHIME_DEFS}
FADE_TICK_MS = 30
FADE_STEP = 0.065  # ~450ms full 0 -> 1 ramp


class AudioMixer(QObject):
    """Multi-channel audio engine safe for both PipeWire desktops and headless runs."""

    settingsChanged = pyqtSignal()
    volumesChanged = pyqtSignal()

    def __init__(
        self,
        config: Config | None = None,
        cache_dir: Path | str | None = None,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._config = config
        self._synth = AudioSynth(cache_dir=cache_dir)

        # Persisted settings
        cfg = config
        chime = str(cfg.get("chime_id", "tibetan_bowl")) if cfg else "tibetan_bowl"
        self._chime_id: str = chime if chime in _VALID_CHIMES else "tibetan_bowl"
        self._muted: bool = bool(cfg.get("muted", False)) if cfg else False
        self._sfx_enabled: bool = bool(cfg.get("sfx_enabled", True)) if cfg else True
        self._tick_enabled: bool = bool(cfg.get("tick_enabled", False)) if cfg else False
        self._tick_volume: float = self._clamp01(float(cfg.get("tick_volume", 0.35)) if cfg else 0.35)
        self._chime_volume: float = self._clamp01(
            float(cfg.get("chime_volume", 0.75)) if cfg else 0.75
        )
        self._auto_mute_on_break: bool = (
            bool(cfg.get("auto_mute_on_break", True)) if cfg else True
        )

        self._ambient_volumes: dict[str, float] = {
            "brown": self._clamp01(float(cfg.get("brown_volume", 0.0)) if cfg else 0.0),
            "rain": self._clamp01(float(cfg.get("rain_volume", 0.0)) if cfg else 0.0),
            "lofi": self._clamp01(float(cfg.get("lofi_volume", 0.0)) if cfg else 0.0),
            "fire": self._clamp01(float(cfg.get("fire_volume", 0.0)) if cfg else 0.0),
        }

        # Live mixer/fade state
        self._timer_running: bool = False
        self._timer_phase: str = "focus"
        self._preview_active: bool = False
        self._current_gains: dict[str, float] = {ch: 0.0 for ch in AMBIENT_CHANNELS}
        self._target_gains: dict[str, float] = {ch: 0.0 for ch in AMBIENT_CHANNELS}

        # Sound asset paths (generate/verify cache)
        self._paths: dict[str, Path] = {}
        try:
            self._paths = self._synth.ensure_all()
        except OSError:
            self._paths = {}

        # QtMultimedia objects (lazily initialized only when a real audio output exists)
        self._sfx_effects: dict[str, QSoundEffect] = {}
        self._ambient_players: dict[str, tuple[QMediaPlayer, QAudioOutput]] = {}
        self._backends_ready: bool = False

        self._fade_timer = QTimer(self)
        self._fade_timer.setInterval(FADE_TICK_MS)
        self._fade_timer.timeout.connect(self._step_fades)

        self._recompute_ambient_targets()

    @staticmethod
    def _clamp01(value: float) -> float:
        return max(0.0, min(1.0, float(value)))

    def _can_use_hardware_audio(self) -> bool:
        if QCoreApplication.instance() is None:
            return False
        if os.environ.get("QT_QPA_PLATFORM", "").lower() == "offscreen":
            return False
        try:
            return len(QMediaDevices.audioOutputs()) > 0
        except Exception:
            return False

    def _ensure_backends(self) -> bool:
        if self._backends_ready:
            return True
        if not self._can_use_hardware_audio() or not self._paths:
            return False
        try:
            for sound_id, path in self._paths.items():
                if sound_id.startswith("ambient_"):
                    continue
                effect = QSoundEffect(self)
                effect.setSource(QUrl.fromLocalFile(str(path)))
                self._sfx_effects[sound_id] = effect

            for ch in AMBIENT_CHANNELS:
                sound_id = f"ambient_{ch}"
                path = self._paths.get(sound_id)
                if path is None:
                    continue
                player = QMediaPlayer(self)
                output = QAudioOutput(self)
                output.setVolume(0.0)
                player.setAudioOutput(output)
                player.setLoops(QMediaPlayer.Loops.Infinite)
                player.setSource(QUrl.fromLocalFile(str(path)))
                self._ambient_players[ch] = (player, output)

            self._backends_ready = True
            return True
        except Exception:
            self._sfx_effects.clear()
            self._ambient_players.clear()
            self._backends_ready = False
            return False

    # --- Properties ---

    @pyqtProperty(str, notify=settingsChanged)
    def chimeId(self) -> str:
        return self._chime_id

    @pyqtProperty("QVariantList", constant=True)
    def chimes(self) -> list[dict[str, str]]:
        return [dict(c) for c in CHIME_DEFS]

    @pyqtProperty(bool, notify=settingsChanged)
    def muted(self) -> bool:
        return self._muted

    @pyqtProperty(bool, notify=settingsChanged)
    def sfxEnabled(self) -> bool:
        return self._sfx_enabled

    @pyqtProperty(bool, notify=settingsChanged)
    def tickEnabled(self) -> bool:
        return self._tick_enabled

    @pyqtProperty(float, notify=settingsChanged)
    def tickVolume(self) -> float:
        return self._tick_volume

    @pyqtProperty(float, notify=settingsChanged)
    def chimeVolume(self) -> float:
        return self._chime_volume

    @pyqtProperty(bool, notify=settingsChanged)
    def autoMuteOnBreak(self) -> bool:
        return self._auto_mute_on_break

    @pyqtProperty(float, notify=volumesChanged)
    def brownVolume(self) -> float:
        return self._ambient_volumes["brown"]

    @pyqtProperty(float, notify=volumesChanged)
    def rainVolume(self) -> float:
        return self._ambient_volumes["rain"]

    @pyqtProperty(float, notify=volumesChanged)
    def lofiVolume(self) -> float:
        return self._ambient_volumes["lofi"]

    @pyqtProperty(float, notify=volumesChanged)
    def fireVolume(self) -> float:
        return self._ambient_volumes["fire"]

    @property
    def targetAmbientGains(self) -> dict[str, float]:
        """Inspectable target gains for diagnostics and unit tests."""
        return dict(self._target_gains)

    @property
    def currentAmbientGains(self) -> dict[str, float]:
        """Inspectable live interpolated gains for diagnostics and unit tests."""
        return dict(self._current_gains)

    # --- Playback Slots ---

    def _play_effect(self, sound_id: str, volume: float) -> None:
        if self._muted or volume <= 0.0:
            return
        if not self._ensure_backends():
            return
        effect = self._sfx_effects.get(sound_id)
        if effect is None:
            return
        try:
            effect.setVolume(self._clamp01(volume))
            effect.play()
        except Exception:
            pass

    @pyqtSlot(str)
    def playClick(self, kind: str) -> None:
        if not self._sfx_enabled or self._muted:
            return
        normalized = kind if kind in CLICK_KINDS else "tap"
        # Keep UI clicks refined and subtle (~0.32-0.38 gain)
        self._play_effect(f"click_{normalized}", 0.36)

    @pyqtSlot(str)
    def playChime(self, chimeId: str) -> None:
        if self._muted:
            return
        target = chimeId if chimeId in _VALID_CHIMES else self._chime_id
        self._play_effect(target, self._chime_volume)

    @pyqtSlot(bool)
    def playTick(self, accent: bool) -> None:
        if not self._tick_enabled or self._muted:
            return
        sound_id = "tick_a" if accent else "tick_b"
        self._play_effect(sound_id, self._tick_volume * 0.55)

    # --- Settings Slots ---

    @pyqtSlot(str)
    def setChime(self, chimeId: str) -> None:
        if chimeId not in _VALID_CHIMES or chimeId == self._chime_id:
            return
        self._chime_id = chimeId
        if self._config is not None:
            self._config.set("chime_id", chimeId)
        self.settingsChanged.emit()

    @pyqtSlot(bool)
    def setMuted(self, muted: bool) -> None:
        m = bool(muted)
        if m == self._muted:
            return
        self._muted = m
        if self._config is not None:
            self._config.set("muted", m)
        self._recompute_ambient_targets()
        self.settingsChanged.emit()

    @pyqtSlot()
    def toggleMute(self) -> None:
        self.setMuted(not self._muted)

    @pyqtSlot(bool)
    def setSfxEnabled(self, v: bool) -> None:
        val = bool(v)
        if val == self._sfx_enabled:
            return
        self._sfx_enabled = val
        if self._config is not None:
            self._config.set("sfx_enabled", val)
        self.settingsChanged.emit()

    @pyqtSlot(bool)
    def setTickEnabled(self, v: bool) -> None:
        val = bool(v)
        if val == self._tick_enabled:
            return
        self._tick_enabled = val
        if self._config is not None:
            self._config.set("tick_enabled", val)
        self.settingsChanged.emit()

    @pyqtSlot(float)
    def setTickVolume(self, v: float) -> None:
        val = self._clamp01(v)
        if abs(val - self._tick_volume) < 1e-4:
            return
        self._tick_volume = val
        if self._config is not None:
            self._config.set("tick_volume", round(val, 4))
        self.settingsChanged.emit()

    @pyqtSlot(float)
    def setChimeVolume(self, v: float) -> None:
        val = self._clamp01(v)
        if abs(val - self._chime_volume) < 1e-4:
            return
        self._chime_volume = val
        if self._config is not None:
            self._config.set("chime_volume", round(val, 4))
        self.settingsChanged.emit()

    @pyqtSlot(bool)
    def setAutoMuteOnBreak(self, v: bool) -> None:
        val = bool(v)
        if val == self._auto_mute_on_break:
            return
        self._auto_mute_on_break = val
        if self._config is not None:
            self._config.set("auto_mute_on_break", val)
        self._recompute_ambient_targets()
        self.settingsChanged.emit()

    @pyqtSlot(str, float)
    def setAmbientVolume(self, channel: str, volume: float) -> None:
        if channel not in AMBIENT_CHANNELS:
            return
        val = self._clamp01(volume)
        if abs(val - self._ambient_volumes[channel]) < 1e-4:
            return
        self._ambient_volumes[channel] = val
        if val > 0.0:
            # Allow immediate audible preview while mixing sliders in the sound drawer
            self._preview_active = True
        if self._config is not None:
            self._config.set(f"{channel}_volume", round(val, 4))
        self._recompute_ambient_targets()
        self.volumesChanged.emit()

    @pyqtSlot(bool, str)
    def syncWithTimer(self, isRunning: bool, phase: str) -> None:
        running = bool(isRunning)
        # Transitioning from running -> paused/stopped ends preview so ambient fades out cleanly
        if self._timer_running and not running:
            self._preview_active = False
        elif running:
            self._preview_active = False
        self._timer_running = running
        self._timer_phase = phase or "focus"
        self._recompute_ambient_targets()

    # --- Smooth Fade Engine ---

    def _should_play_ambient(self) -> bool:
        if self._muted:
            return False
        is_break = self._timer_phase in ("short_break", "long_break")
        if is_break and self._auto_mute_on_break:
            return False
        return self._timer_running or self._preview_active

    def _recompute_ambient_targets(self) -> None:
        allow = self._should_play_ambient()
        needs_fade = False
        for ch in AMBIENT_CHANNELS:
            target = (self._ambient_volumes[ch] * 0.65) if allow else 0.0
            self._target_gains[ch] = target
            if abs(self._current_gains[ch] - target) > 1e-4:
                needs_fade = True

        if needs_fade and not self._fade_timer.isActive():
            self._fade_timer.start()

    def _step_fades(self) -> None:
        still_fading = False
        has_hw = self._ensure_backends() if any(
            g > 0.0 for g in self._target_gains.values()
        ) else self._backends_ready

        for ch in AMBIENT_CHANNELS:
            cur = self._current_gains[ch]
            tgt = self._target_gains[ch]
            diff = tgt - cur
            if abs(diff) <= FADE_STEP:
                nxt = tgt
            else:
                nxt = cur + (FADE_STEP if diff > 0 else -FADE_STEP)
                still_fading = True
            self._current_gains[ch] = max(0.0, min(1.0, nxt))

            if has_hw and ch in self._ambient_players:
                player, output = self._ambient_players[ch]
                try:
                    output.setVolume(self._current_gains[ch])
                    if self._current_gains[ch] > 0.001:
                        if player.playbackState() != QMediaPlayer.PlaybackState.PlayingState:
                            player.play()
                    else:
                        if player.playbackState() == QMediaPlayer.PlaybackState.PlayingState:
                            player.pause()
                except Exception:
                    pass

        if not still_fading:
            self._fade_timer.stop()

    def shutdown(self) -> None:
        self._fade_timer.stop()
        for player, output in self._ambient_players.values():
            try:
                output.setVolume(0.0)
                player.stop()
            except Exception:
                pass
