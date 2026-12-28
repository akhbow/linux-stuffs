# Google Drive rclone Sync Setup Report

**Purpose:** This session brought the `gdrive` rclone bisync project (defined in `~/CLAUDE.md`) up from scratch on this laptop (Fedora 44), after a full OS wipe had erased the previous `rclone.conf`. This report exists so the same setup can be replicated cleanly on a new PC without re-discovering the same gotchas.

**Session date:** 2026-07-03

---

## 1. Architecture

Four systemd **user** units + two scripts, all built around one rclone remote named `gdrive`:

| Component | What it does |
|---|---|
| `~/.config/rclone/rclone.conf` (`[gdrive]`, type `drive`) | OAuth-authenticated connection to Google Drive |
| `rclone-mount.service` | FUSE-mounts the whole `gdrive:` remote live at `~/GoogleDrive` |
| `~/gdrive-refresh.sh` | (Re)writes `rclone-mount.service`, clears VFS cache, restarts the mount |
| `~/gdrive-do-sync.sh` | Runs `rclone bisync` between `~/GoogleDrive/Works - UNDA` (the mounted path) and `gdrive:Works - UNDA` |
| `gdrive-sync.service` + `gdrive-sync.timer` | Added in this session to run `gdrive-do-sync.sh` automatically every ~8 minutes |

Bisync uses the live FUSE mount. The mount already provides near-live read/write access to Drive. Periodic bisync reconciles deletions, renames, and cache edge cases.

## 2. Bugs found and fixed this session

These were latent bugs in the existing scripts/config, invisible until an actual fresh bring-up was attempted. **Check for the same issues if these scripts are copied to the new PC as-is:**

1. The `rclone.conf` file contained only `[gdrive]` / `type = drive`. The remote existed, but OAuth had never been completed and there was no token. Running `rclone config reconnect gdrive:` interactively fixed this. The command opens `http://127.0.0.1:53682/auth?state=...`, which must be opened in a browser on the same machine because it redirects to localhost.
   - Answer each reconnect prompt interactively. Piping `yes y` into the wizard answered *"Configure this as a Shared Drive (Team Drive)?"* with `y`, which set `team_drive = y` and caused `rclone lsd` to return `Shared drive not found: y`. Deleting `team_drive` and `root_folder_id` from `rclone.conf` fixed the error. On the new PC, run the reconnect command yourself and answer `n` to the Team Drive prompt because this is a personal "My Drive" folder.

2. I found a leftover hardcoded username in the `LOCAL` path in `gdrive-do-sync.sh`. I sanitized the path in this repo to `$HOME/GoogleDrive/Works - UNDA`. On the new PC, verify that `LOCAL` matches the new PC's `$HOME`.

3. The setup used `fusermount` (fuse2) in two places: the systemd unit's `ExecStop=` line and the force-unmount step in `gdrive-refresh.sh` (`fusermount -uz`). Both were changed to `fusermount3` because Fedora 44 defaults to fuse3. On the new PC, check which binary exists with `which fusermount3`. This depends on the distribution and FUSE version.

4. Create `~/GoogleDrive` with `mkdir -p ~/GoogleDrive` before starting the service. `rclone mount` requires the directory to exist. Without it, `rclone-mount.service` fails with `cannot open: ... no such file or directory` and systemd restarts it until it reports `Start request repeated too quickly`. Neither script creates the directory. When replicating the setup, consider adding a `mkdir -p %h/GoogleDrive` line to `gdrive-refresh.sh`.

## 3. New: periodic sync timer

Added because the sync previously only ran when manually invoked.

**Files created:**
- `~/.config/systemd/user/gdrive-sync.service`:
  ```ini
  [Unit]
  Description=Rclone Google Drive Bisync (Works - UNDA)
  After=rclone-mount.service
  Requires=rclone-mount.service

  [Service]
  Type=oneshot
  ExecStart=$HOME/gdrive-do-sync.sh
  ```
