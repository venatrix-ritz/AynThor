#!/bin/bash
# setup.sh SERIAL FILES BACKUP: puts Eden Duo next to Eden, with Eden's keys, firmware, settings and saves copied over.
# FILES holds EdenDuo-*.apk and the <title id>-*.dsmod.zip companions. Eden itself is only read.
set -e
export MSYS_NO_PATHCONV=1
S=$1; F=$2; B=$3; A="adb -s $S"
OLD=/sdcard/Android/data/com.miHoYo.Yuanshen/files; NEW=/sdcard/Android/data/dev.igawa6.edenduo/files
[ -e "$B" ] && { echo "$B already exists"; exit 1; }
mkdir -p "$B"
$A pull $OLD/nand/user/save "$B/save" | tail -1
$A pull $OLD/config "$B/config" | tail -1
if $A shell "ls $NEW/nand/user/save/*/*/ 2>/dev/null" | grep -q .; then echo "Eden Duo already has saves, nothing copied"; exit 1; fi
$A install -r "$F"/EdenDuo-*.apk
$A shell "am force-stop com.miHoYo.Yuanshen; am force-stop dev.igawa6.edenduo; mkdir -p $NEW; for d in keys nand config gpu_drivers load; do cp -r $OLD/\$d $NEW/; done"
# The driver path in the settings names Eden's own folder.
$A shell "sed -i 's#Android/data/com.miHoYo.Yuanshen/#Android/data/dev.igawa6.edenduo/#g' $NEW/config/config.ini; grep -c com.miHoYo.Yuanshen $NEW/config/config.ini || true"
T=$(mktemp -d)
for z in "$F"/*.dsmod.zip; do
    n=$(basename "$z" .dsmod.zip); id=${n%%-*}
    mkdir -p "$T/$id/${n#*-}"; unzip -q "$z" -d "$T/$id/${n#*-}"
    $A shell "mkdir -p $NEW/load/$id"
    $A push "$T/$id/${n#*-}" "$NEW/load/$id/" | tail -1
done
rm -r "$T"
for d in keys nand load; do echo "$d: $($A shell "find $OLD/$d -type f | wc -l") files in Eden, $($A shell "find $NEW/$d -type f | wc -l") in Eden Duo"; done
