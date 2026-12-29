#!/usr/bin/env python3
"""Synthesise all sound effects for ToothBrushHero (pure Python, no deps).

Generates small, pleasant, royalty-free WAV files:
  - zone_horn.wav  : short Roman horn call when switching zones (v1.5)
  - triumph.wav    : Roman horn flourish when a session is finished
  - coin.wav       : bright "pling" for the coin reward

Usage:
    python3 scripts/generate_sounds.py
Output:
    ToothBrushHero/Resources/Sounds/*.wav
"""

from __future__ import annotations

import math
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "ToothBrushHero/Resources/Sounds"

SAMPLE_RATE = 44_100


def tone(freq: float, duration: float, decay: float = 6.0, harmonics=None, gain: float = 1.0):
    """Return a list of float samples for one plucked sine tone."""
    harmonics = harmonics or [(1.0, 1.0), (2.0, 0.28), (3.0, 0.1)]
    n = int(SAMPLE_RATE * duration)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        # 4 ms raised-cosine attack to avoid clicks.
        attack = min(1.0, t / 0.004)
        env = attack * math.exp(-decay * t)
        value = 0.0
        for mult, amp in harmonics:
            value += amp * math.sin(2 * math.pi * freq * mult * t)
        out.append(value * env * gain)
    return out


def bell(freq: float, duration: float, decay: float = 5.0, gain: float = 1.0):
    """A slightly bell-like tone with inharmonic partials."""
    return tone(
        freq,
        duration,
        decay=decay,
        harmonics=[(1.0, 1.0), (2.0, 0.35), (2.76, 0.18), (5.4, 0.06)],
        gain=gain,
    )


def mix(tracks, duration: float):
    """Mix (start_seconds, samples) tracks into one buffer of `duration` s."""
    n = int(SAMPLE_RATE * duration)
    buf = [0.0] * n
    for start, samples in tracks:
        offset = int(start * SAMPLE_RATE)
        for i, s in enumerate(samples):
            if offset + i >= n:
                break
            buf[offset + i] += s
    return buf


def normalize(buf, peak: float = 0.78):
    maximum = max(1e-9, max(abs(v) for v in buf))
    scale = peak / maximum
    return [v * scale for v in buf]


def fade_out(buf, seconds: float = 0.03):
    n = min(len(buf), int(SAMPLE_RATE * seconds))
    for i in range(n):
        idx = len(buf) - 1 - i
        buf[idx] *= i / n
    return buf


def write_wav(path: Path, buf) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    frames = b"".join(
        struct.pack("<h", int(max(-1.0, min(1.0, v)) * 32767)) for v in buf
    )
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(SAMPLE_RATE)
        wav.writeframes(frames)


NOTE = {
    "C4": 261.63, "E4": 329.63, "G4": 392.00,
    "C5": 523.25, "D5": 587.33, "E5": 659.25, "G5": 783.99, "A5": 880.00,
    "B5": 987.77, "C6": 1046.50, "D6": 1174.66, "E6": 1318.51, "G6": 1567.98,
    "B6": 1975.53, "C7": 2093.00, "E7": 2637.02,
}


def make_zone_horn():
    # Short Roman horn call in C major: G4 -> C5 with a fifth above (E5).
    buf = mix(
        [
            (0.00, horn(NOTE["G4"], 0.40, gain=0.85, decay=2.6)),
            (0.17, horn(NOTE["C5"], 0.62, gain=0.95, decay=2.0)),
            (0.17, horn(NOTE["E5"], 0.62, gain=0.45, decay=2.0)),
        ],
        1.00,
    )
    return fade_out(normalize(buf, 0.75), seconds=0.05)


def horn(freq: float, duration: float, gain: float = 1.0, decay: float = 2.4):
    """Warm Roman horn tone (tuba/cornu): rich in harmonics, soft attack."""
    harmonics = [(1.0, 1.0), (2.0, 0.55), (3.0, 0.38), (4.0, 0.22), (5.0, 0.12), (6.0, 0.06)]
    n = int(SAMPLE_RATE * duration)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.035)
        release = 1.0
        if t > duration - 0.06:
            release = max(0.0, (duration - t) / 0.06)
        env = attack * release * math.exp(-decay * t)
        value = 0.0
        for mult, amp in harmonics:
            value += amp * math.sin(2 * math.pi * freq * mult * t)
        out.append(value * env * gain)
    return out


def make_triumph():
    # Roman horn flourish: rising call (G4-C5-E5-G5), then a held C major
    # chord with a soft bell shimmer so it still sparkles for the kids.
    buf = mix(
        [
            (0.00, horn(NOTE["G4"], 0.34, gain=0.85, decay=2.6)),
            (0.16, horn(NOTE["C5"], 0.34, gain=0.9, decay=2.6)),
            (0.32, horn(NOTE["E5"], 0.34, gain=0.9, decay=2.6)),
            (0.48, horn(NOTE["G5"], 0.42, gain=0.95, decay=2.3)),
            # Final chord, held with a gentle swell.
            (0.74, horn(NOTE["C4"], 0.80, gain=0.55, decay=1.8)),
            (0.74, horn(NOTE["C5"], 0.80, gain=0.80, decay=1.8)),
            (0.74, horn(NOTE["E5"], 0.80, gain=0.70, decay=1.8)),
            (0.74, horn(NOTE["G5"], 0.80, gain=0.70, decay=1.8)),
            (0.76, bell(NOTE["C6"], 0.70, decay=4.0, gain=0.30)),
            (0.78, bell(NOTE["G6"], 0.62, decay=4.5, gain=0.16)),
        ],
        1.60,
    )
    return fade_out(normalize(buf, 0.80), seconds=0.05)


def make_coin():
    # Bright two-step "pling" for the coin counter.
    buf = mix(
        [
            (0.00, bell(NOTE["B6"], 0.18, decay=12.0, gain=0.85)),
            (0.07, bell(NOTE["E7"], 0.32, decay=11.0, gain=1.0)),
        ],
        0.45,
    )
    return fade_out(normalize(buf, 0.7))


def main() -> None:
    files = {
        "zone_horn.wav": make_zone_horn(),
        "triumph.wav": make_triumph(),
        "coin.wav": make_coin(),
    }
    for name, buf in files.items():
        path = OUT_DIR / name
        write_wav(path, buf)
        print(f"Wrote {path} ({len(buf) / SAMPLE_RATE:.2f}s)")


if __name__ == "__main__":
    main()
