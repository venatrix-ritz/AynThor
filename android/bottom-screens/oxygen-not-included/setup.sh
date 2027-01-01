#!/bin/bash
# setup.sh SERIAL FILES: installs the companion app and puts the mod's zip where OxyDroid can pick it.
# FILES holds ONICompanion-oxydroid.apk and OniCompanionLink-oxydroid.zip.
set -e
export MSYS_NO_PATHCONV=1
S=$1; F=$2; A="adb -s $S"
$A install -r "$F/ONICompanion-oxydroid.apk"
$A shell appops set com.oxydroid MANAGE_EXTERNAL_STORAGE allow
$A shell mkdir -p /sdcard/ONICompanion
$A push "$F/OniCompanionLink-oxydroid.zip" /sdcard/Download/ | tail -1
echo "Then: OxyDroid > Mods > Install mods from a zip, and in the companion: This device > OxyDroid > folder ONICompanion"
