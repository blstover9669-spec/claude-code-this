#!/usr/bin/env python3
"""V2.0's sounds: a new set of sound effects and a new main song, all made
here (numpy synthesis, nothing recorded or borrowed).

  sound effects   taps on every material, boing, chirp, the tag sounds, the
                  orb, sizzle, click, the countdown beeps, the horn, the win
                  and lose fanfares, the whooshes. Each one is matched to the
                  loudness of the sound it replaces, so the game's volumes fit.
  main song       "Shroom Hop": an original bouncy loop (C major, 128 bpm,
                  32 bars, about a minute): a plucky lead, a bouncing bass,
                  off-beat chords and light drums. It loops seamlessly.
  Christmas song  the same song with sleigh bells, a music-box lead and a
                  glockenspiel on top (it replaces Jingle Bells).

Needs numpy and ffmpeg (with libvorbis). Run from the repo root:
    python3 tools/make_v2_audio.py
"""
import os
import subprocess
import sys
import wave

import numpy as np

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFX_DIR = os.path.join(ROOT, "quest", "data", "sfx")
TMP = os.environ.get("V2_AUDIO_TMP", "/tmp/v2_audio")
RNG = np.random.default_rng(2026)


# ================================================================ building blocks

def n_of(dur):
    return max(1, int(round(SR * dur)))


def tt(n):
    return np.arange(n) / SR


def env(n, a=0.003, d=0.1):
    """Quick attack, then an exponential fade (time constant d seconds)."""
    t = tt(n)
    e = np.exp(-t / max(d, 1e-4))
    if a > 0:
        e *= np.clip(t / a, 0.0, 1.0)
    return e


def hold_env(n, a=0.005, hold=0.1, r=0.05):
    """Up, flat for a while, then down."""
    t = tt(n)
    e = np.clip(t / max(a, 1e-4), 0.0, 1.0)
    rel = np.clip((t - a - hold) / max(r, 1e-4), 0.0, 1.0)
    return e * (1.0 - rel) ** 2


def tail(x, ms=6):
    k = min(len(x), int(SR * ms / 1000))
    if k > 0:
        x[-k:] *= np.linspace(1.0, 0.0, k)
    return x


def phase_of(freq, n):
    f = np.full(n, float(freq)) if np.isscalar(freq) else np.asarray(freq, dtype=float)
    return 2.0 * np.pi * np.cumsum(f) / SR, (float(np.max(f)) if f.size else 0.0)


def osc(freq, n, kind="sine", bright=8000.0):
    ph, fmax = phase_of(freq, n)
    if kind == "sine":
        return np.sin(ph)
    if kind == "tri":
        return (2.0 / np.pi) * np.arcsin(np.sin(ph))
    # band-limited square (odd harmonics) or saw (all), up to "bright" Hz
    out = np.zeros(n)
    k = 1
    while k * fmax < min(bright, SR * 0.45):
        if kind == "square":
            if k % 2 == 1:
                out += np.sin(k * ph) / k
        else:
            out += ((-1) ** (k + 1)) * np.sin(k * ph) / k
        k += 1
    return out * (0.85 if kind == "square" else 0.6)


def sweep(f0, f1, n, curve="exp"):
    t = np.linspace(0.0, 1.0, n)
    if curve == "exp":
        return f0 * (f1 / f0) ** t
    return f0 + (f1 - f0) * t


def noise(n):
    return RNG.uniform(-1.0, 1.0, n)


def filt(x, lo=None, hi=None, order=2):
    """Zero-phase band filter in the frequency domain (Butterworth-shaped)."""
    n = len(x)
    m = 1 << (2 * n - 1).bit_length()
    spec = np.fft.rfft(x, m)
    f = np.fft.rfftfreq(m, 1.0 / SR)
    h = np.ones_like(f)
    if hi:
        h *= 1.0 / np.sqrt(1.0 + (f / hi) ** (2 * order))
    if lo:
        h *= 1.0 / np.sqrt(1.0 + (lo / np.maximum(f, 1e-3)) ** (2 * order))
    return np.fft.irfft(spec * h, m)[:n]


def bell(freq, n, decay=0.3, partials=((1.0, 1.0), (2.0, 0.45), (2.76, 0.32), (4.07, 0.18), (5.4, 0.1))):
    out = np.zeros(n)
    for ratio, amp in partials:
        f = freq * ratio
        if f > SR * 0.45:
            continue
        out += amp * np.sin(2.0 * np.pi * f * tt(n)) * env(n, 0.001, decay / (0.6 + ratio * 0.4))
    return out


