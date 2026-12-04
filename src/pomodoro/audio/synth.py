"""Procedural 44.1kHz 16-bit PCM WAV synthesizer with disk caching."""

from __future__ import annotations

import array
import math
import random
import wave
from pathlib import Path
from typing import Callable

from pomodoro.core.config import get_cache_dir

SAMPLE_RATE = 44100
SYNTH_VERSION = "1.0.0"

CHIME_DEFS: list[dict[str, str]] = [
    {"id": "tibetan_bowl", "name": "Tibetan Bowl"},
    {"id": "marimba", "name": "Warm Marimba"},
    {"id": "glass_bell", "name": "Glass Bell"},
    {"id": "desk_bell", "name": "Studio Bell"},
]

CLICK_KINDS: tuple[str, ...] = ("tap", "start", "pause", "reset", "toggle")
AMBIENT_CHANNELS: tuple[str, ...] = ("brown", "rain", "lofi", "fire")

SOUND_IDS: tuple[str, ...] = (
    "tibetan_bowl",
    "marimba",
    "glass_bell",
    "desk_bell",
    "click_tap",
    "click_start",
    "click_pause",
    "click_reset",
    "click_toggle",
    "tick_a",
    "tick_b",
    "ambient_brown",
    "ambient_rain",
    "ambient_lofi",
    "ambient_fire",
)


def _normalize_and_pack(samples: list[float], target_peak: float = 0.85) -> bytes:
    """Normalize floating samples with gentle soft-limiting and pack to 16-bit PCM."""
    if not samples:
        return b""
    peak = max(abs(x) for x in samples)
    scale = (target_peak / peak) if peak > 1e-9 else 0.0
    tanh = math.tanh
    pcm = array.array("h", [0]) * len(samples)
    # Soft saturation keeps peaks smooth and warm without ever hard-clipping
    inv_tanh_cap = 1.0 / tanh(1.15)
    for i, x in enumerate(samples):
        v = tanh(x * scale * 1.15) * inv_tanh_cap
        if v > 1.0:
            v = 1.0
        elif v < -1.0:
            v = -1.0
        pcm[i] = int(v * 32767.0)
    return pcm.tobytes()


