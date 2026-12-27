#!/bin/bash
# build.sh ICONS KEYSTORE: one small app per game; each opens the installed Gen1Recomp straight into that game.
# ICONS holds <game>.png; KEYSTORE has its password in KEYSTORE.pass. Needs ANDROID_HOME and JAVA_HOME.
set -e
cd "$(dirname "$0")"
IC=$1; K=$2; BT=$ANDROID_HOME/build-tools/36.0.0; AJ=$ANDROID_HOME/platforms/android-34/android.jar; J=$JAVA_HOME/bin
mkdir -p out
one(){ g=$1; n=$2; w=w/$g; rm -rf $w; mkdir -p $w/res/mipmap-xxxhdpi $w/res/values $w/src $w/cls $w/dex
cp "$IC/$g.png" $w/res/mipmap-xxxhdpi/ic.png
sed "s/@G@/$g/g; s/@N@/$n/g" AndroidManifest.xml > $w/AndroidManifest.xml; sed "s/@G@/$g/g" Open.java > $w/src/Open.java
$BT/aapt2 compile --dir $w/res -o $w/res.zip
$BT/aapt2 link -o $w/a.apk -I $AJ --manifest $w/AndroidManifest.xml --min-sdk-version 26 --target-sdk-version 34 --version-code 1 --version-name 1.0 $w/res.zip
$J/javac -source 11 -target 11 -nowarn -cp $AJ -d $w/cls $w/src/Open.java 2>/dev/null
$J/java -cp $BT/lib/d8.jar com.android.tools.r8.D8 --lib $AJ --min-api 26 --output $w/dex $(find $w/cls -name '*.class')
python -I -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1],'a',zipfile.ZIP_DEFLATED).write(sys.argv[2],'classes.dex')" $w/a.apk $w/dex/classes.dex
$BT/zipalign -f 4 $w/a.apk $w/b.apk
$J/java -jar $BT/lib/apksigner.jar sign --ks "$K" --ks-pass "file:$K.pass" --out "out/Pokemon-$n.apk" $w/b.apk; rm -f "out/Pokemon-$n.apk.idsig"; echo "$n ok"; }
for p in red:Red blue:Blue yellow:Yellow gold:Gold silver:Silver crystal:Crystal ruby:Ruby sapphire:Sapphire emerald:Emerald; do one ${p%%:*} ${p##*:}; done