- `~/.config/systemd/user/gdrive-sync.timer` (final working version):
  ```ini
  [Unit]
  Description=Run Rclone Google Drive Bisync every 8 minutes

  [Timer]
  OnActiveSec=1min
  OnUnitActiveSec=8min

  [Install]
  WantedBy=timers.target
  ```
- Enabled with: `systemctl --user daemon-reload && systemctl --user enable --now gdrive-sync.timer`

The first setup used `OnCalendar=*:0/8`. Avoid it when runs take close to the scheduled interval.
- `*:0/8` is a wall-clock grid (`:00,:08,:16,...,:56`) that **resets every hour**, so the gap from `:56` to the next hour's `:00` is only **4 minutes**, not 8.
- Bisync takes ~5-6 minutes for this dataset (~20k+ files and folders listed under "Works - UNDA"), longer than the 4-minute gap.
- One tick arrived while the previous run was active. In this setup, systemd queued the tick and fired it as soon as the unit went idle. The log showed one run ending and the next starting in the same second.

The setup uses `OnActiveSec` and `OnUnitActiveSec` to schedule the next run N minutes after each run starts. This keeps the interval consistent when runs finish within it, including across hour boundaries. Use the same relative timer on the new PC unless the sync is nearly instantaneous.

## 4. Step-by-step replication on the new PC

1. Install `rclone` and confirm fuse3 tooling (`which fusermount3`).
2. Copy `gdrive-do-sync.sh` and `gdrive-refresh.sh` over. **Edit `LOCAL=` in `gdrive-do-sync.sh`** to match the new machine's actual `/home/<user>/GoogleDrive/Works - UNDA`. If the new PC isn't Fedora/fuse3, double check the `fusermount3` calls in `gdrive-refresh.sh` are still correct for that system.
3. Create the `gdrive` remote with that exact name because both scripts hardcode it. Complete OAuth interactively:
   ```
   rclone config create gdrive drive   # or: rclone config
   rclone config reconnect gdrive:
   ```
   Open the printed `http://127.0.0.1:53682/...` link in a browser on that same machine. Answer **No** to any "Shared/Team Drive" prompt unless intentionally using one.
4. `mkdir -p ~/GoogleDrive` (must pre-exist before the mount service starts).
5. Run `~/gdrive-refresh.sh` to write and start `rclone-mount.service`.
6. Verify the mount: `systemctl --user status rclone-mount.service`, `rclone lsd gdrive:`, `ls ~/GoogleDrive`.
7. The first bisync on a new machine needs `--resync` to establish the baseline. Run it manually with the flags in `gdrive-do-sync.sh` plus `--resync`. Check that `ls ~/GoogleDrive/"Works - UNDA"` shows the files and that `/tmp/rclone-bisync.log` shows `Bisync successful`.
8. Set up `gdrive-sync.service` + `gdrive-sync.timer` as in section 3 above (using the relative-timer pattern, not `OnCalendar`).
9. `systemctl --user daemon-reload && systemctl --user enable --now gdrive-sync.timer`.

## 5. Verification checklist (also matches CLAUDE.md's standing instruction)

- Check that `systemctl --user status rclone-mount.service` reports `active (running)` and the same PID persists without a restart loop.
- Check that `rclone lsd gdrive:` lists folders without error.
- Check that `ls ~/GoogleDrive/"Works - UNDA"` shows files.
- Verify that `systemctl --user list-timers` shows a next run for `gdrive-sync.timer` at the expected interval from the last trigger.
- Check `journalctl --user -u gdrive-sync.service` for `Starting` followed by `Finished` on each run, with no overlapping `Starting` lines.
- Check that `tail /tmp/rclone-bisync.log` ends in `Bisync successful`.

## 6. Current live config (as of 2026-07-14, laptop + PC)

