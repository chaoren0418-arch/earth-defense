#!/usr/bin/env python3
"""用程式合成佔位背景音樂（不需要任何素材，沒有版權問題）。

    python3 tools/music/make_music.py         產生 assets/music/{lobby,battle,boss}.ogg

每首都是可以無縫循環的一段（整數小節，結尾的殘響接回開頭）。之後換正式音樂時，
直接用同名 .ogg 覆蓋即可，遊戲端 Music.play("<名稱>") 不用改。
需要 numpy 和 ffmpeg（含 libvorbis）。每次產生的檔案內容一樣（亂數種子固定）。
"""
from __future__ import annotations

import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np

RATE = 32000
OUT = Path(__file__).resolve().parents[2] / "assets" / "music"
NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
NOTE = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}


def freq(name: str) -> float:
    """'A4' → 440 Hz。"""
    pitch, octave = name[:-1], int(name[-1])
    return 440.0 * 2 ** ((NOTE[pitch] + 12 * (octave - 4) - 9) / 12)


class Track:
    def __init__(self, bpm: float, bars: int, beats_per_bar: int = 4):
        self.beat = 60.0 / bpm
        self.length = int(round(bars * beats_per_bar * self.beat * RATE))
        # 多留兩秒放殘響，最後折回開頭，循環時不會有斷點
        self.buf = np.zeros(self.length + 2 * RATE)

    def add(self, start_beats: float, wave_: np.ndarray, gain: float) -> None:
        i = int(round(start_beats * self.beat * RATE))
        n = min(len(wave_), len(self.buf) - i)
        if n > 0:
            self.buf[i:i + n] += wave_[:n] * gain

    def render(self) -> np.ndarray:
        out = self.buf[:self.length].copy()
        tail = self.buf[self.length:]
        out[:len(tail)] += tail[:self.length]
        return out


def env(n: int, attack: float, release: float, sustain: float = 1.0) -> np.ndarray:
    t = np.arange(n) / RATE
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    dur = n / RATE
    r = np.clip((dur - t) / max(release, 1e-4), 0, 1)
    return a * r * sustain


def osc(f: float, dur: float, kind: str = "sine", detune: float = 0.0) -> np.ndarray:
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    ph = 2 * np.pi * f * t
    if kind == "sine":
        w = np.sin(ph)
    elif kind == "tri":
        w = 2 / np.pi * np.arcsin(np.sin(ph))
    elif kind == "saw":
        w = 2 * ((f * t) % 1.0) - 1
        if detune:
            w = 0.5 * w + 0.5 * (2 * ((f * (1 + detune) * t) % 1.0) - 1)
    elif kind == "square":
        w = np.sign(np.sin(ph)) * 0.7
    else:
        raise ValueError(kind)
    return w


def lowpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    a = np.exp(-2 * np.pi * cutoff / RATE)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def pad(chord: list[str], dur: float) -> np.ndarray:
    w = sum(osc(freq(n), dur, "saw", 0.004) for n in chord) / len(chord)
    return lowpass(w, 900) * env(len(w), 0.4, 0.8)


def pluck(note: str, dur: float, kind: str = "tri") -> np.ndarray:
    w = osc(freq(note), dur, kind)
    t = np.arange(len(w)) / RATE
    return w * np.exp(-t * 7) * env(len(w), 0.004, 0.05)


def bass(note: str, dur: float) -> np.ndarray:
    w = osc(freq(note), dur, "saw")
    w = lowpass(w, 420)
    t = np.arange(len(w)) / RATE
    return w * (0.6 + 0.4 * np.exp(-t * 6)) * env(len(w), 0.005, 0.04)


def kick(dur: float = 0.35) -> np.ndarray:
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    f = 45 + 110 * np.exp(-t * 30)
    ph = 2 * np.pi * np.cumsum(f) / RATE
    return np.sin(ph) * np.exp(-t * 9)


def noise_hit(rng: np.random.Generator, dur: float, decay: float, cutoff: float) -> np.ndarray:
    n = int(dur * RATE)
    w = rng.uniform(-1, 1, n)
    hp = w - lowpass(w, cutoff)
    t = np.arange(n) / RATE
    return hp * np.exp(-t * decay)


def snare(rng: np.random.Generator) -> np.ndarray:
    n = noise_hit(rng, 0.25, 18, 1200)
    t = np.arange(len(n)) / RATE
    return n * 0.8 + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 25) * 0.5


def write_ogg(name: str, x: np.ndarray) -> None:
    peak = np.max(np.abs(x)) or 1.0
    x = np.tanh(x / peak * 1.3) * 0.85  # 軟限幅，聲音比較飽滿
    pcm = (x * 32767).astype("<i2")
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        wav = Path(tmp) / (name + ".wav")
        with wave.open(str(wav), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(pcm.tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav), "-c:a", "libvorbis", "-q:a", "3",
                        "-map_metadata", "-1", "-fflags", "+bitexact", str(OUT / (name + ".ogg"))], check=True)
    print(name, f"{len(x) / RATE:.1f}s", (OUT / (name + ".ogg")).stat().st_size, "bytes")


