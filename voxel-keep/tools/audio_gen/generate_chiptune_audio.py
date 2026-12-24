#!/usr/bin/env python3
"""
Procedural 8-bit/16-bit Chiptune BGM & SFX Synthesizer for "Voxel Keep: Ember Relic".

100% local, zero external APIs, zero model downloads.
Uses Python 3 + NumPy + built-in `wave` module to generate click-free 16-bit PCM WAV
files at 44100 Hz into `/Users/metaqiang/code/games/voxel-keep/game/assets/audio/`.
"""

from __future__ import annotations

import math
import os
import wave
from pathlib import Path
from typing import Sequence

import numpy as np

SAMPLE_RATE: int = 44100
TWO_PI: float = 2.0 * math.pi

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent
OUTPUT_DIR = REPO_ROOT / "game" / "assets" / "audio"


# ---------------------------------------------------------------------------
# Musical Pitch Utilities
# ---------------------------------------------------------------------------

_NOTE_OFFSETS: dict[str, int] = {
    "C": 0,
    "C#": 1,
    "Db": 1,
    "D": 2,
    "D#": 3,
    "Eb": 3,
    "E": 4,
    "F": 5,
    "F#": 6,
    "Gb": 6,
    "G": 7,
    "G#": 8,
    "Ab": 8,
    "A": 9,
    "A#": 10,
    "Bb": 10,
    "B": 11,
}


def note_to_freq(note: str) -> float:
    """Convert scientific pitch notation (e.g. 'D4', 'F#5', 'Bb2') to Hz."""
    note = note.strip()
    if len(note) >= 2 and note[1] in ("#", "b"):
        pitch_class = note[:2]
        octave = int(note[2:])
    else:
        pitch_class = note[:1]
        octave = int(note[1:])
    midi = (octave + 1) * 12 + _NOTE_OFFSETS[pitch_class]
    return 440.0 * (2.0 ** ((midi - 69) / 12.0))


# ---------------------------------------------------------------------------
# Band-Limited (PolyBLEP) Retro Oscillators & Filters
# ---------------------------------------------------------------------------


def _polyblep(phase: np.ndarray, dt: np.ndarray) -> np.ndarray:
    """Compute PolyBLEP residual for a wrap discontinuity at phase = 0 / 1."""
    blep = np.zeros_like(phase, dtype=np.float64)
    dt_safe = np.maximum(dt, 1e-9)

    mask_start = phase < dt_safe
    if np.any(mask_start):
        u = phase[mask_start] / dt_safe[mask_start]
        blep[mask_start] = u + u - u * u - 1.0

    mask_end = phase > (1.0 - dt_safe)
    if np.any(mask_end):
        u = (phase[mask_end] - 1.0) / dt_safe[mask_end]
        blep[mask_end] = u * u + u + u + 1.0

    return blep


def _freq_to_phase(freq: float | np.ndarray, n_samples: int, init_phase: float = 0.0) -> tuple[np.ndarray, np.ndarray]:
    """Integrate instantaneous frequency (Hz) into normalized phase [0, 1) and dt."""
    if np.isscalar(freq):
        dt = np.full(n_samples, float(freq) / SAMPLE_RATE, dtype=np.float64)
    else:
        dt = np.asarray(freq, dtype=np.float64) / SAMPLE_RATE
    # Start phase cleanly at init_phase
    phase = (init_phase + np.cumsum(dt) - dt) % 1.0
    return phase, dt


def osc_saw(freq: float | np.ndarray, n_samples: int, init_phase: float = 0.0) -> np.ndarray:
    """Band-limited PolyBLEP sawtooth wave in [-1, 1], zero DC."""
    phase, dt = _freq_to_phase(freq, n_samples, init_phase)
    naive = 2.0 * phase - 1.0
    return naive - _polyblep(phase, dt)


def osc_pulse(
    freq: float | np.ndarray,
    n_samples: int,
    duty: float = 0.5,
    init_phase: float = 0.0,
) -> np.ndarray:
    """Band-limited PolyBLEP pulse wave via shifted sawtooth difference (exact zero DC)."""
    phase, dt = _freq_to_phase(freq, n_samples, init_phase)
    saw1 = (2.0 * phase - 1.0) - _polyblep(phase, dt)
    phase2 = (phase - duty) % 1.0
    saw2 = (2.0 * phase2 - 1.0) - _polyblep(phase2, dt)
    # Peak-to-peak is 2.0 regardless of duty; scale slightly so 25%/12.5% don't spike above 1.0
    raw = saw1 - saw2
    scale = 1.0 / max(2.0 * duty, 2.0 * (1.0 - duty))
    return raw * scale


def osc_triangle(freq: float | np.ndarray, n_samples: int, init_phase: float = 0.0) -> np.ndarray:
    """Warm retro triangle wave in [-1, 1], starting at 0 crossing."""
    phase, _ = _freq_to_phase(freq, n_samples, init_phase)
    # 0 at phase=0, +1 at 0.25, 0 at 0.5, -1 at 0.75
    tri = 4.0 * np.abs(((phase + 0.75) % 1.0) - 0.5) - 1.0
    return tri


def osc_sine(freq: float | np.ndarray, n_samples: int, init_phase: float = 0.0) -> np.ndarray:
    """Pure sine oscillator starting at init_phase."""
    phase, _ = _freq_to_phase(freq, n_samples, init_phase)
    return np.sin(TWO_PI * phase)


def retro_noise(n_samples: int, rng: np.random.Generator, hold_samples: int = 1) -> np.ndarray:
    """Deterministic white/LFSR-stepped retro noise in [-1, 1]."""
    if hold_samples <= 1:
        return rng.uniform(-1.0, 1.0, size=n_samples)
    steps = (n_samples + hold_samples - 1) // hold_samples
    vals = rng.uniform(-1.0, 1.0, size=steps)
    return np.repeat(vals, hold_samples)[:n_samples]


def one_pole_lowpass(sig: np.ndarray, cutoff_hz: float) -> np.ndarray:
    """Causal 1-pole low-pass filter implemented via fast FFT linear convolution."""
    n = len(sig)
    if n == 0 or cutoff_hz >= SAMPLE_RATE * 0.48:
        return sig.copy()
    cutoff_hz = max(20.0, float(cutoff_hz))
    a = math.exp(-TWO_PI * cutoff_hz / SAMPLE_RATE)
    # Truncate IR when exponential tail drops below 1e-6
    ir_len = min(max(32, int(math.ceil(-math.log(1e-6) / max(1e-9, -math.log(a))))), max(n, 4096))
    k = np.arange(ir_len, dtype=np.float64)
    ir = (1.0 - a) * (a ** k)
    fft_size = 1 << int(math.ceil(math.log2(n + ir_len - 1)))
    y = np.fft.irfft(np.fft.rfft(sig, fft_size) * np.fft.rfft(ir, fft_size), fft_size)
    return y[:n]


def two_pole_lowpass(sig: np.ndarray, cutoff_hz: float) -> np.ndarray:
    """Smooth causal 2-pole low-pass filter."""
    return one_pole_lowpass(one_pole_lowpass(sig, cutoff_hz), cutoff_hz)


def highpass(sig: np.ndarray, cutoff_hz: float, order: int = 1) -> np.ndarray:
    """Causal high-pass filter via complementary low-pass subtraction."""
    out = sig.copy()
    for _ in range(order):
        out = out - one_pole_lowpass(out, cutoff_hz)
    return out


def bandpass(sig: np.ndarray, low_hz: float, high_hz: float) -> np.ndarray:
    """Causal band-pass filter."""
    return two_pole_lowpass(highpass(sig, low_hz, order=1), high_hz)


def svf_bandpass_sweep(sig: np.ndarray, freq_curve: np.ndarray, q: float = 1.8) -> np.ndarray:
    """Chamberlin state-variable bandpass filter for short SFX cutoff sweeps."""
    n = len(sig)
    out = np.zeros(n, dtype=np.float64)
    low = 0.0
    band = 0.0
    damp = 1.0 / max(0.5, q)
    freqs = np.clip(freq_curve, 80.0, SAMPLE_RATE * 0.28)
    f_arr = 2.0 * np.sin(math.pi * freqs / SAMPLE_RATE)
    for i in range(n):
        f = float(f_arr[i])
        low += f * band
        high = float(sig[i]) - low - damp * band
        band += f * high
        out[i] = band
    return out


# ---------------------------------------------------------------------------
# Envelope & Mix Helpers
# ---------------------------------------------------------------------------


