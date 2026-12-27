# Linux drive for Thor Android

Shows the whole Armada partition inside stock Android as its own drive, named "Linux" next to the memory card. Both systems use the same files; nothing is repartitioned.

Android's kernel has no btrfs, so `lklfuse` from the [Linux Kernel Library](https://github.com/lkl/linux) runs Linux 6.18's own btrfs code in user space and hands the files to Android through FUSE. Android also lists only drives it mounted itself, so it gets a small stand-in drive (its built-in 512 MB virtual disk) and the partition is mounted over it.

## Files
| File | What it does |
|---|---|
| `build.sh` | builds the static ARM64 `lklfuse` from a pinned commit plus the patch |
| `lklfuse.patch` | see below |
| `linuxshare.sh` | `start`, `stop`, `watch` (opens at boot, closes before power-off), `folders` (shows game folders inside apps) |
| `linuxshare-boot.sh` | goes in `/data/adb/service.d/`, starts `watch` |
| `droiddeck-links.sh` | gives DroidDeck Armada's Windows Steam games without a second copy |

## What the patch changes
- **Flush reaches the disk.** Upstream never offers `VIRTIO_BLK_F_FLUSH`, so btrfs sends no barriers and a power cut could leave Armada's root filesystem damaged. The patch offers it and accepts flush requests, which have no data buffer.
- **`fsuid=` and `fsgid=`.** File access runs as Armada's user (1000), so Android cannot change system files on the disk and new files belong to `armada`.
- **Clock that runs through sleep.** `CLOCK_BOOTTIME` instead of `CLOCK_MONOTONIC`, so files made after the Thor slept get the right date.
- **Sync before unmount.** With a file still open the unmount fails, and halting then dropped the last seconds of writes.

## Install on the Thor (root)
1. `/data/adb/linuxshare/`: `lklfuse` (700) and `linuxshare.sh`.
2. `/data/adb/service.d/linuxshare.sh`: a copy of `linuxshare-boot.sh` (755).
3. `/data/adb/magisk/busybox` must exist, or Magisk skips every boot script. It is `lib/arm64-v8a/libbusybox.so` in the Magisk APK of the installed version.
4. Make the stand-in drive once. Nothing may be writing to the memory card: these commands reset all storage, and a busy card makes Android restart itself.

       sm set-virtual-disk true
       sm list-disks                    # shows disk:7,0
       sm partition disk:7,0 public
       sm unmount public:7,1
       mkfs.exfat -L Linux /dev/block/vold/public:7,1
       sm mount public:7,1

The drive is then `/storage/<ID>`, with `home`, `root` and `var` in it. Armada's home is `/storage/<ID>/home/armada`.

## Game folders
Android's own storage is small, so games can stay on the Linux drive, in Armada's own Steam folder too, and still appear as an app's own files. List them in `/data/adb/linuxshare/folders`, one per line, then run `linuxshare.sh folders`:

    <folder on the partition>|<app>|<folder in the app's files, or /folder in Android's storage>
    home/armada/.local/share/Steam/steamapps/common/Dead Space 2|com.somjs.ds2.android|game
    home/armada/.local/share/Steam/steamapps/common/Mewgenics|io.github.espi0207.mewdroidduo|/Android/obb/io.github.espi0207.mewdroidduo

The third part cannot hold spaces. Android treats the folder as the app's own: removing the app or clearing its data can delete the game files on the Linux drive too.

## DroidDeck
`droiddeck-links.sh /storage/<ID>` makes a Steam library in `~/DroidDeck`, where every file is a link to Armada's Steam folder. In DroidDeck add that folder under Steam options > Library > Add library. Saves stay separate, and an update or uninstall in DroidDeck changes only the links; a game that writes into one of its own existing files still writes to Armada's. Games that Armada has as Linux builds are left out, because DroidDeck's Steam would fetch the Windows build. DroidDeck updates a linked game only when it starts it, because an update puts real files in place of the links. Run the script again after Armada or DroidDeck updated games: it puts the links back and keeps added mod files.

Log: `/data/adb/linuxshare/log`. Remove: run `linuxshare.sh stop`, then delete the two paths above, and turn the stand-in drive off with `sm set-virtual-disk false`.

## Tested 2026-12-27 on one Thor
Checked with `btrfs check --readonly` (6.17.1), no errors each time: the real partition before and after a 1 GB plus 1,500-file load closed with a file still being written, and a scratch image after the driver was killed mid-write. A real restart into Armada and back: Armada mounted the partition without a repair step and `btrfs device stats` showed no errors, and Android opened the drive and all app folders by itself 14 seconds after the start-up job began. Not tested yet: starting a game through the DroidDeck links.

## Limits
- Reads run at about 140 MB/s with one reader; several at once share less than that. The driver uses about 530 MB of memory and runs on cores 3 to 7.
- Apps can probably read the drive without the storage permission, because the mount sits on top of Android's own check. That includes Armada's sign-ins and SSH keys in its home folder, so install only apps you trust.
- System files that belong to root can be read but not changed. Android does not index the drive, so gallery apps show nothing from it.
- When Android restarts its system without a full reboot, it sets everything in `/data/adb` to mode 660. `linuxshare.sh` puts the modes back.
- Only one `lklfuse` may have the partition open at a time.
- An Android update that replaces `init_boot` removes root, and with it the drive.
- Files made from Android carry no SELinux label on the Armada side.
