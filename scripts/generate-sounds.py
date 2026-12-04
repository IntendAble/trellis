#!/usr/bin/env python3
"""Generates Trellis's reminder sounds (Chime, Pluck, Bell) into Trellis/Resources/Sounds.

The sounds are synthesized here (MIT, part of this repository); they are not copies of macOS sounds.
Run from the repository root: python3 -I scripts/generate-sounds.py
"""
import math
import random
import struct
import sys
import wave
from pathlib import Path

RATE = 44_100
OUT = Path(sys.argv[1] if len(sys.argv) > 1 else "Trellis/Resources/Sounds")


def write(name, samples):
    peak = max(abs(s) for s in samples) or 1.0
    scale = 0.7 * 32767 / peak
    frames = b"".join(struct.pack("<h", int(s * scale)) for s in samples)
    with wave.open(str(OUT / name), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(frames)


def envelope(i, attack, decay):
    t = i / RATE
    rise = min(1.0, t / attack)
    return rise * math.exp(-t / decay)


def chime():
    # Two soft notes, a fifth apart (E6 then B6).
    n = int(RATE * 0.9)
    out = [0.0] * n
    for start, freq in ((0.0, 1318.5), (0.12, 1975.5)):
        offset = int(start * RATE)
        for i in range(n - offset):
            e = envelope(i, 0.005, 0.22)
            out[offset + i] += e * (math.sin(2 * math.pi * freq * i / RATE) + 0.25 * math.sin(4 * math.pi * freq * i / RATE))
    return out


def pluck():
    # Karplus-Strong string at A4.
    random.seed(7)
    period = int(RATE / 440)
    buf = [random.uniform(-1, 1) for _ in range(period)]
    out = []
    for i in range(int(RATE * 0.6)):
        value = buf[i % period]
        buf[i % period] = 0.996 * 0.5 * (value + buf[(i + 1) % period])
        out.append(value)
    return out


def bell():
    # Inharmonic partials of a small bell around C6.
    base = 1046.5
    partials = ((1.0, 1.0, 0.9), (2.76, 0.5, 0.5), (5.40, 0.25, 0.3), (8.93, 0.12, 0.2))
    n = int(RATE * 1.0)
    return [
        sum(amp * envelope(i, 0.002, decay) * math.sin(2 * math.pi * base * ratio * i / RATE) for ratio, amp, decay in partials)
        for i in range(n)
    ]


OUT.mkdir(parents=True, exist_ok=True)
write("Chime.wav", chime())
write("Pluck.wav", pluck())
write("Bell.wav", bell())