def adsr_envelope(
    n_samples: int,
    attack_s: float = 0.005,
    decay_s: float = 0.06,
    sustain: float = 0.6,
    release_s: float = 0.03,
) -> np.ndarray:
    """Click-free ADSR envelope starting and ending at 0.0."""
    env = np.zeros(n_samples, dtype=np.float64)
    if n_samples <= 0:
        return env
    a = min(int(round(attack_s * SAMPLE_RATE)), max(1, n_samples // 3))
    r = min(int(round(release_s * SAMPLE_RATE)), max(1, n_samples // 3))
    d = min(int(round(decay_s * SAMPLE_RATE)), max(0, n_samples - a - r))
    s_len = max(0, n_samples - a - d - r)

    idx = 0
    if a > 0:
        env[idx : idx + a] = np.linspace(0.0, 1.0, a, endpoint=False)
        idx += a
    if d > 0:
        t = np.linspace(0.0, 1.0, d, endpoint=False)
        env[idx : idx + d] = sustain + (1.0 - sustain) * np.exp(-4.5 * t)
        idx += d
    if s_len > 0:
        env[idx : idx + s_len] = sustain
        idx += s_len
    rem = n_samples - idx
    if rem > 0:
        start_val = env[idx - 1] if idx > 0 else sustain
        t = np.linspace(0.0, 1.0, rem, endpoint=True)
        # Smooth cosine-squared release to exact 0.0
        env[idx:] = start_val * (np.cos(0.5 * math.pi * t) ** 2)
    env[0] = 0.0
    env[-1] = 0.0
    return env


def exp_decay_env(n_samples: int, attack_s: float = 0.003, tau_s: float = 0.06, end_fade_s: float = 0.008) -> np.ndarray:
    """Fast-attack exponential decay envelope guaranteed to hit 0.0 at both ends."""
    t = np.arange(n_samples, dtype=np.float64) / SAMPLE_RATE
    env = np.exp(-t / max(1e-4, tau_s))
    a = min(int(round(attack_s * SAMPLE_RATE)), max(1, n_samples // 4))
    if a > 1:
        env[:a] *= np.linspace(0.0, 1.0, a, endpoint=False)
    ef = min(int(round(end_fade_s * SAMPLE_RATE)), max(1, n_samples // 4))
    if ef > 1:
        fade = np.linspace(1.0, 0.0, ef, endpoint=True)
        env[-ef:] *= fade * fade
    env[0] = 0.0
    env[-1] = 0.0
    return env


def apply_edge_guard(sig: np.ndarray, fade_in_ms: float = 1.5, fade_out_ms: float = 4.0) -> np.ndarray:
    """Ensure exact zero start/end samples with micro-fades to eliminate clicks."""
    out = sig.copy()
    n = len(out)
    if n < 4:
        return out
    fi = min(int(round(fade_in_ms * 1e-3 * SAMPLE_RATE)), n // 4)
    fo = min(int(round(fade_out_ms * 1e-3 * SAMPLE_RATE)), n // 4)
    if fi > 1:
        ramp = 0.5 * (1.0 - np.cos(math.pi * np.linspace(0.0, 1.0, fi, endpoint=False)))
        out[:fi] *= ramp
    if fo > 1:
        ramp = 0.5 * (1.0 + np.cos(math.pi * np.linspace(0.0, 1.0, fo, endpoint=True)))
        out[-fo:] *= ramp
    out[0] = 0.0
    out[-1] = 0.0
    return out


def db_to_linear(db: float) -> float:
    return 10.0 ** (db / 20.0)


def linear_to_db(val: float) -> float:
    return 20.0 * math.log10(max(val, 1e-12))


def finalize_sfx(sig: np.ndarray, target_peak_db: float = -2.0, soft_sat: float = 0.0) -> np.ndarray:
    """Remove DC offset, apply optional musical soft-saturation, guard edges, and normalize peak."""
    out = np.asarray(sig, dtype=np.float64)
    out = out - np.mean(out)
    if soft_sat > 0.0:
        peak_pre = float(np.max(np.abs(out)))
        if peak_pre > 1e-9:
            out = np.tanh((out / peak_pre) * soft_sat) / math.tanh(soft_sat)
            out = out - np.mean(out)
    out = apply_edge_guard(out, fade_in_ms=1.0, fade_out_ms=5.0)
    peak = float(np.max(np.abs(out)))
    if peak > 1e-9:
        out = out * (db_to_linear(target_peak_db) / peak)
    out[0] = 0.0
    out[-1] = 0.0
    return out


def add_circular(buf: np.ndarray, sig: np.ndarray, start_sample: int, pan: float = 0.0, gain: float = 1.0) -> None:
    """Mix mono signal into stereo circular loop buffer (shape: [N, 2]) with constant-power pan."""
    n_total = buf.shape[0]
    m = len(sig)
    if m == 0:
        return
    angle = (np.clip(pan, -1.0, 1.0) + 1.0) * (math.pi * 0.25)
    g_l = gain * math.cos(angle)
    g_r = gain * math.sin(angle)
    idx = (start_sample + np.arange(m)) % n_total
    buf[idx, 0] += sig * g_l
    buf[idx, 1] += sig * g_r


def write_wav(path: Path, samples: np.ndarray) -> None:
    """Write float64 mono [N] or stereo [N, 2] array to 16-bit PCM 44100 Hz WAV."""
    path.parent.mkdir(parents=True, exist_ok=True)
    arr = np.asarray(samples, dtype=np.float64)
    if arr.ndim == 1:
        n_channels = 1
        interleaved = arr
    elif arr.ndim == 2 and arr.shape[1] == 2:
        n_channels = 2
        interleaved = arr.reshape(-1)
    else:
        raise ValueError(f"Unsupported sample shape: {arr.shape}")

    clipped = np.clip(interleaved, -1.0, 1.0)
    pcm16 = np.round(clipped * 32767.0).astype("<i2")

    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(n_channels)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(pcm16.tobytes())


# ---------------------------------------------------------------------------
# 1. BGM: bgm_keep_loop.wav (19.200s, 8 bars @ 100 BPM, D Minor / Dorian)
# ---------------------------------------------------------------------------


def _synth_bgm_lead_note(
    freq: float,
    dur_samples: int,
    velocity: float = 1.0,
    vibrato_depth_cents: float = 14.0,
    vibrato_delay_s: float = 0.14,
    slide_from_freq: float | None = None,
) -> np.ndarray:
    """Expressive 25% pulse lead note with subtle delayed vibrato and optional pitch grace."""
    n = dur_samples
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    f_arr = np.full(n, freq, dtype=np.float64)

    if slide_from_freq is not None:
        slide_len = min(int(0.028 * SAMPLE_RATE), n // 3)
        if slide_len > 1:
            u = np.linspace(0.0, 1.0, slide_len)
            f_arr[:slide_len] = slide_from_freq * ((freq / slide_from_freq) ** u)

    if vibrato_depth_cents > 0.0 and n > int(vibrato_delay_s * SAMPLE_RATE):
        vib_ramp = np.clip((t - vibrato_delay_s) / 0.10, 0.0, 1.0)
        vib = np.sin(TWO_PI * 5.8 * np.maximum(0.0, t - vibrato_delay_s)) * vib_ramp
        f_arr = f_arr * (2.0 ** ((vibrato_depth_cents * vib) / 1200.0))

    raw = osc_pulse(f_arr, n, duty=0.25)
    # Warm yet sparkling 16-bit SNES/GBA lead presence
    raw = one_pole_lowpass(raw, 8600.0)
    env = adsr_envelope(n, attack_s=0.005, decay_s=0.075, sustain=0.70, release_s=0.032)
    return raw * env * velocity


def _synth_bgm_arp_note(freq: float, dur_samples: int, velocity: float = 1.0) -> np.ndarray:
    """Quiet, crystalline 50% square arpeggio note."""
    raw = osc_pulse(freq, dur_samples, duty=0.50)
    raw = one_pole_lowpass(raw, 5600.0)
    env = adsr_envelope(dur_samples, attack_s=0.004, decay_s=0.055, sustain=0.38, release_s=0.025)
    return raw * env * velocity


def _synth_bgm_counter_note(freq: float, dur_samples: int, velocity: float = 1.0) -> np.ndarray:
    """Soft 12.5% pulse counter-harmony shimmer for Section B lift."""
    raw = osc_pulse(freq, dur_samples, duty=0.125)
    raw = one_pole_lowpass(raw, 6200.0)
    env = adsr_envelope(dur_samples, attack_s=0.015, decay_s=0.09, sustain=0.56, release_s=0.045)
    return raw * env * velocity


def _synth_bgm_bass_note(freq: float, dur_samples: int, velocity: float = 1.0) -> np.ndarray:
    """Warm NES/16-bit triangle bass with subtle upper harmonic clarity for laptop & headphone playback."""
    tri = osc_triangle(freq, dur_samples)
    harm = osc_triangle(freq * 2.0, dur_samples) * 0.16
    body = 0.84 * tri + harm
    body = one_pole_lowpass(body, 1800.0)
    env = adsr_envelope(dur_samples, attack_s=0.004, decay_s=0.05, sustain=0.74, release_s=0.024)
    return body * env * velocity


def _synth_bgm_kick() -> np.ndarray:
    n = int(0.11 * SAMPLE_RATE)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    f = 44.0 + 108.0 * np.exp(-t / 0.016)
    body = 0.75 * osc_triangle(f, n) + 0.25 * osc_sine(f, n)
    click = osc_pulse(320.0, n, duty=0.5) * np.exp(-t / 0.003) * 0.18
    env = exp_decay_env(n, attack_s=0.002, tau_s=0.036, end_fade_s=0.012)
    return one_pole_lowpass((body + click) * env, 1800.0)


def _synth_bgm_snare(rng: np.random.Generator, accent: float = 1.0) -> np.ndarray:
    n = int(0.115 * SAMPLE_RATE)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    n_sig = retro_noise(n, rng, hold_samples=2)
    n_filt = bandpass(n_sig, 1150.0, 5600.0)
    tone_f = 165.0 + 85.0 * np.exp(-t / 0.014)
    tone = osc_triangle(tone_f, n) * np.exp(-t / 0.024) * 0.42
    env = exp_decay_env(n, attack_s=0.0015, tau_s=0.034, end_fade_s=0.014)
    return (n_filt * 0.75 + tone) * env * accent


def _synth_bgm_hat(rng: np.random.Generator, open_hat: bool = False, accent: float = 1.0) -> np.ndarray:
    dur = 0.095 if open_hat else 0.042
    tau = 0.032 if open_hat else 0.011
    n = int(dur * SAMPLE_RATE)
    n_sig = retro_noise(n, rng, hold_samples=1)
    n_filt = bandpass(n_sig, 5800.0, 12500.0)
    env = exp_decay_env(n, attack_s=0.001, tau_s=tau, end_fade_s=0.008)
    return n_filt * env * accent


def generate_bgm_keep_loop() -> np.ndarray:
    """
    Generate `bgm_keep_loop.wav`:
    - 100.0 BPM, 4/4 time, 8 bars = 32 beats = 128 sixteenth-note steps.
    - Exact sample count: 128 * 6615 = 846,720 samples = EXACTLY 19.200000 seconds.
    - Circular wrap-around rendering + stereo ping-pong delay -> 100% seamless loop!
    - Key: D Minor / Dorian twilight castle adventure.
    """
    rng = np.random.default_rng(20260401)
    step_samples = 6615  # 44100 * (60 / 100) / 4 = exact integer!
    total_steps = 128  # 8 bars * 16 sixteenth notes
    total_samples = total_steps * step_samples  # 846,720 samples = 19.200s exact

    mix = np.zeros((total_samples, 2), dtype=np.float64)
    lead_dry = np.zeros(total_samples, dtype=np.float64)

    # -----------------------------------------------------------------------
    # 1. Lead Melody (25% pulse) — (start_step, dur_steps, note, vel, slide_from)
    # Progression:
    #   Bar 1 (0..15):   Dm
    #   Bar 2 (16..31):  C
    #   Bar 3 (32..47):  Bb
    #   Bar 4 (48..63):  A7sus4 -> A7
    #   Bar 5 (64..79):  Gm7
    #   Bar 6 (80..95):  Dm (with Dorian B4 flourish!)
    #   Bar 7 (96..111): Bb (8 steps) -> C (8 steps)
    #   Bar 8 (112..127): A7sus4 (8 steps) -> A7 (8 steps) -> resolves cleanly to Dm!
    # -----------------------------------------------------------------------
    lead_notes: list[tuple[int, float, str, float, str | None]] = [
        # Bar 1: Dm — iconic noble dungeon motif
        (0, 2.5, "D5", 1.00, None),
        (3, 1.0, "F5", 0.92, None),
        (4, 2.0, "A5", 1.00, "G5"),
        (6, 2.0, "G5", 0.92, None),
        (8, 2.0, "F5", 0.95, None),
        (10, 2.0, "E5", 0.88, None),
        (12, 3.0, "D5", 0.95, None),
        (15, 1.0, "E5", 0.82, None),
        # Bar 2: C — flowing adventurous answer
        (16, 2.5, "G5", 0.98, None),
        (19, 1.0, "F5", 0.88, None),
        (20, 2.0, "E5", 0.95, None),
        (22, 2.0, "C5", 0.90, None),
        (24, 3.5, "E5", 0.94, None),
        (28, 2.0, "D5", 0.88, None),
        (30, 2.0, "C5", 0.86, None),
        # Bar 3: Bb — warm soaring lift
        (32, 2.5, "F5", 1.00, None),
        (35, 1.0, "G5", 0.92, None),
        (36, 2.5, "A5", 1.00, "G5"),
        (39, 1.0, "G5", 0.90, None),
        (40, 2.0, "F5", 0.95, None),
        (42, 2.0, "D5", 0.92, None),
        (44, 3.5, "F5", 0.94, None),
        # Bar 4: A7sus4 -> A7 — gothic tension cadence
        (48, 3.5, "E5", 0.96, None),
        (52, 2.0, "D5", 0.90, None),
        (54, 2.0, "E5", 0.92, None),
        (56, 3.5, "C#5", 0.96, None),
        (60, 2.0, "A4", 0.88, None),
        (62, 2.0, "C#5", 0.90, None),
        # Bar 5: Gm7 — Section B adventurous climb
        (64, 2.5, "Bb5", 1.00, "A5"),
        (67, 1.0, "A5", 0.92, None),
        (68, 2.0, "G5", 0.96, None),
        (70, 2.0, "F5", 0.90, None),
        (72, 2.0, "G5", 0.96, None),
        (74, 2.0, "A5", 0.94, None),
        (76, 3.5, "G5", 0.92, None),
        # Bar 6: Dm (Dorian B5 bright castle sparkle!)
        (80, 2.5, "A5", 1.00, None),
        (83, 1.0, "B5", 0.94, None),  # Dorian bright 6th!
        (84, 2.0, "A5", 0.96, None),
        (86, 2.0, "F5", 0.90, None),
        (88, 3.5, "D5", 0.96, None),
        (92, 2.0, "E5", 0.88, None),
        (94, 2.0, "F5", 0.92, None),
        # Bar 7: Bb -> C — heroic climbing climax
        (96, 2.0, "F5", 0.98, None),
        (98, 2.0, "A5", 0.96, None),
        (100, 2.0, "Bb5", 1.00, None),
        (102, 2.0, "A5", 0.94, None),
        (104, 2.0, "G5", 0.98, None),
        (106, 2.0, "A5", 0.96, None),
        (108, 2.0, "C6", 1.02, "Bb5"),
        (110, 2.0, "G5", 0.92, None),
        # Bar 8: A7sus4 -> A7 — exciting turnaround back into D5 at step 0!
        (112, 3.5, "A5", 1.00, None),
        (116, 2.0, "G5", 0.92, None),
        (118, 2.0, "F5", 0.90, None),
        (120, 2.5, "E5", 0.96, None),
        (123, 1.5, "C#5", 0.92, None),
        (125, 1.5, "A4", 0.88, None),
        (126.5, 1.3, "C#5", 0.90, None),
    ]

    for start_st, dur_st, note, vel, slide_note in lead_notes:
        st_idx = int(round(start_st * step_samples)) % total_samples
        dur_smp = max(1200, int(round(dur_st * step_samples * 0.94)))
        s_freq = note_to_freq(slide_note) if slide_note else None
        sig = _synth_bgm_lead_note(
            note_to_freq(note),
            dur_smp,
            velocity=vel,
            vibrato_depth_cents=15.0 if dur_st >= 2.5 else 0.0,
            slide_from_freq=s_freq,
        )
        idx = (st_idx + np.arange(len(sig))) % total_samples
        lead_dry[idx] += sig

    # Mix dry lead near center, plus circular stereo ping-pong echo (dotted-8th = 3 steps)
    add_circular(mix, lead_dry, 0, pan=0.12, gain=0.38)
    delay_1 = 3 * step_samples
    delay_2 = 6 * step_samples
    echo_1 = one_pole_lowpass(lead_dry, 4400.0)
    echo_2 = one_pole_lowpass(lead_dry, 2900.0)
    add_circular(mix, echo_1, delay_1, pan=-0.65, gain=0.135)
    add_circular(mix, echo_2, delay_2, pan=0.60, gain=0.068)

    # -----------------------------------------------------------------------
    # 2. 16th-Note Arpeggio Harmony (50% quiet square wave, panned slightly left)
    # -----------------------------------------------------------------------
    arp_bars: list[tuple[int, int, list[str]]] = [
        (0, 16, ["D4", "F4", "A4", "D5"]),
        (16, 16, ["C4", "E4", "G4", "C5"]),
        (32, 16, ["Bb3", "D4", "F4", "Bb4"]),
        (48, 8, ["A3", "D4", "E4", "A4"]),
        (56, 8, ["A3", "C#4", "E4", "G4"]),
        (64, 16, ["G3", "Bb3", "D4", "F4"]),
        (80, 16, ["D4", "F4", "A4", "B4"]),  # Subtle Dorian color!
        (96, 8, ["Bb3", "D4", "F4", "Bb4"]),
        (104, 8, ["C4", "E4", "G4", "C5"]),
        (112, 8, ["A3", "D4", "E4", "A4"]),
        (120, 8, ["A3", "C#4", "E4", "A4"]),
    ]
    arp_pattern = [0, 1, 2, 3, 2, 1, 2, 3]  # 8-step sparkling up-down pattern

    for bar_start, bar_len, chord in arp_bars:
        for offset in range(bar_len):
            step = bar_start + offset
            note = chord[arp_pattern[offset % len(arp_pattern)]]
            vel = 1.0 if (offset % 4 == 0) else (0.82 if offset % 2 == 0 else 0.68)
            dur_smp = int(step_samples * 0.86)
            sig = _synth_bgm_arp_note(note_to_freq(note), dur_smp, velocity=vel)
            # Gentle alternating stereo shimmer (wide left-of-center)
            pan = -0.58 if (offset % 2 == 0) else -0.34
            add_circular(mix, sig, step * step_samples, pan=pan, gain=0.185)

    # -----------------------------------------------------------------------
    # 3. Counter-Harmony (12.5% thin pulse) — enters softly in Section B & cadences
    # -----------------------------------------------------------------------
    counter_notes: list[tuple[int, float, str, float]] = [
        # Subtle harmonic pads in bars 3-4
        (32, 8.0, "D5", 0.55),
        (40, 8.0, "D5", 0.50),
        (48, 8.0, "A4", 0.55),
        (56, 8.0, "G4", 0.55),
        # Richer melodic 3rds/6ths counter-line in bars 5-8
        (64, 4.0, "G5", 0.72),
        (68, 4.0, "D5", 0.68),
        (72, 4.0, "Bb4", 0.68),
        (76, 4.0, "D5", 0.65),
        (80, 4.0, "F5", 0.72),
        (84, 4.0, "D5", 0.68),
        (88, 8.0, "A4", 0.65),
        (96, 4.0, "D5", 0.75),
        (100, 4.0, "F5", 0.75),
        (104, 4.0, "E5", 0.78),
        (108, 4.0, "G5", 0.80),
        (112, 8.0, "E5", 0.75),
        (120, 8.0, "G4", 0.72),
    ]
    for start_st, dur_st, note, vel in counter_notes:
        dur_smp = int(round(dur_st * step_samples * 0.92))
        sig = _synth_bgm_counter_note(note_to_freq(note), dur_smp, velocity=vel)
        add_circular(mix, sig, start_st * step_samples, pan=0.52, gain=0.140)

    # -----------------------------------------------------------------------
    # 4. Warm Triangle Bassline (driving adventure dungeon groove, centered)
    # -----------------------------------------------------------------------
    bass_bars: list[tuple[int, int, str, str, str]] = [
        # (start_step, len_steps, root, fifth, octave)
        (0, 16, "D2", "A2", "D3"),
        (16, 16, "C2", "G2", "C3"),
        (32, 16, "Bb1", "F2", "Bb2"),
        (48, 8, "A1", "E2", "A2"),
        (56, 8, "A1", "E2", "G2"),
        (64, 16, "G1", "D2", "G2"),
        (80, 16, "D2", "A2", "D3"),
        (96, 8, "Bb1", "F2", "Bb2"),
        (104, 8, "C2", "G2", "C3"),
        (112, 8, "A1", "E2", "A2"),
        (120, 8, "A1", "C#2", "E2"),
    ]
    # Groovy 8-step rhythmic bass riff: [root(3), oct(1), fifth(2), oct(2)]
    bass_riff_8 = [(0, 2.8, 0, 1.00), (3, 1.0, 2, 0.82), (4, 1.9, 1, 0.90), (6, 1.9, 2, 0.88)]

    for bar_start, bar_len, root, fifth, octave in bass_bars:
        tones = [root, fifth, octave]
        for half in range(0, bar_len, 8):
            for off, dur_st, tone_idx, vel in bass_riff_8:
                step = bar_start + half + off
                # Turnaround bass walk on final 4 steps of bar 8 leading into D2!
                if step >= 124:
                    continue
                dur_smp = int(round(dur_st * step_samples))
                sig = _synth_bgm_bass_note(note_to_freq(tones[tone_idx]), dur_smp, velocity=vel)
                add_circular(mix, sig, step * step_samples, pan=0.0, gain=0.27)

    # Bar 8 final 4-step ascending bass walk into bar 1 D2: A1 -> B1 -> C#2
    for st, dur_st, note in [(124, 1.4, "A1"), (125.5, 1.2, "B1"), (126.8, 1.1, "C#2")]:
        sig = _synth_bgm_bass_note(note_to_freq(note), int(round(dur_st * step_samples)), velocity=0.92)
        add_circular(mix, sig, int(round(st * step_samples)), pan=0.0, gain=0.27)

    # -----------------------------------------------------------------------
    # 5. Soft Retro Percussion (Kick, Snare, Crisp Filtered Hi-Hats)
    # -----------------------------------------------------------------------
    kick_sig = _synth_bgm_kick()
    for bar in range(8):
        b0 = bar * 16
        # Kick on beats 1 (0), 2.5 (6), 3 (8), and syncopated 4.5 (14) on odd bars
        kick_steps = [0, 6, 8] if bar % 2 == 0 else [0, 6, 8, 14]
        for ks in kick_steps:
            add_circular(mix, kick_sig, (b0 + ks) * step_samples, pan=0.0, gain=0.24)

        # Snare on beats 2 (4) and 4 (12)
        for ss in (4, 12):
            sn = _synth_bgm_snare(rng, accent=1.0)
            add_circular(mix, sn, (b0 + ss) * step_samples, pan=0.14, gain=0.25)

        # Subtle snare turnaround fill at end of bar 4 & bar 8
        if bar == 3:
            add_circular(mix, _synth_bgm_snare(rng, accent=0.68), (b0 + 15) * step_samples, pan=0.16, gain=0.23)
        elif bar == 7:
            add_circular(mix, _synth_bgm_snare(rng, accent=0.72), (b0 + 14) * step_samples, pan=0.16, gain=0.23)
            add_circular(mix, _synth_bgm_snare(rng, accent=0.90), (b0 + 15) * step_samples, pan=0.10, gain=0.25)

        # Crisp soft hi-hats on 8ths + gentle 16th ghost notes
        for off in range(0, 16, 2):
            is_open = (off == 14) and (bar % 2 == 0)
            acc = 0.88 if (off % 4 == 2) else 0.58
            hat = _synth_bgm_hat(rng, open_hat=is_open, accent=acc)
            add_circular(mix, hat, (b0 + off) * step_samples, pan=-0.34, gain=0.165)
        for ghost in (3, 11):
            hat = _synth_bgm_hat(rng, open_hat=False, accent=0.38)
            add_circular(mix, hat, (b0 + ghost) * step_samples, pan=-0.40, gain=0.145)

    # -----------------------------------------------------------------------
    # 6. Mastering: DC removal, gentle high-frequency polish, clean -5.0 dBFS peak
    # -----------------------------------------------------------------------
    mix[:, 0] -= np.mean(mix[:, 0])
    mix[:, 1] -= np.mean(mix[:, 1])

    # Circularly filter with gentle 11.5 kHz warmth and clean 55 Hz low-cut (keeps bass tight!)
    freqs = np.fft.rfftfreq(total_samples, d=1.0 / SAMPLE_RATE)
    lpf_mag = 1.0 / np.sqrt(1.0 + (freqs / 11500.0) ** 4)
    hpf_mag = 1.0 / np.sqrt(1.0 + (48.0 / np.maximum(freqs, 1e-6)) ** 2)
    hpf_mag[0] = 0.0
    eq_mag = lpf_mag * hpf_mag
    for ch in range(2):
        mix[:, ch] = np.fft.irfft(np.fft.rfft(mix[:, ch]) * eq_mag, n=total_samples)

    # Very light transparent soft-limiting for musical glue before exact peak normalization
    peak_pre = float(np.max(np.abs(mix)))
    if peak_pre > 1e-9:
        mix = np.tanh((mix / peak_pre) * 1.12) / math.tanh(1.12)
        mix[:, 0] -= np.mean(mix[:, 0])
        mix[:, 1] -= np.mean(mix[:, 1])

    # Normalize strictly to -5.0 dBFS peak (~0.5623) so SFX always shine clearly above BGM
    peak = float(np.max(np.abs(mix)))
    target_peak = db_to_linear(-5.0)
    mix *= target_peak / peak
    return mix


# ---------------------------------------------------------------------------
# 2-10. Retro SFX Generators (Mono, 44100 Hz, Crisp & Click-Free)
# ---------------------------------------------------------------------------


def generate_sfx_jump() -> np.ndarray:
    """sfx_jump.wav (~0.18s): Crisp ascending retro pulse sweep."""
    n = int(round(0.18 * SAMPLE_RATE))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    u = t / (n / SAMPLE_RATE)

    # Snappy upward exponential bend: A3 (220 Hz) -> F5 (698 Hz)
    f_main = 220.0 * ((698.0 / 220.0) ** (u ** 0.72))
    main = osc_pulse(f_main, n, duty=0.25)
    sparkle = osc_pulse(f_main * 2.0, n, duty=0.50) * np.exp(-t / 0.055) * 0.25
    body = osc_triangle(f_main * 0.5, n) * np.exp(-t / 0.07) * 0.22

    env = adsr_envelope(n, attack_s=0.004, decay_s=0.06, sustain=0.45, release_s=0.065)
    sig = one_pole_lowpass((main + sparkle + body) * env, 7200.0)
    return finalize_sfx(sig, target_peak_db=-2.4)


def generate_sfx_dash() -> np.ndarray:
    """sfx_dash.wav (~0.16s): Punchy filtered white-noise whoosh + short falling square blip."""
    rng = np.random.default_rng(1002)
    n = int(round(0.16 * SAMPLE_RATE))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    u = t / (n / SAMPLE_RATE)

    # Sweeping bandpass whoosh: 4200 Hz -> 850 Hz
    noise = retro_noise(n, rng, hold_samples=1)
    f_sweep = 4200.0 * ((850.0 / 4200.0) ** (u ** 0.85))
    whoosh = svf_bandpass_sweep(noise, f_sweep, q=1.5) * exp_decay_env(n, attack_s=0.004, tau_s=0.048, end_fade_s=0.018)

    # Short falling square blip in first 72 ms for crisp instant feel
    n_blip = int(round(0.072 * SAMPLE_RATE))
    tb = np.arange(n_blip, dtype=np.float64) / SAMPLE_RATE
    f_blip = 580.0 * np.exp(-tb / 0.042) + 135.0
    blip = osc_pulse(f_blip, n_blip, duty=0.25) * exp_decay_env(n_blip, attack_s=0.002, tau_s=0.026, end_fade_s=0.010)

    # Subtle kinetic low thump
    f_sub = 135.0 * np.exp(-t / 0.020) + 52.0
    sub = osc_triangle(f_sub, n) * exp_decay_env(n, attack_s=0.002, tau_s=0.028, end_fade_s=0.012)

    sig = whoosh * 0.90 + sub * 0.42
    sig[:n_blip] += blip * 0.65
    sig = one_pole_lowpass(sig, 8200.0)
    return finalize_sfx(sig, target_peak_db=-2.0, soft_sat=1.7)


def generate_sfx_slash() -> np.ndarray:
    """sfx_slash.wav (~0.14s): Sharp sword swoosh (high-passed noise burst + descending metallic pulse)."""
    rng = np.random.default_rng(1003)
    n = int(round(0.14 * SAMPLE_RATE))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    u = t / (n / SAMPLE_RATE)

    # Air-slicing swept noise burst centered in crisp 1.4-5.4 kHz sword swoosh band
    noise = retro_noise(n, rng, hold_samples=1)
    f_air = 5400.0 * ((1250.0 / 5400.0) ** (u ** 0.72))
    air = svf_bandpass_sweep(noise, f_air, q=1.55)
    air_hp = bandpass(noise, 2400.0, 7200.0) * 0.40
    air_env = exp_decay_env(n, attack_s=0.002, tau_s=0.040, end_fade_s=0.015)

    # Descending metallic thin-pulse glint with punchy body
    f_blade = 1120.0 * ((210.0 / 1120.0) ** (u ** 0.65))
    blade = (0.70 * osc_pulse(f_blade, n, duty=0.125) + 0.30 * osc_pulse(f_blade * 1.5, n, duty=0.25)) * exp_decay_env(
        n, attack_s=0.002, tau_s=0.036, end_fade_s=0.015
    )

    # Steel ring transient on attack
    ring = (
        osc_sine(1680.0, n) * osc_sine(720.0, n) * exp_decay_env(n, attack_s=0.001, tau_s=0.020, end_fade_s=0.010)
    )

    sig = (air + air_hp) * air_env * 0.78 + blade * 0.68 + ring * 0.36
    sig = one_pole_lowpass(sig, 7600.0)
    return finalize_sfx(sig, target_peak_db=-1.8, soft_sat=1.7)


def generate_sfx_hit_enemy() -> np.ndarray:
    """sfx_hit_enemy.wav (~0.15s): Tactile arcade impact thud + short mid-pitch square crunch."""
    rng = np.random.default_rng(1004)
    n = int(round(0.15 * SAMPLE_RATE))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE

    # Impact punch thud: 240 Hz -> 62 Hz
    f_thud = 62.0 + 185.0 * np.exp(-t / 0.015)
    thud = (0.72 * osc_triangle(f_thud, n) + 0.28 * osc_sine(f_thud, n)) * exp_decay_env(
        n, attack_s=0.0015, tau_s=0.038, end_fade_s=0.014
    )

    # Crisp stepped retro arcade mid-pitch square crunch (3 rapid downward steps)
    f_step = np.where(t < 0.028, 494.0, np.where(t < 0.062, 330.0, 220.0))
    crunch = osc_pulse(f_step, n, duty=0.50) * exp_decay_env(n, attack_s=0.002, tau_s=0.044, end_fade_s=0.016)

    # Crisp mid-high impact noise crunch
    burst_n = retro_noise(n, rng, hold_samples=2)
    burst = bandpass(burst_n, 1100.0, 5200.0) * exp_decay_env(n, attack_s=0.001, tau_s=0.022, end_fade_s=0.010)

    sig = thud * 0.65 + one_pole_lowpass(crunch, 6000.0) * 0.68 + burst * 0.56
    return finalize_sfx(sig, target_peak_db=-1.6, soft_sat=1.35)


def generate_sfx_enemy_defeat() -> np.ndarray:
    """sfx_enemy_defeat.wav (~0.32s): Satisfying descending arcade pop + sparkling victory blip."""
    rng = np.random.default_rng(1005)
    n = int(round(0.32 * SAMPLE_RATE))
    sig = np.zeros(n, dtype=np.float64)

    # Phase 1 (0.00 - 0.17s): Descending bubbly slime pop
    n1 = int(round(0.17 * SAMPLE_RATE))
    t1 = np.arange(n1, dtype=np.float64) / SAMPLE_RATE
    u1 = t1 / (n1 / SAMPLE_RATE)
    wobble = 1.0 + 0.10 * np.sin(TWO_PI * 34.0 * t1)
    f_pop = (520.0 * ((105.0 / 520.0) ** (u1 ** 0.78))) * wobble
    pop_tone = (0.65 * osc_pulse(f_pop, n1, duty=0.25) + 0.35 * osc_triangle(f_pop, n1)) * exp_decay_env(
        n1, attack_s=0.002, tau_s=0.055, end_fade_s=0.018
    )
    pop_burst = bandpass(retro_noise(n1, rng, hold_samples=3), 700.0, 3800.0) * exp_decay_env(
        n1, attack_s=0.001, tau_s=0.022, end_fade_s=0.012
    )
    sig[:n1] += one_pole_lowpass(pop_tone, 5200.0) * 0.70 + pop_burst * 0.35

    # Phase 2 (0.12 - 0.32s): Crisp 2-note reward sparkle blip (A5 -> D6)
    blips = [
        (0.12, 0.075, "A5", 0.52),
        (0.18, 0.138, "D6", 0.65),
    ]
    for st_s, dur_s, note, amp in blips:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(dur_s * SAMPLE_RATE)), n - s0)
        freq = note_to_freq(note)
        tone = 0.70 * osc_pulse(freq, m, duty=0.25) + 0.30 * osc_triangle(freq * 2.0, m)
        env = exp_decay_env(m, attack_s=0.003, tau_s=dur_s * 0.42, end_fade_s=0.015)
        sig[s0 : s0 + m] += one_pole_lowpass(tone * env, 7800.0) * amp

    return finalize_sfx(sig, target_peak_db=-1.8)


def generate_sfx_relic_pickup() -> np.ndarray:
    """
    sfx_relic_pickup.wav (~0.42s):
    Bright heroic major-7th 4-note chiptune chime arpeggio (D5-F#5-A5-D6) with soft shimmer decay.
    """
    n = int(round(0.42 * SAMPLE_RATE))
    sig = np.zeros(n, dtype=np.float64)

    # Heroic 4-note arpeggio: D5 -> F#5 -> A5 -> D6
    notes = [
        (0.000, 0.16, "D5", 0.72),
        (0.062, 0.17, "F#5", 0.76),
        (0.124, 0.18, "A5", 0.80),
        (0.186, 0.232, "D6", 0.92),
    ]
    for st_s, dur_s, note, amp in notes:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(dur_s * SAMPLE_RATE)), n - s0)
        freq = note_to_freq(note)
        # Dual slight-detune pulse + glassy bell triangle overtone
        p1 = osc_pulse(freq, m, duty=0.25)
        p2 = osc_pulse(freq * 1.003, m, duty=0.125) * 0.32
        bell = osc_triangle(freq * 2.0, m) * np.exp(-np.arange(m) / (0.045 * SAMPLE_RATE)) * 0.26
        env = exp_decay_env(m, attack_s=0.003, tau_s=dur_s * 0.48, end_fade_s=0.022)
        sig[s0 : s0 + m] += one_pole_lowpass((p1 + p2 + bell) * env, 8600.0) * amp

    # Soft ethereal major-7th shimmer (C#6) + warm D4 gemstone body
    s_maj7 = int(round(0.155 * SAMPLE_RATE))
    m_maj7 = n - s_maj7
    maj7 = (
        osc_sine(note_to_freq("C#6"), m_maj7) * 0.65
        + osc_pulse(note_to_freq("C#6"), m_maj7, duty=0.50) * 0.35
    )
    maj7_env = adsr_envelope(m_maj7, attack_s=0.025, decay_s=0.08, sustain=0.35, release_s=0.12)
    sig[s_maj7:] += one_pole_lowpass(maj7 * maj7_env, 6200.0) * 0.22

    warm_body = osc_triangle(note_to_freq("D4"), n) * adsr_envelope(
        n, attack_s=0.006, decay_s=0.12, sustain=0.30, release_s=0.14
    )
    sig += warm_body * 0.18

    return finalize_sfx(sig, target_peak_db=-1.8)


def generate_sfx_player_hurt() -> np.ndarray:
    """sfx_player_hurt.wav (~0.26s): Gritty low descending saw/square buzz alert."""
    rng = np.random.default_rng(1007)
    n = int(round(0.26 * SAMPLE_RATE))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE

    # Harsh descending 3-stage alert with gritty saw + detuned square buzz
    f_base = np.where(
        t < 0.075,
        246.94 * (1.0 - 0.14 * (t / 0.075)),  # B3 sliding down
        np.where(
            t < 0.155,
            174.61 * (1.0 - 0.15 * ((t - 0.075) / 0.080)),  # F3 tritone drop
            116.54 * np.exp(-(t - 0.155) / 0.18),  # Bb2 low drop
        ),
    )

    saw = osc_saw(f_base, n)
    sq_detune = osc_pulse(f_base * 0.985, n, duty=0.25)
    buzz_edge = osc_pulse(f_base * 2.01, n, duty=0.125) * 0.28
    buzz_am = 0.78 + 0.22 * np.sign(np.sin(TWO_PI * 36.0 * t))
    tone_env = adsr_envelope(n, attack_s=0.003, decay_s=0.08, sustain=0.58, release_s=0.075)
    grit_tone = one_pole_lowpass((0.52 * saw + 0.42 * sq_detune + buzz_edge) * buzz_am * tone_env, 5000.0)

    # Low impact thud + gritty noise burst on hit frame
    f_sub = 120.0 * np.exp(-t / 0.025) + 46.0
    sub = osc_triangle(f_sub, n) * exp_decay_env(n, attack_s=0.002, tau_s=0.055, end_fade_s=0.020)
    noise = bandpass(retro_noise(n, rng, hold_samples=3), 450.0, 3200.0) * exp_decay_env(
        n, attack_s=0.001, tau_s=0.036, end_fade_s=0.015
    )

    sig = grit_tone * 0.78 + sub * 0.36 + noise * 0.40
    return finalize_sfx(sig, target_peak_db=-1.5, soft_sat=1.35)


def generate_sfx_shrine_unlock() -> np.ndarray:
    """
    sfx_shrine_unlock.wav (~0.85s):
    Grand ascending mystical dungeon chord fanfare (D4-A4-D5-F#5-A5-D6 shimmer).
    """
    n = int(round(0.85 * SAMPLE_RATE))
    sig = np.zeros(n, dtype=np.float64)

    # Ascending harp-like mystical chord cascade: D4 -> A4 -> D5 -> F#5 -> A5 -> D6
    arp_notes = [
        (0.000, 0.84, "D4", 0.55, 0.50),
        (0.060, 0.78, "A4", 0.58, 0.50),
        (0.120, 0.72, "D5", 0.65, 0.25),
        (0.180, 0.66, "F#5", 0.68, 0.25),
        (0.240, 0.60, "A5", 0.72, 0.25),
        (0.300, 0.54, "D6", 0.85, 0.25),
    ]
    for st_s, dur_s, note, amp, duty in arp_notes:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(dur_s * SAMPLE_RATE)), n - s0)
        t = np.arange(m, dtype=np.float64) / SAMPLE_RATE
        base_f = note_to_freq(note)
        # Gentle mystical vibrato blooming on sustained tail
        vib_ramp = np.clip((t - 0.14) / 0.15, 0.0, 1.0)
        f_arr = base_f * (2.0 ** ((12.0 * np.sin(TWO_PI * 5.6 * t) * vib_ramp) / 1200.0))

        pulse = osc_pulse(f_arr, m, duty=duty)
        tri = osc_triangle(f_arr, m) * 0.35
        env = adsr_envelope(m, attack_s=0.008, decay_s=0.14, sustain=0.52, release_s=0.22)
        sig[s0 : s0 + m] += one_pole_lowpass((pulse + tri) * env, 7000.0) * amp

    # Deep temple bass pedal D3 anchoring the mystical activation
    s_bass = 0
    m_bass = n
    bass = 0.75 * osc_triangle(note_to_freq("D3"), m_bass) + 0.25 * osc_sine(note_to_freq("D2"), m_bass)
    bass_env = adsr_envelope(m_bass, attack_s=0.03, decay_s=0.18, sustain=0.60, release_s=0.28)
    sig[s_bass:] += one_pole_lowpass(bass * bass_env, 1200.0) * 0.62

    # High crystalline shimmer overtones (F#6 + A6) blooming at peak
    for st_s, note, amp in [(0.34, "F#6", 0.22), (0.38, "A6", 0.20)]:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = n - s0
        shimmer = osc_sine(note_to_freq(note), m) * 0.65 + osc_pulse(note_to_freq(note), m, duty=0.125) * 0.35
        shimmer_env = adsr_envelope(m, attack_s=0.04, decay_s=0.12, sustain=0.40, release_s=0.24)
        sig[s0:] += one_pole_lowpass(shimmer * shimmer_env, 9200.0) * amp

    return finalize_sfx(sig, target_peak_db=-1.8)


def generate_sfx_victory() -> np.ndarray:
    """
    sfx_victory.wav (~1.40s):
    Triumphant retro castle-clear fanfare melody in D Major!
    4-voice arrangement: 25% pulse brass lead + 50% pulse harmony + triangle bass + crisp snare/cymbal.
    """
    rng = np.random.default_rng(1009)
    n = int(round(1.40 * SAMPLE_RATE))
    sig = np.zeros(n, dtype=np.float64)

    # Heroic fanfare lead (25% pulse brass):
    # Triplet pickup (A4-A4-A4) -> D5 -> E5 -> F#5 -> A5 -> D6!
    lead_events = [
        (0.00, 0.075, "A4", 0.85, False),
        (0.08, 0.075, "A4", 0.90, False),
        (0.16, 0.075, "A4", 0.95, False),
        (0.24, 0.195, "D5", 1.00, False),
        (0.45, 0.115, "E5", 0.94, False),
        (0.57, 0.115, "F#5", 0.98, False),
        (0.69, 0.120, "A5", 1.02, False),
        (0.82, 0.565, "D6", 1.08, True),
    ]
    for st_s, dur_s, note, amp, vibrato in lead_events:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(dur_s * SAMPLE_RATE)), n - s0)
        t = np.arange(m, dtype=np.float64) / SAMPLE_RATE
        f0 = note_to_freq(note)
        if vibrato:
            vib_ramp = np.clip((t - 0.12) / 0.10, 0.0, 1.0)
            f_arr = f0 * (2.0 ** ((18.0 * np.sin(TWO_PI * 6.0 * t) * vib_ramp) / 1200.0))
        else:
            f_arr = f0
        voice = osc_pulse(f_arr, m, duty=0.25) + osc_pulse(f_arr * 1.002, m, duty=0.50) * 0.25
        env = adsr_envelope(
            m,
            attack_s=0.005,
            decay_s=0.07,
            sustain=0.72 if vibrato else 0.62,
            release_s=0.18 if vibrato else 0.025,
        )
        sig[s0 : s0 + m] += one_pole_lowpass(voice * env, 7200.0) * (amp * 0.55)

    # Warm harmony voice (50% square brass)
    harm_events = [
        (0.00, 0.075, "F#4", 0.70),
        (0.08, 0.075, "F#4", 0.72),
        (0.16, 0.075, "F#4", 0.75),
        (0.24, 0.195, "A4", 0.80),
        (0.45, 0.115, "B4", 0.76),
        (0.57, 0.115, "D5", 0.80),
        (0.69, 0.120, "E5", 0.84),
        (0.82, 0.565, "F#5", 0.88),
        (0.82, 0.565, "A5", 0.62),  # Rich triumphant triad fill on final chord!
    ]
    for st_s, dur_s, note, amp in harm_events:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(dur_s * SAMPLE_RATE)), n - s0)
        voice = osc_pulse(note_to_freq(note), m, duty=0.50)
        is_final = st_s >= 0.80
        env = adsr_envelope(
            m,
            attack_s=0.006,
            decay_s=0.08,
            sustain=0.66 if is_final else 0.58,
            release_s=0.20 if is_final else 0.025,
        )
        sig[s0 : s0 + m] += one_pole_lowpass(voice * env, 5200.0) * (amp * 0.34)

    # Regal triangle bass
    bass_events = [
        (0.00, 0.22, "A2", 0.75),
        (0.24, 0.20, "D2", 0.90),
        (0.45, 0.115, "G2", 0.84),
        (0.57, 0.115, "A2", 0.86),
        (0.69, 0.120, "A2", 0.90),
        (0.82, 0.565, "D2", 0.98),
        (0.82, 0.565, "D3", 0.50),
    ]
    for st_s, dur_s, note, amp in bass_events:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(dur_s * SAMPLE_RATE)), n - s0)
        f0 = note_to_freq(note)
        voice = 0.76 * osc_triangle(f0, m) + 0.24 * osc_sine(f0, m)
        is_final = st_s >= 0.80
        env = adsr_envelope(
            m,
            attack_s=0.005,
            decay_s=0.08,
            sustain=0.72 if is_final else 0.68,
            release_s=0.22 if is_final else 0.025,
        )
        sig[s0 : s0 + m] += one_pole_lowpass(voice * env, 1500.0) * (amp * 0.44)

    # Crisp snare fanfare accents + celebratory shimmer burst at final chord (0.82s)
    for st_s, acc in [(0.00, 0.45), (0.08, 0.55), (0.16, 0.65), (0.24, 0.85), (0.69, 0.75), (0.82, 1.00)]:
        sn = _synth_bgm_snare(rng, accent=acc)
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(len(sn), n - s0)
        sig[s0 : s0 + m] += sn[:m] * 0.24

    # Retro cymbal crash shimmer on final D6 downbeat
    s_cym = int(round(0.82 * SAMPLE_RATE))
    m_cym = n - s_cym
    cym = bandpass(retro_noise(m_cym, rng, hold_samples=1), 4600.0, 12000.0)
    cym_env = exp_decay_env(m_cym, attack_s=0.004, tau_s=0.16, end_fade_s=0.08)
    sig[s_cym:] += cym * cym_env * 0.20

    # Sparkling victory grace arpeggio shimmer on final tail (D6-F#6-A6)
    for st_s, note in [(0.86, "F#6"), (0.91, "A6"), (0.96, "D7")]:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(0.28 * SAMPLE_RATE)), n - s0)
        sp = osc_sine(note_to_freq(note), m) * exp_decay_env(m, attack_s=0.005, tau_s=0.09, end_fade_s=0.03)
        sig[s0 : s0 + m] += sp * 0.10

    return finalize_sfx(sig, target_peak_db=-1.5)


