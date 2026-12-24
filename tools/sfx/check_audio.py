#!/usr/bin/env python3
"""聲音交件的驗收（Muse 交件前、我們收到後各跑一次）。

    python3 tools/sfx/check_audio.py 資料夾 --batch 1        資料夾裡是解碼後的 sfx/、music/、manifest.json、SOURCES.csv
    python3 tools/sfx/check_audio.py 資料夾 --only ui_tap    只看檔名開頭是 ui_tap 的

需要 numpy、scipy、soundfile 和 ffmpeg。只能量數字，聽不出好不好聽。規格：docs/AUDIO_SPEC_MUSE.md。
結束碼：0 = 沒有錯誤（可以有提醒），1 = 有錯誤。
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy import signal

LIST = Path(__file__).resolve().parents[2] / "docs" / "audio_files.json"
LIMIT_KB = {"sfx": 250, "music": 1000, "ambience": 500, "jingle": 220}
LUFS = {"music": (-16, 1.0), "ambience": (-26, 2.0), "jingle": (-14, 1.0)}


def dbfs(x: float) -> float:
    return 20 * np.log10(max(float(x), 1e-9))


def ebur(path: Path) -> tuple[float, float]:
    t = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(path), "-af", "ebur128=peak=true", "-f", "null", "-"],
                       capture_output=True, text=True).stderr
    s = t[t.rfind("Summary:"):]
    v = lambda k: float(re.search(k + r":\s+(-?[\d.]+|-inf)", s)[1])
    return v("I"), v("Peak")


def synthetic_reason(m: np.ndarray, sr: int) -> str:
    """只抓最明顯的方波：每一小段的取樣都停在正負兩個平台上（峰度接近 1；真實錄音最低約 1.4）。
    混過、濾過的電子音量不出來，還是要用耳朵聽。"""
    n = int(0.012 * sr)
    m = np.pad(m, (0, max(0, 2 * n - len(m))))
    fr = m[:len(m) // n * n].reshape(-1, n)
    r = np.sqrt((fr ** 2).mean(axis=1))
    fr = fr[r > r.max() * 0.2]
    fr = fr - fr.mean(axis=1, keepdims=True)
    k = (fr ** 4).mean(axis=1) / ((fr ** 2).mean(axis=1) ** 2 + 1e-15)
    return "是方波（電子合成），請換成真實聲源" if np.median(k) < 1.25 else ""


def check(path: Path, spec: dict) -> tuple[list[str], list[str]]:
    err, warn = [], []
    kind = spec["kind"]
    x, sr = sf.read(path, always_2d=True)
    info = sf.info(path)
    sec, ch = len(x) / sr, x.shape[1]
    kb = path.stat().st_size / 1024
    if sr != 44100:
        err.append(f"取樣率 {sr}，要 44100")
    if kb > LIMIT_KB[kind]:
        err.append(f"{kb:.0f} KB，上限 {LIMIT_KB[kind]} KB")
    pk = np.abs(x).max()
    if pk < 1e-4:
        return ["整個檔案沒有聲音"], warn
    env = np.abs(x).max(axis=1)
    if kind == "sfx":
        if info.subtype != "PCM_16" or info.format != "WAV":
            err.append(f"格式 {info.format} {info.subtype}，要 WAV PCM_16")
        if ch != 1:
            err.append(f"{ch} 聲道，要單聲道")
        if sec * 1000 > spec["max_ms"] + 5:
            err.append(f"{sec * 1000:.0f} 毫秒，最長 {spec['max_ms']} 毫秒")
        if not -4.05 <= dbfs(pk) <= -1.95:
            err.append(f"峰值 {dbfs(pk):.1f} dBFS，要 −3（±1）")
        first = np.argmax(env > pk * 0.05) / sr * 1000
        if first > 10:
            err.append(f"開頭空白 {first:.0f} 毫秒，要 10 毫秒以內")
        tail = np.abs(x[-max(1, int(0.005 * sr)):]).max()
        if dbfs(tail / pk) > -37:
            err.append(f"結尾沒有收乾淨（最後 5 毫秒 {dbfs(tail / pk):.0f} dB）")
        # 手機喇叭聽不聽得到：150 Hz 以上要有足夠的能量
        m = x.mean(axis=1)
        hi = signal.sosfilt(signal.butter(4, 180, "hp", fs=sr, output="sos"), m)
        lost = 10 * np.log10((hi ** 2).sum() / ((m ** 2).sum() + 1e-12) + 1e-9)
        if lost < -9:
            warn.append(f"大部分是低音，手機喇叭會很小聲（{lost:.0f} dB）")
    else:
        if info.format != "OGG" or info.subtype != "VORBIS":
            err.append(f"格式 {info.format} {info.subtype}，要 OGG VORBIS")
        if ch != 2:
            err.append(f"{ch} 聲道，要立體聲")
        if not spec["min_s"] - 0.05 <= sec <= spec["max_s"] + 0.05:
            err.append(f"{sec:.1f} 秒，要 {spec['min_s']:g}–{spec['max_s']:g} 秒")
        lufs, tp = ebur(path)
        want, tol = LUFS[kind]
        if abs(lufs - want) > tol + 0.05:
            err.append(f"響度 {lufs:.1f} LUFS，要 {want}（±{tol:g}）")
        if tp > -0.95:
            err.append(f"真實峰值 {tp:.1f} dBTP，不能超過 −1")
        if kind in ("music", "ambience"):
            n = int(0.05 * sr)
            a, b = np.sqrt((x[-n:] ** 2).mean()), np.sqrt((x[:n] ** 2).mean())
            whole = np.sqrt((x ** 2).mean())
            if a < whole * 0.03:
                err.append("結尾是空白或淡出，循環會斷掉")
            jump = np.abs(x[0] - x[-1]).max()
            near = np.abs(np.diff(np.vstack([x[-2000:], x[:2000]]), axis=0))
            usual = np.percentile(np.delete(near, 1999, axis=0), 99.9)
            if jump > max(usual * 2.5, 0.02):
                err.append(f"循環接縫有跳動（{jump:.3f}），會聽到「喀」")
            if b > 0 and abs(dbfs(a / b)) > 14:
                warn.append(f"接縫前後音量差 {abs(dbfs(a / b)):.0f} dB，請用耳朵確認")
    why = synthetic_reason(x.mean(axis=1), sr)
    if why:
        err.append(why)
    return err, warn


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("folder", type=Path)
    ap.add_argument("--batch", type=int, default=0)
    ap.add_argument("--only", default="")
    a = ap.parse_args()
    want = [f for f in json.loads(LIST.read_text("utf-8")) if (not a.batch or f["batch"] == a.batch) and Path(f["path"]).name.startswith(a.only)]
    bad = 0
    say = lambda mark, name, text: print(f"{mark}  {name}：{text}")
    man = {}
    mf = a.folder / "manifest.json"
    if mf.exists():
        d = json.loads(mf.read_text("utf-8"))
        man = {f["path"]: f for f in (d["files"] if isinstance(d, dict) else d)}
    else:
        say("錯誤", "manifest.json", "沒有這個檔")
        bad += 1
    src = defaultdict(list)
    sp = a.folder / "SOURCES.csv"
    if sp.exists():
        with sp.open(encoding="utf-8-sig", newline="") as fh:
            for r in csv.DictReader(fh):
                src[(r.get("file") or "").strip()].append(r)
    else:
        say("錯誤", "SOURCES.csv", "沒有這個檔")
        bad += 1
    hashes = defaultdict(list)
    for spec in want:
        p = a.folder / spec["path"]
        if not p.exists():
            say("錯誤", spec["path"], "缺檔")
            bad += 1
            continue
        raw = p.read_bytes()
        h = hashlib.sha256(raw).hexdigest()
        hashes[h].append(spec["path"])
        try:
            err, warn = check(p, spec)
        except Exception as e:  # 壞檔也要列出來，不要讓整支程式停掉
            err, warn = [f"打不開：{e}"], []
        if man and man.get(spec["path"], {}).get("sha256") != h:
            err.append("manifest.json 沒有這個檔，或 sha256 不一樣")
        if sp.exists():
            rows = src.get(spec["path"], [])
            if not rows:
                err.append("SOURCES.csv 沒有寫來源")
            for r in rows:
                if (r.get("license") or "").strip() not in ("CC0", "public-domain", "own"):
                    err.append(f"授權「{r.get('license')}」不接受")
                if not (r.get("source_url") or "").strip() or not (r.get("author") or "").strip():
                    err.append("來源或作者空白")
        bad += len(err)
        for e in err:
            say("錯誤", spec["path"], e)
        for w in warn:
            say("提醒", spec["path"], w)
    for h, ps in hashes.items():
        if len(ps) > 1:
            say("錯誤", "、".join(ps), "是同一個檔案，變化版要真的不同")
            bad += 1
    print(f"檢查 {len(want)} 個檔，{bad} 個錯誤")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
