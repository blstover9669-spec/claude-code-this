#!/usr/bin/env bash
# Cross-compiles the SteamVR (Windows x64, OpenXR + OpenGL) build from Linux with MinGW-w64.
# Output: build-pc/marPhysics1-SteamVR/ (marPhysics1.exe + openxr_loader.dll)
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=build-pc/marPhysics1-SteamVR
mkdir -p "$OUT"
x86_64-w64-mingw32-g++ -O2 -std=c++17 -mwindows \
  -static -static-libgcc -static-libstdc++ \
  -Ithird_party/openxr/include \
  app/src/main/cpp/main.cpp \
  third_party/openxr/win64/openxr_loader.dll \
  -lopengl32 -lgdi32 -luser32 \
  -o "$OUT/marPhysics1.exe"
cp third_party/openxr/win64/openxr_loader.dll "$OUT/"
echo "Built $OUT/marPhysics1.exe"