# ---------------------------------------------------------------------------
# 11-16. Roguelike Upgrade Retro SFX Generators (Mono, 44100 Hz, Click-Free)
# ---------------------------------------------------------------------------


def generate_sfx_spin_slash() -> np.ndarray:
    """
    sfx_spin_slash.wav (~0.24s):
    Powerful 3rd-hit 360-degree ember whirlwind slash:
    wide arched filtered flame swoosh + rising-falling heroic fifth-stacked pulse sweep + kinetic punch.
    """
    rng = np.random.default_rng(1010)
    n = int(round(0.24 * SAMPLE_RATE))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    u = t / (n / SAMPLE_RATE)

    # Layer A: Wide 360-degree ember whirlwind swoosh (rising-then-falling SVF bandpass sweep)
    noise_air = retro_noise(n, rng, hold_samples=1)
    arch = np.sin(math.pi * (u ** 0.78))  # Smooth bell peaking near u ~ 0.38
    f_swoosh = 950.0 * ((5200.0 / 950.0) ** arch)
    swoosh = svf_bandpass_sweep(noise_air, f_swoosh, q=1.40)

    # Swirling ember spark texture with rapid rotary flutter
    noise_ember = retro_noise(n, rng, hold_samples=2)
    ember_flutter = 0.76 + 0.24 * np.sin(TWO_PI * 26.0 * t)
    ember = bandpass(noise_ember, 1500.0, 5800.0) * ember_flutter * 0.34
    swoosh_env = adsr_envelope(n, attack_s=0.010, decay_s=0.075, sustain=0.52, release_s=0.095)

    # Layer B: Rising-falling heroic pulse sweep (D4 -> A5 apex -> D3 finisher, C1 smooth join)
    apex = 0.34
    u_rise = np.clip(u / apex, 0.0, 1.0)
    u_fall = np.clip((u - apex) / (1.0 - apex), 0.0, 1.0)
    f_rise = 293.66 * ((880.0 / 293.66) ** np.sin(0.5 * math.pi * u_rise))
    f_fall = 880.0 * ((146.83 / 880.0) ** (1.0 - np.cos(0.5 * math.pi * u_fall)))
    f_hero = np.where(u <= apex, f_rise, f_fall)

    hero_raw = (
        0.62 * osc_pulse(f_hero, n, duty=0.25)
        + 0.34 * osc_pulse(f_hero * 1.498, n, duty=0.125)
        + 0.28 * osc_triangle(f_hero * 0.5, n)
    )
    hero_env = adsr_envelope(n, attack_s=0.008, decay_s=0.068, sustain=0.58, release_s=0.090)
    hero = one_pole_lowpass(hero_raw * hero_env, 6800.0)

    # Layer C: Kinetic spin-launch punch + apex steel flash
    f_thump = 68.0 + 142.0 * np.exp(-t / 0.018)
    thump = (0.70 * osc_triangle(f_thump, n) + 0.30 * osc_sine(f_thump, n)) * exp_decay_env(
        n, attack_s=0.002, tau_s=0.038, end_fade_s=0.014
    )

    sig = (swoosh + ember) * swoosh_env * 0.72 + hero * 0.86 + thump * 0.56

    # Bright steel gleam blooming right through the 360-degree spin apex
    s_ring = int(round(0.036 * SAMPLE_RATE))
    m_ring = min(int(round(0.105 * SAMPLE_RATE)), n - s_ring)
    ring = (
        osc_sine(1760.0, m_ring)
        * osc_sine(587.33, m_ring)
        * adsr_envelope(m_ring, attack_s=0.012, decay_s=0.030, sustain=0.35, release_s=0.045)
    )
    sig[s_ring : s_ring + m_ring] += ring * 0.28

    sig = one_pole_lowpass(sig, 6800.0)
    return finalize_sfx(sig, target_peak_db=-1.6, soft_sat=1.45)


