# Async-move transmission image 4.1.5-4: port of PR #9103 (2026-12-28)

Same base as 4.1.5-3; the daemon adds commits `4246c4cc9`, `e8f0ab508` and `ea649356e` (README.md, "The last 0.1% of a download").

**The last 1 MiB of a 64 MiB download** (`endgame_run.sh`): one fast seeder (4 MB/s), one or two very slow ones (4 kB/s), throwaway containers with their own tracker.

| seeders | 4.1.5-3 | 4.1.5-4 |
|---|---|---|
| one fast, one slow | 193.0 s, 194.5 s | **0.5 s, 0.5 s** |
| one fast, two slow | 202.0 s | **0.5 s** |

Every run ended with the original's SHA-256 and no corrupt pieces. On 4.1.5-4 the leecher counted 67,108,864 bytes downloaded, the file's exact size. One file and one local network: no real swarm and no webseeds were tested.

**Unit tests** (`libtransmission-test`): 616 run, 0 failed, 28 skipped themselves, 11 disabled upstream; 8 of them are new, from the PR. The tests outside that binary were not rebuilt.

**Status while a completion move copies** (`status_move_run.sh`, 1 GiB onto the rclone mount): 17 samples at 100% with the destination incomplete, RPC status 4 in all of them; first status 6 at 46.84 s, with the destination at full size.

**Stop:** 3.8 s and exit code 0, the same on 4.1.5-3. The test scripts now set `rpc-port`: without it the image never counts as started, and every test container took the full 60 s to stop and was then killed.

Results: `results/status-move-new-4.1.5-4.json`.

---

# Async-move transmission image 4.1.5-3: refreshed linuxserver base (2026-12-27)

Same daemon source as 4.1.5-2 apart from line breaks (`code_style.sh` failed on our own patch); `BASE` is now lscr.io/linuxserver/transmission:4.1.5-r0-ls377. `--version` prints `transmission-daemon 4.1.5 (004527f8d1)`. Unit tests were not rerun, because the behavior is unchanged.

| | 4.1.5-3 | 4.1.5-2 (2026-12-20) |
|---|---|---|
| copy duration (3 GiB onto the rclone mount) | 36.1 s | 32.5 s |
| failed polls during the move | **0 / 37** | **0 / 32** |
| median / max latency during the move | 3.3 ms / 13.9 ms | 1.6 ms / 5.4 ms |
| post-move verify | 100%, haveValid 3,221,225,472, no error, 174 s | 100%, 9 s |

The machine was busy during this run (load about 9: image builds and two nightly workers), and the verify read the file back while it was still uploading. The moved file's SHA-256 was not compared separately this time; the verify checks every piece's hash.

**Status while a completion move copies** (`status_move_run.sh`, 1 GiB): 18 samples at 100% with the destination incomplete, RPC status 4 in all of them; first status 6 at 50.42 s, with the destination at full size. The script now gives its folders to uid 1010 itself; the first run had stalled on `ubuntu`-only folders, as on 2026-12-20.

Results: `results/run-patched-4.1.5-3.{json,log}`, `results/status-move-new-4.1.5-3.json`.

---

# Async-move transmission image 4.1.5-2: refreshed linuxserver base (2026-12-20)

Same daemon source as 4.1.5-1 (branch `async-move-4.1.5`); only `BASE` changed, to lscr.io/linuxserver/transmission:4.1.5-r0-ls376. `--version` prints `transmission-daemon 4.1.5 (004527f8d1)`. Unit tests were not rerun, because the source is unchanged.

A first build of this tag reported 4.1.4: `transmission-src.tar` was still the November export. Run `prepare-source.sh` before every build and check `--version` before testing.

| | 4.1.5-2 | 4.1.5-1 (2026-12-13) |
|---|---|---|
| copy duration (3 GiB onto the rclone mount) | 32.5 s (99.3 MB/s) | 35.5 s (90.8 MB/s) |
| failed polls during the move | **0 / 32** | **0 / 35** |
| median / max latency during the move | 1.6 ms / 5.4 ms | 1.8 ms / 7.0 ms |
| post-move verify | 100%, haveValid 3,221,225,472, no error, 9 s | 100%, 12 s |

The SHA-256 of the moved file, read back through the mount, matches the local original.

**Status while a completion move copies** (`status_move_run.sh`, 1 GiB): 15 samples at 100% with the destination incomplete, RPC status 4 in all of them; first status 6 at 41.13 s, with the destination at full size. The test folders must be readable by uid 1010 (group `media`); a first run with `ubuntu`-only folders never started downloading.

Results: `results/run-patched-4.1.5-2.{json,log}`, `results/daemon-patched-4.1.5-2.log`, `results/status-move-new-4.1.5-2.json`.

---

# Async-move transmission image 4.1.5-1: port to upstream 4.1.5 (2026-12-13)

## The port