def place(buf, x, at):
    """Adds x into buf starting at sample `at` (clipped at the end)."""
    s = int(at)
    if s >= len(buf):
        return
    e = min(len(buf), s + len(x))
    buf[s:e] += x[: e - s]


def mix(dur, parts):
    buf = np.zeros(n_of(dur))
    for at, x in parts:
        place(buf, x, n_of(at) if at > 0 else 0)
    return buf


# ================================================================ sound effects

def s_tap_grass():
    n = n_of(0.1)
    x = filt(noise(n), 160, 1900) * env(n, 0.002, 0.022)
    x += 0.45 * osc(sweep(150, 95, n), n) * env(n, 0.002, 0.03)
    return x


def s_tap_wood():
    n = n_of(0.14)
    x = osc(390, n) * env(n, 0.001, 0.045)
    x += 0.45 * osc(1170, n) * env(n, 0.001, 0.016)
    x += 0.35 * filt(noise(n), 2200, None) * env(n, 0.0005, 0.004)
    return x


def s_tap_stone():
    n = n_of(0.1)
    x = filt(noise(n), 1500, 5200) * env(n, 0.0007, 0.012)
    x += 0.5 * osc(830, n) * env(n, 0.001, 0.02)
    x += 0.25 * osc(2450, n) * env(n, 0.001, 0.01)
    return x


def s_tap_cap():
    n = n_of(0.2)
    x = osc(sweep(270, 165, n), n) * env(n, 0.002, 0.06)
    x += 0.25 * osc(sweep(540, 330, n), n) * env(n, 0.002, 0.04)
    return x


def s_tap_leaf():
    n = n_of(0.13)
    x = filt(noise(n), 2600, 9000) * env(n, 0.004, 0.032)
    return x * (1.0 + 0.6 * np.sin(2.0 * np.pi * 70.0 * tt(n)))


def s_tap_crystal():
    n = n_of(0.55)
    return bell(1568.0, n, 0.32) + 0.35 * bell(2093.0, n, 0.2)


def s_tap_cloud():
    n = n_of(0.22)
    return filt(noise(n), 80, 900) * env(n, 0.03, 0.06)


def s_boing():
    n = n_of(0.42)
    t = tt(n)
    f = np.where(t < 0.1, 220.0 * (520.0 / 220.0) ** (t / 0.1), 520.0 * (1.0 + 0.07 * np.sin(2.0 * np.pi * 21.0 * t) * np.exp(-(t - 0.1) / 0.2)))
    x = osc(f, n) + 0.2 * osc(f * 2.0, n)
    return x * env(n, 0.003, 0.17)


def s_chirp():
    a = osc(sweep(1100, 2050, n_of(0.055)), n_of(0.055), "tri") * hold_env(n_of(0.055), 0.004, 0.03, 0.02)
    b = osc(sweep(1350, 2350, n_of(0.06)), n_of(0.06), "tri") * hold_env(n_of(0.06), 0.004, 0.035, 0.02)
    return mix(0.17, [(0.0, a), (0.09, b)])


def s_tag_made():
    n1 = n_of(0.5)
    return mix(0.55, [(0.0, bell(1046.5, n1, 0.28)), (0.08, bell(1568.0, n1, 0.34)),
                      (0.08, 0.15 * filt(noise(n_of(0.2)), 6000, None) * env(n_of(0.2), 0.002, 0.05))])


def s_tag_got():
    n = n_of(0.55)
    t = tt(n)
    f = sweep(392.0, 262.0, n) * (1.0 + 0.035 * np.sin(2.0 * np.pi * 9.0 * t))
    x = filt(osc(f, n, "square", 3000), None, 2400) * hold_env(n, 0.01, 0.3, 0.2)
    return x


def s_tag_other():
    n = n_of(0.24)
    return osc(659.3, n, "tri") * env(n, 0.002, 0.07) + 0.3 * osc(1318.5, n) * env(n, 0.002, 0.04)


def s_orb():
    notes = [1046.5, 1318.5, 1568.0, 2093.0]
    parts = [(i * 0.05, bell(f, n_of(0.45), 0.2 + 0.05 * i)) for i, f in enumerate(notes)]
    parts.append((0.12, 0.12 * filt(noise(n_of(0.3)), 7000, None) * env(n_of(0.3), 0.01, 0.08)))
    return mix(0.7, parts)