def generate_sfx_parry() -> np.ndarray:
    """
    sfx_parry.wav (~0.28s):
    Ultra-satisfying resonant metallic fireball deflect parry chime:
    punchy crisp impact + forged-steel harmonic bell ring + bright arcade deflect glint.
    """
    rng = np.random.default_rng(1011)
    n = int(round(0.28 * SAMPLE_RATE))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE

    # Layer A: Punchy crisp impact transient + forged anvil knock + fireball spark burst
    f_punch = 110.0 + 270.0 * np.exp(-t / 0.012)
    punch = (0.65 * osc_triangle(f_punch, n) + 0.35 * osc_sine(f_punch, n)) * exp_decay_env(
        n, attack_s=0.001, tau_s=0.028, end_fade_s=0.010
    )
    anvil_mid = osc_pulse(440.0, n, duty=0.25) * exp_decay_env(
        n, attack_s=0.001, tau_s=0.020, end_fade_s=0.008
    )
    clank = (
        osc_pulse(1480.0, n, duty=0.125)
        * osc_sine(587.33, n)
        * exp_decay_env(n, attack_s=0.001, tau_s=0.015, end_fade_s=0.008)
    )
    spark = bandpass(retro_noise(n, rng, hold_samples=1), 2800.0, 9600.0) * exp_decay_env(
        n, attack_s=0.001, tau_s=0.015, end_fade_s=0.008
    )

    # Layer B: Resonant metallic deflect chime anchored on bright D6 with forged-steel partials
    f0 = note_to_freq("D6")
    # Micro upward pitch ping at onset gives unmistakable kinetic "deflect bounce" feel
    f_chime = f0 * (1.0 - 0.048 * np.exp(-t / 0.006))

    ring_fund = (0.62 * osc_sine(f_chime, n) + 0.38 * osc_pulse(f_chime, n, duty=0.25)) * exp_decay_env(
        n, attack_s=0.002, tau_s=0.115, end_fade_s=0.032
    )
    ring_fifth = osc_sine(f_chime * 1.5, n) * exp_decay_env(
        n, attack_s=0.002, tau_s=0.098, end_fade_s=0.028
    )
    # Classic circular metal bar/bell inharmonic partial (ratio ~2.756) for genuine steel ring
    ring_metal = osc_sine(f_chime * 2.756, n) * exp_decay_env(
        n, attack_s=0.001, tau_s=0.056, end_fade_s=0.020
    )
    shimmer_am = 0.84 + 0.16 * np.sin(TWO_PI * 30.0 * t)
    ring_high = (
        (0.65 * osc_sine(f_chime * 2.0, n) + 0.35 * osc_sine(f_chime * 2.5198, n))
        * shimmer_am
        * exp_decay_env(n, attack_s=0.003, tau_s=0.082, end_fade_s=0.026)
    )

    sig = (
        punch * 0.72
        + anvil_mid * 0.32
        + clank * 0.44
        + spark * 0.48
        + ring_fund * 0.78
        + ring_fifth * 0.46
        + ring_metal * 0.26
        + ring_high * 0.34
    )

    # Layer C: Quick 3-step heroic retro pulse glint (A5 -> D6 -> A6) for instant arcade parry read
    glints = [
        (0.006, 0.032, "A5", 0.30),
        (0.024, 0.046, "D6", 0.34),
        (0.046, 0.095, "A6", 0.28),
    ]
    for st_s, dur_s, note, amp in glints:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(dur_s * SAMPLE_RATE)), n - s0)
        tone = osc_pulse(note_to_freq(note), m, duty=0.25)
        env = exp_decay_env(m, attack_s=0.002, tau_s=dur_s * 0.45, end_fade_s=0.010)
        sig[s0 : s0 + m] += one_pole_lowpass(tone * env, 9600.0) * amp

    sig = one_pole_lowpass(sig, 10800.0)
    return finalize_sfx(sig, target_peak_db=-1.5, soft_sat=1.25)


