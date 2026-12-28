"""Used by endgame_run.sh: starts the download and times its last 1 MiB."""
import hashlib, json, os, subprocess, sys, time, urllib.request, urllib.error
LABEL, DEST, SRC = sys.argv[1:4]
SID = {}
def rpc(port, method, args=None):
    for _ in range(3):
        req = urllib.request.Request(f"http://127.0.0.1:{port}/transmission/rpc", data=json.dumps({"method": method, "arguments": args or {}}).encode(),
                                     headers={"X-Transmission-Session-Id": SID.get(port, ""), "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=10) as r: return json.loads(r.read())["arguments"]
        except urllib.error.HTTPError as e:
            if e.code == 409: SID[port] = e.headers["X-Transmission-Session-Id"]; continue
            raise
def up(port):
    for _ in range(240):
        try: return rpc(port, "session-get")
        except Exception: time.sleep(.25)
    raise SystemExit("rpc not up")
def one(port, fields):
    ts = rpc(port, "torrent-get", {"fields": fields})["torrents"]; return ts[0] if ts else {}
peers = [(19181, "eg-fast"), (19182, "eg-slow")] + [(19184, "eg-slow2")] * (os.environ.get("SLOW") == "2")
for port, name in [*peers, (19183, "eg-leech")]:
    up(port)
    if not one(port, ["id"]): subprocess.run(["docker", "exec", name, "transmission-remote", "-a", "/eg.torrent"], check=True, capture_output=True)
    if name != "eg-leech":
        for _ in range(240):
            if one(port, ["percentDone"]).get("percentDone") == 1: break
            time.sleep(.25)
        else: raise SystemExit(name + " never became a seed")
t0 = time.time(); tail = None; peers = 0
while time.time() - t0 < 240:
    t = one(19183, ["percentDone", "leftUntilDone", "peersSendingToUs", "downloadedEver", "corruptEver", "peers"])
    peers = max(peers, t.get("peersSendingToUs", 0)); left = t.get("leftUntilDone", 1)
    if tail is None and t.get("percentDone", 0) > 0 and left <= 1048576: tail = time.time(); at = round(tail - t0, 1); print(LABEL, "last 1 MiB at", at, "s, left", left, flush=True)
    if left == 0 and t.get("percentDone") == 1: break
    time.sleep(.1)
else:
    print(LABEL, "NOT DONE after 240 s, left", left); raise SystemExit(0)
end = time.time(); time.sleep(2)
t = one(19183, ["downloadedEver", "corruptEver"])
h = lambda p: hashlib.sha256(subprocess.run(["sudo", "-n", "cat", p], capture_output=True, check=True).stdout).hexdigest()
print(LABEL, f"done at {end-t0:.1f} s, tail {end-tail:.1f} s, seeders sending {peers}, downloaded {t['downloadedEver']} of 67108864, corrupt {t['corruptEver']}, same bytes {h(DEST)==h(SRC)}", flush=True)
