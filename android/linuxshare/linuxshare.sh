#!/system/bin/sh
# Shows the whole Armada partition to Android as its own drive. Usage: linuxshare.sh start|stop|watch|folders
# Android only lists drives that vold mounts, so vold gets a small stand-in drive (sm set-virtual-disk) and the partition is mounted over it.
D=/data/adb/linuxshare; B=$(readlink -f /dev/block/by-name/ARMADA_ROOT); M=/mnt/linuxshare; E=/mnt/user/0/emulated/0/Android/data; L=$D/log
say(){ echo "$(date '+%F %T') $*" >> $L; }
is_linux(){ [ "$(dd if=$B bs=1 skip=$((65536+64)) count=8 2>/dev/null)" = _BHRfS_M ]; }
drive(){ N=$(sed -n 's,^/dev/block/vold/public:7\,[0-9]* /mnt/media_rw/\([^ ]*\) .*,\1,p' /proc/mounts | head -n 1); A=/mnt/user/0/$N; [ -n "$N" ] && grep -q "^/dev/fuse $A " /proc/mounts; }
off(){ [ -n "$(getprop sys.shutdown.requested)$(getprop sys.powerctl)" ]; }
modes(){ # an Android system restart sets everything in /data/adb to 660, which stops Magisk's boot scripts and the driver
  [ -x $D/lklfuse ] && [ -x /data/adb/magisk/busybox ] && return
  chmod 700 /data/adb $D $D/lklfuse $D/btrfs; chmod 755 /data/adb/magisk /data/adb/magisk/busybox /data/adb/modules /data/adb/post-fs-data.d /data/adb/service.d /data/adb/service.d/*.sh; say "file modes put back"
}
folders(){ # also shows folders of the partition as app folders; $D/folders holds "<folder on the partition>|<app>|<folder in the app's files, or /folder in Android's storage>"
  [ -f $D/folders ] || return 0
  while IFS='|' read -r f p t; do
    U=$(sed -n "s/^$p \([0-9]*\) .*/\1/p" /data/system/packages.list); [ -d "$M/$f" ] && [ -n "$U" ] || continue # also finds apps on the SD card
    case $t in
      /*) T=${E%/Android/data}$t; W=/data/media/0$t; [ -d $W ] || { mkdir -p $W; chown $U:1078 $W; chmod 2770 $W; };;
      *) T=$E/$p/files/$t; W=/data/media/0/Android/data/$p; grep -q " $T " /proc/mounts || { mkdir -p $W/files/$t; chown $U:1078 $W $W/files $W/files/$t; chmod 2770 $W $W/files $W/files/$t; };;
    esac
    grep -q " $T " /proc/mounts || { mount --bind "$M/$f" $T && say "$p shown"; }
  done < $D/folders
}
show(){ grep -q "^lklfuse $M " /proc/mounts && drive && ! grep -q "^lklfuse $A " /proc/mounts && mount --bind $M $A && say "drive $N shown"; }
hide(){ grep -oE "^lklfuse /mnt/user/0/[^ ]+" /proc/mounts | cut -d" " -f2 | sort -u | while read -r m; do umount $m 2>/dev/null || umount -l $m 2>/dev/null; done; }
stop(){
  hide
  P=$(pidof lklfuse) || { blockdev --setro $B; return 0; }
  umount $M 2>/dev/null
  i=0; while pidof lklfuse >/dev/null && [ $i -lt 24 ]; do
    [ $i = 6 ] && kill -TERM $P # a file is still open somewhere: the driver then closes the disk itself
    sleep 0.25; i=$((i+1)); done
  umount -l $M 2>/dev/null
  pidof lklfuse >/dev/null && { say "stop: still busy"; return 1; }
  blockdev --setro $B; say "closed"
}
start(){
  pidof lklfuse >/dev/null && return 0
  modes; tail -n 200 $L > $L.t 2>/dev/null && mv $L.t $L
  grep -q "^$B " /proc/mounts && { say "already mounted elsewhere"; return 1; }
  is_linux || { say "no Linux partition found"; return 1; }
  mkdir -p $M; blockdev --setrw $B
  renice -n $((0-$(cut -d' ' -f19 /proc/$$/stat))) -p $$ >/dev/null 2>&1 # normal priority, and cores 3 to 7 only: twice the speed of the slow cores
  taskset f8 $D/lklfuse $B $M -s -o "type=btrfs,mb=512,allow_other,uid=1023,gid=1023,umask=0,fsuid=1000,fsgid=1000,lock=$D/lock,opts=subvolid=5\\,commit=5\\,noatime" >> $L 2>&1
  i=0; while ! grep -q " $M " /proc/mounts && [ $i -lt 40 ]; do sleep 0.25; i=$((i+1)); done
  P=$(pidof lklfuse); ls $M/home >/dev/null 2>&1 && [ -n "$P" ] || { say "could not open"; stop; return 1; }
  echo -1000 > /proc/$P/oom_score_adj; say "opened"
}
watch(){ # opens it once the user storage is up, puts it back if Android remounts storage or ends the driver, closes it before power-off
  n=0; while [ $n -lt 5 ]; do
    until [ -d /mnt/user/0/emulated/0/Android ]; do off && return; sleep 2; done
    start; pidof lklfuse >/dev/null || return 1
    while pidof lklfuse >/dev/null; do
      off && { stop; return; }
      show; [ -d $E ] && ! grep -q "^lklfuse $E/" /proc/mounts && folders
      sleep 1
    done
    [ "$(tail -n 1 $L | cut -d" " -f3)" = closed ] && return
    say "driver ended by itself"; hide; umount -l $M 2>/dev/null; blockdev --setro $B; n=$((n+1)); sleep 5
  done
}
case "$1" in start|stop|watch|folders) $1;; esac