def generate_sfx_crate_smash() -> np.ndarray:
    """
    sfx_crate_smash.wav (~0.22s):
    Crisp retro wooden crate shatter (hollow knock + splintering bandpass noise cracks)
    followed by a brief bouncy retro coin clink.
    """
    rng = np.random.default_rng(1012)
    n = int(round(0.22 * SAMPLE_RATE))
    sig = np.zeros(n, dtype=np.float64)

    # Layer A1: Hollow wooden crate impact thump + plank box resonance (0.000 - 0.092s)
    n_w = int(round(0.092 * SAMPLE_RATE))
    t_w = np.arange(n_w, dtype=np.float64) / SAMPLE_RATE
    f_wood = 148.0 + 230.0 * np.exp(-t_w / 0.014)
    wood_knock = (
        0.58 * osc_triangle(f_wood, n_w)
        + 0.26 * osc_pulse(285.0 * np.exp(-t_w / 0.040) + 120.0, n_w, duty=0.50)
        + 0.24 * osc_sine(480.0 * np.exp(-t_w / 0.028), n_w)
    ) * exp_decay_env(n_w, attack_s=0.001, tau_s=0.028, end_fade_s=0.012)
    sig[:n_w] += one_pole_lowpass(wood_knock, 2600.0) * 0.96

    # Layer A2: Primary dry wooden shatter crack + staggered plank-splinter snaps
    cracks = [
        (0.000, 0.088, 420.0, 3400.0, 2, 0.024, 0.86, None),
        (0.025, 0.058, 720.0, 4200.0, 2, 0.016, 0.58, 520.0),
        (0.050, 0.052, 620.0, 3800.0, 2, 0.014, 0.44, 380.0),
    ]
    for st_s, dur_s, lo_hz, hi_hz, hold, tau_s, amp, clack_hz in cracks:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(dur_s * SAMPLE_RATE)), n - s0)
        noise = retro_noise(m, rng, hold_samples=hold)
        burst = bandpass(noise, lo_hz, hi_hz) * exp_decay_env(m, attack_s=0.001, tau_s=tau_s, end_fade_s=0.010)
        sig[s0 : s0 + m] += burst * amp
        if clack_hz is not None:
            clack = osc_triangle(clack_hz, m) * exp_decay_env(m, attack_s=0.001, tau_s=0.010, end_fade_s=0.006)
            sig[s0 : s0 + m] += clack * (amp * 0.42)

    # Layer B: Brief bouncy retro coin clink popping out (A5 -> E6)
    coin_notes = [
        (0.082, 0.044, "A5", 0.46, False),
        (0.114, 0.104, "E6", 0.62, True),
    ]
    for st_s, dur_s, note, amp, add_sparkle in coin_notes:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(dur_s * SAMPLE_RATE)), n - s0)
        freq = note_to_freq(note)
        tone = 0.68 * osc_pulse(freq, m, duty=0.25) + 0.32 * osc_triangle(freq * 2.0, m)
        if add_sparkle:
            tone = tone + osc_sine(freq * 2.0, m) * np.exp(-np.arange(m) / (0.032 * SAMPLE_RATE)) * 0.28
        env = exp_decay_env(m, attack_s=0.002, tau_s=dur_s * 0.44, end_fade_s=0.014)
        sig[s0 : s0 + m] += one_pole_lowpass(tone * env, 8400.0) * amp

    return finalize_sfx(sig, target_peak_db=-1.8, soft_sat=1.30)


