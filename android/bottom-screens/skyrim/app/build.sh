#!/bin/bash
# Builds SkyrimDS.apk without Gradle. Needs ANDROID_HOME, JAVA_HOME and a keystore with its password in KEYSTORE.pass.
set -e
cd "$(dirname "$0")"
K=$1; BT=$ANDROID_HOME/build-tools/36.0.0; AJ=$ANDROID_HOME/platforms/android-34/android.jar; J=$JAVA_HOME/bin; W=$(mktemp -d -p "$PWD" build.XXXX)
mkdir -p $W/cls $W/dex
$BT/aapt2 compile --dir res -o $W/res.zip
$BT/aapt2 link -o $W/a.apk -I $AJ --manifest AndroidManifest.xml --min-sdk-version 30 --target-sdk-version 34 --version-code 1 --version-name 1.0 -A assets $W/res.zip
$J/javac -encoding UTF-8 -source 17 -target 17 -nowarn -cp $AJ -d $W/cls src/kathaus/skyrimds/*.java 2>&1 | grep -v "^warning\|^Note\|^1 warning" || true
$J/java -cp $BT/lib/d8.jar com.android.tools.r8.D8 --lib $AJ --min-api 30 --output $W/dex $(find $W/cls -name '*.class')
python -I -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1],'a',zipfile.ZIP_DEFLATED).write(sys.argv[2],'classes.dex')" $W/a.apk $W/dex/classes.dex
$BT/zipalign -f 4 $W/a.apk $W/b.apk
$J/java -jar $BT/lib/apksigner.jar sign --ks "$K" --ks-pass "file:$K.pass" --out ../out/SkyrimDS.apk $W/b.apk
$J/java -jar $BT/lib/apksigner.jar verify --print-certs ../out/SkyrimDS.apk | head -1
