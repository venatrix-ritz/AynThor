# Linux share for Thor Android

Shows one folder of the Armada disk, `~/Shared` (`/var/home/armada/Shared`), inside stock Android as `/sdcard/Linux`. Both systems use the same files; nothing is repartitioned.

Android's kernel has no btrfs, so `lklfuse` from the [Linux Kernel Library](https://github.com/lkl/linux) runs Linux 6.18's own btrfs code in user space and hands the folder to Android through FUSE.

## Files
| File | What it does |
|---|---|
| `build.sh` | builds the static ARM64 `lklfuse` from a pinned commit plus the patch |
| `lklfuse.patch` | see below |
| `linuxshare.sh` | `start`, `stop`, `watch` (opens at boot, closes before power-off), `folders` (shows game folders inside apps) |
| `linuxshare-boot.sh` | goes in `/data/adb/service.d/`, starts `watch` |

## What the patch changes
- **Flush reaches the disk.** Upstream never offers `VIRTIO_BLK_F_FLUSH`, so btrfs sends no barriers and a power cut could leave Armada's root filesystem damaged. The patch offers it and accepts flush requests, which have no data buffer.
- **`fsuid=` and `fsgid=`.** File access runs as Armada's user (1000), so Android cannot change system files on the disk and new files belong to `armada`.
- **Clock that runs through sleep.** `CLOCK_BOOTTIME` instead of `CLOCK_MONOTONIC`, so files made after the Thor slept get the right date.
- **Sync before unmount.** With a file still open the unmount fails, and halting then dropped the last seconds of writes.

## Install on the Thor (root)
1. `/data/adb/linuxshare/`: `lklfuse` (700) and `linuxshare.sh`.
2. `/data/adb/service.d/linuxshare.sh`: a copy of `linuxshare-boot.sh` (755).
3. `/data/adb/magisk/busybox` must exist, or Magisk skips every boot script. It is `lib/arm64-v8a/libbusybox.so` in the Magisk APK of the installed version.
4. `~/Shared` must exist on the Armada side and belong to uid 1000.

## Game folders
Android's own storage is small, so big games can stay in the share and still appear as an app's own files. List them in `/data/adb/linuxshare/folders`, one per line, then run `linuxshare.sh folders`:

    <folder in the share>|<app>|<folder in the app's files>
    AndroidGames/Dishonored|ch.plum.dishonoredrecomp|Dishonored

The third part cannot hold spaces. Android treats the folder as the app's own: removing the app or clearing its data can delete the game files in the share too.

Log: `/data/adb/linuxshare/log`. Remove: run `linuxshare.sh stop`, then delete the two paths above.

## Tested 2026-12-27 on one Thor
Checked with `btrfs check --readonly` (6.17.1), no errors each time: the real partition before and after a 1 GB plus 1,500-file load closed with a file still being written, and a scratch image after the driver was killed mid-write. Not tested yet: opening by itself after a real restart, and the folder seen from inside Armada.

## Limits
- Reads run at about 140 MB/s, and the driver uses about 530 MB of memory.
- Apps can probably read the folder without the storage permission, because the mount sits on top of Android's own check. Keep keys and passwords out of it.
- Only one `lklfuse` may have the partition open at a time.
- An Android update that replaces `init_boot` removes root, and with it the share.
- Files made from Android carry no SELinux label on the Armada side.