def generate_sfx_heal() -> np.ndarray:
    """
    sfx_heal.wav (~0.35s):
    Warm sparkling heart recovery arpeggio (gentle bright triangle/pulse chime in soothing G Major).
    """
    n = int(round(0.35 * SAMPLE_RATE))
    sig = np.zeros(n, dtype=np.float64)

    # Gentle warm rising 5-note heart recovery arpeggio: G4 -> B4 -> D5 -> G5 -> B5
    notes = [
        (0.000, 0.145, "G4", 0.62, False),
        (0.046, 0.155, "B4", 0.68, False),
        (0.092, 0.165, "D5", 0.76, False),
        (0.138, 0.175, "G5", 0.84, True),
        (0.184, 0.164, "B5", 0.90, True),
    ]
    for st_s, dur_s, note, amp, add_vib in notes:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(dur_s * SAMPLE_RATE)), n - s0)
        t = np.arange(m, dtype=np.float64) / SAMPLE_RATE
        f0 = note_to_freq(note)
        if add_vib:
            vib_ramp = np.clip((t - 0.04) / 0.06, 0.0, 1.0)
            f_arr = f0 * (2.0 ** ((10.0 * np.sin(TWO_PI * 5.6 * t) * vib_ramp) / 1200.0))
        else:
            f_arr = f0

        tri = osc_triangle(f_arr, m) * 0.58
        pulse = one_pole_lowpass(osc_pulse(f_arr, m, duty=0.50), 4800.0) * 0.28
        chime_oct = osc_sine(f_arr * 2.0, m) * np.exp(-t / 0.048) * 0.22
        env = exp_decay_env(m, attack_s=0.004, tau_s=dur_s * 0.52, end_fade_s=0.022)
        sig[s0 : s0 + m] += (tri + pulse + chime_oct) * env * amp

    # Comforting warm heart-glow pad (G3 + D4 soft triangle)
    pad = 0.68 * osc_triangle(note_to_freq("G3"), n) + 0.32 * osc_triangle(note_to_freq("D4"), n)
    pad_env = adsr_envelope(n, attack_s=0.018, decay_s=0.10, sustain=0.35, release_s=0.12)
    sig += one_pole_lowpass(pad * pad_env, 1900.0) * 0.26

    # Sparkling fairy-dust chime overtones blooming on top (D6 -> G6)
    for st_s, dur_s, note, amp in [(0.162, 0.175, "D6", 0.18), (0.208, 0.140, "G6", 0.20)]:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(dur_s * SAMPLE_RATE)), n - s0)
        sp = osc_sine(note_to_freq(note), m) * exp_decay_env(m, attack_s=0.006, tau_s=0.060, end_fade_s=0.024)
        sig[s0 : s0 + m] += sp * amp

    return finalize_sfx(sig, target_peak_db=-2.2, soft_sat=0.0)


