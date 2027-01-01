#!/bin/bash
# setup.sh SERIAL FILES: installs the companion app and puts the plugin into the port's game folder.
# FILES holds FNVDS.apk and FNVDS.dll. xNVSE comes from the port itself: Files > Mods > Download NVSE.
# adb push cannot write to the Linux drive (chown is refused), so files go through /data/local/tmp.
set -eo pipefail
export MSYS_NO_PATHCONV=1
S=$1; F=$2; A="adb -s $S"
G=$($A shell 'for r in /storage/*/home/armada/Shared/AndroidGames /sdcard/Shared/AndroidGames /sdcard; do for n in "Fallout New Vegas" FalloutNV; do [ -e "$r/$n/FalloutNV.exe" ] && echo "$r/$n" && exit; done; done' | tr -d '\r')
[ -n "$G" ] || { echo "No Fallout: New Vegas folder found"; exit 1; }
echo "game: $G"
$A install -r "$F/FNVDS.apk"
$A shell appops set com.fnvds.companion MANAGE_EXTERNAL_STORAGE allow
$A shell "mkdir -p '$G/Data/NVSE/Plugins' '$G/FNVDS'"
$A push "$F/FNVDS.dll" /data/local/tmp/FNVDS.dll | tail -1
$A shell "cp /data/local/tmp/FNVDS.dll '$G/Data/NVSE/Plugins/FNVDS.dll' && rm /data/local/tmp/FNVDS.dll"
$A shell "ls -la '$G/Data/NVSE/Plugins'; ls '$G' | grep -i nvse || echo 'xNVSE is missing: in the port, Files > Mods > Download NVSE'"