def _write_wav(path: Path, samples: list[float], target_peak: float = 0.85) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.with_suffix(".wav.tmp")
    pcm_bytes = _normalize_and_pack(samples, target_peak=target_peak)
    with wave.open(str(tmp_path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(pcm_bytes)
    tmp_path.replace(path)


def _apply_fade_edges(samples: list[float], fade_in_ms: float = 4.0, fade_out_ms: float = 15.0) -> None:
    n = len(samples)
    fi = min(n // 2, int(SAMPLE_RATE * fade_in_ms / 1000.0))
    fo = min(n // 2, int(SAMPLE_RATE * fade_out_ms / 1000.0))
    half_pi = math.pi * 0.5
    sin = math.sin
    for i in range(fi):
        g = sin(half_pi * (i / float(fi)))
        samples[i] *= g
    for i in range(fo):
        g = sin(half_pi * (i / float(fo)))
        samples[n - 1 - i] *= g


def _seamless_crossfade(raw: list[float], loop_len: int, fade_len: int) -> list[float]:
    """Fold tail [loop_len : loop_len + fade_len] into head with equal-power cosine blend."""
    out = raw[:loop_len]
    half_pi = math.pi * 0.5
    cos = math.cos
    sin = math.sin
    inv_fade = 1.0 / float(fade_len)
    for i in range(fade_len):
        p = i * inv_fade
        w_head = sin(half_pi * p)
        w_tail = cos(half_pi * p)
        out[i] = out[i] * w_head + raw[loop_len + i] * w_tail
    return out


# --- Completion Chimes ---


def _synth_tibetan_bowl() -> list[float]:
    """Warm singing bowl with gentle 1.3Hz beating shimmer and resonant overtones."""
    dur = 3.2
    n = int(SAMPLE_RATE * dur)
    two_pi = 2.0 * math.pi
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin
    exp = math.exp

    # Partials: (freq_hz, amp, decay_tau_s)
    w1, w2, w3, w4, w5 = (
        two_pi * 220.0,
        two_pi * 221.3,
        two_pi * 608.5,
        two_pi * 1184.0,
        two_pi * 440.0,
    )
    out = [0.0] * n
    for i in range(n):
        t = i * inv_sr
        attack = 1.0 - exp(-t * 55.0)
        e1 = exp(-t * 0.92)
        e2 = exp(-t * 0.95)
        e3 = exp(-t * 1.95)
        e4 = exp(-t * 3.20)
        e5 = exp(-t * 1.50)
        out[i] = attack * (
            0.52 * e1 * sin(w1 * t)
            + 0.44 * e2 * sin(w2 * t)
            + 0.22 * e3 * sin(w3 * t)
            + 0.08 * e4 * sin(w4 * t)
            + 0.10 * e5 * sin(w5 * t)
        )
    _apply_fade_edges(out, fade_in_ms=8.0, fade_out_ms=90.0)
    return out


def _synth_marimba() -> list[float]:
    """Warm wooden rising fifth + octave arpeggio (C5 -> G5 -> C6)."""
    dur = 1.75
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    two_pi = 2.0 * math.pi
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin
    exp = math.exp

    notes = [
        (0.00, 523.25, 0.85, 3.1),
        (0.16, 783.99, 0.78, 3.4),
        (0.32, 1046.50, 0.72, 2.5),
    ]
    for onset, freq, gain, decay in notes:
        start_idx = int(onset * SAMPLE_RATE)
        w1 = two_pi * freq
        w4 = two_pi * (freq * 3.98)
        w_body = two_pi * (freq * 0.5)
        for i in range(start_idx, n):
            t = (i - start_idx) * inv_sr
            if t > 1.35:
                break
            att = 1.0 - exp(-t * 280.0)
            fund = exp(-t * decay) * sin(w1 * t)
            overtone = 0.22 * exp(-t * 24.0) * sin(w4 * t)
            thump = 0.14 * exp(-t * 38.0) * sin(w_body * t)
            out[i] += gain * att * (fund + overtone + thump)
    _apply_fade_edges(out, fade_in_ms=3.0, fade_out_ms=70.0)
    return out


def _synth_glass_bell() -> list[float]:
    """Crystalline celesta chord (E5, B5, F#6) with airy decay."""
    dur = 2.6
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    two_pi = 2.0 * math.pi
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin
    exp = math.exp

    notes = [
        (0.00, 659.25, 0.75, 1.45),
        (0.075, 987.77, 0.65, 1.65),
        (0.15, 1479.98, 0.50, 1.95),
    ]
    for onset, freq, gain, decay in notes:
        start_idx = int(onset * SAMPLE_RATE)
        w1 = two_pi * freq
        w2 = two_pi * (freq * 2.002)
        w3 = two_pi * (freq * 3.01)
        for i in range(start_idx, n):
            t = (i - start_idx) * inv_sr
            att = 1.0 - exp(-t * 140.0)
            v = (
                0.78 * exp(-t * decay) * sin(w1 * t)
                + 0.18 * exp(-t * (decay * 2.1)) * sin(w2 * t)
                + 0.06 * exp(-t * (decay * 3.5)) * sin(w3 * t)
            )
            out[i] += gain * att * v
    _apply_fade_edges(out, fade_in_ms=5.0, fade_out_ms=80.0)
    return out


def _synth_desk_bell() -> list[float]:
    """Refined brass studio bell: crisp mallet strike, warm rounded harmonics."""
    dur = 2.0
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    two_pi = 2.0 * math.pi
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin
    exp = math.exp

    w1 = two_pi * 880.0
    w2 = two_pi * 1762.0
    w3 = two_pi * 2436.0
    w4 = two_pi * 440.0
    for i in range(n):
        t = i * inv_sr
        att = 1.0 - exp(-t * 360.0)
        strike = 0.20 * exp(-t * 120.0) * sin(two_pi * 3200.0 * t)
        out[i] = att * (
            0.60 * exp(-t * 1.8) * sin(w1 * t)
            + 0.24 * exp(-t * 3.2) * sin(w2 * t)
            + 0.12 * exp(-t * 5.4) * sin(w3 * t)
            + 0.18 * exp(-t * 2.6) * sin(w4 * t)
            + strike
        )
    _apply_fade_edges(out, fade_in_ms=2.0, fade_out_ms=65.0)
    return out


# --- Tactile UI Clicks & Mechanical Escapement ---


def _synth_click_tap() -> list[float]:
    """Subtle damped ceramic/wood switch click (~22ms)."""
    n = int(SAMPLE_RATE * 0.022)
    rng = random.Random(101)
    two_pi = 2.0 * math.pi
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin
    exp = math.exp
    out = [0.0] * n
    lp = 0.0
    for i in range(n):
        t = i * inv_sr
        white = rng.uniform(-1.0, 1.0)
        lp = 0.72 * lp + 0.28 * white
        att = 1.0 - exp(-t * 1800.0)
        body = 0.65 * exp(-t * 220.0) * sin(two_pi * 430.0 * t)
        transient = 0.35 * exp(-t * 480.0) * (sin(two_pi * 1650.0 * t) + 0.45 * lp)
        out[i] = att * (body + transient)
    _apply_fade_edges(out, fade_in_ms=0.6, fade_out_ms=4.0)
    return out


def _synth_click_start() -> list[float]:
    """Crisp mechanical engage with subtle rising harmonic pair (~48ms)."""
    n = int(SAMPLE_RATE * 0.048)
    two_pi = 2.0 * math.pi
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin
    exp = math.exp
    out = [0.0] * n
    offset = int(0.014 * SAMPLE_RATE)
    for i in range(n):
        t = i * inv_sr
        att1 = 1.0 - exp(-t * 1500.0)
        s = att1 * (
            0.55 * exp(-t * 180.0) * sin(two_pi * 340.0 * t)
            + 0.45 * exp(-t * 130.0) * sin(two_pi * 660.0 * t)
        )
        if i >= offset:
            t2 = (i - offset) * inv_sr
            att2 = 1.0 - exp(-t2 * 1400.0)
            s += att2 * 0.48 * exp(-t2 * 105.0) * sin(two_pi * 990.0 * t2)
        out[i] = s
    _apply_fade_edges(out, fade_in_ms=0.8, fade_out_ms=6.0)
    return out


def _synth_click_pause() -> list[float]:
    """Soft mechanical release with gentle downward cadence (~48ms)."""
    n = int(SAMPLE_RATE * 0.048)
    two_pi = 2.0 * math.pi
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin
    exp = math.exp
    out = [0.0] * n
    offset = int(0.014 * SAMPLE_RATE)
    for i in range(n):
        t = i * inv_sr
        att1 = 1.0 - exp(-t * 1400.0)
        s = att1 * (
            0.50 * exp(-t * 165.0) * sin(two_pi * 780.0 * t)
            + 0.35 * exp(-t * 200.0) * sin(two_pi * 390.0 * t)
        )
        if i >= offset:
            t2 = (i - offset) * inv_sr
            att2 = 1.0 - exp(-t2 * 1300.0)
            s += att2 * 0.52 * exp(-t2 * 115.0) * sin(two_pi * 520.0 * t2)
        out[i] = s
    _apply_fade_edges(out, fade_in_ms=0.8, fade_out_ms=6.0)
    return out


def _synth_click_reset() -> list[float]:
    """Double-detent spring return click (~56ms)."""
    n = int(SAMPLE_RATE * 0.056)
    two_pi = 2.0 * math.pi
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin
    exp = math.exp
    out = [0.0] * n
    offset = int(0.022 * SAMPLE_RATE)
    for i in range(n):
        t = i * inv_sr
        att1 = 1.0 - exp(-t * 1600.0)
        s = att1 * (
            0.50 * exp(-t * 220.0) * sin(two_pi * 540.0 * t)
            + 0.25 * exp(-t * 420.0) * sin(two_pi * 1350.0 * t)
        )
        if i >= offset:
            t2 = (i - offset) * inv_sr
            att2 = 1.0 - exp(-t2 * 1600.0)
            s += att2 * (
                0.55 * exp(-t2 * 160.0) * sin(two_pi * 380.0 * t2)
                + 0.20 * exp(-t2 * 360.0) * sin(two_pi * 1020.0 * t2)
            )
        out[i] = s
    _apply_fade_edges(out, fade_in_ms=0.8, fade_out_ms=7.0)
    return out


def _synth_click_toggle() -> list[float]:
    """Precision tactile switch snap (~28ms)."""
    n = int(SAMPLE_RATE * 0.028)
    two_pi = 2.0 * math.pi
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin
    exp = math.exp
    out = [0.0] * n
    for i in range(n):
        t = i * inv_sr
        att = 1.0 - exp(-t * 1900.0)
        out[i] = att * (
            0.55 * exp(-t * 210.0) * sin(two_pi * 380.0 * t)
            + 0.45 * exp(-t * 340.0) * sin(two_pi * 1240.0 * t)
        )
    _apply_fade_edges(out, fade_in_ms=0.6, fade_out_ms=4.0)
    return out


def _synth_tick(high_hz: float, low_hz: float, seed: int) -> list[float]:
    """Delicate mechanical horological escapement impulse (~24ms)."""
    n = int(SAMPLE_RATE * 0.024)
    rng = random.Random(seed)
    two_pi = 2.0 * math.pi
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin
    exp = math.exp
    out = [0.0] * n
    lp = 0.0
    for i in range(n):
        t = i * inv_sr
        lp = 0.65 * lp + 0.35 * rng.uniform(-1.0, 1.0)
        att = 1.0 - exp(-t * 2400.0)
        out[i] = att * (
            0.52 * exp(-t * 420.0) * sin(two_pi * high_hz * t)
            + 0.40 * exp(-t * 260.0) * sin(two_pi * low_hz * t)
            + 0.16 * exp(-t * 600.0) * lp
        )
    _apply_fade_edges(out, fade_in_ms=0.4, fade_out_ms=3.5)
    return out


# --- Seamless Ambient Soundscape Loops (6.0s each) ---


def _synth_ambient_brown() -> list[float]:
    """Deep, warm velvety brown noise with DC blocking and seamless loop crossfade."""
    loop_len = SAMPLE_RATE * 6
    fade_len = int(SAMPLE_RATE * 0.6)
    total = loop_len + fade_len
    rng = random.Random(401)
    uniform = rng.uniform

    raw = [0.0] * total
    brown = 0.0
    lp = 0.0
    dc_prev_in = 0.0
    dc_prev_out = 0.0
    for i in range(total):
        w = uniform(-1.0, 1.0)
        brown = 0.986 * brown + 0.042 * w
        # High-pass DC blocker (~18Hz) to keep low end tight
        hp = brown - dc_prev_in + 0.997 * dc_prev_out
        dc_prev_in = brown
        dc_prev_out = hp
        # Gentle warmth low-pass
        lp = 0.86 * lp + 0.14 * hp
        raw[i] = lp

    return _seamless_crossfade(raw, loop_len, fade_len)


def _synth_ambient_rain() -> list[float]:
    """Soft pink-filtered rainfall bed layered with subtle organic raindrops."""
    loop_len = SAMPLE_RATE * 6
    fade_len = int(SAMPLE_RATE * 0.6)
    total = loop_len + fade_len
    rng = random.Random(402)
    uniform = rng.uniform

    raw = [0.0] * total
    b0 = b1 = b2 = lp = 0.0
    for i in range(total):
        w = uniform(-1.0, 1.0)
        # Lightweight 3-pole pink filter for warm natural rain texture
        b0 = 0.997 * b0 + w * 0.029
        b1 = 0.985 * b1 + w * 0.032
        b2 = 0.950 * b2 + w * 0.048
        pink = b0 + b1 + b2 + w * 0.035
        lp = 0.68 * lp + 0.32 * pink
        raw[i] = lp

    # Add gentle discrete raindrop patters across the loop
    two_pi = 2.0 * math.pi
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin
    exp = math.exp
    drop_count = 65
    for _ in range(drop_count):
        pos = rng.randint(0, total - 800)
        freq = rng.uniform(900.0, 2600.0)
        amp = rng.uniform(0.04, 0.11)
        decay = rng.uniform(160.0, 320.0)
        w = two_pi * freq
        drop_len = min(700, total - pos)
        for j in range(drop_len):
            t = j * inv_sr
            raw[pos + j] += amp * exp(-t * decay) * sin(w * t)

    return _seamless_crossfade(raw, loop_len, fade_len)


def _synth_ambient_lofi() -> list[float]:
    """Warm analog studio chord pad (phase-locked to 6.0s) with gentle vinyl warmth."""
    loop_sec = 6.0
    loop_len = int(SAMPLE_RATE * loop_sec)
    fade_len = int(SAMPLE_RATE * 0.6)
    total = loop_len + fade_len
    rng = random.Random(403)
    uniform = rng.uniform

    # Snap frequencies to exact integer cycles per 6.0s for inherently seamless phase!
    base_notes = (87.31, 130.81, 164.81, 220.0, 261.63)
    snapped = [round(f * loop_sec) / loop_sec for f in base_notes]
    two_pi = 2.0 * math.pi
    w0, w1, w2, w3, w4 = (two_pi * f for f in snapped)
    w_lfo = two_pi * (2.0 / loop_sec)  # 2 gentle breathing swells per 6s
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin

    raw = [0.0] * total
    pink = 0.0
    lp_noise = 0.0
    for i in range(total):
        t = i * inv_sr
        breath = 0.88 + 0.12 * sin(w_lfo * t)
        pad = breath * (
            0.34 * sin(w0 * t)
            + 0.28 * sin(w1 * t)
            + 0.20 * sin(w2 * t)
            + 0.14 * sin(w3 * t)
            + 0.07 * sin(w4 * t)
        )
        # Subtle warm analog tape floor
        w = uniform(-1.0, 1.0)
        pink = 0.97 * pink + 0.03 * w
        lp_noise = 0.82 * lp_noise + 0.18 * pink
        raw[i] = pad + 0.28 * lp_noise

    return _seamless_crossfade(raw, loop_len, fade_len)


def _synth_ambient_fire() -> list[float]:
    """Cozy hearth: deep flickering draft rumble with sparse organic wood crackles."""
    loop_sec = 6.0
    loop_len = int(SAMPLE_RATE * loop_sec)
    fade_len = int(SAMPLE_RATE * 0.6)
    total = loop_len + fade_len
    rng = random.Random(404)
    uniform = rng.uniform
    two_pi = 2.0 * math.pi
    inv_sr = 1.0 / SAMPLE_RATE
    sin = math.sin
    exp = math.exp

    w_mod1 = two_pi * (3.0 / loop_sec)
    w_mod2 = two_pi * (5.0 / loop_sec)

    raw = [0.0] * total
    brown = 0.0
    lp = 0.0
    for i in range(total):
        t = i * inv_sr
        w = uniform(-1.0, 1.0)
        brown = 0.990 * brown + 0.038 * w
        lp = 0.92 * lp + 0.08 * brown
        flicker = 0.78 + 0.14 * sin(w_mod1 * t) + 0.08 * sin(w_mod2 * t)
        raw[i] = lp * flicker

    # Layer organic wood pops & crackles
    crackle_count = 42
    for _ in range(crackle_count):
        pos = rng.randint(0, total - 1200)
        freq = rng.uniform(1100.0, 3200.0)
        amp = rng.uniform(0.06, 0.22)
        decay = rng.uniform(180.0, 520.0)
        w = two_pi * freq
        burst_len = min(900, total - pos)
        for j in range(burst_len):
            t = j * inv_sr
            noise = rng.uniform(-0.35, 0.35)
            raw[pos + j] += amp * exp(-t * decay) * (0.7 * sin(w * t) + noise)

    return _seamless_crossfade(raw, loop_len, fade_len)


_GENERATORS: dict[str, tuple[Callable[[], list[float]], float]] = {
    "tibetan_bowl": (_synth_tibetan_bowl, 0.85),
    "marimba": (_synth_marimba, 0.85),
    "glass_bell": (_synth_glass_bell, 0.82),
    "desk_bell": (_synth_desk_bell, 0.80),
    "click_tap": (_synth_click_tap, 0.55),
    "click_start": (_synth_click_start, 0.62),
    "click_pause": (_synth_click_pause, 0.58),
    "click_reset": (_synth_click_reset, 0.60),
    "click_toggle": (_synth_click_toggle, 0.55),
    "tick_a": (lambda: _synth_tick(2150.0, 920.0, 201), 0.52),
    "tick_b": (lambda: _synth_tick(1720.0, 760.0, 202), 0.48),
    "ambient_brown": (_synth_ambient_brown, 0.72),
    "ambient_rain": (_synth_ambient_rain, 0.68),
    "ambient_lofi": (_synth_ambient_lofi, 0.65),
    "ambient_fire": (_synth_ambient_fire, 0.70),
}


class AudioSynth:
    """Manages generation and versioned disk caching of procedural WAV assets."""

    def __init__(self, cache_dir: Path | str | None = None) -> None:
        self.cache_dir: Path = (
            Path(cache_dir) if cache_dir is not None else get_cache_dir() / "audio"
        )
        self._version_file = self.cache_dir / ".synth_version"

    def _is_cache_current(self) -> bool:
        if not self._version_file.exists():
            return False
        try:
            return self._version_file.read_text(encoding="utf-8").strip() == SYNTH_VERSION
        except OSError:
            return False

    def _write_version_marker(self) -> None:
        self.cache_dir.mkdir(parents=True, exist_ok=True)
        self._version_file.write_text(f"{SYNTH_VERSION}\n", encoding="utf-8")

    def sound_path(self, sound_id: str) -> Path:
        return self.cache_dir / f"{sound_id}.wav"

    def ensure_sound(self, sound_id: str, *, force: bool = False) -> Path:
        if sound_id not in _GENERATORS:
            raise KeyError(f"Unknown sound_id: {sound_id}")
        path = self.sound_path(sound_id)
        if not force and self._is_cache_current() and path.exists() and path.stat().st_size > 44:
            return path
        gen_fn, peak = _GENERATORS[sound_id]
        samples = gen_fn()
        _write_wav(path, samples, target_peak=peak)
        return path

    def ensure_all(self, *, force: bool = False) -> dict[str, Path]:
        self.cache_dir.mkdir(parents=True, exist_ok=True)
        stale = force or not self._is_cache_current()
        paths: dict[str, Path] = {}
        for sound_id in SOUND_IDS:
            paths[sound_id] = self.ensure_sound(sound_id, force=stale)
        self._write_version_marker()
        return paths