def generate_sfx_card_pick() -> np.ndarray:
    """
    sfx_card_pick.wav (~0.48s):
    Magical roguelike blessing power-up chord fanfare:
    crisp card lock-in snap + rapid arcane Dmaj9 arpeggio surge + lush uplifting blessing chord bloom.
    """
    rng = np.random.default_rng(1014)
    n = int(round(0.48 * SAMPLE_RATE))
    sig = np.zeros(n, dtype=np.float64)

    # Phase 1: Crisp magical card snap / lock-in transient (0.000 - 0.042s)
    n_snap = int(round(0.042 * SAMPLE_RATE))
    t_snap = np.arange(n_snap, dtype=np.float64) / SAMPLE_RATE
    snap_air = bandpass(retro_noise(n_snap, rng, hold_samples=1), 2200.0, 7400.0) * exp_decay_env(
        n_snap, attack_s=0.001, tau_s=0.010, end_fade_s=0.006
    )
    f_pick = 587.33 * ((880.0 / 587.33) ** np.clip(t_snap / 0.026, 0.0, 1.0))
    snap_blip = osc_pulse(f_pick, n_snap, duty=0.25) * exp_decay_env(
        n_snap, attack_s=0.001, tau_s=0.014, end_fade_s=0.006
    )
    sig[:n_snap] += snap_air * 0.34 + one_pole_lowpass(snap_blip, 7200.0) * 0.36

    # Phase 2: Rapid arcane power-up arpeggio cascade (D5 -> F#5 -> A5 -> C#6 -> E6)
    arp_events = [
        (0.018, 0.130, "D5", 0.56),
        (0.054, 0.135, "F#5", 0.62),
        (0.090, 0.145, "A5", 0.68),
        (0.126, 0.155, "C#6", 0.74),
        (0.162, 0.165, "E6", 0.78),
    ]
    for st_s, dur_s, note, amp in arp_events:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = min(int(round(dur_s * SAMPLE_RATE)), n - s0)
        freq = note_to_freq(note)
        p1 = osc_pulse(freq, m, duty=0.25)
        p2 = osc_pulse(freq * 1.003, m, duty=0.125) * 0.28
        tri = osc_triangle(freq, m) * 0.26
        env = exp_decay_env(m, attack_s=0.003, tau_s=dur_s * 0.45, end_fade_s=0.018)
        sig[s0 : s0 + m] += one_pole_lowpass((p1 + p2 + tri) * env, 8400.0) * (amp * 0.64)

    # Phase 3: Triumphant empowering Dmaj9 blessing chord bloom (0.190 - 0.480s)
    s_ch = int(round(0.190 * SAMPLE_RATE))
    m_ch = n - s_ch
    t_ch = np.arange(m_ch, dtype=np.float64) / SAMPLE_RATE

    # Crown lead D6 with bright unison detune + joyous blooming vibrato
    f_crown = note_to_freq("D6")
    vib_ramp = np.clip((t_ch - 0.055) / 0.08, 0.0, 1.0)
    f_crown_vib = f_crown * (2.0 ** ((13.0 * np.sin(TWO_PI * 6.2 * t_ch) * vib_ramp) / 1200.0))
    crown = (
        0.65 * osc_pulse(f_crown_vib, m_ch, duty=0.25)
        + 0.30 * osc_pulse(f_crown_vib * 1.0025, m_ch, duty=0.50)
    ) * adsr_envelope(m_ch, attack_s=0.006, decay_s=0.075, sustain=0.62, release_s=0.115)
    sig[s_ch:] += one_pole_lowpass(crown, 8200.0) * 0.62

    # Warm inner blessing triad (F#5 + A5 + E5)
    for note, amp in [("F#5", 0.34), ("A5", 0.34), ("E5", 0.26)]:
        f_v = note_to_freq(note)
        v = 0.65 * osc_pulse(f_v, m_ch, duty=0.50) + 0.35 * osc_triangle(f_v, m_ch)
        env = adsr_envelope(m_ch, attack_s=0.008, decay_s=0.080, sustain=0.54, release_s=0.120)
        sig[s_ch:] += one_pole_lowpass(v * env, 5800.0) * amp

    # Solid heroic bass anchor (D3 + D4)
    bass = 0.70 * osc_triangle(note_to_freq("D3"), m_ch) + 0.30 * osc_sine(note_to_freq("D4"), m_ch)
    bass_env = adsr_envelope(m_ch, attack_s=0.006, decay_s=0.080, sustain=0.58, release_s=0.125)
    sig[s_ch:] += one_pole_lowpass(bass * bass_env, 1600.0) * 0.44

    # Arcane starlight sparkle twinkles on chord tail (F#6 -> A6 -> D7)
    for st_s, note, amp in [(0.220, "F#6", 0.16), (0.258, "A6", 0.15), (0.296, "D7", 0.13)]:
        s0 = int(round(st_s * SAMPLE_RATE))
        m = n - s0
        tw = (0.75 * osc_sine(note_to_freq(note), m) + 0.25 * osc_pulse(note_to_freq(note), m, duty=0.125))
        tw_env = exp_decay_env(m, attack_s=0.004, tau_s=0.068, end_fade_s=0.025)
        sig[s0:] += one_pole_lowpass(tw * tw_env, 9800.0) * amp

    return finalize_sfx(sig, target_peak_db=-1.6, soft_sat=1.10)


