#!/usr/bin/env python3
"""在本機開網頁版：python3 serve.py [資料夾]，再用瀏覽器開 http://localhost:8060 。

只用 Python 內建模組。直接雙擊 index.html 不行（瀏覽器不讓本機檔案載入遊戲資料），要經過這個小伺服器。
只聽本機（127.0.0.1），區網其他裝置連不到；要用手機試玩請放到網站主機。
"""
import functools
import http.server
import os
import sys
import webbrowser

PORT = int(os.environ.get("PORT", "8060"))
folder = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map,
                      ".wasm": "application/wasm", ".pck": "application/octet-stream", ".js": "text/javascript"}

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()


handler = functools.partial(Handler, directory=folder)
with http.server.ThreadingHTTPServer(("127.0.0.1", PORT), handler) as httpd:
    url = f"http://localhost:{PORT}/"
    print(f"地球保衛戰網頁版：{url}（按 Ctrl+C 結束）")
    if "--no-browser" not in sys.argv:
        try:
            webbrowser.open(url)
        except Exception:
            pass
    httpd.serve_forever()
