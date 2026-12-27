#!/system/bin/sh
# Shows Armada's ~/Shared folder to Android apps as "Linux". Usage: linuxshare.sh start|stop|watch
D=/data/adb/linuxshare; B=$(readlink -f /dev/block/by-name/ARMADA_ROOT); M=/mnt/linuxshare; V=/data/media/0/Linux; A=/mnt/user/0/emulated/0/Linux; L=$D/log
say(){ echo "$(date '+%F %T') $*" >> $L; }
is_linux(){ [ "$(dd if=$B bs=1 skip=$((65536+64)) count=8 2>/dev/null)" = _BHRfS_M ]; }
stop(){
  umount $A 2>/dev/null || umount -l $A 2>/dev/null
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
  tail -n 200 $L > $L.t 2>/dev/null && mv $L.t $L
  grep -q "^$B " /proc/mounts && { say "already mounted elsewhere"; return 1; }
  is_linux || { say "no Linux partition found"; return 1; }
  mkdir -p $M $V; chown 1023:1023 $V; chmod 2770 $V; blockdev --setrw $B
  $D/lklfuse $B $M -s -o "type=btrfs,mb=512,allow_other,uid=1023,gid=1023,umask=0,modules=subdir,subdir=/armada/Shared,fsuid=1000,fsgid=1000,lock=$D/lock,opts=subvol=home\\,commit=5\\,noatime" >> $L 2>&1
  i=0; while ! grep -q " $M " /proc/mounts && [ $i -lt 40 ]; do sleep 0.25; i=$((i+1)); done
  P=$(pidof lklfuse); ls $M >/dev/null 2>&1 && [ -n "$P" ] || { say "could not open"; stop; return 1; }
  echo -1000 > /proc/$P/oom_score_adj
  mount --bind $M $A && say "opened"
}
watch(){ # opens it once the user storage is up, puts it back if Android remounts storage, closes it before power-off
  until [ -d /mnt/user/0/emulated/0/Android ]; do sleep 2; done
  start; pidof lklfuse >/dev/null || return 1
  while pidof lklfuse >/dev/null; do
    [ -n "$(getprop sys.shutdown.requested)$(getprop sys.powerctl)" ] && { stop; return; }
    grep -q " $A " /proc/mounts || { [ -d $A ] && mount --bind $M $A && say "shown again"; }
    sleep 1
  done
  [ "$(tail -n 1 $L | cut -d" " -f3)" = closed ] && return
  say "driver ended by itself"; umount -l $A $M 2>/dev/null; blockdev --setro $B
}
case "$1" in start|stop|watch) $1;; esac
