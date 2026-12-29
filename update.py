#!/usr/bin/env python3
"""Refresh the video list in index.html from the SLC Aviation YouTube feed.
Run:  python3 update.py   then upload index.html to GitHub again.
Preview with working videos:  python3 update.py --preview  (opens http://localhost:8000)"""
import json, re, sys, urllib.request, urllib.error, pathlib

FEED = "https://www.youtube.com/feeds/videos.xml?channel_id=UCi31lugk49JtoRa8_a2IVrA"
HERE = pathlib.Path(__file__).parent
page = HERE / "index.html"

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k): return None
opener = urllib.request.build_opener(NoRedirect)

def is_short(vid):
    """youtube.com/shorts/ID answers 200 for a Short and redirects for a normal video."""
    try:
        req = urllib.request.Request(f"https://www.youtube.com/shorts/{vid}", method="HEAD",
                                     headers={"User-Agent": "Mozilla/5.0"})
        return opener.open(req, timeout=15).status == 200
    except urllib.error.HTTPError:
        return False
    except Exception:
        return True

import time
for attempt in range(5):
    try:
        req = urllib.request.Request(FEED, headers={"User-Agent": "Mozilla/5.0"})
        xml = urllib.request.urlopen(req, timeout=20).read().decode("utf-8")
        break
    except urllib.error.HTTPError as err:
        if attempt == 4: sys.exit(f"YouTube feed failed ({err.code}). Try again in a minute.")
        time.sleep(3)
vids = []
for e in re.findall(r"<entry>(.*?)</entry>", xml, re.S):
    vid = re.search(r"<yt:videoId>(.*?)</yt:videoId>", e).group(1)
    title = re.search(r"<title>(.*?)</title>", e).group(1)
    title = (title.replace("&amp;", "&").replace("&quot;", '"').replace("&#39;", "'")
                  .replace("&lt;", "<").replace("&gt;", ">").replace("￼", ""))
    title = re.sub(r"\s*@\S+", "", title).strip()          # drop @mentions
    pub = re.search(r"<published>(.*?)</published>", e).group(1)
    views = re.search(r'views="(\d+)"', e)
    vids.append({"id": vid, "t": title, "d": pub, "v": int(views.group(1)) if views else 0,
                 "s": is_short(vid)})

block = "[\n" + ",\n".join(" " + json.dumps(v, ensure_ascii=False) for v in vids) + "\n]"
html = page.read_text("utf-8")
html = re.sub(r"/\*VIDEOS_START\*/.*?/\*VIDEOS_END\*/",
              lambda m: "/*VIDEOS_START*/" + block + "/*VIDEOS_END*/", html, flags=re.S)
page.write_text(html, "utf-8")
print(f"Updated {len(vids)} videos ({sum(v['s'] for v in vids)} Shorts). Newest: {vids[0]['t']}")

if "--preview" in sys.argv:
    import http.server, functools, webbrowser
    webbrowser.open("http://localhost:8000")
    print("Previewing at http://localhost:8000  (Ctrl+C to stop)")
    http.server.ThreadingHTTPServer(("127.0.0.1", 8000),
        functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(HERE))).serve_forever()