def s_sizzle():
    n = n_of(0.75)
    x = filt(noise(n), 800, 5200) * env(n, 0.01, 0.26)
    pops = (RNG.random(n) < 0.0015).astype(float)
    pops = filt(pops, 1200, 7000) * 6.0
    return x * 0.7 + pops * env(n, 0.0, 0.3)


def s_click():
    n = n_of(0.05)
    return osc(1850, n) * env(n, 0.0005, 0.008) + 0.3 * filt(noise(n), 3000, None) * env(n, 0.0003, 0.003)


def s_beep():
    n = n_of(0.17)
    return (osc(880, n) + 0.2 * osc(880, n, "tri")) * hold_env(n, 0.005, 0.1, 0.05)


def s_beep_go():
    n = n_of(0.46)
    return (osc(1318.5, n) + 0.4 * osc(1760, n) + 0.15 * osc(2637, n)) * hold_env(n, 0.005, 0.3, 0.13)


def brass(freq, n, a=0.04, hold=0.2, r=0.15, bright=2600, vib=0.0):
    t = tt(n)
    f = freq * (1.0 + vib * np.sin(2.0 * np.pi * 5.5 * t) * np.clip(t / 0.25, 0, 1))
    x = filt(osc(f, n, "saw", 7000), None, bright)
    return x * hold_env(n, a, hold, r)


def s_horn():
    n = n_of(0.95)
    x = sum(brass(f, n, 0.08, 0.5, 0.3, 1800, 0.004) for f in (261.6, 329.6, 392.0))
    return x / 3.0


def s_fanfare_win():
    parts = []
    for i, f in enumerate((523.3, 659.3, 784.0)):
        parts.append((i * 0.15, brass(f, n_of(0.18), 0.01, 0.1, 0.05)))
    parts.append((0.45, brass(1046.5, n_of(1.2), 0.02, 0.75, 0.4, 3000, 0.006)))
    for f in (261.6, 329.6, 392.0):
        parts.append((0.45, 0.45 * brass(f, n_of(1.2), 0.04, 0.7, 0.45, 2000)))
    parts.append((0.45, 0.25 * bell(2093.0, n_of(0.8), 0.4)))
    return mix(2.0, parts)


def s_fanfare_lose():
    parts = []
    for i, f in enumerate((392.0, 370.0, 349.2)):
        parts.append((i * 0.4, brass(f, n_of(0.38), 0.03, 0.25, 0.1, 1200)))
    parts.append((1.2, brass(329.6, n_of(0.9), 0.03, 0.55, 0.3, 1200, 0.02)))
    return mix(2.2, parts)


def s_whoosh():
    n = n_of(0.48)
    t = tt(n)
    hump = np.sin(np.pi * np.clip(t / 0.45, 0, 1)) ** 2
    return filt(noise(n), 350, 3200) * hump


def s_whoosh_up():
    n = n_of(0.6)
    t = tt(n)
    rise = np.clip(t / 0.45, 0, 1) ** 1.5 * np.exp(-np.clip(t - 0.45, 0, None) / 0.06)
    x = filt(noise(n), 500, 4200) * rise
    return x + 0.25 * osc(sweep(300, 1250, n), n) * rise


SFX = {
    "tap_grass": s_tap_grass, "tap_wood": s_tap_wood, "tap_stone": s_tap_stone, "tap_cap": s_tap_cap,
    "tap_leaf": s_tap_leaf, "tap_crystal": s_tap_crystal, "tap_cloud": s_tap_cloud, "boing": s_boing,
    "chirp": s_chirp, "tag_made": s_tag_made, "tag_got": s_tag_got, "tag_other": s_tag_other, "orb": s_orb,
    "sizzle": s_sizzle, "click": s_click, "beep": s_beep, "beep_go": s_beep_go, "horn": s_horn,
    "fanfare_win": s_fanfare_win, "fanfare_lose": s_fanfare_lose, "whoosh": s_whoosh, "whoosh_up": s_whoosh_up,
}


# ================================================================ "Shroom Hop" (the main song)

