#!/bin/bash
# setup.sh SERIAL FILES: installs the companion app and puts the plugin into the port's Skyrim folder.
# FILES holds SkyrimDS.apk and SkyrimDS.dll. SKSE must be on in the port (Mods page).
# adb push cannot write to the Linux drive (chown is refused), so files go through /data/local/tmp.
set -eo pipefail
export MSYS_NO_PATHCONV=1
S=$1; F=$2; A="adb -s $S"
G=$($A shell 'for r in /storage/*/home/armada/Shared/AndroidGames /sdcard/Shared/AndroidGames /sdcard; do for n in Skyrim "The Elder Scrolls V Skyrim"; do [ -e "$r/$n/TESV.exe" ] && echo "$r/$n" && exit; done; done' | tr -d '\r')
[ -n "$G" ] || { echo "No Skyrim folder found"; exit 1; }
echo "game: $G"
$A shell "[ ! -L '$G/Data' ]" || { echo "Data is a link to another copy of the game: make it a folder of links first, or the plugin lands there"; exit 1; }
$A install -r "$F/SkyrimDS.apk"
$A shell appops set kathaus.skyrimds MANAGE_EXTERNAL_STORAGE allow
$A shell "mkdir -p '$G/Data/SKSE/Plugins' '$G/SkyrimDS'"
$A push "$F/SkyrimDS.dll" /data/local/tmp/SkyrimDS.dll | tail -1
$A shell "cp /data/local/tmp/SkyrimDS.dll '$G/Data/SKSE/Plugins/SkyrimDS.dll' && rm /data/local/tmp/SkyrimDS.dll"
$A shell "ls -la '$G/Data/SKSE/Plugins'; ls '$G' | grep -i skse || echo 'SKSE is missing: turn it on in the port (Mods page)'"