def generate_sfx_boss_slam() -> np.ndarray:
    """
    sfx_boss_slam.wav (~0.45s):
    Heavy retro 8-bit/16-bit boss shockwave impact thump + stone-cracking crunch + low descending seismic rumble.
    """
    rng = np.random.default_rng(1015)
    n = int(round(0.45 * SAMPLE_RATE))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    u = t / (n / SAMPLE_RATE)

    # Layer A: Massive seismic impact thump (220 Hz -> 42 Hz sub-punch + audible 2nd harmonic)
    f_slam = 42.0 + 178.0 * np.exp(-t / 0.024)
    sub_body = 0.56 * osc_sine(f_slam, n) + 0.44 * osc_triangle(f_slam, n)
    punch_harm = osc_triangle(f_slam * 2.0, n) * np.exp(-t / 0.032) * 0.34
    slam_env = exp_decay_env(n, attack_s=0.002, tau_s=0.082, end_fade_s=0.028)
    slam = one_pole_lowpass((sub_body + punch_harm) * slam_env, 1400.0)

    # Layer B: Stone-cracking impact burst + gritty 8-bit square crunch
    stone_crack = bandpass(retro_noise(n, rng, hold_samples=3), 260.0, 3200.0) * exp_decay_env(
        n, attack_s=0.001, tau_s=0.036, end_fade_s=0.014
    )
    f_crunch = 68.0 + 128.0 * np.exp(-t / 0.025)
    sq_crunch = one_pole_lowpass(
        osc_pulse(f_crunch, n, duty=0.50) * exp_decay_env(n, attack_s=0.0015, tau_s=0.052, end_fade_s=0.018),
        2400.0,
    )

    # Layer C: Low descending seismic shockwave rumble (LFSR quake noise + sub-growl tremor)
    quake_raw = 0.62 * retro_noise(n, rng, hold_samples=6) + 0.38 * retro_noise(n, rng, hold_samples=3)
    f_quake = 1150.0 * ((175.0 / 1150.0) ** (u ** 0.72))
    quake_filt = svf_bandpass_sweep(quake_raw, f_quake, q=1.35)

    f_growl = 128.0 * ((44.0 / 128.0) ** (u ** 0.78))
    tremor_am = 0.82 + 0.18 * np.sin(TWO_PI * 22.0 * t)
    sub_growl = two_pole_lowpass(
        (0.54 * osc_saw(f_growl, n) + 0.46 * osc_pulse(f_growl * 0.99, n, duty=0.25)) * tremor_am,
        580.0,
    )
    rumble_env = adsr_envelope(n, attack_s=0.012, decay_s=0.14, sustain=0.52, release_s=0.18)
    rumble = highpass((quake_filt * 0.92 + sub_growl * 0.68) * rumble_env, 34.0, order=1)

    sig = slam * 0.86 + stone_crack * 0.78 + sq_crunch * 0.64 + rumble * 0.96
    sig = one_pole_lowpass(sig, 5400.0)
    return finalize_sfx(sig, target_peak_db=-1.2, soft_sat=1.70)


# ---------------------------------------------------------------------------
# Verification & Main Entrypoint
# ---------------------------------------------------------------------------


def verify_wav_file(path: Path, is_loop: bool = False) -> dict[str, float | int | str]:
    """Read back a written WAV file and verify PCM integrity, levels, DC offset, and click safety."""
    with wave.open(str(path), "rb") as wf:
        n_channels = wf.getnchannels()
        sampwidth = wf.getsampwidth()
        framerate = wf.getframerate()
        n_frames = wf.getnframes()
        raw = wf.readframes(n_frames)

    assert sampwidth == 2, f"{path.name}: expected 16-bit PCM, got {sampwidth * 8}-bit"
    assert framerate == SAMPLE_RATE, f"{path.name}: expected {SAMPLE_RATE} Hz, got {framerate} Hz"
    assert n_frames > 0, f"{path.name}: empty WAV!"

    pcm = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32767.0
    if n_channels == 2:
        pcm = pcm.reshape(-1, 2)

    duration = n_frames / float(framerate)
    peak = float(np.max(np.abs(pcm)))
    rms = float(np.sqrt(np.mean(pcm ** 2)))
    dc = float(np.max(np.abs(np.mean(pcm, axis=0))))

    assert peak <= 0.98, f"{path.name}: clipping detected! peak={peak:.4f}"
    assert peak >= 0.25, f"{path.name}: too quiet/silent! peak={peak:.4f}"
    assert dc < 0.005, f"{path.name}: excessive DC offset={dc:.5f}"

    if is_loop:
        boundary_jump = float(np.max(np.abs(pcm[-1] - pcm[0])))
        assert boundary_jump < 0.08, f"{path.name}: loop wrap discontinuity={boundary_jump:.4f}"
        edge_info = f"wrap_jump={boundary_jump:.5f}"
    else:
        start_val = float(np.max(np.abs(pcm[0])))
        end_val = float(np.max(np.abs(pcm[-1])))
        assert start_val < 0.002 and end_val < 0.002, (
            f"{path.name}: non-zero SFX edge! start={start_val:.5f}, end={end_val:.5f}"
        )
        edge_info = f"start={start_val:.5f} end={end_val:.5f}"

    return {
        "file": path.name,
        "channels": n_channels,
        "rate": framerate,
        "frames": n_frames,
        "duration_s": duration,
        "peak": peak,
        "peak_db": linear_to_db(peak),
        "rms_db": linear_to_db(rms),
        "dc": dc,
        "edge": edge_info,
        "bytes": path.stat().st_size,
    }


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    jobs: list[tuple[str, callable, bool]] = [
        ("bgm_keep_loop.wav", generate_bgm_keep_loop, True),
        ("sfx_jump.wav", generate_sfx_jump, False),
        ("sfx_dash.wav", generate_sfx_dash, False),
        ("sfx_slash.wav", generate_sfx_slash, False),
        ("sfx_hit_enemy.wav", generate_sfx_hit_enemy, False),
        ("sfx_enemy_defeat.wav", generate_sfx_enemy_defeat, False),
        ("sfx_relic_pickup.wav", generate_sfx_relic_pickup, False),
        ("sfx_player_hurt.wav", generate_sfx_player_hurt, False),
        ("sfx_shrine_unlock.wav", generate_sfx_shrine_unlock, False),
        ("sfx_victory.wav", generate_sfx_victory, False),
        ("sfx_spin_slash.wav", generate_sfx_spin_slash, False),
        ("sfx_parry.wav", generate_sfx_parry, False),
        ("sfx_crate_smash.wav", generate_sfx_crate_smash, False),
        ("sfx_heal.wav", generate_sfx_heal, False),
        ("sfx_card_pick.wav", generate_sfx_card_pick, False),
        ("sfx_boss_slam.wav", generate_sfx_boss_slam, False),
    ]

    print(f"Synthesizing {len(jobs)} chiptune WAV assets into {OUTPUT_DIR}...\n")
    print(
        f"{'Filename':<24} {'Ch':>2} {'Rate':>6} {'Dur(s)':>8} {'Peak':>7} {'Peak(dB)':>9} "
        f"{'RMS(dB)':>8} {'DC':>8} {'Size(KB)':>9}  Edge/Loop"
    )
    print("-" * 112)

    for filename, generator, is_loop in jobs:
        out_path = OUTPUT_DIR / filename
        audio = generator()
        write_wav(out_path, audio)
        stats = verify_wav_file(out_path, is_loop=is_loop)
        print(
            f"{stats['file']:<24} {stats['channels']:>2} {stats['rate']:>6} "
            f"{stats['duration_s']:>8.3f} {stats['peak']:>7.4f} {stats['peak_db']:>9.2f} "
            f"{stats['rms_db']:>8.2f} {stats['dc']:>8.5f} {stats['bytes'] / 1024.0:>9.1f}  {stats['edge']}"
        )

    print(f"\nAll {len(jobs)} WAV files synthesized and verified with 0 clipping, 0 DC issues, and clean loop/edge envelopes!")


if __name__ == "__main__":
    main()
