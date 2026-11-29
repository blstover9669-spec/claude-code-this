# Shroom Scramble

Arm-powered tag on floating mushroom islands — a WebXR game for Meta Quest (with a desktop fallback).

You have no legs, only hands. Your hands are solid: push against the ground, trunks, rocks or mushrooms and your body moves the other way. Let go mid-swing and you keep your momentum, so you can run, leap and climb using nothing but your arms.

## Play it

### Native Quest app (APK)

[Download ShroomScramble-quest.apk](https://github.com/blstover9669-spec/claude-code-this/raw/claude/wonderful-brahmagupta-z9wixs/releases/ShroomScramble-quest.apk) (31 MB). It's a standalone native build: Godot 4.4 with OpenXR. It launches straight into VR, needs no browser and works offline. Your hands follow the Touch controllers' grip pose.

**V9 (build 9) — what's new**
- **The Gear Void.** Each time a glowshroom pulls you away, there's a 50% chance you land in the Gear Void instead of the yellow halls. It's pitch dark with a glowing blue grid floor, big floating blue outline cubes, a giant gear slowly turning far away, and a huge blue fuzz with glowing blue eyes on the horizon, watching you. Here you're free: run and climb around the grid with your arms.

V9 installs over V8 as a normal update, since it uses the same signing key.

**V8 (build 8)**
- **Glowshrooms you can eat.** Small glowing mushrooms, yellow and cyan, grow on all the islands. Touch one to grab it, then bring it to your mouth: *chomp!* Then things get weird:
  - You turn dark purple. Your saved color doesn't change.
  - Your vision goes red at the edges.
  - Every 3–5 seconds you fade into a strange place for 4–6 seconds: yellow hallways under buzzing lights, darkness in the distance, halls that sway and jump. You float there and can't move; you can only look around.
  - There are three weird places: a maze, a tilted one, and an upside-down one with tall halls.
  - After the third one the red fades and your color slowly comes back.

  While you're away your body stays where you were, so you can still be tagged or melted. Eaten glowshrooms grow back somewhere else after 30 seconds.

V8 installs over V7 as a normal update, since it uses the same signing key.

**V7 (build 7)**
- **Night time with fireflies.** After about 2 minutes of day, the sky fades through dusk into night. Night brings a starry sky, a moon, moonlight, glowing lantern mushrooms and crystals, and fireflies blinking around you wherever you go. Night lasts about 3 minutes, then dawn brings the day back, and the cycle repeats.

V7 installs over V6 as a normal update, since it uses the same signing key.

**V6 (build 6)**
- **A bigger map.** Four new islands you can reach from the Meadow:
  - **Sunset Isle**, behind the spawn: stepping rocks, a treehouse tree and mushrooms.
  - **Spire Isle**, up a log ramp: a giant red mushroom, the new highest spot to escape the lava.
  - **Cloud Cliffs**, up a staircase of clouds off the west edge.
  - **South Grove**, past the bouncy shroom: stepping rocks, a big tree and crystals.

  The shrmonks find their way to all of them.

V6 installs over V5 as a normal update, since it uses the same signing key. The old V5 notes are below.

**Mod version (frozen, it won't get updates):** [Download ModShroomScramble.apk](https://github.com/blstover9669-spec/claude-code-this/raw/claude/wonderful-brahmagupta-z9wixs/releases/ModShroomScramble.apk). It's a separate app called "Shroom Scramble MOD" (`com.shroomscramble.vr.mod`), so it installs next to the normal game and keeps its own name and color. Tap **X** on the left controller to open **ModeratorMenu** on your left hand, then poke its toggles with your right hand:
- **Fly:OFF/ON**: hold a trigger to fly the way that hand points.
- **platforms:OFF/ON**: hold grip (or A on the right, or hold X on the left) to put a platform under that hand, so you can push off it even in mid-air. Let go and it disappears.

**V5 (build 5)**
- **The void is deadly during a round.** Fall off the islands mid-game and you're out, just like melting in lava. You spectate as a ghost until the next round. If you were IT, someone else becomes IT. In free play you still just pop back onto the meadow.
- **Shrmonks see the lava coming.** They know how fast it rises, so they climb early to spots that stay dry the longest. They spread out instead of piling onto one ledge, and they move higher well before the lava reaches them. They won't take a route the lava will cut off, chase someone into the lava, or flee toward it.
- **Shrmonks don't fall off things.** They check the landing before leaping, dodging or bouncing, they stop at ledges, and if they get stuck on a dead-end ledge they hop off to safety.
- Lava Rise now usually goes the full 150 seconds, with a fight for the top perches at the end. Before, most shrmonks melted in the first minute. Survivors are ranked by height.

V5 installs over V4 as a normal update, since it uses the same signing key.

**V4 (build 4):** the wrist watch stays on your wrist instead of turning to face you.

**V3 (build 3)**
- **Mirror.** There's a mirror next to the scoreboard. In it you're a shrmonk, the same fuzzy model as the bots, with your name above your head and arms that follow your hands. It's a real stereo reflection with depth, and it only renders while you're close and looking at it, so it doesn't cost frames elsewhere. The wardrobe has one too, so you can see your new color while you pick it.
- **COMBINED mode:** rising lava, orbs and spore tag all at once. Getting spored costs you 3 orbs, and melting knocks you out. The last ones standing win, ranked by orbs.
- **Fixed: the hand-under-a-cap glitch.** Reaching under a mushroom cap and pulling up used to make the hand glitch. It spammed hit particles and sounds and let you float or fly. Now a stuck hand pops free once you pull it clear, your head can never be shoved through things, and hit sounds and dust are based on your real hand speed.
- **Fixed:** the scoreboard no longer shows news from the previous round.

**V2 (build 2):** name entry in a pitch-black room on first launch, plus a WARDROBE (name and color, both saved). Also fixed shrmonks staying invisible after Lava Rise, made crystals properly slippery, and made the wrist display readable.

To sideload it:

1. Turn on **developer mode** for your headset in the Meta Horizon phone app (Menu → Devices → your headset → Headset settings → Developer mode). This requires a free Meta developer account.
2. Plug the Quest into a computer and accept the "Allow USB debugging" prompt inside the headset.
3. Install the APK, either by dragging it onto [SideQuest](https://sidequestvr.com/) or with `adb install -r ShroomScramble-quest.apk`.
4. In the headset, open your app library, switch the filter to **Unknown Sources**, and launch **Shroom Scramble**.

The Godot project lives in `quest/`. It's a port of the web version: the same level, colliders, bot nav graph and sounds are exported from the web build with `tools/export_godot_data.js`, and the same physics tests pass with identical numbers. To rebuild, run `tools/build_apk.sh` (it needs Godot 4.4.1, its export templates, JDK 17 and the Android SDK).

### Web version (no install)

**On a Quest:** open this link in the Meta Quest Browser and press **ENTER VR**:

https://raw.githack.com/blstover9669-spec/claude-code-this/claude/wonderful-brahmagupta-z9wixs/index.html

The first time, githack shows a one-off "External Content Notice". Tap **Open the page** to continue.

This runs on the headset itself, with no PC involved. Both arms are tracked by your two Touch controllers, just like any other Quest game.

**On a computer:** open the same link and press **Desktop preview**. It's a keyboard-and-mouse preview for people without a headset, not the real thing.

**Shorter link (optional):** in the repo, go to *Settings → Pages*, choose *Deploy from a branch*, select this branch and `/ (root)`, then save. The game will then be at `https://blstover9669-spec.github.io/claude-code-this/`.

## How to move (VR)

- **Run:** put your hands on the ground and swing them backwards, one after the other.
- **Jump:** push down hard with both hands, then lift them.
- **Climb:** reach up a trunk, stem or wall and pull down; repeat hand over hand.
- **Fling:** let go mid-push. Your speed carries you through the air.
- **Pink spotted caps are bouncy** — slap one (or land on it) to launch. **Crystals are slippery.** **Clouds** are soft and climbable.
- **Right thumbstick:** snap turn (you can switch it off on the console).

Punch the buttons on the wooden console next to the spawn point to start a round, change the mode, set the number of bots (3/5/7/9), pick a difficulty, change your colour, or toggle snap turn. Your left wrist shows the timer and your status.

## Modes

| Mode | Goal |
| --- | --- |
| **Tag** | One player is IT. Touch someone to pass it on. Least total time as IT wins. |
| **Spore Tag** | Touching spreads spores. Stay clean until the timer runs out. |
| **Orb Rush** | Grab the glowing orbs hidden around the islands, many of them up high. Most orbs wins. |
| **Lava Rise** | Lava rises from below. Climb high and be the last one standing. |
| **Combined** (Quest app) | All of the above at once: rising lava, orbs to grab and spores spreading. Survive with the most orbs. |

In the Quest app, falling off the islands during a round knocks you out, the same as melting.

The bots ("fuzzlings", or shrmonks) gallop on their hands, pounce on you when they're IT, dodge and flee when they're not, and plan routes across the islands, including jumps between mushroom caps, decks, rocks and clouds. In the Quest app they also read the rising lava: each route is timed, so they know which spots the lava will reach before they do. They stop at ledges and check every leap before they make it.

## Desktop controls

`WASD` move · mouse look · `Space` jump · `Shift` sprint · hold `W` against a wall to climb · click to slap (or press console buttons) · `Enter` start/stop round · `Q`/`E` change mode · `M` back to the menu.

## How it works

- **Arm locomotion** (`src/player.js`): each hand is a small sphere swept from where it was to where your controller is. When it hits something, the hand sticks to that spot and your body is moved so that the hand stays put. Lifting a hand off a surface releases it, and when your last hand lets go you get the average velocity of the last ~85 ms of body motion (with a small boost and a cap).
- **Collision** (`src/physics.js`): the whole level is built from signed-distance primitives (spheres, boxes, capsules, cylinders, half-ellipsoids). Every visible solid has a matching collider, so your hands hit exactly what you see.
- **Bots** (`src/nav.js`, `src/bots.js`): a navigation graph of ground and perch nodes. Every jump edge is a ballistic arc that has been checked against the world before use, and the bots path with A*.
- **Everything else**: the sound is synthesised with WebAudio (each surface has its own hand-tap sound, plus spatial bot chirps), and the level is built from merged, vertex-coloured low-poly meshes so it runs comfortably on a Quest.

No build step: it's plain ES modules plus three.js from a CDN. To run it locally, serve the folder (`python3 -m http.server`) and open `http://localhost:8000`. WebXR needs `https://` or `localhost`.
