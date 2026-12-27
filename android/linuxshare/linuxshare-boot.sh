#!/system/bin/sh
/system/bin/nsenter -t 1 -m /system/bin/setsid /system/bin/sh /data/adb/linuxshare/linuxshare.sh watch </dev/null >/dev/null 2>&1 &
