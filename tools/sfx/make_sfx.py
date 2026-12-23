#!/usr/bin/env python3
"""用程式合成佔位音效（不需要任何素材，沒有版權問題）。

    python3 tools/sfx/make_sfx.py            產生 assets/sfx/*.wav

每次產生的檔案完全一樣（亂數種子固定）。之後換正式音效時，直接用同名 .wav 覆蓋即可，
遊戲端 Sfx.play("<名稱>") 不用改。格式：22050 Hz、16-bit、單聲道。
"""
from __future__ import annotations

import math
import random
import struct
import sys
import wave
from pathlib import Path

RATE = 22050
OUT = Path(__file__).resolve().parents[2] / "assets" / "sfx"


def env(t: float, dur: float, attack: float = 0.005, curve: float = 3.0) -> float:
    if t < attack:
        return t / attack
    return max(0.0, 1.0 - (t - attack) / max(1e-6, dur - attack)) ** curve


def tone(freq0: float, freq1: float, dur: float, wave_type: str = "sine", vol: float = 0.6,
         noise: float = 0.0, curve: float = 3.0, seed: int = 1, vibrato: float = 0.0) -> list[float]:
    rng = random.Random(seed)
    n = int(RATE * dur)
    out, phase = [], 0.0
    for i in range(n):
        t = i / RATE
        k = i / max(1, n - 1)
        f = freq0 * (freq1 / freq0) ** k if freq0 > 0 and freq1 > 0 else freq0
        f *= 1.0 + vibrato * math.sin(t * 40.0)
        phase += 2 * math.pi * f / RATE
        if wave_type == "square":
            s = 1.0 if math.sin(phase) >= 0 else -1.0
        elif wave_type == "saw":
            s = 2.0 * ((phase / (2 * math.pi)) % 1.0) - 1.0
        elif wave_type == "tri":
            s = 2.0 * abs(2.0 * ((phase / (2 * math.pi)) % 1.0) - 1.0) - 1.0
        else:
            s = math.sin(phase)
        s = s * (1.0 - noise) + (rng.random() * 2 - 1) * noise
        out.append(s * vol * env(t, dur, curve=curve))
    return out


def mix(*parts: list[float]) -> list[float]:
    n = max(len(p) for p in parts)
    return [sum(p[i] for p in parts if i < len(p)) for i in range(n)]


def seq(*parts: list[float], gap: float = 0.0) -> list[float]:
    out: list[float] = []
    for p in parts:
        out.extend(p)
        out.extend([0.0] * int(gap * RATE))
    return out


def lowpass(x: list[float], a: float) -> list[float]:
    y, prev = [], 0.0
    for s in x:
        prev += a * (s - prev)
        y.append(prev)
    return y


def save(name: str, samples: list[float]) -> None:
    peak = max(1e-6, max(abs(s) for s in samples))
    gain = min(1.0, 0.9 / peak)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s * gain)) * 32767)) for s in samples))


