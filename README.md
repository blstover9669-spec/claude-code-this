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
- **World:** white ground, cyan sky, crates, the **marSpawner** on a stand to your right, and **Mar**, an original physics
  NPC, standing right in front of you. No voice lines.

## Mar: a real active ragdoll

![Mar walking, getting knocked over and getting back up, all from physics](docs/mar_demo.gif)

*Rendered from the shipped build's own physics: Mar walks over, takes a hard shove, falls, and gets back up using only
its muscles. ([MP4](docs/mar_demo.mp4))*

Mar is not animated. It's **13 rigid bodies** (pelvis, torso, head, upper and lower legs, feet, upper arms, forearms)
held together by **12 joints with human-like limits**. Knees and elbows only bend one way. The **only** forces Mar
can use are its own **joint muscles**: torque-limited motors at each joint. Nothing pushes it from outside, and
nothing moves it into place.

- **Standing:** ankle and hip muscles keep its centre of mass over its feet. While you stay close and nothing disturbs
  it, it stands still for as long as you like.
- **Walking:** a physics stepping controller (in the style of SIMBICON) swings real legs and places each foot using
  balance feedback, so friction on its feet is what moves it. When you walk more than about 3 m away it follows you,
  and once it reaches you it **paces around you** at about 2.3 m.
- **Known limitation:** Mar can't yet come to a dead stop from walking. Every way of braking I tried (fading the
  steps, slowing the approach, braking steps, catching the stop with the standing balance) made it topple, so it
  paces instead.
- **Shoves:** push it, slam into it or throw a crate at it. A shove makes it take catching steps with the leg on the
  side it's falling toward, then walk on. A big one knocks it over, its muscles go limp, and it falls as a true ragdoll.
- **Getting up, with muscles only:** after a fall it rests a moment, then rolls onto its front if needed, pushes up,
  gets onto hands and knees, brings a foot forward, rises and finds its balance again. If an attempt fails it rests
  and tries again, rolling the other way. In testing it got back up after **142 of 159** random knock-downs
  within 30 s (89%, average **8.3 s** from hitting the floor to standing). You can also grab it and stand it up yourself.

## Your body and hands

- Your avatar is a white ball. Walking pushes the ball with a force, so it rolls.
- Your **hands are real physics bodies** too: flat hand-sized rectangles (0.6 kg each), pulled toward your controllers
  by strength-limited muscles. The reaction pushes back on your body. They stop at the floor, crates and Mar instead of
  passing through.
- **Grip** locks your hand to whatever it touches with a real joint, so heavy things lag and feel heavy, and pulling
  on Mar pulls you too.

## The marSpawner (spawn gun)

![Aiming the marSpawner with a crate preview, and a close-up of the tool](docs/marspawner.png)

An original spawn tool: a chunky white body, a glowing cyan emitter and a little screen on the back that shows the
selected item. It's a real 1 kg physics object that rests on a stand to your right. If you drop it out of the world
it goes back on its stand.

- **Grip** it and it settles into your hand, barrel pointing where your controller points.
- A **cyan guide line** and a **see-through preview** show where the item will appear. The preview turns red when
  it can't go there (Mar needs a floor).
- **Trigger** spawns the item there, with a flash of light.
- **B / Y** on the hand holding it switches the item: **CRATE**, **BALL** (rolls and bounces), **PLANK** (for
  building), **MAR** (another full active-ragdoll Mar that balances, walks, falls and gets up on its own) and
  **REMOVE** (point at a crate, ball, plank or Mar to delete it).
- Everything it makes is a normal physics object: you can grab it, throw it, stack it or knock it over. Spawned Mars
  bump into each other and into you. Limits: 60 props and 6 Mars at once.

## Controls

| Input | Action |
|---|---|
| Left thumbstick | Walk (mode 1, default) |
| Hold **A** or **X** | Walk forward where you look (mode 2) |
| **≡ menu button** (3 lines, left controller) | Switch between mode 1 and mode 2 (left stick click also works) |
| Right thumbstick left/right | Snap turn 30° |
| **B** / **Y** | Jump |
| Grip | Grab crates, balls, planks, the marSpawner, or grab Mar and drag it around |
| Trigger | Press PLAY in the menu; spawn / remove while holding the marSpawner |
| **B** / **Y** on the hand holding the marSpawner | Next item (the other hand's B / Y still jumps) |

## marPhysics 1 engine

All in `app/src/main/cpp/main.cpp`:
- Sequential-impulse solver with friction, 240 Hz+ substeps
- Box and sphere bodies; box contacts sample corners, edge midpoints and face centres so fast props can't tunnel
- Ball-socket joints with one-sided anatomical limits and torque-limited angular motors (muscles)
- Warm-started joints and torsional ground friction, so planted feet don't creep or spin
- Physics hands driven by strength-limited muscles; grabbing creates a weld joint
- Any number of Mars (each its own ragdoll), bouncing balls, static bodies, ray casting for the marSpawner

## How Mar was tuned and tested

Mar's walking, balance and get-up settings were found by automatic search in a **headless simulation of this exact
engine**: the game code compiled for the desktop with no headset, run hundreds of times faster than real time. Every
candidate was scored on walking, turning, stopping, standing still and shoves, at 72, 90, 120 and 144 Hz. The result
was then checked on tests the search never saw:

- Random shoves while standing (20–45 N·s, random direction): 1 fall in 30 trials
- Random shoves while walking (15–35 N·s): 3 falls in 30 trials
- Following a player walking in circles for 60 s at each frame rate: no falls
- Getting up after random knock-downs, crates in the world, within 30 s: 142 of 159 (89%)
- Standing still when you're close and nothing disturbs it: 100% of the time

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
