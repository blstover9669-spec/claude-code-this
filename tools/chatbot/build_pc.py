#!/usr/bin/env python3
"""Puts GUS's Windows folder together (and zips it):
    build_pc.py PARTS OUT_FOLDER BRAIN_FILE TOKENIZER.json

PARTS holds what others made and this one packs: py312.zip (python.org's
embeddable Python for Windows), wheels/ (numpy, tokenizers, sherpa-onnx, its
core, pycryptodome, certifi, msvc-runtime: all for cp312 win_amd64), ears/ (Whisper base.en int8) and
voice/ (a Piper voice, its tokens.txt and espeak-ng-data)."""
import glob, os, shutil, sys, zipfile

parts, out, brain, words = sys.argv[1:5]
here = os.path.dirname(os.path.abspath(__file__))
top = os.path.join(out, "GUS")
files = os.path.join(top, "files")
shutil.rmtree(top, ignore_errors=True)
py = os.path.join(files, "python")
os.makedirs(py)
zipfile.ZipFile(os.path.join(parts, "py312.zip")).extractall(py)
# (only its own folder and packages: whatever Python is on that PC stays out of it)
pth = glob.glob(py + "/python*._pth")[0]
open(pth, "w").write(os.path.basename(pth).replace("._pth", ".zip") + "\n.\nlib\n")
lib = os.path.join(py, "lib")
for w in glob.glob(parts + "/wheels/*.whl"):
    z = zipfile.ZipFile(w)
    for n in z.namelist():
        # (Windows' own runtime files and onnxruntime go next to python.exe)
        if ".data/" in n:
            if not n.lower().endswith(".dll") or "sherpa-onnx-c" in n:
                continue
            t = os.path.join(py, os.path.basename(n))
        elif "/tests/" in n or "/test/" in n or "/SelfTest/" in n or n.startswith("bin/") or n.endswith((".lib", ".h", ".pyi")):
            continue
        else:
            t = os.path.join(lib, n)
        if n.endswith("/"):
            continue
        os.makedirs(os.path.dirname(t), exist_ok=True)
        open(t, "wb").write(z.read(n))
for n in ("gus.py", "brain.py", "helpers.py", "careful.py", "way.py"):
    shutil.copy(os.path.join(here, "pc", n), files)
shutil.copytree(os.path.join(parts, "ears"), os.path.join(files, "ears"))
shutil.copytree(os.path.join(parts, "voice"), os.path.join(files, "voice"))
# (his voice only speaks English: the other languages' word lists aren't needed)
for f in glob.glob(files + "/voice/espeak-ng-data/*_dict"):
    if os.path.basename(f) != "en_dict":
        os.remove(f)
os.makedirs(files + "/brain")
shutil.copy(brain, files + "/brain/gus.brain")
shutil.copy(words, files + "/brain/tokenizer.json")
shutil.copy(os.path.join(here, "../../quest/data/names/rude.txt"), files + "/brain/rude.txt")
shutil.copy(os.path.join(here, "pc", "LICENSES.txt"), files)
t = open(os.path.join(here, "pc", "GUS.cmd")).read()
open(top + "/GUS.cmd", "w", newline="").write(t.replace("\n", "\r\n"))
n = sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(top) for f in fs)
print("folder: %.0f MB" % (n / 1e6))
