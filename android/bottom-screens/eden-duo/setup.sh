#!/bin/bash
# setup.sh SERIAL FILES BACKUP: puts Eden Duo next to Eden, with Eden's keys, firmware, settings and saves copied over.
# FILES holds EdenDuo-*.apk and the <title id>-*.dsmod.zip companions. Eden itself is only read.
set -eo pipefail
export MSYS_NO_PATHCONV=1
S=$1; F=$2; B=$3; A="adb -s $S"
OLD=/sdcard/Android/data/com.miHoYo.Yuanshen/files; NEW=/sdcard/Android/data/dev.igawa6.edenduo/files
[ -e "$B" ] && { echo "$B already exists"; exit 1; }
mkdir -p "$B"
$A pull $OLD/nand/user/save "$B/save" | tail -1
$A pull $OLD/config "$B/config" | tail -1
if $A shell "ls $NEW/nand/user/save/*/*/ 2>/dev/null" | grep -q .; then echo "Eden Duo already has saves, nothing copied"; exit 1; fi
$A install -r "$F"/EdenDuo-*.apk
# Eden Duo has to make its own data folder: one made by adb belongs to the shell and the app may not read it.
$A shell "am force-stop com.miHoYo.Yuanshen; am start -n dev.igawa6.edenduo/org.yuzu.yuzu_emu.ui.main.MainActivity >/dev/null; sleep 6; am force-stop dev.igawa6.edenduo; [ -d $NEW/config ]"
$A shell "mkdir -p $NEW/load; for d in keys nand gpu_drivers load; do [ -z \"\$(ls $OLD/\$d)\" ] || cp -r $OLD/\$d/* $NEW/\$d/; done"
# The driver path in the settings names Eden's own folder.
$A shell "sed 's#Android/data/com.miHoYo.Yuanshen/#Android/data/dev.igawa6.edenduo/#g' $OLD/config/config.ini > /data/local/tmp/eden.ini; cat /data/local/tmp/eden.ini > $NEW/config/config.ini; rm /data/local/tmp/eden.ini"
T=$(cygpath -m "$(mktemp -d)" 2>/dev/null || mktemp -d)
for z in "$F"/*.dsmod.zip; do
    n=$(basename "$z" .dsmod.zip); id=${n%%-*}
    mkdir -p "$T/load/$id/${n#*-}"; unzip -q "$z" -d "$T/load/$id/${n#*-}"
done
$A push "$T/load" /data/local/tmp/edenduo-load | tail -1
$A shell "cp -r /data/local/tmp/edenduo-load/* $NEW/load/; rm -r /data/local/tmp/edenduo-load"
rm -r "$T"
for d in keys nand load; do echo "$d: $($A shell "find $OLD/$d -type f | wc -l") files in Eden, $($A shell "find $NEW/$d -type f | wc -l") in Eden Duo"; done
echo "Then open Eden Duo: Start fresh, Games, pick the Switch folder, Deep scan on (it finds the updates)"