- Remote: `gdrive` (type `drive`, personal My Drive, no `team_drive` set)
- Mount: `~/GoogleDrive` via `rclone-mount.service`. The service has been `inactive` and `disabled` on both machines since the `Works - UNDA` migration (see `gdrive-works-unda-migration.md`). On 2026-07-14, the PC had an empty `~/GoogleDrive` with no access to `Works - UNDA` through it, while `rclone lsd gdrive:` still worked against the remote.
- Synced folder: `Works - UNDA`
- Sync cadence: every ~8 minutes via `gdrive-sync.timer` (relative timer)
- Bisync flags: `--exclude "**/.~lock.*#" --resilient --max-lock 30m --remove-empty-dirs --conflict-resolve newer --conflict-loser num` (`--max-lock 15m` added 2026-07-14, see §7)
- `loginctl enable-linger <user>`: enabled on both machines 2026-07-14 (see §7)
- Log: `/tmp/rclone-bisync.log`

## 7. Incident 2026-07-14: stale bisync lock silently blocked all sync for ~12 hours

**Symptom:** changes under `Works - UNDA` (noticed via the `RESEARCH IDEAS` folder specifically) stopped propagating to Drive and to the other machine. Traced via `/tmp/rclone-bisync.log` and `journalctl --user -u gdrive-sync.service`.

Two gaps in the original setup caused the stale lock.
1. `gdrive-do-sync.sh` did not pass `--max-lock` to `rclone bisync`. The default is `0`, so lock files never expire. Rclone encodes "never" as "Expires at 2226-05-26" in the log.
2. KDE logout on the laptop sent SIGTERM to a bisync run. At 8 minutes into the run, `journalctl` showed `org.kde.LogoutPrompt`, then `org.kde.Shutdown`, and then `gdrive-sync.service` exiting with `code=killed, status=15/TERM`. The command `loginctl show-user <user> -p Linger` returned `Linger=no`, so systemd shut down the entire `--user` instance and its units at logout. Rclone could not remove its `.lck` file.

The orphaned lock never expired. It blocked dozens of timer ticks over ~12 hours, including after a reboot, with `prior lock file found`. Sync resumed after manual deletion.

**Fix (applied to both laptop and PC, 2026-07-14):**
- Added `--max-lock 15m` to `gdrive-do-sync.sh` on both machines. Normal runs took ~5-12 minutes for this dataset. After an interrupted run, the lock expires and a later timer tick can resume without a manual `rclone deletefile`.
- `loginctl enable-linger <user>` on both machines, so the user's systemd `--user` instance now survives logout/session-end and an in-flight bisync is no longer killed mid-run by a desktop logout.

**Verification:** manual `~/gdrive-do-sync.sh` runs on both machines completed with `Sinkronisasi selesai dengan sukses`; the lock file's `TimeExpires` now shows a realistic ~15-minute window (confirmed via `lock file renewed for 15m0s` in the log) instead of the year 2226.

The script now uses `--max-lock 30m`.

If the problem returns, inspect the lock with `cat ~/.cache/rclone/bisync/*.lck`. A `TimeExpires` far in the future and no process from `ps -p <the PID field>` indicate a stale lock from before the fix or from a machine without it. Run `rclone deletefile` on the `.lck` path printed in the bisync error, then retry. The `--max-lock` setting should prevent a recurrence.

## 8. Incident 2026-07-28: Missing bisync baseline caused repeated error 7

**Symptom:** `gdrive-sync.timer` fires every 8 min but every run fails with exit code 7; `tail /tmp/rclone-bisync.log` shows `Bisync critical error: cannot find prior Path1 or Path2 listings, likely due to critical error on prior run` repeatedly (started 2026-07-25 16:49, hundreds of failed ticks).

The active baseline files `~/.cache/rclone/bisync/*..gdrive_Works_-_UNDA.path1.lst` and `.path2.lst` were missing. Only `*.lst-old` (last good, 09:07) and `*.lst-err` (failed run, 09:16) remained. A prior critical error left a `-err` listing before the baseline completed. With `--resilient`, recovery still required `--resync`, so each automatic retry failed.

