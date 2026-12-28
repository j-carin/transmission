# Transmission 4.1.5 with background completion moves and an endgame that finishes

This branch is stock Transmission **4.1.5** plus a backport of upstream PR
[#8875](https://github.com/transmission/transmission/pull/8875) ("relocate completed
torrents on a background thread", by Daniel Altamirano), plus one fix of ours that
makes a manual move of a torrent that is still downloading safe (see below), plus a port
of upstream PR [#9103](https://github.com/transmission/transmission/pull/9103) ("restore
bounded endgame requests", by sinnet3000) so downloads no longer sit at 99.9%. Nothing
else is changed.

## The problem it fixes

When `incomplete-dir` and `download-dir` are on different filesystems, Transmission
moves a finished torrent by copying it, and it does the copy **synchronously on its
session thread**. For the whole copy the daemon is frozen: RPC and the web UI stop
answering, peers stall, and other torrents make no progress. With a slow destination
(NAS, SMB, an rclone/FUSE mount, a USB disk) and a large torrent, that is many minutes.
Sonarr and Radarr see the client as down and back off.

It has been reported upstream for years (#694, #6420, #6961, #7611, and the umbrella
#2462 "nonblocking disk IO"). PR #8875 fixes it by running the move on a dedicated
worker thread, modelled on Transmission's existing background verify worker. As of
this writing it is unreviewed and targets `main`, so it does not apply to the 4.1.x
releases people actually run. This branch is that backport.

## Measured result

A 3 GiB torrent moved from local disk onto an rclone mount of a remote storage box
(about 27 MB/s), with an RPC call fired every second during the move. The stock
comparison was run once, on 4.1.3; the later images were re-run patched only.

|                                     | patched 4.1.4-2 | patched 4.1.4 | patched 4.1.3 | stock 4.1.3 |
|-------------------------------------|-----------------|---------------|---------------|-------------|
| copy duration                       | 119.2 s         | 121.2 s       | 120.1 s       | 119.1 s     |
| `torrent-set-location` returned in  | 0.003 s         | 0.002 s       | 0.001 s       | 118.9 s     |
| RPC polls failed (10 s timeout)     | **0 / 119**     | **0 / 121**   | **0 / 120**   | **108 / 119** |
| longest stretch with no RPC answer  | 1.0 s           | 1.0 s         | 1.0 s         | 118.9 s     |
| data verified at destination        | 100%            | 100%          | 100%          | 100%        |

Full method and per-poll data: [`TEST_RESULTS.md`](TEST_RESULTS.md), [`results/`](results/),
[`asyncmove_test.py`](asyncmove_test.py).

## What changed versus upstream's PR

The two backport commits are cherry-picked with their original authorship. Their changes in
`torrent.cc`, `torrent.h`, `session.cc` and `session.h` are identical to the PR, and
`libtransmission/move.cc` is byte-identical. Adapting to 4.1.x (done on 4.1.3; the
same two commits cherry-picked onto 4.1.4 and 4.1.5 without conflicts) meant:

- `torrent.cc`: 4.1.3 uses `doomed_.emit(tor)` where `main` has `doomed_(tor)`; the PR's
  `move_remove(tor)` goes before it.
- `move.h` includes `tr-macros.h` (4.1.3 has no `types.h`).
- The new tests in `tests/libtransmission/move-test.cc` were rewritten against 4.1.3's
  test APIs and C++17.
- 4.1.3 still has the write cache that `main` removed; it is flushed on the session
  thread by the existing `close_torrent_files()` before the move is queued.

The client still identifies as stock 4.1.5 everywhere: peer-id `-TR4150-`, user agent
`Transmission/4.1.5`, and `--version` prints `transmission-daemon 4.1.5 (004527f8d1)`.
Private trackers see nothing new.

## Moving a torrent that is still downloading

The PR as written (and `main` with it) has a gap that upstream issue #8806 worries
about: on a *manual* set-location of a torrent that is still downloading, blocks that
were requested before the move keep arriving during the copy and are written anyway,
into the old directory or into files that were already copied, and are then lost while
the torrent counts them as done. The automatic move on completion is not exposed,
since that torrent has nothing left to download. Measured with a live peer
([`active_move_test.py`](active_move_test.py)): the previous image moved a 512 MiB,
64-file torrent at 30% and then reported it complete, with no hash failures, but a
verify found 98.68% and 17 of the 64 files differed from the original.

The fix (commit `b45a79d82`) keeps one rule: a torrent in the Moving state never
writes or reads piece data.

- Blocks received before the move are flushed from the write cache by the existing
  `close_torrent_files()` on the session thread, before the state becomes Moving, so
  they travel with the copy.
- A peer block that arrives while Moving is dropped before the cache and reported as a
  reject, so it is re-requested after the move. New requests were already held back.
- Webseeds get the same treatment, and send no new requests while Moving (they never
  checked whether downloading was allowed).
- Queued upload requests are not read from disk while Moving. This also closes a few
  seconds after a completion move starts in which a peer could be sent bytes read from
  the half-copied destination file.

All of this runs on the session thread, so nothing can slip in between the flush and
the state change. Pausing the torrent for the move was the other option, but the queue
or a user could start it again mid-move, and webseeds would then write anyway. It
would also announce a stop to trackers for every move. With the fix the same test
reaches 100% on verify, 64 of 64 files match by SHA-256, and nothing is left in the
old directory. The cost is re-downloading what was in flight (about 12 MB at 4 MB/s).

Tests on 4.1.4 with the fix: the full ctest suite passes (635 run, 0 failed; 22 of
them skip for missing locales or IPv6), including the 25 move and incomplete-dir tests,
which also pass repeated 15 times. Two of those are new for the downloading case, and
one of them fails if `close_torrent_files()` stops flushing the cache. On 4.1.5: 673 run,
0 failed (28 self-skip for missing locales or IPv6), the 25 move tests included.

## Status while moving

During a background move the torrent is already done and running, so its activity is
Seed, and RPC used to report status 6 (seeding) with `downloadDir` at the destination
while the copy was still writing. Sonarr and Radarr treat a seeding torrent as finished
and imported half-copied files (two episodes landed truncated on 2026-11-22). Since
4.1.4-5, `tr_torrent::stats()` reports status 4 (downloading) while a move is in flight
and Seed once it finishes. Only the reported status changes; queueing still uses the
real activity.

## The last 0.1% of a download

Stock 4.1.x asks exactly one peer for each block. At the end of a download the last
blocks wait for whichever peer holds them, and when that peer's request times out the
same peer takes the block again in the same pulse. A download can then sit at 99.9% with
full seeds connected until it is stopped and started (upstream issue
[#8935](https://github.com/transmission/transmission/issues/8935); three downloads here
on 2026-12-27).

PR #9103 lets one more peer race for a block once every remaining block is requested. It
targets `main`, so commit `4246c4cc9` is a hand port to 4.1.5's older wishlist. Different
from the PR:

- No refill right after a reject: 4.1.5 does not do that.
- A late copy of a block we already have no longer stops reading from that peer. In
  endgame such copies are common, and the blocks buffered behind one sat unread.
- `e8f0ab508`, `ea649356e`: a peer whose request just timed out or was rejected skips that
  block for its next two pulses, in the common pool too. Stock gives it straight back to the
  same peer, and with two stalled peers on it an idle fast peer never got a turn.
- `e8f0ab508`, `ea649356e`: webseeds get no endgame duplicates (their requests can't be
  cancelled), and a banned webseed hands back the blocks it was fetching.

[`endgame_run.sh`](endgame_run.sh) measures it: a fast seeder (4 MB/s), a very slow one
(4 kB/s) and a leecher; results in `TEST_RESULTS.md`.

## Docker image (linuxserver base)

`Dockerfile` builds the daemon on Alpine with the same flags as Alpine's own package
and drops it into the exact `lscr.io/linuxserver/transmission` image (pinned by digest).
Only `/usr/bin/transmission-daemon` differs, so it is a drop-in replacement for an
existing linuxserver container: same s6 setup, PUID/PGID, volumes and config.

```sh
cd asyncmove
./prepare-source.sh                 # exports this branch + submodules to transmission-src.tar
docker build -t local/transmission-asyncmove:4.1.5-4 .
```

The pinned base is arm64 (`linux/arm64`); for amd64, set `--build-arg BASE=` to the
amd64 digest of the same linuxserver tag. Then point your compose service's `image:` at
the new tag and recreate the container.

## Keeping it current

When upstream tags a new release, a new `async-move-<version>` branch is cut from the
tag, the backport is cherry-picked onto it, and the image is rebuilt on that release's
linuxserver image. If #8875 (or an equivalent) is merged into a release, the fork is
retired in favour of stock. The full diff against stock: `git diff 4.1.5 async-move-4.1.5`.

| branch | upstream tag | linuxserver base (arm64 digest) | image tag | status |
|--------|--------------|---------------------------------|-----------|--------|
| `async-move-4.1.5` | 4.1.5 (`004527f8d1`, 2026-12-07) | 4.1.5-r0-ls377, `sha256:614730b08c3f…` | `local/transmission-asyncmove:4.1.5-4` | current: deployed 2026-12-28, adds the port of PR #9103 (unit tests, slow-seeder test, live rclone-mount move with status while moving) |
| `async-move-4.1.5` | 4.1.5 (`004527f8d1`, 2026-12-07) | 4.1.5-r0-ls377, `sha256:614730b08c3f…` | `local/transmission-asyncmove:4.1.5-3` | kept for rollback: deployed 2026-12-27, same daemon on a refreshed base (live rclone-mount move, status while moving) |
| `async-move-4.1.5` | 4.1.5 (`004527f8d1`, 2026-12-07) | 4.1.5-r0-ls376, `sha256:63cb095d7eba…` | `local/transmission-asyncmove:4.1.5-2` | deployed 2026-12-20, same daemon on a refreshed base (live rclone-mount move, status while moving); image removed 2026-12-28 |
| `async-move-4.1.5` | 4.1.5 (`004527f8d1`, 2026-12-07) | 4.1.5-r0-ls374, `sha256:906d88f5be23…` | `local/transmission-asyncmove:4.1.5-1` | built and tested 2026-12-13 (unit tests, live rclone-mount move, status while moving); image removed 2026-12-27 |
| `async-move-4.1.4` | 4.1.4 (`a6d907d9ea`, 2026-10-24) | 4.1.4-r0-ls370, `sha256:e0eb9f3a56e5…` | `local/transmission-asyncmove:4.1.4-5` | previous: reports status Download, not Seed, while a completion move is copying (2026-11-22); image removed 2026-12-27 |
| `async-move-4.1.4` | 4.1.4 (`a6d907d9ea`, 2026-10-24) | 4.1.4-r0-ls370, `sha256:e0eb9f3a56e5…` | `local/transmission-asyncmove:4.1.4-4` | previous: same daemon as 4.1.4-2, rebuilt 2026-11-22 on linuxserver's refreshed base (OS packages); image removed |
| `async-move-4.1.4` | 4.1.4 (`a6d907d9ea`, 2026-10-24) | 4.1.4-r0-ls369, `sha256:3510e0a7b8da…` | `local/transmission-asyncmove:4.1.4-3` | previous: rebuilt 2026-11-15; kept for rollback |
| `async-move-4.1.4` | 4.1.4 (`a6d907d9ea`, 2026-10-24) | 4.1.4-r0-ls367, `sha256:48ef9dd6e3d7…` | `local/transmission-asyncmove:4.1.4-2` | retired 2026-11-22: with the downloading-move fix; tested 2026-11-01 |
| `async-move-4.1.4` at `5e572ea0f` | 4.1.4 | 4.1.4-r0-ls367, same digest | `local/transmission-asyncmove:4.1.4` | previous: PR backport only; kept for rollback |
| `async-move-4.1.3` | 4.1.3 (`838877323f`) | 4.1.3-r0-ls364, `sha256:50e09ccd5cd7…` (first built on ls363, `sha256:4813745e2c72…`) | `local/transmission-asyncmove:4.1.3` | previous; kept for rollback |

No warranty. It moves your files; test it on a throwaway torrent first.