Branch `async-move-4.1.5` off tag 4.1.5 (`004527f8d1`). The 15 commits of `4.1.4..async-move-4.1.4` (the two #8875 backport commits, `b45a79d82`, `dbdfb8dfb`, `754e71a0e` and the `asyncmove/` image, test and README commits) cherry-picked in order with no conflicts. Upstream's 4.1.5 changes in the files we touch were read for interactions:

- `peer-msgs.cc`: partial blocks are now kept in a bounded list, piece data past the end of the torrent is rejected, `HAVE` is ignored before metainfo. Our drop-while-Moving check in `client_got_block()` runs after all of these, so it still sees every block before `Cache::write_block()`.
- `webseed.cc`: only the requested bytes of a response are used. Our check in `use_fetched_blocks()` and `max_available_reqs()` is unchanged.
- `cache.cc` (#9315): trims skip a removed or errored torrent's blocks. Our pre-move flush calls `Cache::flush_torrent()` directly, not the trim, so it is unaffected.
- `torrent.cc`: the new `tr_torrentStatAsync()` reads `tr_torrent::stats()`, so it also reports status 4 while a move copies.

New commit `cfdb5c2e8`: `BASE` pinned to lscr.io/linuxserver/transmission:4.1.5-r0-ls374, and `GIT_COMMIT` set to the 4.1.5 tag. Alpine's APKBUILD for 4.1.5-r0 has the same makedepends and flags as 4.1.4.

`code_style.sh --check` (the repo's pre-commit hook) flags 6 lines in `move.cc`, `torrent.cc` and `move-test.cc`. They come from the cherry-picked backport, and `async-move-4.1.4` has the same findings. They were left as they are, so `move.cc` stays byte-identical to the PR.

## Unit tests (host build, gcc 13, RelWithDebInfo, fresh build dir)

- `libtransmission-test --gtest_filter='*Move*:*IncompleteDir*'`: 25 tests from 4 suites, 25 passed.
- Full `ctest`: 673 run, 0 failed (684 listed, 11 disabled upstream; 28 self-skip for missing locales or global IPv6).

## Image

- Tags: `local/transmission-asyncmove:4.1.5-1` and `:4.1.5-1-cfdb5c2e8`, image ID `sha256:4e5e1f69a663`, built with `scripts/dbuild.sh` (build.slice).
- Base: 4.1.5-r0-ls374, linux/arm64 manifest `sha256:906d88f5be2332c924c3caf0e67e182d626d61127d5f692625fddec68171123a` of index `sha256:5965c4fa29bdc5f2da0be179e12724c80c4afce1a839fcec265d534bd414c180`.
- `--version` prints `transmission-daemon 4.1.5 (004527f8d1)`; `version.h` has peer-id prefix `-TR4150-` and user agent `4.1.5`, the same as stock.

## Live test: completed-torrent move on the rclone mount

Same method and container settings as the 4.1.4-2 run below (`asyncmove_test.py`, container `transmission-asyncmove-test`, RPC on `127.0.0.1:19091`, local incomplete dir, `complete/_asyncmove-test` on the `bigbox-media` mount), with a fresh 3 GiB `/dev/urandom` file and a tracker-less torrent of 768 pieces of 4 MiB.

| | patched 4.1.5-1 | patched 4.1.4-2 (2026-11-01) |
|---|---|---|
| copy duration | 35.5 s (90.8 MB/s) | 119.2 s (27.0 MB/s) |
| `torrent-set-location` returned after | 0.002 s | 0.003 s |
| baseline RPC median | 1.7 ms | 1.8 ms |
| failed polls during the move | **0 / 35** | **0 / 119** |
| median / max latency during the move | 1.8 ms / 7.0 ms | 1.7 ms / 5.3 ms |
| longest stretch with no RPC answer | 1.0 s (the poll interval) | 1.0 s |
| post-move verify | 100%, haveValid 3,221,225,472, no error, 12 s | 100%, 26 s |

The copy ran about three times faster than in November; the mount's write path (the rclone VFS cache) is the bottleneck, and the daemon's copy code is unchanged. rclone uploaded the file at 03:45:30 ET ("Copied (new)", "upload succeeded try #1").

**Shutdown.** The first `docker stop -t 60`, sent while rclone was still uploading the moved file, ended in SIGKILL (exit 137) with nothing logged after the verify, as in the 4.1.4 runs. Restarted after the upload finished and stopped again, it shut down in 3 s with exit 0 and "shutting down" logged. The live service's `stop_grace_period: 30m` covers it.

Results: `results/run-patched-4.1.5-1.{json,log}`, `results/daemon-patched-4.1.5-1.log`.

## Live test: status while a completion move copies

`status_move_run.sh new-4.1.5-1 local/transmission-asyncmove:4.1.5-1`, the same setup as the 4.1.4-5 run below (tracker, seeder and leecher, 1 GiB file, leecher's incomplete dir on local disk and `complete/_pluribus-movetest` on the mount).

- 17 samples at 100% with the destination file incomplete; RPC status 4 in all of them, 6 in none.
- First status 6 at 42.56 s, the same sample in which the destination reached 1,073,741,824 bytes.

Results: `results/status-move-new-4.1.5-1.json`.

## Cleanup

Throwaway containers, the `pmtest` network, `/mnt/block/asyncmove-test-415`, `/mnt/block/pluribus-movetest`, `complete/_asyncmove-test` and `complete/_pluribus-movetest` on the mount, and the host build directory were removed. The live `transmission` container was not touched.

---

# Async-move transmission image 4.1.4-5: status while a completion move copies (2026-11-22)

## The change

Commit `754e71a0e` on `async-move-4.1.4`, one line in `tr_torrent::stats()`: while `is_moving()` and `activity()` is Seed, the reported status is Download (4) instead of Seed (6). Queueing and session counts still read `activity()`.

Why: during a background completion move the torrent is done and running, so RPC said seeding (status 6, `leftUntilDone` 0, `downloadDir` already the destination) while the copy was still writing. Sonarr and Radarr mark a seeding torrent Completed and import it. On 2026-11-22 Sonarr imported Pluribus S01E07 and S01E08 mid-move and kept truncated copies (2.91 of 3.94 GB, 0.62 of 3.71 GB); five Radarr imports on 11-08 and 11-14 failed with "File copy incomplete" for the same reason. Stock Transmission never showed this because its synchronous copy blocks RPC until the move is done.

## Unit tests (host build, gcc 13, RelWithDebInfo, fresh build dir)

- `libtransmission-test --gtest_filter='*Move*:*IncompleteDir*'`: 25 tests from 4 suites, 25 passed.
- Full `ctest`: 629 run, 0 failed (640 listed, 11 disabled upstream; the skipped ones are the usual locale and IPv6 self-skips).

## Live test: a real completion move onto the rclone mount

`status_move_run.sh` + `status_move_poll.py` + `mini_tracker.py`. Throwaway tracker, seeder and leecher on a bridge network. The leecher has `incomplete-dir-enabled` with `/downloads/incomplete` on local disk and `/downloads/complete` on the `bigbox-media` mount (`complete/_pluribus-movetest`), the same layout as the live container. One 1 GiB random file, 256 pieces of 4 MiB. The poller reads `torrent-get` every 0.5 s alongside the destination file's size on the host.

| | 4.1.4-4 | 4.1.4-5 |
|---|---|---|
| samples at 100% with the destination file incomplete | 33 (about 17 s) | 33 (about 17 s) |
| RPC status in those samples | **6 (seeding)** | **4 (downloading)** |
| first status 6 | 44.6 s, destination 0 bytes | 65.5 s, the same sample the destination reached 1 GiB |
| destination file | byte-identical to the original | byte-identical to the original |

Results: `results/status-move-old-4.1.4-4.json`, `results/status-move-new-4.1.4-5.json`.

## Image and deploy

- Tags: `local/transmission-asyncmove:4.1.4-5` and `:4.1.4-5-754e71a0e`, image ID `sha256:e7788a30d86e`; same Dockerfile and base as 4.1.4-4 (ls370). `--version` prints `transmission-daemon 4.1.4 (a6d907d9ea)`.
- Deployed 2026-11-22 with no torrent downloading or moving: healthy, VPN exit IP not the host's, 180 torrents present and none errored, Sonarr and Radarr download-client tests pass. `:4.1.4-4` and `:4.1.4-3` kept for rollback.

## Cleanup

Throwaway containers and the `pmtest` network removed; `/mnt/block/pluribus-movetest`, `complete/_pluribus-movetest` and the host build directory deleted. The live container was only recreated with the new tag.

---

# Async-move transmission image 4.1.4-2: moving a torrent that is still downloading (2026-11-01)

## The change

Commit `b45a79d82` on `async-move-4.1.4` (32 lines in `peer-msgs.cc`, `webseed.cc` and a comment in `torrent.cc`, plus two unit tests). Rule: a torrent in the Moving state never writes or reads piece data.

- Before the state becomes Moving, `set_location_in_session_thread()` calls `close_torrent_files()`, which already flushes this torrent's blocks from the write cache (`Cache::flush_torrent()`) and then closes its fds. No extra flush was needed. This happens in the same session-thread task as the state change, so no block can enter the cache in between.
- `tr_peerMsgsImpl::client_got_block()`: while Moving, the block is dropped before `Cache::write_block()`. If it was an active request, it is unset and published as `GotRejected`, and the wishlist's `reset_block()` makes it requestable again. The function returns 0, so the peer stays connected. New requests were already held back, because `maybe_send_block_requests()` checks `client_can_download()`.
- Webseed: `use_fetched_blocks()` drops the block while Moving (`on_rejection()` for that block), and `max_available_reqs()` returns nothing while Moving. Webseeds never checked `client_can_download()`, so they would have kept requesting and writing during a move.
- `add_next_block()`: queued peer requests are not read from disk while Moving. Fast-extension peers get a reject; other peers get nothing, as with any unservable request. During a completion move this used to read from `download_dir` first, i.e. from the half-copied destination file, until the next rechoke (up to 10 s).

Why not pause the torrent for the move and restart it afterwards? The queue or a user can start it again mid-move, and webseeds would then write anyway. It also sends a tracker `stopped` and `started` for every move. Refusing blocks at the two write entry points holds whatever the run state is.

## Unit tests (host build, gcc 13, RelWithDebInfo, fresh build dir)

- New: `MoveTest.setLocationOfActiveDownloadFlushesCachedBlocks`. A leech (the zero torrent with piece 0 corrupt) receives piece 0 into the write cache only. In the same session-thread task, the test checks that the disk still has the corrupt bytes, then requests the move. After the move, the destination file must have the new bytes on disk, the old directory must be gone, and a verify must reach 100%. **With the cache flush removed from `close_torrent_files()`, this test fails** (checked, then reverted).
- New: `MoveTest.setLocationOfActiveDownloadHoldsTransfersUntilMoved`. A gated mock job is put on the session's move worker so the torrent's move stays queued and the torrent stays Moving. While it waits, `client_can_download()` and `client_can_upload()` are false and the source is untouched. After the gate opens: the move finishes, downloading is allowed again, and the missing piece received then lands at the new location and completes the torrent. The old directory is not recreated.
- `libtransmission-test --gtest_filter='*Move*:*IncompleteDir*'`: 25 tests from 4 suites, 25 passed. With `--gtest_repeat=15`: 15 of 15 iterations passed.
- Full `ctest`: 635 run, 0 failed (633 before plus the 2 new). 22 skip themselves (locales, global IPv6); 11 are disabled upstream.

## Image

- Tags: `local/transmission-asyncmove:4.1.4-2` and `local/transmission-asyncmove:4.1.4-2-dbdfb8dfbe`
- Image ID: `sha256:29b3a1fd01c3da6aa93c1e25bd1425fa38eec836fa5bd1b954f4afdd840552fd` (local only)
- Source: `async-move-4.1.4` at `dbdfb8dfbe` (the fix plus the test-driver commit), exported by `prepare-source.sh`; `Dockerfile` unchanged
- Base for both stages: unchanged, `lscr.io/linuxserver/transmission@sha256:48ef9dd6e3d7e48de55d43cc1e16fd6e9ea269a2f06c0593a3ecbd74755fd387` (linux/arm64, `4.1.4-r0-ls367`)
- 11 layers: the base's 10 plus `/usr/bin/transmission-daemon` (root:root 0755, 1,837,928 B). `--version` prints `transmission-daemon 4.1.4 (a6d907d9ea)`; version.h has `-TR4140-` / `4.1.4`; ldd resolves every library. The builder's `apk add` upgraded no runtime package.
- `:4.1.4` (`baf0e25a788c`) and `:4.1.3` (`b5f18e548ec1`) were not touched.

## Live test: moving while downloading, with a real peer

`active_run.sh` + `active_move_test.py` + `mini_tracker.py`. Throwaway containers on a user-defined bridge `amtest`:
- a stdlib HTTP tracker
- a seeder with the data on local disk
- a leecher with `/downloads/incomplete` on local disk, `/downloads/complete` on the `bigbox-media` rclone mount (`complete/_asyncmove-test/<label>`), and a 4 MB/s download limit

DHT, PEX, LPD and port forwarding are off, and so is uTP (over the bridge it stalled in bursts; TCP holds the limit). The data is 64 files of 8 MiB from `/dev/urandom`, one public torrent with 2,048 pieces of 256 KiB. At 30% the leecher gets `torrent-set-location {location:/downloads/complete, move:true}` and the download finishes at the new location. Then:
- check the old directory for leftovers
- full `torrent-verify`
- SHA-256 of every file against the pristine copy

Both images ran the identical procedure (the seeder ran the same image as the leecher).

| | previous `:4.1.4` | fixed `:4.1.4-2` |
|---|---|---|
| moved at | 30.2% (162,004,992 B valid) | 30.2% (162,004,992 B valid) |
| `set-location` returned in | 0.006 s | 0.007 s |
| move worker: start to done | 3.2 s | 3.1 s |
| verified data while Moving | grew by 16.0 MB (blocks written during the copy) | **flat**; 12 MB arrived on the wire and was dropped |
| torrent reported complete | yes, `corruptEver` 0 | yes, `corruptEver` 0 |
| files left in the old directory | none | none |
| full verify afterwards | **98.68%** (529,793,024 of 536,870,912 B) | **100%** (536,870,912 B) |
| files matching the pristine SHA-256 | **47 of 64** | **64 of 64** |

On the previous image, the torrent called itself complete with no hash failure while 1.3% of its data was missing from disk. Only a manual verify showed it. The blocks written during the copy were lost: they went into source files the copy had already passed, which were then deleted, or into destination files the copy then overwrote. The fixed image re-downloaded the dropped in-flight blocks after the move: about 12 MB, three seconds at the limit.

Both runs showed one 26 to 27 s stretch with no RPC answer, starting within a second of the move finishing, as the download resumed onto the rclone mount. It is the same on both images, so it is not from this change. The likely cause is the session thread opening and writing files on the FUSE mount, which the live setup never does: it downloads to local disk and moves only completed torrents.

Results: `results/active-old-4.1.4.{json,log}`, `results/active-patched-4.1.4-2.{json,log}`, `results/daemon-active-*.log`.

## Live test: completed-torrent move on the rclone mount (regression check)

Same method, container name, ports and settings as the 4.1.4 run below. The same driver (`asyncmove_test.py`), a fresh 3 GiB `/dev/urandom` file, and a tracker-less torrent of 768 pieces of 4 MiB.

| | fixed 4.1.4-2 | previous 4.1.4 (earlier today) |
|---|---|---|
| copy duration | 119.2 s (27.0 MB/s) | 121.2 s (26.6 MB/s) |
| `torrent-set-location` returned after | 0.003 s | 0.002 s |
| baseline RPC median | 1.8 ms | 1.3 ms |
| failed polls during the move | **0 / 119** | **0 / 121** |
| median / max latency during the move | 1.7 ms / 5.3 ms | 1.4 ms / 8.1 ms |
| longest stretch with no RPC answer | 1.0 s (the poll interval) | 1.0 s |
| post-move verify | 100%, haveValid 3,221,225,472, no error, 26 s | 100%, 81 s |

```
17:46:20.172 inf move Background move worker thread started (move.cc:32)
17:46:20.172 inf move Starting a move job; 0 more still queued (move.cc:61)
17:48:18.876 inf move Move job completed successfully (move.cc:78)
17:48:18.876 inf asyncmove-3g.bin Finished moving files from '/downloads/incomplete' to '/downloads/complete' (torrent.cc:1796)
```

**Remote integrity.** rclone uploaded the file at 12:51:22 ET ("Copied (new)", "upload succeeded try #1"). Its SHA-256 on the storage box (`sha256sum` over SSH), `df05bc6b27581ece13f7d92eea6d5bbc3808c6344cd1c0a959db9b0672a21e5c`, matches the local pristine copy.

**Shutdown.** The first `docker stop` (10 s default) again ended in SIGKILL, exit 137, as in the 4.1.4 run below. This time the timing is known:
- The stop came at 12:49:18 ET, while rclone was still uploading the file the daemon had just verified.
- The daemon logged nothing at all after the verify, not even "shutting down".
- Restarted after the upload finished and stopped again, it shut down cleanly in 4.9 s (exit 0, "shutting down" logged).

So a stop seems to stall while the mount is busy uploading a file the daemon has open, independent of this change. The live service's `stop_grace_period: 30m` covers it.

Results: `results/run-patched-4.1.4-2.{json,log}`, `results/daemon-patched-4.1.4-2.log`.

## Cleanup

- All throwaway containers (tracker, seeders, leechers, `transmission-asyncmove-test`) were removed, along with the `amtest` network.
- The local test directory `/mnt/block/asyncmove-test2` was deleted.
- `complete/_asyncmove-test` was deleted from the mount; a listing on the storage box confirms it is gone.
- The host build directory was deleted.
- The live `transmission` container, `docker-compose.yaml` and Plex were not touched.

---

# Async-move transmission image: 4.1.4 port, build and live-mount test (2026-11-01)

## Source

- Branch `async-move-4.1.4`, cut from upstream tag 4.1.4 (`a6d907d9ea`, released 2026-10-24).
- The two backport commits (`5eec1cce1`, `d152de0b3` on the 4.1.3 branch) cherry-picked with no conflicts. `git range-diff` shows the second commit identical and the first differing only in diff context: 4.1.4 changed the line above one hunk in `save_resume_file()` (the new config-dir lock check). The added and removed lines are the same as on 4.1.3.
- Upstream 4.1.4 touches the same files (config-dir lock in `session.cc`/`session.h`, `set_file_priorities()` now taking the torrent lock, `is_piece_checked()` made public). None of it overlaps the move path; the move worker never calls into those.
- The `asyncmove/` commits cherry-picked cleanly, then the Dockerfile was moved to the 4.1.4 base.

## Unit tests (host build, gcc 13, RelWithDebInfo)

- `libtransmission-test --gtest_filter='*Move*:*IncompleteDir*'`: 23 tests from 4 suites, 23 passed.
- The same filter with `--gtest_repeat=15`: 15 of 15 iterations passed.
- Full `ctest`: 633 run, 0 failed. 22 of the 633 are skipped by the tests themselves (`da_DK`/`fr_FR`/`ru_RU` locales not installed, no global IPv6 source); 11 more are disabled upstream and not counted.

## Image

- Tags: `local/transmission-asyncmove:4.1.4` and `local/transmission-asyncmove:4.1.4-326f15f3ed`
- Image ID: `sha256:baf0e25a788cf3eaeab8483fa3ddf51f8ecbe1ba322c4d594963997e4e934348` (local only)
- Source: branch `async-move-4.1.4` at `326f15f3ed`, exported by `prepare-source.sh`
- Base for both stages: `lscr.io/linuxserver/transmission@sha256:48ef9dd6e3d7e48de55d43cc1e16fd6e9ea269a2f06c0593a3ecbd74755fd387`, the linux/arm64 manifest of `4.1.4-r0-ls367` (index `sha256:5b3c27a96c8a37c878a525ebf377a32032c3a3acfe845ecaa7c3eb10b09c2caa`, built 2026-10-30, image ID `4412c552e2b1`)
- The final image is the base's 10 layers unchanged plus one layer holding only `/usr/bin/transmission-daemon` (root:root, 0755). Env, entrypoint, cmd, volumes and ports are identical to the base; two labels are added.
- The aports APKBUILD for 4.1.4-r0 uses the same flags as 4.1.3-r0, so the build recipe is unchanged.
- This time the builder's `apk add` upgraded nothing: musl 1.2.6-r6, libstdc++ 15.2.0-r9, libcrypto3/libssl3 3.5.9-r0 and zlib 1.3.2-r1 are the base's own versions.

| | stock 4.1.4 image | patched image |
|---|---|---|
| `transmission-daemon --version` | `transmission-daemon 4.1.4 (a6d907d9ea)` | `transmission-daemon 4.1.4 (a6d907d9ea)` |
| `version.h` | | `PEERID_PREFIX "-TR4140-"`, `USERAGENT_PREFIX "4.1.4"`, `LONG_VERSION_STRING "4.1.4 (a6d907d9ea)"` |
| ldd | 19 libs, all resolved | 19 libs, all resolved |
| size | 1,823,864 B | 1,836,696 B |

## Live test on the rclone mount (patched image only)

Same method and driver as the 4.1.3 run below: one throwaway container `transmission-asyncmove-test` on the default bridge, RPC on `127.0.0.1:19091`, PUID/PGID 1010, its own `/config`; a local-disk directory as `/downloads/incomplete` and `complete/_asyncmove-test` on the `bigbox-media` rclone mount as `/downloads/complete`. DHT, PEX, LPD, port forwarding and watch-dir off, an unpublished peer port, message-level 4, `incomplete-dir-enabled=false`. One fresh 3 GiB file from `/dev/urandom`, one tracker-less torrent of 768 pieces of 4 MiB, hard-linked into the incomplete dir from a pristine copy.

| | patched 4.1.4 | patched 4.1.3 (2026-10-09) |
|---|---|---|
| copy duration (move sent until source gone and destination full) | 121.2 s (26.6 MB/s) | 120.1 s (26.8 MB/s) |
| `torrent-set-location` RPC returned after | 0.002 s | 0.001 s |
| baseline RPC median (11 polls before the move) | 1.3 ms | 1.3 ms |
| polls sent during the move | 121 | 120 |
| failed polls (no answer within 10 s) | **0** | **0** |
| median / max latency during the move | 1.4 ms / 8.1 ms | 1.2 ms / 4.6 ms |
| longest stretch with no RPC answer | 1.0 s (the poll interval) | 1.0 s |
| post-move verify | 100%, haveValid 3,221,225,472, no error, 81 s | 100%, no error, 26 s |

The verify took longer than in October because it read the file back through the mount while rclone was uploading it.

Daemon log:

```
03:31:53.177 inf move Background move worker thread started (move.cc:32)
03:31:53.177 inf move Starting a move job; 0 more still queued (move.cc:61)
03:33:53.889 inf move Move job completed successfully (move.cc:78)
03:33:53.889 inf asyncmove-3g.bin Finished moving files from '/downloads/incomplete' to '/downloads/complete' (torrent.cc:1791)
```

**Remote integrity.** This time the file was left on the mount until rclone had uploaded it ("Copied (new)", "upload succeeded try #1" at 03:36:57). Its SHA-256 computed on the storage box over SSH, `c8efecc8e2887e83d371c4b48f2934ac5dde920c1420cbc9d5894c58e22c6eb4`, matches the local pristine copy.

### Shutdown check

The first `docker stop` of the test container (default 10 s grace) ended in SIGKILL, exit 137, about a minute after the verify finished. It did not happen again in six more stops of the same image, each 4 to 7 s with exit 0 and `queue.json` written:
- the same config restarted, no move
- a fresh 64 MiB torrent moved onto the mount, then stopped
- the 3 GiB torrent re-verified on the mount, then stopped
- move then verify then stop, three times

A seventh run with the live service's `cap_drop: ALL`, `cap_add` list and `no-new-privileges` also started, answered RPC and stopped cleanly in 4.5 s. The daemon log of the killed run was not kept, so the cause is unknown. Clean stops take 4 to 7 s against a 10 s default, so a slow one can reach the limit; a longer `stop_grace_period` on the service would cover it.

Results: `results/run-patched-4.1.4.json` (per-poll data), `results/run-patched-4.1.4.log`, `results/daemon-patched-4.1.4.log`.

### Cleanup

The test container (and the shutdown-check containers) were removed, the local test directory deleted, and `complete/_asyncmove-test` deleted from the mount; a listing on the storage box confirms it is gone. The live `transmission` container and the compose file were not touched.

---

# Async-move transmission image: 4.1.3 build and live-mount test (2026-10-09)

## Image

- Tags: `local/transmission-asyncmove:4.1.3` and `local/transmission-asyncmove:4.1.3-d152de0b31`
- Image ID: `sha256:599e979ea7203c652d1094b30baccab1010d7052f40ada8d61bcb997f47a6e07` (local only, never pushed, so there is no repo digest)
- Source: branch `async-move-4.1.3` at `d152de0b31` (two commits on tag 4.1.3), exported with every submodule (recursively) by `prepare-source.sh` into `transmission-src.tar`
- Base for both stages: `lscr.io/linuxserver/transmission@sha256:4813745e2c721997d8849f5718786fd4406b3c656fbef479f87a161e51383cbd` (image ID `a22ab22238f5`, label `4.1.3-r0-ls363`), the linuxserver 4.1.3 image this was tested against

The final image has the base's 10 layers unchanged plus one layer that holds only `/usr/bin/transmission-daemon` (root:root, 0755). Its config (env, entrypoint, cmd, volumes) is identical to the base. The only metadata change is two added labels.

### Version and libraries

| | stock image | patched image |
|---|---|---|
| `transmission-daemon --version` | `transmission-daemon 4.1.3 (838877323f)` | `transmission-daemon 4.1.3 (838877323f)` (byte-identical) |
| `version.h` | | `PEERID_PREFIX "-TR4130-"`, `USERAGENT_PREFIX "4.1.3"`, `LONG_VERSION_STRING "4.1.3 (838877323f)"` |
| ldd | 20 libs, all resolved | the same 20 libs, all resolved, no missing |
| size | 1,812,088 B | 1,826,584 B |

**Revision string.** 4.1.3's CMakeLists.txt reads `$GIT_COMMIT` only when `$JENKINS_URL` is also set. Otherwise it uses git, or a `REVISION` file, or `0`, and it keeps only the first 10 characters. The Dockerfile sets both, with the full 4.1.3 tag hash `838877323facc4cc2b677fe817e203779c437bb1`. Stock prints `838877323f`.

**Build flags.** These follow the aports `community/transmission` APKBUILD (4.1.3-r0):
- clang/clang++ with `-flto -O2 -DNDEBUG` and `-fuse-ld=lld`, on top of abuild's defaults from `/usr/share/abuild/default.conf`
- `CMAKE_BUILD_TYPE=None`, `ENABLE_DEPRECATED=ON`, `ENABLE_NLS=ON`, `INSTALL_LIB=OFF`, `WITH_CRYPTO=openssl`, `WITH_SYSTEMD=OFF`
- system deflate, event2, miniupnpc and psl
- only the daemon target is built (CLI, GTK, Qt, utils and tests are off)

**Builder libraries.** The builder is the live image plus `apk add` of the build deps. Alpine edge has moved on since the base was built, so that install upgraded four runtime packages inside the builder stage only:
- musl 1.2.6-r3 to r5
- libcrypto3/libssl3 3.5.8-r1 to 3.5.9-r0
- zlib 1.3.2-r0 to r1

The headers the binary compiled against are therefore one patch release newer for OpenSSL and zlib. The sonames are the same, and the final image runs against the base's own r3/3.5.8/r0 libraries, which is what both test runs exercised. curl, libevent, libdeflate, libpsl, miniupnpc and libstdc++ matched the live versions exactly.

## Live test on the rclone mount

### Setup

Each image ran as a throwaway container on the default bridge network:
- the patched one as `transmission-asyncmove-test` with RPC on `127.0.0.1:19091`
- the stock one as `transmission-stock-test` with RPC on `127.0.0.1:19092`

Both used the linuxserver PUID/PGID convention and their own `/config`. Mounts:
- a directory on local disk as `/downloads/incomplete`
- a directory on an rclone mount of a remote storage box as `/downloads/complete`


Settings were the image defaults with these changes:
- DHT, PEX, LPD, port forwarding and watch-dir off
- unique peer ports, which were not published
- message-level 4
- `incomplete-dir-enabled=false`

**Data.** One file, 3 GiB (3,221,225,472 B) from `/dev/urandom`, as one torrent with no trackers (768 pieces of 4 MiB). Each run got the same file, hard-linked into the incomplete dir from a pristine copy.

**Procedure** (`asyncmove_test.py`, identical for both images):
1. Add the torrent with `download-dir=/downloads/incomplete`. Incomplete-dir is disabled so that reaching 100% does not start the automatic completion move. That move uses the same `set_location()` path, so the result applies to it.
2. Wait for 100%.
3. Fire one `torrent-get` RPC per second, each on its own thread with a 10 s timeout. A poll counts as failed if it gets no answer within 10 s. Baseline polling runs for 10 s first.
4. Send `torrent-set-location {location:/downloads/complete, move:true}`.
5. Watch the source and destination files every second until the destination holds all 3 GiB and the source is gone.
6. Keep polling for 5 s more.
7. Run `torrent-verify` and wait for it to finish.

### Results

| | patched (async move) | stock 4.1.3 |
|---|---|---|
| copy duration (move sent until source gone and destination full) | 120.1 s (26.8 MB/s) | 119.1 s (27.0 MB/s) |
| `torrent-set-location` RPC returned after | 0.001 s | 118.9 s |
| baseline RPC median (before the move) | 1.3 ms | 1.3 ms |
| polls sent during the move | 120 | 119 |
| failed polls (no answer within 10 s) | **0** | **108** |
| median latency, all polls during the move | 1 ms | 10.0 s (timeout) |
| median / max latency of answered polls | 1.2 ms / 4.6 ms | 4.9 s / 9.9 s (these are the last ~10 s of polls, answered when the freeze lifted) |
| longest stretch with no RPC answer | 1.0 s (the poll interval) | **118.9 s**, the whole copy |
| post-move verify | 100%, haveValid 3,221,225,472, no error, 26 s | 100%, haveValid 3,221,225,472, no error, 36 s |

Daemon log for the patched move:

```
18:11:30.345 inf move Background move worker thread started (move.cc:32)
18:11:30.345 inf move Starting a move job; 0 more still queued (move.cc:61)
18:13:29.789 inf move Move job completed successfully (move.cc:78)
18:13:29.790 inf asyncmove-3g.bin Finished moving files from '/downloads/incomplete' to '/downloads/complete' (torrent.cc:1787)
```

**Reading.** Both images copy at the same speed, because the mount (the rclone VFS cache write path) is the bottleneck. The stock daemon was completely unreachable for the whole copy, and even the `set-location` call that started the move took 119 s to return. Scaled to the mount's rate, that is the 27-minute freeze seen on the 32 GB pack. The patched daemon answered every poll in a few milliseconds during the same copy.

### Remote integrity

The stock run's destination file was uploaded by rclone at 18:20:28 ("Copied (new)", "upload succeeded try #1"). Its SHA-256 on the storage box, computed on the remote side, is `4348ac8b51b1020aca96f4ae09d3af80def4c95de8156f9755a1faedcb29886c`, identical to the local source.

The patched run's destination file was deleted to reset for the stock run (18:14:34) before rclone had finished uploading it. That delete produced the rclone line `Failed to copy: Update ReadFrom failed: context canceled` followed by `upload canceled` and `removed cache file as file deleted`. It was the test's own `rm`, not a Transmission move: that move had finished at 18:13:29 and been verified by 18:14:13. As a result, the patched run's data was verified through the mount (hash check of all 768 pieces) but not checksummed on the box itself. The data path is the same `tr_sys_path_copy` in both images; the patch changes only which thread runs it.

## Notes and surprises

- **The "verify to 100%" before the move was the fast path.** 4.1.3 treats a newly added torrent whose files exist at the right size as a seed without hashing (`is_new_torrent_a_seed()`, unless `torrent-added-verify-mode` is `full`). It reported 100% in under a second. The full hash verify ran only after the move, at the destination, and passed for both images.
- rclone queued the destination for upload twice in each run: once when the copy closed the file, and again when the post-move verify closed it.
- The test containers were on plain bridge networking, as asked. With DHT, PEX and LPD off and no trackers, the only outbound traffic is Transmission's own global-IP lookup at start (it logged `Cached IPv4 global address`, the box's real IP). The data was random bytes, so there was nothing to announce.
- Each test daemon logged `ERR Couldn't read '/config/queue.json'` on first start. This is harmless (a fresh config), but it reached the journal through the container log driver.
- The first build attempt failed at cmake configure, because clang needed gcc's `libgcc_s.so` (from `build-base`, which abuild always installs) and the flags were read from the wrong file. Both are fixed in the Dockerfile. That failed build may have raised a logerror alert.

## Cleanup

- Both test containers were stopped (exit 0) and removed.
- The local test directory was deleted.
- The test directory was deleted from the mount, and a listing on the remote confirms it is gone.
- The builder-stage intermediate image was removed.

The live `transmission` container was never touched. It was started 2026-10-07T01:37:33Z, still runs image `a22ab22238f5`, and `docker-compose.yaml` was last modified 2026-09-28.

## Files

- `Dockerfile`
- `prepare-source.sh` (writes `transmission-src.tar`, the build context)
- `asyncmove_test.py` (the test driver)
- `results/` (per-poll JSON for both runs, the driver logs, the stock daemon log and the build log)