def lobby() -> np.ndarray:
    """大廳：慢、安靜，和弦鋪底加琶音。Am - F - C - G，16 小節。"""
    tr = Track(bpm=84, bars=16)
    chords = [["A3", "C4", "E4"], ["F3", "A3", "C4"], ["C3", "E3", "G3", "C4"], ["G3", "B3", "D4"]]
    arps = [["A4", "C5", "E5", "A5"], ["F4", "A4", "C5", "F5"], ["C5", "E5", "G5", "C6"], ["G4", "B4", "D5", "G5"]]
    roots = ["A2", "F2", "C3", "G2"]
    for bar in range(16):
        k = bar % 4
        tr.add(bar * 4, pad(chords[k], 4 * tr.beat + 0.6), 0.35)
        tr.add(bar * 4, bass(roots[k], 2 * tr.beat), 0.25)
        tr.add(bar * 4 + 2, bass(roots[k], 2 * tr.beat), 0.18)
        pattern = [0, 1, 2, 3, 2, 1, 2, 3] if bar % 8 < 4 else [0, 2, 1, 3, 0, 3, 2, 1]
        if bar >= 4:
            for i, idx in enumerate(pattern):
                tr.add(bar * 4 + i * 0.5, pluck(arps[k][idx], 0.6), 0.16)
    return tr.render()


def battle(rng: np.random.Generator) -> np.ndarray:
    """戰鬥：128 BPM，八分音符貝斯、鼓、主旋律。Am - F - G - Em。"""
    tr = Track(bpm=128, bars=16)
    roots = ["A2", "F2", "G2", "E2"]
    chords = [["A3", "C4", "E4"], ["F3", "A3", "C4"], ["G3", "B3", "D4"], ["E3", "G3", "B3"]]
    melody = [
        ["E5", None, "A5", None, "G5", "E5", "D5", None], ["C5", None, "F5", None, "E5", "C5", "A4", None],
        ["B4", None, "D5", None, "G5", None, "F#5", "G5"], ["E5", None, None, None, "B4", None, "E5", None],
    ]
    for bar in range(16):
        k = bar % 4
        b = bar * 4
        for i in range(8):
            octave_up = roots[k][:-1] + str(int(roots[k][-1]) + 1)
            tr.add(b + i * 0.5, bass(roots[k] if i % 2 == 0 else octave_up, 0.5 * tr.beat), 0.32)
        tr.add(b, pad(chords[k], 4 * tr.beat), 0.16)
        for beat in range(4):
            tr.add(b + beat, kick(), 0.55)
            if beat % 2 == 1:
                tr.add(b + beat, snare(rng), 0.32)
            for half in (0.0, 0.5):
                tr.add(b + beat + half, noise_hit(rng, 0.05, 60, 6000), 0.10)
        if bar >= 8:
            for i, n in enumerate(melody[k]):
                if n:
                    tr.add(b + i * 0.5, pluck(n, 0.45, "square"), 0.12)
    return tr.render()


def boss(rng: np.random.Generator) -> np.ndarray:
    """關主：140 BPM，低沉、半音下行。Dm - Bb - A - Dm（和聲小調）。"""
    tr = Track(bpm=140, bars=16)
    roots = ["D2", "A#1", "A1", "D2"]
    chords = [["D3", "F3", "A3"], ["A#2", "D3", "F3"], ["A2", "C#3", "E3"], ["D3", "F3", "A3"]]
    riff = ["D5", "D5", "C#5", "D5", "F5", "E5", "D5", "C#5"]
    for bar in range(16):
        k = bar % 4
        b = bar * 4
        for i in range(16):
            tr.add(b + i * 0.25, bass(roots[k], 0.25 * tr.beat), 0.30 if i % 4 == 0 else 0.2)
        tr.add(b, pad(chords[k], 4 * tr.beat), 0.2)
        for beat in range(4):
            tr.add(b + beat, kick(), 0.6)
            tr.add(b + beat + 0.75, kick(0.2), 0.3)
            if beat % 2 == 1:
                tr.add(b + beat, snare(rng), 0.38)
        if bar % 2 == 1:
            shift = 0 if k < 2 else -1
            for i, n in enumerate(riff):
                pitch, octave = n[:-1], int(n[-1])
                idx = (NOTE[pitch] + shift) % 12
                name = NAMES[idx]
                tr.add(b + i * 0.5, pluck(name + str(octave), 0.4, "saw"), 0.10)
    return tr.render()


def main() -> None:
    rng = np.random.default_rng(7)
    write_ogg("lobby", lobby())
    write_ogg("battle", battle(rng))
    write_ogg("boss", boss(rng))


if __name__ == "__main__":
    main()
