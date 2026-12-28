#!/bin/bash
# make.sh OUTDIR : builds the Android side of SansasOS into OUTDIR (core.dex, framework.dex, framework2.dex, framework-res.apk).
# Android's framework classes come from Robolectric's build of AOSP 6.0.1 (Apache 2.0); R8 is Google's compiler.
set -e; H=$(cd "$(dirname "$0")" && pwd); mkdir -p "$1"; OUT=$(cd "$1" && pwd); W=${FW_WORK:-$H/../build/fw}; mkdir -p $W; W=$(cd $W && pwd); D=${FW_DL:-$W/dl}; mkdir -p $D; unset JAVA_TOOL_OPTIONS _JAVA_OPTIONS
get() { [ -f "$D/$1" ] || { echo "  GET  $1"; curl -fsSL --retry 4 -o "$D/$1.part" "$2"; mv "$D/$1.part" "$D/$1"; }; echo "$3  $D/$1" | sha256sum -c --quiet || { echo "wrong checksum: $D/$1"; exit 1; }; }
get android-all.jar https://repo1.maven.org/maven2/org/robolectric/android-all/6.0.1_r3-robolectric-r1/android-all-6.0.1_r3-robolectric-r1.jar a2d84271c5f033b1d082741a02f37a2d043120c0c09e5854e97ece9c3bb11d31
get r8.jar https://dl.google.com/android/maven2/com/android/tools/r8/9.7.0-alpha04/r8-9.7.0-alpha04.jar 68c5da348b57769f0b4e8039336653a1c727cda5b82e78bce0a27ca70cf0eefb
newer() { local t=$1; shift; [ ! -f $t ] || [ -n "$(find "$@" -newer $t -type f | head -1)" ]; }
if newer $W/pub.jar $H/pick.py $H/publicize.py; then echo "  PICK framework classes"; python3 $H/pick.py $D/android-all.jar $W/in.jar >/dev/null; python3 $H/publicize.py $W/in.jar $W/pub.jar; fi
if newer $W/core/core.dex $H/src $H/aosp $H/patch.py $H/build.sh $W/pub.jar; then echo "  JAVA core and services"; BASE=$W/pub.jar R8JAR=$D/r8.jar $H/build.sh $W/core > $W/core.log 2>&1 || { cat $W/core.log; exit 1; }; grep -q " error" $W/core.log && { cat $W/core.log; rm -f $W/core/core.dex; exit 1; }; touch $W/core/core.dex; fi
if newer $W/framework/classes.dex $W/in.jar $H/keep.pro; then
    echo "  R8   framework (about a minute)"; (cd $W/core/cls && jar cf $W/corelang.jar java/lang); mkdir -p $W/framework; java -Xmx${FW_HEAP:-4g} -cp $D/r8.jar com.android.tools.r8.R8 --release --dex --min-api 23 --android-platform-build --lib $W/corelang.jar --pg-conf $H/keep.pro --output $W/fw.zip $W/in.jar > $W/r8.log 2>&1 || { grep -v -i -E "^(missing|warning)" $W/r8.log | tail -20; exit 1; }
    unzip -o -q $W/fw.zip -d $W/framework; touch $W/framework/classes.dex; fi
if newer $W/framework-res.apk $H/mkres.py; then echo "  RES  framework resources"; python3 $H/mkres.py $D/android-all.jar $W/framework-res.apk > /dev/null; fi
put() { cmp -s $1 $OUT/$2 || cp $1 $OUT/$2; }; put $W/core/core.dex core.dex; put $W/framework/classes.dex framework.dex; put $W/framework/classes2.dex framework2.dex; put $W/framework-res.apk framework-res.apk
