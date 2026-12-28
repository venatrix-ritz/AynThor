#!/bin/bash
# setup.sh SERIAL FILES: installs the companion app and puts the plugin into the port's Skyrim folder.
# FILES holds SkyrimDS.apk and SkyrimDS.dll. SKSE must be on in the port (Mods page).
set -e
export MSYS_NO_PATHCONV=1
S=$1; F=$2; A="adb -s $S"
G=$($A shell 'for r in /storage/*/home/armada/Shared/AndroidGames /sdcard/Shared/AndroidGames /sdcard; do for n in Skyrim "The Elder Scrolls V Skyrim"; do [ -e "$r/$n/TESV.exe" ] && echo "$r/$n" && exit; done; done' | tr -d '\r')
[ -n "$G" ] || { echo "No Skyrim folder found"; exit 1; }
echo "game: $G"
$A install -r "$F/SkyrimDS.apk"
$A shell appops set kathaus.skyrimds MANAGE_EXTERNAL_STORAGE allow
$A shell "mkdir -p '$G/Data/SKSE/Plugins' '$G/SkyrimDS'"
$A push "$F/SkyrimDS.dll" "$G/Data/SKSE/Plugins/SkyrimDS.dll" | tail -1
$A shell "ls -la '$G/Data/SKSE/Plugins'; ls '$G' | grep -i skse || echo 'SKSE is missing: turn it on in the port (Mods page)'"
