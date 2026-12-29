#!/usr/bin/env python3
"""Generate the looping Roman march for ToothBrushHero.

The march is exactly 30.0 seconds long (12 bars of 4/4 at 96 BPM, C major)
so it lines up with the 30-second brushing zones: every zone change starts
with the beginning of the march. Pure Python (stdlib only), 22.05 kHz mono
16-bit PCM WAV to keep the app small.

Arrangement: horn melody, low brass bass (root + fifth), a light kithara
arpeggio and a marching drum (low drum on 1 & 3, snare on 2 & 4).

Usage:
    python3 scripts/generate_march.py
Output:
    ToothBrushHero/Resources/Sounds/march.wav
"""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "ToothBrushHero/Resources/Sounds/march.wav"

SR = 22_050
BPM = 96.0
BEAT = 60.0 / BPM          # 0.625 s
BARS = 12
DURATION = BARS * 4 * BEAT  # 30.0 s

NOTE = {
    "F2": 87.31, "G2": 98.00, "A2": 110.00, "C3": 130.81, "D3": 146.83, "G3": 196.00,
    "A3": 220.00, "B3": 246.94, "C4": 261.63, "D4": 293.66, "E4": 329.63, "F4": 349.23,
    "G4": 392.00, "A4": 440.00, "B4": 493.88, "C5": 523.25, "E5": 659.25,
}


# ---------------------------------------------------------------------------
# Instruments
# ---------------------------------------------------------------------------

def brass(freq: float, dur: float, gain: float = 1.0, decay: float = 1.8):
    """Horn/tuba-like brass tone with a soft attack."""
    harmonics = [(1.0, 1.0), (2.0, 0.5), (3.0, 0.35), (4.0, 0.2), (5.0, 0.1)]
    n = int(SR * dur)
    out = [0.0] * n
    attack = min(0.03, dur * 0.25)
    for i in range(n):
        t = i / SR
        a = min(1.0, t / attack) if attack > 0 else 1.0
        release = 1.0
        if t > dur - 0.05:
            release = max(0.0, (dur - t) / 0.05)
        env = a * release * math.exp(-decay * t)
        v = 0.0
        for mult, amp in harmonics:
            v += amp * math.sin(2.0 * math.pi * freq * mult * t)
        out[i] = v * env * gain
    return out


def bass(freq: float, dur: float, gain: float = 1.0):
    """Darker low brass tone for the bass line."""
    harmonics = [(1.0, 1.0), (2.0, 0.35), (3.0, 0.16), (4.0, 0.07)]
    n = int(SR * dur)
    out = [0.0] * n
    attack = min(0.025, dur * 0.25)
    for i in range(n):
        t = i / SR
        a = min(1.0, t / attack) if attack > 0 else 1.0
        release = 1.0
        if t > dur - 0.06:
            release = max(0.0, (dur - t) / 0.06)
        env = a * release * math.exp(-1.1 * t)
        v = 0.0
        for mult, amp in harmonics:
            v += amp * math.sin(2.0 * math.pi * freq * mult * t)
        out[i] = v * env * gain
    return out


def pluck(freq: float, dur: float = 0.30, gain: float = 1.0):
    """Short kithara / lyre pluck."""
    harmonics = [(1.0, 1.0), (2.0, 0.38), (3.0, 0.14), (4.0, 0.05)]
    n = int(SR * dur)
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.004) * math.exp(-7.5 * t)
        v = 0.0
        for mult, amp in harmonics:
            v += amp * math.sin(2.0 * math.pi * freq * mult * t)
        out[i] = v * env * gain
    return out


def low_drum(gain: float = 1.0):
    """Timpani-like low drum with a falling pitch."""
    dur = 0.45
    n = int(SR * dur)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        freq = 96.0 - 46.0 * min(1.0, t / 0.18)
        phase += 2.0 * math.pi * freq / SR
        env = min(1.0, t / 0.004) * math.exp(-9.0 * t)
        out[i] = math.sin(phase) * env * gain
    return out


def snare(seed: int, gain: float = 1.0):
    """Short, soft noise burst for beats 2 and 4."""
    dur = 0.16
    n = int(SR * dur)
    rng = random.Random(seed)
    out = [0.0] * n
    prev = 0.0
    for i in range(n):
        t = i / SR
        x = rng.uniform(-1.0, 1.0)
        hp = x - 0.7 * prev
        prev = x
        env = min(1.0, t / 0.002) * math.exp(-28.0 * t)
        out[i] = hp * env * gain * 0.5
    return out


# ---------------------------------------------------------------------------
# Composition (C major, 12 bars)
# ---------------------------------------------------------------------------

