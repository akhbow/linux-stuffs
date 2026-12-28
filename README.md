# Linux Stuffs

[![Dr. Dwi Wahyu Prabowo, S.Si., M.Eng. | Fasilkom UNDA](https://img.shields.io/badge/Dr._Dwi_Wahyu_Prabowo%2C_S.Si.%2C_M.Eng.-Fasilkom_UNDA-0B2A4A?labelColor=A31F34)](https://bowo.staff.unda.ac.id) ![Shell](https://img.shields.io/badge/Shell-4EAA25?logo=gnubash&logoColor=white) [![License: MIT](https://img.shields.io/badge/License-MIT-yellow)](LICENSE)

A personal collection of scripts, configurations, and fixes for Linux.

## Project Structure

| Project Name | Description | Link |
| :--- | :--- | :--- |
| CachyOS NTFS Fix | Scripts for NTFS mounting, lock files, and permissions in dual-boot setups on CachyOS and Arch. | [View Project](./cachyos-ntfs-fix) |
| Fedora NTFS Fix | Dual-driver (`ntfs-3g` + `ntfs3`) NTFS mount setup for Fedora (internal + external disks). | [View Project](./fedora-ntfs-fix) |
| GDrive Bisync Sync | Two-way Google Drive sync via `rclone bisync` with systemd timers and a stuck-sync watchdog. | [View Project](./gdrive-bisync-sync) |
| Fastfetch Config | Boxed hardware/software/uptime layout for `fastfetch` (Fedora). | [View Project](./fastfetch-config) |
| Lenovo IdeaPad Battery Profile | `conservation_mode` (~60%) battery limit for Lenovo IdeaPad on Fedora via the `lenovoctl` CLI and a systemd boot service. | [View Project](./lenovo-ideapad-battery-profile) |

---

## How to Use
Each sub-folder contains its own documentation and installation scripts. Navigate to the specific project folder for detailed instructions.

```bash
cd linux-stuffs/cachyos-ntfs-fix
# or
cd linux-stuffs/fedora-ntfs-fix
# or
cd linux-stuffs/gdrive-bisync-sync
# or
cd linux-stuffs/lenovo-ideapad-battery-profile
```

## Prerequisites

- For the CachyOS / Arch-based NTFS fix, install `ntfs-3g` and `bash`.
- For the Fedora NTFS fix, use `ntfs-3g`, `bash`, and `dnf`. Fedora includes the kernel `ntfs3` driver.
- Drive sync requires `rclone` (v1.74+) and `fuse3` on Linux with systemd.
- The Lenovo battery profile uses `bash` and `systemd` on Fedora or other systemd distributions. Sysfs writes require root or sudo.
