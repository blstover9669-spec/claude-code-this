#!/usr/bin/env bash
# Cross-compiles the SteamVR (Windows x64, OpenXR + OpenGL) build from Linux with MinGW-w64.
# Output: build-pc/marPhysics1-SteamVR.exe — one self-contained file (no openxr_loader.dll needed).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build-pc
x86_64-w64-mingw32-g++ -O2 -std=c++17 -mwindows \
  -static -static-libgcc -static-libstdc++ \
  -Ithird_party/openxr/include \
  app/src/main/cpp/main.cpp \
  -lopengl32 -lgdi32 -luser32 -ladvapi32 \
  -o build-pc/marPhysics1-SteamVR.exe
echo "Built build-pc/marPhysics1-SteamVR.exe"