BPM = 128.0
EIGHTH = 60.0 / BPM / 2.0
NOTE = {}
for octave in range(1, 8):
    for i, nm in enumerate(["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]):
        NOTE["%s%d" % (nm, octave)] = 440.0 * 2.0 ** ((i - 9) / 12.0 + (octave - 4))

# melody, bar by bar: (note or "-", eighths) -- every bar adds up to 8
A = [
    [("E5", 2), ("G5", 2), ("E5", 1), ("D5", 1), ("C5", 2)],
    [("D5", 2), ("B4", 2), ("G4", 3), ("-", 1)],
    [("C5", 2), ("E5", 2), ("A5", 2), ("G5", 1), ("E5", 1)],
    [("F5", 3), ("E5", 1), ("D5", 2), ("C5", 2)],
    [("E5", 1), ("E5", 1), ("G5", 2), ("C6", 2), ("B5", 1), ("A5", 1)],
    [("G5", 3), ("D5", 1), ("B4", 2), ("D5", 2)],
    [("C5", 2), ("A4", 2), ("C5", 2), ("F5", 2)],
    [("E5", 2), ("D5", 2), ("G4", 4)],
]
B = [
    [("A5", 2), ("G5", 1), ("F5", 1), ("C5", 2), ("F5", 2)],
    [("G5", 2), ("F5", 1), ("E5", 1), ("D5", 4)],
    [("E5", 2), ("G5", 2), ("B5", 2), ("G5", 2)],
    [("A5", 3), ("G5", 1), ("E5", 2), ("C5", 2)],
    [("F5", 2), ("A5", 2), ("C6", 2), ("A5", 2)],
    [("B5", 2), ("G5", 2), ("D5", 2), ("B4", 2)],
    [("C5", 1), ("E5", 1), ("G5", 1), ("C6", 1), ("G5", 2), ("E5", 2)],
    [("C5", 6), ("-", 2)],
]
CH_A = ["C", "G", "Am", "F", "C", "G", "F", "G"]
CH_B = ["F", "G", "Em", "Am", "F", "G", "C", "C"]
CHORDS = {"C": ("C", ["C4", "E4", "G4"]), "G": ("G", ["B3", "D4", "G4"]), "Am": ("A", ["A3", "C4", "E4"]),
          "F": ("F", ["A3", "C4", "F4"]), "Em": ("E", ["B3", "E4", "G4"])}
SONG = [(A, CH_A, "a1"), (A, CH_A, "a2"), (B, CH_B, "b"), (A, CH_A, "a3")]


def lead_pluck(f, n, length):
    x = 0.65 * osc(f, n, "tri") + 0.35 * filt(osc(f, n, "square", 6000), None, 3500)
    return x * env(n, 0.004, min(0.42, 0.11 + length * 0.55))


def music_box(f, n, length):
    return bell(f, n, min(0.9, 0.35 + length), ((1.0, 1.0), (3.0, 0.22), (4.2, 0.08)))


def kick(n):
    return np.sin(2.0 * np.pi * np.cumsum(sweep(130, 46, n)) / SR) * env(n, 0.001, 0.11)


def snare(n):
    return 0.6 * filt(noise(n), 900, 7000) * env(n, 0.001, 0.07) + 0.35 * osc(190, n) * env(n, 0.001, 0.05)


def hat(n, open_=False):
    return filt(noise(n), 7000, None) * env(n, 0.0005, 0.06 if open_ else 0.018)


def jingle(n):
    out = np.zeros(n)
    for f in (2600.0, 3100.0, 3700.0, 4400.0, 5200.0):
        out += np.sin(2.0 * np.pi * f * RNG.uniform(0.98, 1.02) * tt(n)) * env(n, 0.001, RNG.uniform(0.05, 0.12))
    return out * 0.25 + 0.35 * filt(noise(n), 6000, None) * env(n, 0.001, 0.04)


def song(xmas: bool) -> np.ndarray:
    bars = sum(len(sec) for sec, _, _ in SONG)
    total = n_of(bars * 8 * EIGHTH)
    buf = np.zeros(total + n_of(3.0))
    bar = 0
    for sec, chords, part in SONG:
        for b in range(8):
            t0 = bar * 8 * EIGHTH
            root_name, tones = CHORDS[chords[b]]
            # melody
            e = 0
            for nm, length in sec[b]:
                if nm != "-":
                    f = NOTE[nm]
                    dur = length * EIGHTH
                    n = n_of(dur + 0.6)
                    vel = 0.32 if part != "a2" else 0.28
                    if xmas:
                        place(buf, vel * 1.1 * music_box(f, n, dur), n_of(t0 + e * EIGHTH))
                        place(buf, 0.09 * bell(f * 2.0, n, 0.35), n_of(t0 + e * EIGHTH))
                    else:
                        place(buf, vel * lead_pluck(f, n, dur), n_of(t0 + e * EIGHTH))
                        if part in ("a2", "a3"):
                            place(buf, 0.06 * bell(f * 2.0, n, 0.25), n_of(t0 + e * EIGHTH))
                e += length
            # bass: root, octave hop, fifth, octave hop
            r = NOTE[root_name + "2"]
            for pos, mult, ln in ((0, 1.0, 1.6), (3, 2.0, 0.8), (4, 1.5, 1.6), (7, 2.0, 0.8)):
                n = n_of(ln * EIGHTH + 0.05)
                x = osc(r * mult, n) + 0.25 * filt(osc(r * mult, n, "saw", 2000), None, 700)
                place(buf, 0.36 * x * hold_env(n, 0.006, ln * EIGHTH * 0.7, 0.06), n_of(t0 + pos * EIGHTH))
            # off-beat chord stabs
            for pos in (1, 3, 5, 7):
                n = n_of(0.26)
                x = sum(osc(NOTE[nm], n, "tri") for nm in tones) / 3.0
                place(buf, (0.12 if not xmas else 0.1) * x * env(n, 0.004, 0.07), n_of(t0 + pos * EIGHTH))
            # drums
            for pos in (0, 4) + ((6,) if b % 2 == 1 else ()):
                place(buf, (0.5 if not xmas else 0.38) * kick(n_of(0.3)), n_of(t0 + pos * EIGHTH))
            for pos in (2, 6):
                place(buf, 0.24 * snare(n_of(0.25)), n_of(t0 + pos * EIGHTH))
            for pos in range(8):
                if xmas:
                    place(buf, (0.12 if pos % 2 == 0 else 0.08) * jingle(n_of(0.16)), n_of(t0 + pos * EIGHTH))
                else:
                    place(buf, (0.05 if pos % 2 == 0 else 0.08) * hat(n_of(0.1), pos == 7), n_of(t0 + pos * EIGHTH))
            bar += 1
    # the loop: what rings on past the end comes back in at the start
    over = buf[total:]
    out = buf[:total].copy()
    out[: len(over)] += over
    return out


# ================================================================ in and out

def write_wav(path, x):
    pcm = np.clip(x, -1.0, 1.0)
    pcm = (pcm * 32767.0).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def to_ogg(wav, ogg, q=4):
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", wav, "-c:a", "libvorbis",
                    "-q:a", str(q), ogg], check=True)


