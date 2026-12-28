#!/bin/bash
# build-app.sh FNVDS_DIR KEYSTORE OUT_DIR: the companion app without Gradle. KEYSTORE has its password in KEYSTORE.pass.
# Needs ANDROID_HOME (build-tools 36.0.0, platform 36) and JAVA_HOME (17).
set -e
A="$1/app/src/main"; K="$2"; O="$3"; W="$O/app"; BT="$ANDROID_HOME/build-tools/36.0.0"; AJ="$ANDROID_HOME/platforms/android-36/android.jar"; J="$JAVA_HOME/bin"
rm -rf $W; mkdir -p $W/gen/com/fnvds/companion $W/cls $W/dex
sed 's#<manifest #<manifest package="com.fnvds.companion" #' $A/AndroidManifest.xml > $W/AndroidManifest.xml
echo 'package com.fnvds.companion; final class BuildConfig { static final boolean DEBUG=false; static final String APPLICATION_ID="com.fnvds.companion"; static final String VERSION_NAME="1.0.0"; static final int VERSION_CODE=109; }' > $W/gen/com/fnvds/companion/BuildConfig.java
$BT/aapt2.exe compile --dir $A/res -o $W/res.zip
$BT/aapt2.exe link -o $W/a.apk -I $AJ --manifest $W/AndroidManifest.xml --java $W/gen --min-sdk-version 26 --target-sdk-version 33 --version-code 110 --version-name 1.0.0-android $([ -d $A/assets ] && echo -A $A/assets) $W/res.zip
"$J/javac" -encoding UTF-8 -source 17 -target 17 -nowarn -cp $AJ -d $W/cls $(find $A/java $W/gen -name '*.java') 2>&1 | grep -v "^warning\|^Note\|^1 warning" || true
"$J/java" -cp $BT/lib/d8.jar com.android.tools.r8.D8 --lib $AJ --min-api 26 --output $W/dex $(find $W/cls -name '*.class' | sed 's/.*/&/')
python -I -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1],'a',zipfile.ZIP_DEFLATED).write(sys.argv[2],'classes.dex')" $W/a.apk $W/dex/classes.dex
$BT/zipalign.exe -f 4 $W/a.apk $W/b.apk; ls -la $W/*.apk
"$J/java" -jar $BT/lib/apksigner.jar sign --ks $K --ks-pass file:$K.pass --out $O/FNVDS.apk $W/b.apk && "$J/java" -jar $BT/lib/apksigner.jar verify $O/FNVDS.apk && ls -la $O/FNVDS.apk
