#!/usr/bin/env python3
"""Create the original, dependency-free audio resources used by PistolDuel."""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path


SAMPLE_RATE = 24_000
OUTPUT = Path(__file__).resolve().parents[1] / "Resources" / "Audio"
random.seed(7319)


def normalize(samples: list[float], peak: float = 0.88) -> list[float]:
    maximum = max((abs(sample) for sample in samples), default=1.0)
    scale = peak / maximum if maximum > 0 else 1.0
    return [max(-0.98, min(0.98, sample * scale)) for sample in samples]


def write_mono(name: str, samples: list[float]) -> None:
    OUTPUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUTPUT / name), "wb") as audio:
        audio.setnchannels(1)
        audio.setsampwidth(2)
        audio.setframerate(SAMPLE_RATE)
        audio.writeframes(b"".join(struct.pack("<h", int(sample * 32767)) for sample in normalize(samples)))


def write_stereo(name: str, left: list[float], right: list[float]) -> None:
    OUTPUT.mkdir(parents=True, exist_ok=True)
    left = normalize(left, peak=0.58)
    right = normalize(right, peak=0.58)
    with wave.open(str(OUTPUT / name), "wb") as audio:
        audio.setnchannels(2)
        audio.setsampwidth(2)
        audio.setframerate(SAMPLE_RATE)
        audio.writeframes(b"".join(
            struct.pack("<hh", int(l * 32767), int(r * 32767))
            for l, r in zip(left, right)
        ))


def make_shot() -> None:
    duration = 0.20
    previous_noise = 0.0
    samples = []
    for index in range(int(SAMPLE_RATE * duration)):
        time = index / SAMPLE_RATE
        noise = random.uniform(-1.0, 1.0)
        crack = (noise - previous_noise * 0.78) * math.exp(-time / 0.018)
        previous_noise = noise
        thump = math.sin(2 * math.pi * (92 - 45 * time) * time) * math.exp(-time / 0.075)
        mechanism = math.sin(2 * math.pi * 920 * time) * math.exp(-time / 0.009)
        samples.append(0.70 * crack + 0.42 * thump + 0.08 * mechanism)
    write_mono("PistolShot.wav", samples)


def make_ricochet() -> None:
    duration = 0.40
    previous_noise = 0.0
    samples = []
    for index in range(int(SAMPLE_RATE * duration)):
        time = index / SAMPLE_RATE
        noise = random.uniform(-1.0, 1.0)
        transient = (noise - previous_noise * 0.72) * math.exp(-time / 0.012)
        previous_noise = noise
        frequency = 1680 - 760 * time / duration
        ring = math.sin(2 * math.pi * frequency * time) * math.exp(-time / 0.17)
        overtone = math.sin(2 * math.pi * frequency * 2.16 * time) * math.exp(-time / 0.11)
        samples.append(0.28 * transient + 0.70 * ring + 0.20 * overtone)
    write_mono("WallRicochet.wav", samples)


def make_clank() -> None:
    duration = 0.24
    previous_noise = 0.0
    samples = []
    for index in range(int(SAMPLE_RATE * duration)):
        time = index / SAMPLE_RATE
        noise = random.uniform(-1.0, 1.0)
        transient = (noise - previous_noise * 0.68) * math.exp(-time / 0.010)
        previous_noise = noise
        body = (
            0.60 * math.sin(2 * math.pi * 245 * time) * math.exp(-time / 0.075)
            + 0.36 * math.sin(2 * math.pi * 570 * time) * math.exp(-time / 0.095)
            + 0.18 * math.sin(2 * math.pi * 1030 * time) * math.exp(-time / 0.055)
        )
        samples.append(0.30 * transient + body)
    write_mono("PistolClank.wav", samples)


def make_theme() -> None:
    duration = 12.0
    frame_count = int(SAMPLE_RATE * duration)
    left = [0.0] * frame_count
    right = [0.0] * frame_count
    phrase = (293.66, 440.00, 349.23, 440.00, 523.25, 440.00, 349.23, 329.63)
    bass = (73.42, 110.00, 87.31, 110.00, 65.41, 98.00, 87.31, 110.00)

    for index in range(frame_count):
        time = index / SAMPLE_RATE
        phrase_time = time % 4.0
        beat = int(phrase_time / 0.5)
        note_time = phrase_time % 0.5
        note_frequency = phrase[beat]
        bass_frequency = bass[beat]

        attack = min(1.0, note_time / 0.035)
        note_envelope = attack * math.exp(-note_time / 0.39)
        note_phase = 2 * math.pi * note_frequency * note_time
        melody = (math.sin(note_phase) + 0.22 * math.sin(note_phase * 2)) * note_envelope * 0.22

        bass_time = phrase_time % 1.0
        bass_attack = min(1.0, bass_time / 0.025)
        bass_envelope = bass_attack * math.exp(-bass_time / 0.72)
        bass_phase = 2 * math.pi * bass_frequency * bass_time
        low = (math.sin(bass_phase) + 0.16 * math.sin(bass_phase * 2)) * bass_envelope * 0.24

        pulse_phase = time % 1.0
        tick = 0.0
        if pulse_phase < 0.025:
            tick = math.sin(2 * math.pi * 2200 * pulse_phase) * (1 - pulse_phase / 0.025) * 0.025

        seam = min(1.0, (duration - time) / 0.045)
        left[index] = (melody * 0.91 + low + tick) * seam
        right[index] = (melody * 0.86 + low + tick * 0.72) * seam

    write_stereo("DuelTheme.wav", left, right)


if __name__ == "__main__":
    make_shot()
    make_ricochet()
    make_clank()
    make_theme()
    print(f"Generated original audio files in {OUTPUT}")
