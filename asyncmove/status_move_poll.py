import json, os, sys, time, subprocess, urllib.request, urllib.error
LABEL, DEST, OUT = sys.argv[1:4]
TOTAL = 1073741824
def rpc(port, method, args=None, sid={}):
    for _ in range(3):
        req = urllib.request.Request(f"http://127.0.0.1:{port}/transmission/rpc", data=json.dumps({"method": method, "arguments": args or {}}).encode(),
                                     headers={"X-Transmission-Session-Id": sid.get(port, ""), "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=10) as r: return json.loads(r.read())["arguments"]
        except urllib.error.HTTPError as e:
            if e.code == 409: sid[port] = e.headers["X-Transmission-Session-Id"]; continue
            raise
def wait_up(port):
    for _ in range(120):
        try: rpc(port, "session-get"); return
        except Exception: time.sleep(1)
    raise SystemExit("rpc not up")
def log(m): print(f"[{LABEL} {time.strftime('%H:%M:%S')}] {m}", flush=True)
wait_up(19193); wait_up(19191)
subprocess.run(["docker","exec","pm-seeder","transmission-remote","-a","/pm.torrent"], check=True, capture_output=True)
for _ in range(300):
    t = rpc(19193, "torrent-get", {"fields": ["status","percentDone"]})["torrents"][0]
    if t["percentDone"] >= 1 and t["status"] == 6: break
    time.sleep(1)
log("seeder ready")
subprocess.run(["docker","exec","pm-leecher","transmission-remote","-a","/pm.torrent"], check=True, capture_output=True)
samples = []; t0 = time.time(); prev = None
while time.time() - t0 < 1800:
    try:
        t = rpc(19191, "torrent-get", {"fields": ["status","percentDone","leftUntilDone","downloadDir","isFinished"]})["torrents"][0]
    except Exception as e:
        t = {"err": str(e)}
    try: sz = os.stat(DEST).st_size
    except OSError: sz = None
    s = {"t": round(time.time() - t0, 2), **t, "dest_size": sz}
    samples.append(s)
    key = (t.get("status"), t.get("percentDone") == 1, sz == TOTAL)
    if key != prev: log(f"status={t.get('status')} pct={t.get('percentDone')} dest={sz}"); prev = key
    if t.get("status") == 6 and sz == TOTAL and len([x for x in samples if x.get("status") == 6 and x["dest_size"] == TOTAL]) > 6: break
    time.sleep(0.5)
done = [s for s in samples if s.get("percentDone") == 1]
bad = [s for s in samples if s.get("status") == 6 and s["dest_size"] != TOTAL]
moving = [s for s in done if s["dest_size"] != TOTAL]
summary = {"label": LABEL, "samples": len(samples), "done_but_dest_incomplete": len(moving),
           "status_while_dest_incomplete": sorted({s.get("status") for s in moving}),
           "seeding_while_dest_incomplete": len(bad),
           "first_status6_t": next((s["t"] for s in samples if s.get("status") == 6), None),
           "dest_full_t": next((s["t"] for s in samples if s["dest_size"] == TOTAL), None)}
json.dump({"summary": summary, "samples": samples}, open(OUT, "w"), indent=1)
log(json.dumps(summary))