# Chord per bar: (bass root, kithara chord tones)
CHORDS = [
    ("C3", ["C4", "E4", "G4"]),
    ("G2", ["B3", "D4", "G4"]),
    ("C3", ["C4", "E4", "G4"]),
    ("F2", ["A3", "C4", "F4"]),
    ("C3", ["C4", "E4", "G4"]),
    ("G2", ["B3", "D4", "G4"]),
    ("C3", ["C4", "E4", "G4"]),
    ("F2", ["A3", "C4", "F4"]),
    ("C3", ["C4", "E4", "G4"]),
    ("G2", ["B3", "D4", "G4"]),
    ("C3", ["C4", "E4", "G4"]),
    ("C3", ["C4", "E4", "G4"]),
]

FIFTH_BASS = {"C3": "G3", "G2": "D3", "F2": "C3"}

# Horn melody: (note, beats) per bar; each bar adds up to 4 beats.
MELODY = [
    [("C4", 1.0), ("C4", 0.5), ("C4", 0.5), ("G4", 1.0), ("E4", 1.0)],
    [("D4", 1.0), ("D4", 0.5), ("D4", 0.5), ("G4", 1.0), ("F4", 1.0)],
    [("E4", 1.0), ("G4", 1.0), ("C5", 1.0), ("B4", 1.0)],
    [("A4", 1.0), ("B4", 0.5), ("C5", 0.5), ("C5", 2.0)],
    [("C4", 1.0), ("C4", 0.5), ("C4", 0.5), ("G4", 1.0), ("E4", 1.0)],
    [("D4", 1.0), ("D4", 0.5), ("D4", 0.5), ("G4", 1.0), ("F4", 1.0)],
    [("E4", 1.0), ("G4", 1.0), ("C5", 1.0), ("B4", 1.0)],
    [("A4", 1.0), ("B4", 0.5), ("C5", 0.5), ("C5", 2.0)],
    [("G4", 1.0), ("G4", 0.5), ("G4", 0.5), ("C5", 1.0), ("A4", 1.0)],
    [("F4", 1.0), ("F4", 0.5), ("F4", 0.5), ("G4", 1.0), ("B4", 1.0)],
    [("C5", 1.0), ("B4", 1.0), ("A4", 1.0), ("G4", 1.0)],
    [("G4", 1.0), ("G4", 0.5), ("G4", 0.5), ("C4", 2.0)],
]


def add(buffer, start_sec: float, samples) -> None:
    offset = int(round(start_sec * SR))
    for i, sample in enumerate(samples):
        idx = offset + i
        if idx >= len(buffer):
            break
        buffer[idx] += sample


def render() -> list[float]:
    buffer = [0.0] * int(round(SR * DURATION))

    # Pre-render drum strokes.
    low = low_drum(gain=0.62)
    snares = [snare(seed=100 + i, gain=0.24) for i in range(4)]

    for bar in range(BARS):
        bar_start = bar * 4 * BEAT
        root, tones = CHORDS[bar]

        # --- Melody ---
        cursor = bar_start
        for note, beats in MELODY[bar]:
            dur = beats * BEAT
            # Let the note ring for up to 90 % of its length + short tail.
            add(buffer, cursor, brass(NOTE[note], min(dur * 1.05, dur + 0.25), gain=0.70))
            cursor += dur

        # --- Bass: root on beat 1, fifth on beat 3 ---
        add(buffer, bar_start, bass(NOTE[root], 2.0 * BEAT, gain=0.52))
        add(buffer, bar_start + 2 * BEAT, bass(NOTE[FIFTH_BASS[root]], 2.0 * BEAT, gain=0.46))

        # --- Kithara arpeggio (eighth notes) ---
        pattern = [0, 1, 2, 1, 0, 1, 2, 1]
        for step, tone_index in enumerate(pattern):
            t = bar_start + step * (BEAT / 2.0)
            add(buffer, t, pluck(NOTE[tones[tone_index]], 0.30, gain=0.20))

        # --- Marching drum ---
        for beat in range(4):
            t = bar_start + beat * BEAT
            if beat in (0, 2):
                add(buffer, t, low)
            else:
                add(buffer, t, snares[(bar + beat) % len(snares)])

    return buffer


def fade(buffer, seconds: float = 0.06):
    n = min(len(buffer), int(SR * seconds))
    for i in range(n):
        buffer[i] *= i / n
        buffer[-1 - i] *= i / n
    return buffer


def normalize(buffer, peak: float = 0.72):
    maximum = max(1e-9, max(abs(v) for v in buffer))
    scale = peak / maximum
    return [v * scale for v in buffer]


def write_wav(path: Path, buffer) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    frames = b"".join(
        struct.pack("<h", int(max(-1.0, min(1.0, v)) * 32767)) for v in buffer
    )
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(SR)
        wav.writeframes(frames)


def main() -> None:
    buffer = normalize(render(), 0.72)
    buffer = fade(buffer, 0.06)
    rms = math.sqrt(sum(v * v for v in buffer) / len(buffer))
    write_wav(OUT, buffer)
    print(f"Wrote {OUT} ({len(buffer) / SR:.2f}s, {OUT.stat().st_size // 1024} KB, peak={max(abs(v) for v in buffer):.2f}, rms={rms:.3f})")


if __name__ == "__main__":
    main()
