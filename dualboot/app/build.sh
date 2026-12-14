#!/bin/bash
# Build "Démarrer iOS" without Gradle: aapt2 (manifest, assets), javac, d8, zipalign, apksigner (the debug key).
set -e
SDK=${ANDROID_SDK:-$LOCALAPPDATA/Android/Sdk}
BT=$SDK/build-tools/36.0.0
JAR=$SDK/platforms/android-36/android.jar
KS=${KEYSTORE:-$USERPROFILE/.android/debug.keystore}
cd "$(dirname "$0")"
rm -rf out && mkdir -p out/classes
"$BT/aapt2.exe" link -o out/base.apk --manifest AndroidManifest.xml -I "$JAR" -A assets \
	--min-sdk-version 30 --target-sdk-version 35
javac -nowarn --release 11 -cp "$JAR" -d out/classes $(find src -name '*.java') 2>&1 | grep -v "^warning\|^1 warning\|bootstrap classpath" || true
"$BT/d8.bat" --lib "$JAR" --min-api 30 --output out $(find out/classes -name '*.class')
python - <<PY
import zipfile
z = zipfile.ZipFile("out/base.apk", "a")
z.write("out/classes.dex", "classes.dex")
z.close()
PY
"$BT/zipalign.exe" -f -p 4 out/base.apk out/aligned.apk
"$BT/apksigner.bat" sign --ks "$KS" --ks-pass pass:android --out out/hakios-ios.apk out/aligned.apk
"$BT/apksigner.bat" verify out/hakios-ios.apk && ls -l out/hakios-ios.apk
