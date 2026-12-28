# Task: Migrate "Works - UNDA" off the FUSE mount to a real local folder

You are running on the PC. This machine has the same rclone/systemd-user Google
Drive setup as the user's laptop (remote name `gdrive`, mount at `~/GoogleDrive`
via `rclone-mount.service`, bisync via `gdrive-do-sync.sh` on a timer). The
laptop was already migrated on 2026-07-03; this document tells you how to do
the same thing here. Verify the setup with the commands in Step 0 before proceeding.

## Why

`~/GoogleDrive` is a FUSE mount (`rclone mount`), not real local storage.
Files are fetched on demand and cached under `--vfs-cache-mode full` with a
5 GB cache cap. If `Works - UNDA` is larger than 5 GB, files that fall out of
the cache must be fetched over the network when opened, which delays access.
Give `Works - UNDA` a local directory outside the FUSE mount and point
the existing bisync at it. The mount and the rest of Drive keep their current setup.

## Migration constraints

- Keep the remote name `gdrive`. Both
  `gdrive-do-sync.sh` and `gdrive-refresh.sh` hardcode it.
- Leave `gdrive-refresh.sh` and `rclone-mount.service` in place. They manage the
  FUSE mount for the rest of Drive and are unaffected by this change.
- Keep the `--resync` step (Step 5). It is required the first time
  bisync runs with a new pair of local and remote paths, per this project's
  known rclone constraints.
- Do not delete anything on the `gdrive:` remote at any point. Every step here
  only creates/reads local files or reconfigures local scripts/services.

## Step 0. Verify assumptions before changing anything

Read the output of these commands to check whether this machine matches the laptop.

```bash
rclone listremotes                                   # must include "gdrive:"
systemctl --user list-timers | grep gdrive           # confirm gdrive-sync.timer exists
cat ~/gdrive-do-sync.sh                               # find current LOCAL= path
cat ~/.config/systemd/user/gdrive-sync.service        # check for After=/Requires= rclone-mount.service
rclone size gdrive:"Works - UNDA"                     # actual size/object count on this account
df -h ~                                               # confirm enough free disk space for that size
```

If `gdrive-sync.timer` is missing, stop and tell the user. The sync topology
differs from the laptop and steps 1/7
won't apply as written.

## Step 1. Pause the sync timer

```bash
systemctl --user stop gdrive-sync.timer
```

## Step 2. Create the local folder

Sibling to `~/GoogleDrive`, not inside it.

```bash
mkdir -p ~/"Works - UNDA"
```

## Step 3. Seed the folder with a full copy from Drive

Run this one-time download in the background and poll it.
It can take a long time.

```bash
rclone copy gdrive:"Works - UNDA" ~/"Works - UNDA" \
    --progress --stats-one-line --stats 10s
```

Throughput can vary from multiple MiB/s to tens of KiB/s,
and the estimated finish time can vary
from minutes to several days. Drive requires an API round-trip per file.
Because most files are small, the file count affects the duration more than
the total size. On the laptop, 14.4 GB across 4,064 files took ~2 hours.

Check for an rclone error before concluding that Drive is throttling the copy.

```bash
grep -o "userRateLimitExceeded" /path/to/copy.log
```

A raw grep for `403` or `rate limit` will false-positive on ordinary numbers
in the progress stream (e.g. "5.403 MiB/s"). Only `userRateLimitExceeded` or an
explicit `ERROR` line from rclone means something is actually wrong.

When it finishes, confirm before moving on:

```bash
du -sh ~/"Works - UNDA"
find ~/"Works - UNDA" -type f | wc -l
```

The file count and approximate size should match the `rclone size` output
from Step 0.

## Step 4. Repoint the sync script

In `~/gdrive-do-sync.sh`, update only the `LOCAL` line.
Keep the remote, excludes, and flags as they are.

```bash
# before
LOCAL="/home/<user>/GoogleDrive/Works - UNDA"
# after
LOCAL="/home/<user>/Works - UNDA"
```

Use `$HOME` resolved to the actual path on this machine, not a literal copy of
the laptop's username.

## Step 5. Decouple the sync service from the mount

Edit `~/.config/systemd/user/gdrive-sync.service`. Remove the mount
dependency because the local folder works independently of FUSE.

```ini
[Unit]
Description=Rclone Google Drive Bisync (Works - UNDA)
# delete these two lines if present:
# After=rclone-mount.service
# Requires=rclone-mount.service

[Service]
Type=oneshot
ExecStart=/home/<user>/gdrive-do-sync.sh
```

If the service file already omits both lines, continue to Step 6.


## Step 6. Establish a fresh bisync baseline

Run this by hand (not via the timer) so you can watch it succeed. Substitute
the real local path from Step 2.

```bash
rclone bisync "/home/<user>/Works - UNDA" gdrive:"Works - UNDA" \
    --resync --resilient --remove-empty-dirs \
    --exclude "**/.~lock.*#" \
    --log-file /tmp/rclone-bisync.log --log-level INFO
```

Tail the log until it ends in `Bisync successful`. Expect "nothing to
transfer" in both directions, since Step 3 already seeded an exact copy. If it
reports actual transfers or errors, stop and investigate before proceeding.
Do not restart the timer on top of a failed resync.

## Step 7. Reload and resume

```bash
systemctl --user daemon-reload
systemctl --user start gdrive-sync.timer
```

The timer's `OnActiveSec=1min` (check the actual value in
`gdrive-sync.timer` on this machine) means a real sync cycle fires almost
immediately after this. Wait for it, then re-check
`/tmp/rclone-bisync.log` for a second clean `Bisync successful` (or "No
changes found") to confirm the *ongoing*, non-resync sync path works.

## Verification checklist

- [ ] `ls -la ~/"Works - UNDA"` shows local files with non-zero sizes.
- [ ] `du -sh ~/"Works - UNDA"` matches the remote size from Step 0.
- [ ] Files open immediately without a network fetch.
- [ ] `systemctl --user status rclone-mount.service gdrive-sync.timer gdrive-sync.service` shows a healthy mount, an active timer, and a clean last run.
- [ ] `/tmp/rclone-bisync.log` ends in `Bisync successful`, no errors, for both the resync run and the first automatic timer cycle.
- [ ] `~/GoogleDrive/Works - UNDA` still shows the same Drive content. Use `~/Works - UNDA` as the working directory.

## If something goes wrong

Drive remains the source of truth throughout these steps.
Rollback affects only the local setup.

1. Revert the `LOCAL=` line in `gdrive-do-sync.sh` and restore the
   `After=`/`Requires=` lines in `gdrive-sync.service` (from Step 0's captured
   `cat` output).
2. `systemctl --user daemon-reload && systemctl --user start gdrive-sync.timer`
   to resume the original FUSE-backed sync.
3. Delete the local copy at `~/"Works - UNDA"`.

## When done

Report back: final file count and size in `~/"Works - UNDA"`, confirmation the
timer is active with a clean last run, and anything that differed from this
runbook (e.g. a different timer interval, a missing `Requires=` line, a
different remote folder size) so the record stays accurate for next time.
