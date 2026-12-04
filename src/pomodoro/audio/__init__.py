"""Procedural WAV synthesis and multi-channel audio mixer."""

from pomodoro.audio.mixer import AudioMixer
from pomodoro.audio.synth import (
    AMBIENT_CHANNELS,
    CHIME_DEFS,
    CLICK_KINDS,
    SAMPLE_RATE,
    SOUND_IDS,
    SYNTH_VERSION,
    AudioSynth,
)

__all__ = [
    "AMBIENT_CHANNELS",
    "AudioMixer",
    "AudioSynth",
    "CHIME_DEFS",
    "CLICK_KINDS",
    "SAMPLE_RATE",
    "SOUND_IDS",
    "SYNTH_VERSION",
]