def read_ogg(path):
    """The old sound's samples (to match its loudness)."""
    r = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "1",
                        "-ar", str(SR), "-"], check=True, capture_output=True)
    return np.frombuffer(r.stdout, dtype="<f4").astype(float)


def loudness(x):
    # the loud part's level (RMS of the samples over 10% of the peak)
    a = np.abs(x)
    if a.max() <= 0:
        return 0.0
    loud = x[a > a.max() * 0.1]
    return float(np.sqrt(np.mean(loud ** 2))) if loud.size else 0.0


def main():
    os.makedirs(TMP, exist_ok=True)
    report = []
    for name, fn in SFX.items():
        x = fn()
        x = tail(x - np.mean(x))
        old = os.path.join(SFX_DIR, name + ".ogg")
        target = loudness(read_ogg(old)) if os.path.exists(old) else 0.25
        cur = loudness(x)
        if cur > 0:
            x *= target / cur
        peak = np.max(np.abs(x))
        if peak > 0.95:
            x *= 0.95 / peak
        wav = os.path.join(TMP, name + ".wav")
        write_wav(wav, x)
        to_ogg(wav, os.path.join(SFX_DIR, name + ".ogg"), 5)
        report.append("%-13s %.2fs loud %.3f (old %.3f) peak %.2f" % (name, len(x) / SR, loudness(x), target, np.max(np.abs(x))))
    for xmas, name in ((False, "main_music"), (True, "xmas_music")):
        x = song(xmas)
        x = np.tanh(x * 1.15) / np.tanh(1.15)
        x *= 0.89 / np.max(np.abs(x))
        wav = os.path.join(TMP, name + ".wav")
        write_wav(wav, x)
        to_ogg(wav, os.path.join(SFX_DIR, name + ".ogg"), 3)
        report.append("%-13s %.1fs (loops)" % (name, len(x) / SR))
    print("\n".join(report))


if __name__ == "__main__":
    sys.exit(main())
