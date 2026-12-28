#!/bin/bash
# usage: pm_run.sh LABEL IMAGE   -- real completion move (incomplete-dir on local disk -> complete on the rclone mount)
set -euo pipefail
umask 007
LABEL=$1; IMAGE=$2
T=/mnt/block/pluribus-movetest
MNT=/mnt/block/media-storage/complete/_pluribus-movetest
SRC=/mnt/block/src/transmission/asyncmove
D=$(cd "$(dirname "$0")" && pwd)
settings() { cat > "$1" <<J
{ "dht-enabled": false, "pex-enabled": false, "lpd-enabled": false, "port-forwarding-enabled": false,
  "watch-dir-enabled": false, "rpc-authentication-required": false, "rpc-whitelist-enabled": false,
  "rpc-host-whitelist-enabled": false, "message-level": 4, "peer-port": 51413, "rpc-port": 9091, "utp-enabled": false,
  "download-dir": "/downloads/complete", "incomplete-dir": "/downloads/incomplete", "incomplete-dir-enabled": $2 }
J
}
docker network inspect pmtest >/dev/null 2>&1 || docker network create pmtest >/dev/null
docker ps --format '{{.Names}}' | grep -qx amtracker || docker run -d --name amtracker --network pmtest --user 1010:1010 \
  --entrypoint python3 -v $SRC/mini_tracker.py:/t.py:ro "$IMAGE" -u /t.py >/dev/null
docker rm -f pm-seeder pm-leecher >/dev/null 2>&1 || true
sudo -n rm -rf $T/seed-config $T/seed-data $T/leech-config $T/leech-inc; mkdir -p $T/seed-config $T/seed-data $T/leech-config $T/leech-inc
cp -al $T/pristine/pm-data $T/seed-data/
settings $T/seed-config/settings.json false
settings $T/leech-config/settings.json true
# The daemons run as 1010; pm.bin is a hard link to pristine/, so only the directories change owner.
sudo -n chown 1010:1010 $T/seed-config $T/leech-config $T/leech-inc $T/seed-data $T/seed-data/pm-data
sudo -n rm -rf $MNT; mkdir -p $MNT
docker run -d --name pm-seeder --network pmtest -e PUID=1010 -e PGID=1010 -e TZ=Etc/UTC -v $T/seed-config:/config \
  -v $T/seed-data:/downloads/complete -v $T/pm.torrent:/pm.torrent:ro -p 127.0.0.1:19193:9091 "$IMAGE" >/dev/null
docker run -d --name pm-leecher --network pmtest -e PUID=1010 -e PGID=1010 -e TZ=Etc/UTC -v $T/leech-config:/config \
  -v $T/leech-inc:/downloads/incomplete -v $MNT:/downloads/complete -v $T/pm.torrent:/pm.torrent:ro -p 127.0.0.1:19191:9091 "$IMAGE" >/dev/null
python3 -I $D/status_move_poll.py "$LABEL" $MNT/pm-data/pm.bin $T/out-$LABEL.json
docker logs pm-leecher > $T/daemon-$LABEL.log 2>&1
docker stop -t 60 pm-leecher pm-seeder >/dev/null; docker rm pm-leecher pm-seeder >/dev/null
echo "run $LABEL finished"
