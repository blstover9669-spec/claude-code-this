#!/bin/bash
# build.sh NAME : builds apps/apk-src/NAME into apps/apk/NAME.apk with aapt, javac, d8 and apksigner (R8JAR = r8.jar)
set -e; cd "$(dirname "$0")/$1"; A=${ANDROID_JAR:-/usr/lib/android-sdk/platforms/android-23/android.jar}; T=$(mktemp -d); trap 'rm -rf $T' EXIT; unset JAVA_TOOL_OPTIONS _JAVA_OPTIONS
mkdir -p $T/gen $T/cls ../../apk; AS=; [ -d assets ] && AS="-A assets"; aapt package -f -m -J $T/gen -M AndroidManifest.xml -S res $AS -I $A -F $T/a.apk >/dev/null
javac -nowarn -source 8 -target 8 -bootclasspath $A -d $T/cls $(find src $T/gen -name '*.java') 2>&1 | grep -v -E '^(warning|Note|[0-9]+ warn)' || true
java -cp ${R8JAR:?} com.android.tools.r8.D8 --release --min-api 16 --lib $A --output $T $(find $T/cls -name '*.class'); (cd $T && aapt add a.apk classes.dex >/dev/null); zipalign -f 4 $T/a.apk $T/b.apk
K=${KEYSTORE:-$T/debug.jks}; [ -f $K ] || keytool -genkeypair -keystore $K -storepass android -keypass android -alias a -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=SansasOS samples" 2>/dev/null
apksigner sign --ks $K --ks-pass pass:android --v1-signing-enabled true --v2-signing-enabled true --out ../../apk/$1.apk $T/b.apk; rm -f ../../apk/$1.apk.idsig; ls -la ../../apk/$1.apk | awk '{print $NF, $5}'
