# marPhysics 1

An original VR physics sandbox for **Meta Quest** (native APK) and **SteamVR** (Windows PC),
built on OpenXR. Both versions share one source file. It's inspired by physics-sandbox VR games but uses its own name,
art and code. Physics runs on **marPhysics 1**, a custom rigid-body engine written for this game.

## Install: SteamVR (PC)

1. Download `release/marPhysics1-SteamVR.exe`. It's a single file: no `openxr_loader.dll` or anything else needed.
2. Start SteamVR with your headset connected (Index, Vive, Quest via Link/Air Link/Virtual Desktop, WMR, etc.).
3. Once only: SteamVR → Settings → OpenXR → **Set SteamVR as OpenXR Runtime**.
4. Run `marPhysics1-SteamVR.exe`. A desktop window mirrors your left eye. Problems are written to `marPhysics1.log`.

Index: A = walk (mode 2), B = jump, left stick click = switch mode (Index has no menu button).
Vive wands: trackpad = move, trackpad click = walk (mode 2), left menu = switch mode, right menu = jump.

## Install: Quest APK

1. Turn on Developer Mode for your headset (Meta Horizon phone app → Devices → Developer Mode).
2. Plug the headset into a PC and install `release/marPhysics1.apk`:
   - with SideQuest: drag the APK onto it, or
   - with adb: `adb install -r release/marPhysics1.apk`
3. In the headset: App Library → filter **Unknown Sources** → **marPhysics 1**.

## What happens

- **Startup:** a black void. You float on your white ball and the "marPhysics 1" title glows in front of you.
- **After 2 seconds** the title breaks apart into voxels, swirls, and reassembles on top of the menu panel.
- **Menu:** white laser pointers come from both controllers. Point at **PLAY** and pull the trigger.
- **World:** white ground, cyan sky, and **Mar**, an original physics NPC, standing right in front of you.
  Mar stays upright with a physics balance controller and walks with physics forces. It keeps a comfortable
  distance from you and turns to face you. Shove it, slam into it, or throw a crate at it and it falls over limp,
  then gets back up after a few seconds. You can grab it and drag it around. There are crates to throw too. No voice lines.

## Controls

| Input | Action |
|---|---|
| Left thumbstick | Walk (mode 1, default) |
| Hold **A** or **X** | Walk forward where you look (mode 2) |
| **≡ menu button** (3 lines, left controller) | Switch between mode 1 and mode 2 (left stick click also works) |
| Right thumbstick left/right | Snap turn 30° |
| **B** / **Y** | Jump |
| Grip | Grab crates, or grab Mar and drag it around |
| Trigger | Press PLAY in the menu |

Your avatar is a white ball. Walking applies force to the ball, so it rolls and is physics-driven.
Your hands are flat hand-shaped rectangles that push objects.

## marPhysics 1 engine

All in `app/src/main/cpp/main.cpp`:
- Sequential-impulse solver with friction at a fixed 240 Hz substep
- Box bodies (point-in-OBB contacts), sphere bodies, ground plane
- Balancing NPC: upright/heading controller, friction-limited walk drive, knock-down and get-up states
- Box contacts sample corners, edge midpoints and face centres, so fast props can't pass through
- Spring-joint grabbing; the reaction force on your body lets you climb

## Build from source

**SteamVR / Windows:** `pc/build.sh` cross-compiles from Linux with MinGW-w64, or on Windows with Visual Studio:
`cmake -S pc -B build-pc -A x64 && cmake --build build-pc --config Release`.
The PC build has its own tiny OpenXR loader: it reads the active runtime from the registry
(`HKLM\SOFTWARE\Khronos\OpenXR\1\ActiveRuntime`) and loads it directly, so no `openxr_loader.dll` ships.
OpenXR headers are in `third_party/openxr` (Khronos, Apache 2.0).

**Quest APK:**

Requires JDK 17+, Android SDK (platform 34, build-tools 34), NDK 27.2.12479018, CMake 3.22.1.

```
echo "sdk.dir=/path/to/android-sdk" > local.properties
./gradlew assembleDebug
# → app/build/outputs/apk/debug/app-debug.apk
```