The `--resilient` flag lets a run finish despite transient per-file errors. Rclone requires manual recovery for a missing or corrupt baseline because an automatic resync could mass-delete files if the two sides had diverged.

**Fix (recovery, NOT a code change):** stop the timer, run a one-shot `--resync` with the same flags as `gdrive-do-sync.sh`, confirm `Bisync successful`, then resume the timer and verify the next automatic tick ends clean (`No changes found` / `Bisync successful`). Exact command:
```bash
systemctl --user stop gdrive-sync.timer
/usr/bin/rclone bisync "/home/<user>/Works - UNDA" gdrive:"Works - UNDA" \
    --resync --resilient --max-lock 30m --remove-empty-dirs \
    --exclude "**/.~lock.*#" --conflict-resolve newer --conflict-loser num \
    --log-file /tmp/rclone-bisync.log --log-level INFO
# confirm "Bisync successful" in the log, then:
systemctl --user start gdrive-sync.timer
```
The run ended with `Bisync successful` in 5m18s. The two sides were nearly identical, so it transferred 3 files / 15 KiB. It recreated the `*.path1.lst` and `*.path2.lst` baseline files (595.075 B). The first automatic run after resync reported `No changes found`.

Before resync, compare the results of `du -sh ~/Works\ -\ UNDA` and `find … -type f | wc -l` with `rclone size gdrive:"Works - UNDA"`. This read-only check found 4.193 local files / 15,0 GiB and 4.201 remote objects / 14,8 GiB. Google-native Docs and Sheets account for the ~8-object gap. Drive reports their size as "unknown size". With `--conflict-resolve newer`, `--resync` keeps the newer version in a conflict and does not mass-delete on its own.

No code-level prevention was identified because rclone requires manual recovery from a missing baseline. To detect repeated failures before they last 3 days, the watchdog can grep the last bisync result for `Bisync successful` or `No changes found` and alert if neither appears across N consecutive ticks. Section 9 describes the watchdog added on 2026-07-28.

## 9. Watchdog for stuck bisync (added 2026-07-28)

The watchdog alerts when the condition in §8 persists, so it can be caught before 3 days pass. Recover manually as described in §8 because automatic resync is unsafe when the baseline is missing.

**Files:**
- `~/gdrive-bisync-watchdog.sh` reads the last bisync result from `/tmp/rclone-bisync.log` and alerts at the consecutive failure threshold.
- `~/.config/systemd/user/gdrive-bisync-watchdog.service` runs the script as a oneshot service.
- `~/.config/systemd/user/gdrive-bisync-watchdog.timer` fires every 10 min with `OnActiveSec=1min` and `OnUnitActiveSec=10min`. Like the sync timer in §3, it uses relative timing to avoid uneven intervals at hour boundaries.

**Behavior:**
- The watchdog alerts after 3 consecutive failed runs (≈30 min, compared with the 3 days in §8).
- Alert channel: desktop `notify-send -u critical` + append to `~/.cache/rclone/bisync-watchdog.log` + drops marker file `~/.cache/rclone/bisync-watchdog.ALERT`.
- A clean run (`Bisync successful` / `No changes found`) resets the counter to 0 and clears the alert marker.
- State persisted in `~/.cache/rclone/bisync-watchdog.state` (`COUNTER`, `ALERTED`) so it survives across timer ticks/reboots.

**Enable:**
```bash
chmod +x ~/gdrive-bisync-watchdog.sh
systemctl --user daemon-reload
systemctl --user enable --now gdrive-bisync-watchdog.timer
```

Run `systemctl --user status gdrive-bisync-watchdog.timer` and confirm the timer is active. The sandbox test passed on 2026-07-28. The watchdog alerted on the 3rd simulated failure and reset after a clean run.

**If you get the alert:** do NOT let the watchdog fix it. Follow §8 recovery (`--resync` manually, confirm `Bisync successful`, resume `gdrive-sync.timer`). When the next clean bisync run lands, the watchdog auto-clears.
