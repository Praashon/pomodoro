"""Unit tests for procedural AudioSynth WAV generation and AudioMixer."""

from __future__ import annotations

import os
import struct
import sys
import tempfile
import unittest
import wave
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

from PyQt6.QtWidgets import QApplication

from pomodoro.audio.mixer import AudioMixer
from pomodoro.audio.synth import SAMPLE_RATE, SOUND_IDS, SYNTH_VERSION, AudioSynth
from pomodoro.core.config import Config


class TestAudioSynthAndMixer(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls._app = QApplication.instance() or QApplication(sys.argv)

    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.cache_dir = Path(self._tmp.name) / "audio_cache"
        self.cfg_path = Path(self._tmp.name) / "config.json"

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_synth_generates_valid_44100_16bit_wavs_and_caches(self) -> None:
        synth = AudioSynth(cache_dir=self.cache_dir)
        paths = synth.ensure_all()
        self.assertEqual(set(paths.keys()), set(SOUND_IDS))

        version_file = self.cache_dir / ".synth_version"
        self.assertTrue(version_file.is_file())
        self.assertEqual(version_file.read_text(encoding="utf-8").strip(), SYNTH_VERSION)

        for sid, path in paths.items():
            self.assertTrue(path.is_file(), f"Missing WAV for {sid}")
            with wave.open(str(path), "rb") as wf:
                self.assertEqual(wf.getnchannels(), 1)
                self.assertEqual(wf.getsampwidth(), 2)
                self.assertEqual(wf.getframerate(), SAMPLE_RATE)
                frames = wf.getnframes()
                self.assertGreater(frames, 500)
                raw = wf.readframes(frames)
                samples = struct.unpack(f"<{frames}h", raw)
                peak = max(abs(s) for s in samples)
                self.assertGreater(peak, 2000, f"Sound {sid} unexpectedly silent")
                self.assertLessEqual(peak, 32767)

                if sid.startswith("ambient_"):
                    # 6.0s seamless loops
                    self.assertEqual(frames, SAMPLE_RATE * 6)
                    seam_diff = abs(samples[0] - samples[-1]) / 32767.0
                    self.assertLess(seam_diff, 0.05, f"Ambient loop {sid} has audible seam")

        # Verify cache hit does not rewrite existing files
        mtime_before = paths["click_tap"].stat().st_mtime_ns
        synth.ensure_all()
        mtime_after = paths["click_tap"].stat().st_mtime_ns
        self.assertEqual(mtime_before, mtime_after)

        # Verify version bump forces regeneration
        version_file.write_text("0.0.1\n", encoding="utf-8")
        synth.ensure_all()
        self.assertEqual(version_file.read_text(encoding="utf-8").strip(), SYNTH_VERSION)

    def test_mixer_headless_safety_fades_and_auto_mute_on_break(self) -> None:
        cfg = Config(self.cfg_path)
        mixer = AudioMixer(config=cfg, cache_dir=self.cache_dir)
        try:
            self.assertEqual(mixer.chimeId, "tibetan_bowl")
            self.assertEqual(len(mixer.chimes), 4)
            self.assertTrue(mixer.sfxEnabled)
            self.assertFalse(mixer.tickEnabled)
            self.assertTrue(mixer.autoMuteOnBreak)
            self.assertFalse(mixer.muted)

            # Safe no-crash calls in headless/offscreen mode
            mixer.playClick("start")
            mixer.playClick("tap")
            mixer.playChime("")
            mixer.playChime("marimba")
            mixer.setTickEnabled(True)
            mixer.playTick(True)
            mixer.playTick(False)

            # Mixing ambient rain in focus -> targets > 0 and smoothly ramps up
            mixer.setAmbientVolume("rain", 0.8)
            self.assertAlmostEqual(mixer.rainVolume, 0.8, places=3)
            self.assertGreater(mixer.targetAmbientGains["rain"], 0.4)

            for _ in range(25):
                mixer._step_fades()
            self.assertAlmostEqual(
                mixer.currentAmbientGains["rain"],
                mixer.targetAmbientGains["rain"],
                places=3,
            )

            # Switching to short_break with autoMuteOnBreak=True fades ambient to 0
            mixer.syncWithTimer(True, "short_break")
            self.assertEqual(mixer.targetAmbientGains["rain"], 0.0)
            for _ in range(25):
                mixer._step_fades()
            self.assertEqual(mixer.currentAmbientGains["rain"], 0.0)

            # Disabling autoMuteOnBreak restores ambient during break
            mixer.setAutoMuteOnBreak(False)
            self.assertGreater(mixer.targetAmbientGains["rain"], 0.4)

            # Master mute forces target back to 0
            mixer.toggleMute()
            self.assertTrue(mixer.muted)
            self.assertEqual(mixer.targetAmbientGains["rain"], 0.0)
            mixer.toggleMute()
            self.assertFalse(mixer.muted)

            # Pausing timer fades ambient back to 0
            mixer.syncWithTimer(True, "focus")
            self.assertGreater(mixer.targetAmbientGains["rain"], 0.4)
            mixer.syncWithTimer(False, "focus")
            self.assertEqual(mixer.targetAmbientGains["rain"], 0.0)

            # Verify config persistence
            mixer.setChime("glass_bell")
            mixer.setChimeVolume(0.6)
            mixer2 = AudioMixer(config=Config(self.cfg_path), cache_dir=self.cache_dir)
            try:
                self.assertEqual(mixer2.chimeId, "glass_bell")
                self.assertAlmostEqual(mixer2.chimeVolume, 0.6, places=3)
                self.assertAlmostEqual(mixer2.rainVolume, 0.8, places=3)
            finally:
                mixer2.shutdown()
        finally:
            mixer.shutdown()


if __name__ == "__main__":
    unittest.main()
