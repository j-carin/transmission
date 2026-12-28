#!/bin/bash
# usage: endgame_run.sh LABEL IMAGE [RUNS]
# One fast seeder (4 MB/s), one very slow one (4 kB/s) and a leecher, throwaway containers on
# network egtest. Prints how long the last 1 MiB took. Test data in $T, made on first use.
# SLOW=2 adds a second very slow seeder.
set -euo pipefail
umask 007
LABEL=$1; IMAGE=$2; RUNS=${3:-1}
T=/mnt/block/asyncmove-test-415/endgame
D=$(cd "$(dirname "$0")" && pwd)
mkdir -p $T/pristine
settings() { cat > "$1" <<J
{ "dht-enabled": false, "pex-enabled": false, "lpd-enabled": false, "port-forwarding-enabled": false,
  "watch-dir-enabled": false, "rpc-authentication-required": false, "rpc-whitelist-enabled": false,
  "rpc-host-whitelist-enabled": false, "message-level": 3, "peer-port": 51413, "rpc-port": 9091, "utp-enabled": false,
  "download-dir": "/downloads/complete", "incomplete-dir-enabled": false,
  "speed-limit-up-enabled": $2, "speed-limit-up": $3 }
J
}
if [ ! -f $T/eg.torrent ]; then
  head -c 67108864 /dev/urandom > $T/pristine/eg.bin
  docker run --rm --entrypoint transmission-create -v $T:/t local/transmission-asyncmove:4.1.5-3 -p -s 256 \
    -t http://egtracker:6969/announce -o /t/eg.torrent /t/pristine/eg.bin >/dev/null
fi
clean() { docker rm -f eg-fast eg-slow eg-slow2 eg-leech egtracker >/dev/null 2>&1 || true; docker network rm egtest >/dev/null 2>&1 || true; }
trap clean EXIT; trap "exit 130" INT TERM; clean
docker network create egtest >/dev/null
install -m 644 $D/mini_tracker.py $T/t.py  # uid 1010 must be able to read it
docker run -d --name egtracker --network egtest --user 1010:1010 --entrypoint python3 -v $T/t.py:/t.py:ro "$IMAGE" -u /t.py >/dev/null
up() {  # name port limited rate [data]
  sudo -n rm -rf $T/$1; mkdir -p $T/$1/config $T/$1/data
  settings $T/$1/config/settings.json $3 $4
  if [ "${5:-}" ]; then ln $T/pristine/eg.bin $T/$1/data/eg.bin; fi
  sudo -n chown -R 1010:1010 $T/$1/config; sudo -n chown 1010:1010 $T/$1/data
  docker run -d --name $1 --network egtest -e PUID=1010 -e PGID=1010 -e TZ=Etc/UTC -v $T/$1/config:/config \
    -v $T/$1/data:/downloads/complete -v $T/eg.torrent:/eg.torrent:ro -p 127.0.0.1:$2:9091 "$IMAGE" >/dev/null
}
sudo -n chown 1010:1010 $T/pristine/eg.bin; sudo -n chmod 644 $T/eg.torrent
up eg-fast 19181 true 4000 seed; up eg-slow 19182 true 4 seed
[ "${SLOW:-1}" = 2 ] && up eg-slow2 19184 true 4 seed
for n in $(seq $RUNS); do
  docker rm -f eg-leech >/dev/null 2>&1 || true
  up eg-leech 19183 false 0
  python3 -I $D/endgame_poll.py "$LABEL-$n" $T/eg-leech/data/eg.bin $T/pristine/eg.bin
done
