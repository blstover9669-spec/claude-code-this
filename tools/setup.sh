#!/bin/bash
# Puts everything that builds and tests the game on a fresh Linux computer
# (Ubuntu), in /opt/qtools: Godot 4.4.1 with its export templates, JDK 17, the
# Android SDK. What's there already is left alone. Needs the internet, about
# 5 GB, and a few minutes. The signing key isn't in here (see tools/build_apk.sh).
#   tools/setup.sh
set -uo pipefail
Q=/opt/qtools; V=4.4.1; mkdir -p "$Q/dl"; cd "$Q/dl"
get() { [ -s "$2" ] || { curl -fsSL --retry 4 -o "$2.part" "$1" && mv "$2.part" "$2"; } || { echo "setup: couldn't get $1"; return 1; }; }
godot() {
  [ -x "$Q/godot" ] || { get "https://github.com/godotengine/godot/releases/download/$V-stable/Godot_v$V-stable_linux.x86_64.zip" godot.zip \
    && unzip -q -o godot.zip && mv "Godot_v$V-stable_linux.x86_64" "$Q/godot" && chmod +x "$Q/godot" && rm godot.zip; }
  echo "setup: $("$Q/godot" --version 2>/dev/null)"
}
templates() {
  local t="$HOME/.local/share/godot/export_templates/$V.stable"
  [ -s "$t/android_source.zip" ] || { mkdir -p "$t"; get "https://github.com/godotengine/godot/releases/download/$V-stable/Godot_v$V-stable_export_templates.tpz" templates.tpz \
    && unzip -q -o -j templates.tpz 'templates/android_*' 'templates/linux_*x86_64*' 'templates/windows_*x86_64*' 'templates/version.txt' -d "$t" && rm templates.tpz; }
  echo "setup: templates: $(ls "$t" | wc -l) files"
}
jdk() {
  # (a real JDK 17: Godot's Gradle build doesn't take a newer one)
  local j=/usr/lib/jvm/java-17-openjdk-amd64
  [ -x "$j/bin/keytool" ] || { get "https://api.adoptium.net/v3/binary/latest/17/ga/linux/x64/jdk/hotspot/normal/eclipse" jdk17.tgz \
    && mkdir -p "$j" && tar -xzf jdk17.tgz -C "$j" --strip-components=1 && rm jdk17.tgz; }
  echo "setup: $("$j/bin/java" -version 2>&1 | grep -m1 version)"
}
android() {
  local s="$Q/android-sdk"; export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
  [ -x "$s/cmdline-tools/latest/bin/sdkmanager" ] || { mkdir -p "$s/cmdline-tools"; get https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip cmd.zip \
    && unzip -q -o cmd.zip -d "$s/cmdline-tools" && rm -rf "$s/cmdline-tools/latest" && mv "$s/cmdline-tools/cmdline-tools" "$s/cmdline-tools/latest" && rm cmd.zip; }
  local want=(platform-tools "build-tools;34.0.0" "platforms;android-34" "ndk;23.2.8568313")
  [ -d "$s/ndk/23.2.8568313" ] && [ -x "$s/build-tools/34.0.0/apksigner" ] && [ -d "$s/platforms/android-34" ] || {
    yes 2>/dev/null | "$s/cmdline-tools/latest/bin/sdkmanager" --sdk_root="$s" --licenses > /dev/null 2>&1
    "$s/cmdline-tools/latest/bin/sdkmanager" --sdk_root="$s" "${want[@]}" > "$Q/dl/sdk.txt" 2>&1; }
  echo "setup: android: $(ls "$s/build-tools" "$s/platforms" "$s/ndk" 2>/dev/null | tr '\n' ' ')"
}
godot & templates & (jdk && android) & wait
echo "setup: done"
