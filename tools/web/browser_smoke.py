#!/usr/bin/env python3
"""網頁版冒煙測試：用無頭 Chromium 開 build/web，點登入 → 大廳 → 出擊 → 戰鬥中拖曳，各截一張圖。

需要 Playwright（pip install playwright && python3 -m playwright install chromium）。
注意：0.6.1 製作時雲端環境不能下載瀏覽器，這支程式還沒有實際跑過，第一次用時可能要修。
用法：python3 tools/web/browser_smoke.py build/web 輸出資料夾
桌機（1280×800 視窗，滑鼠）和手機（390×844，觸控）各跑一次。
"""
import http.server
import functools
import json
import sys
import threading
import time
from pathlib import Path

from playwright.sync_api import sync_playwright

web = Path(sys.argv[1]).resolve()
out = Path(sys.argv[2]).resolve()
out.mkdir(parents=True, exist_ok=True)


class Quiet(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map, ".wasm": "application/wasm"}

    def log_message(self, *a):
        pass


httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=str(web)))
threading.Thread(target=httpd.serve_forever, daemon=True).start()
URL = f"http://127.0.0.1:{httpd.server_address[1]}/index.html"
results = []


def game_point(page, x, y):
    """遊戲座標（1080×1920）→ 視窗座標（直式畫面置中、等比例縮放）。"""
    vw, vh = page.viewport_size["width"], page.viewport_size["height"]
    s = min(vw / 1080, vh / 1920)
    return (vw - 1080 * s) / 2 + x * s, (vh - 1920 * s) / 2 + y * s


def run(p, name, viewport, mobile):
    browser = p.chromium.launch(args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--autoplay-policy=user-gesture-required"])
    ctx = browser.new_context(viewport=viewport, is_mobile=mobile, has_touch=mobile, device_scale_factor=2 if mobile else 1, locale="en-US")
    page = ctx.new_page()
    logs = []
    page.on("console", lambda m: logs.append(f"{m.type}: {m.text}"))
    page.on("pageerror", lambda e: logs.append(f"pageerror: {e}"))
    t0 = time.time()
    page.goto(URL)
    # 等引擎載入、登入畫面出現（Godot 印出 "Godot Engine" 後還要幾秒）
    page.wait_for_function("() => document.querySelector('#status') === null || getComputedStyle(document.querySelector('#status')).display === 'none' || document.querySelector('#status').style.visibility === 'hidden'", timeout=120000)
    time.sleep(4)
    load_s = time.time() - t0
    shots = {}

    def shot(tag):
        f = out / f"web_{name}_{tag}.png"
        page.screenshot(path=str(f))
        shots[tag] = f.name

    def tap(x, y):
        gx, gy = game_point(page, x, y)
        if mobile:
            page.touchscreen.tap(gx, gy)
        else:
            page.mouse.click(gx, gy)

    shot("1_login")
    tap(540, 1160)  # 開始遊戲
    time.sleep(3)
    shot("2_lobby")
    tap(540, 1725)  # 出擊
    time.sleep(6)
    shot("3_battle")
    # 戰鬥中左右拖曳（桌機用滑鼠拖、手機用觸控）
    sx, sy = game_point(page, 540, 1500)
    ex, _ = game_point(page, 240, 1500)
    if mobile:
        cdp = ctx.new_cdp_session(page)
        cdp.send("Input.dispatchTouchEvent", {"type": "touchStart", "touchPoints": [{"x": sx, "y": sy}]})
        for k in range(1, 11):
            cdp.send("Input.dispatchTouchEvent", {"type": "touchMove", "touchPoints": [{"x": sx + (ex - sx) * k / 10, "y": sy}]})
            time.sleep(0.03)
        cdp.send("Input.dispatchTouchEvent", {"type": "touchEnd", "touchPoints": []})
    else:
        page.mouse.move(sx, sy)
        page.mouse.down()
        page.mouse.move(ex, sy, steps=10)
        page.mouse.up()
    time.sleep(8)
    shot("4_battle_later")
    tap(982, 78)  # 暫停
    time.sleep(1.5)
    shot("5_pause")
    errors = [l for l in logs if l.startswith("pageerror") or "SCRIPT ERROR" in l or l.startswith("error")]
    results.append({"name": name, "viewport": viewport, "mobile": mobile, "load_seconds": round(load_s, 1),
                     "shots": shots, "errors": errors, "log_tail": logs[-15:]})
    browser.close()


with sync_playwright() as p:
    run(p, "desktop", {"width": 1280, "height": 800}, False)
    run(p, "phone", {"width": 390, "height": 844}, True)
(out / "web_smoke.json").write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")
print(json.dumps(results, ensure_ascii=False, indent=2))
httpd.shutdown()