SOUNDS = {
    # 武器開火
    "shot_cannon": lambda: tone(900, 300, 0.07, "square", 0.35, noise=0.3, seed=2),
    "shot_scatter": lambda: lowpass(tone(500, 120, 0.12, "sine", 0.6, noise=0.8, seed=3), 0.35),
    "shot_beam": lambda: tone(1400, 500, 0.12, "saw", 0.3, vibrato=0.02),
    "shot_missile": lambda: lowpass(tone(200, 80, 0.25, "sine", 0.6, noise=0.7, curve=1.5, seed=4), 0.2),
    "shot_arc": lambda: tone(2200, 900, 0.1, "square", 0.25, noise=0.5, seed=5),
    "shot_cryo": lambda: tone(2600, 1800, 0.08, "tri", 0.35, noise=0.15, seed=6),
    "shot_rail": lambda: mix(tone(120, 60, 0.35, "saw", 0.5, curve=2.0), tone(3000, 600, 0.2, "sine", 0.3)),
    "shot_mortar": lambda: lowpass(tone(160, 90, 0.18, "sine", 0.7, noise=0.4, seed=7), 0.25),
    "shot_singularity": lambda: tone(300, 900, 0.3, "sine", 0.5, vibrato=0.1, curve=1.5),
    "shot_orbital": lambda: mix(tone(80, 80, 0.6, "saw", 0.35, curve=1.2), tone(1800, 1200, 0.5, "sine", 0.2, curve=1.2)),
    # 命中與擊破
    # 0.12.4：刀類武器原本設定了 shot_blade 卻沒有這個檔（8 把刀砍下去沒聲音）；聖光法杖補一個光束聲
    "shot_blade": lambda: mix(lowpass(tone(1800, 500, 0.14, "sine", 0.35, noise=0.9, curve=2.2, seed=21), 0.45), tone(2400, 1600, 0.06, "tri", 0.2)),
    "shot_laser": lambda: mix(tone(1600, 1900, 0.22, "sine", 0.3, vibrato=0.03, curve=1.4), tone(800, 950, 0.22, "tri", 0.2, curve=1.4)),
    # 0.12.4：寵物放技能的聲音（依屬性，音量比武器小）
    "pet_fire": lambda: lowpass(tone(500, 180, 0.16, "sine", 0.5, noise=0.6, curve=1.8, seed=22), 0.3),
    "pet_thunder": lambda: tone(2600, 900, 0.12, "square", 0.22, noise=0.5, seed=23),
    "pet_ice": lambda: seq(tone(2800, 2800, 0.04, "tri", 0.3), tone(3500, 3200, 0.08, "tri", 0.25)),
    "pet_earth": lambda: lowpass(tone(220, 120, 0.12, "sine", 0.6, noise=0.5, seed=24), 0.25),
    "pet_wind": lambda: lowpass(tone(900, 1400, 0.16, "sine", 0.2, noise=0.8, curve=1.5, seed=25), 0.5),
    "hit": lambda: lowpass(tone(400, 200, 0.05, "sine", 0.5, noise=0.6, seed=8), 0.5),
    "hit_crit": lambda: mix(tone(1600, 2400, 0.09, "square", 0.3), tone(400, 200, 0.06, "sine", 0.4, noise=0.5, seed=9)),
    "hit_rock": lambda: lowpass(tone(300, 260, 0.06, "sine", 0.4, noise=0.9, seed=10), 0.15),
    "kill": lambda: mix(lowpass(tone(300, 60, 0.22, "sine", 0.7, noise=0.6, curve=2, seed=11), 0.3), tone(700, 1400, 0.08, "tri", 0.25)),
    "kill_chest": lambda: seq(tone(880, 880, 0.07, "tri", 0.4), tone(1175, 1175, 0.07, "tri", 0.4), tone(1568, 1568, 0.16, "tri", 0.45)),
    "boss_kill": lambda: mix(lowpass(tone(150, 30, 0.9, "sine", 0.9, noise=0.6, curve=1.4, seed=12), 0.15), tone(400, 1600, 0.5, "saw", 0.15, curve=1.5)),
    "explode": lambda: lowpass(tone(180, 40, 0.35, "sine", 0.8, noise=0.85, curve=1.8, seed=13), 0.18),
    "zap": lambda: tone(3000, 1200, 0.12, "square", 0.22, noise=0.6, seed=14),
    "gravity": lambda: tone(90, 45, 0.6, "sine", 0.6, vibrato=0.15, curve=1.2),
    # 卡牌、關卡機制、結算
    "card_open": lambda: seq(tone(660, 660, 0.06, "sine", 0.4), tone(990, 990, 0.06, "sine", 0.4), tone(1320, 1320, 0.12, "sine", 0.4)),
    "card_pick": lambda: mix(tone(1047, 1047, 0.18, "tri", 0.4, curve=2), tone(1568, 1568, 0.18, "sine", 0.25, curve=2)),
    "enrage": lambda: mix(tone(110, 220, 0.6, "saw", 0.4, curve=1.2), tone(116, 232, 0.6, "saw", 0.3, curve=1.2)),
    "surge": lambda: tone(200, 600, 0.35, "square", 0.25, curve=1.5),
    "evolve": lambda: tone(300, 150, 0.4, "sine", 0.5, vibrato=0.2, curve=1.5),
    "clear": lambda: seq(*[tone(f, f, 0.12, "tri", 0.4) for f in (523, 659, 784)], tone(1047, 1047, 0.35, "tri", 0.45)),
    "defeat": lambda: seq(*[tone(f, f * 0.98, 0.18, "saw", 0.3) for f in (392, 330, 262)], tone(196, 180, 0.5, "saw", 0.3)),
    "weapon_get": lambda: seq(*[tone(f, f, 0.08, "square", 0.25) for f in (784, 988, 1175, 1568)], tone(2093, 2093, 0.3, "tri", 0.35)),
    "coin": lambda: seq(tone(1568, 1568, 0.05, "square", 0.25), tone(2093, 2093, 0.12, "square", 0.25)),
    "ui_click": lambda: tone(1200, 900, 0.04, "tri", 0.3),
    # 0.12.6 獲得演出、開寶箱、孵蛋、討伐巨獸
    "chest_shake": lambda: lowpass(tone(260, 200, 0.09, "sine", 0.5, noise=0.7, seed=31), 0.3),
    "chest_open": lambda: mix(lowpass(tone(180, 90, 0.25, "sine", 0.6, noise=0.5, curve=2, seed=32), 0.25), seq(tone(1047, 1047, 0.06, "tri", 0.3), tone(1568, 1568, 0.08, "tri", 0.3), tone(2093, 2093, 0.25, "sine", 0.3, curve=1.6))),
    "egg_crack": lambda: lowpass(tone(1800, 900, 0.05, "square", 0.25, noise=0.9, seed=33), 0.55),
    "reward_pop": lambda: tone(1320, 1760, 0.08, "tri", 0.3, curve=2.2),
    "raid_skill": lambda: mix(lowpass(tone(140, 50, 0.6, "sine", 0.8, noise=0.6, curve=1.5, seed=34), 0.2), tone(300, 900, 0.4, "saw", 0.12, curve=1.6)),
}


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    # 可以只產生指定的音效：python3 tools/sfx/make_sfx.py shot_blade pet_fire
    only = set(sys.argv[1:])
    for name, make in SOUNDS.items():
        if only and name not in only:
            continue
        save(name, make())
    print(f"wrote {len(SOUNDS)} sounds to {OUT}")


if __name__ == "__main__":
    main()
