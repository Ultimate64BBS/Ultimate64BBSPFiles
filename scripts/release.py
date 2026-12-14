#!/usr/bin/env python3
"""release.py - build the PFiles of this repo and pack them into one zip per game and version.

  python3 scripts/release.py v1.0.0          (or any version text, e.g. ci-42)

Needs 64tass on the PATH and Python 3. The board's SDK (sdk/pfbuild.py and sdk/u64bbs.inc) is found through
$U64BBS_SDK, or else in the sibling folder Ultimate64BBS/sdk. Output, in release/:

  MINES-<version>.zip     one folder, MINES/, to copy into LOCAL/MODULES/PFILES/ on the board:
                            MINES/MINES.PF        the PFile (checked by pfbuild.py)
                            MINES/PFILE.INF       title, ABI, size and CRC-32
                            MINES/README.md       what the game is, how to play, the design
                            LICENSE
  SKETCH-<version>.zip    the same for CNet-A-Sketch (SKETCH/, with ART/FRAME.ANS)
  WOF-<version>.zip       Wheel of Fortune (WOF/): the main part WOF.PF, the parts WOF1.PF .. WOF7.PF, the screens,
                          the player's notes and WOF.CFG. The puzzle shards are not in the zip: they come from the
                          original's PuzData (puzconv.py) and are not in the repo.
  RANDIMG-<version>.zip   RandomImages (RANDIMG/): RANDIMG.PF, the lists PICS.LST and PETS.LST, the pictures in IMAGES/
                          (ANSI) and PETSCII/ (.P40 and .P80); a picture that does not fit fails the release
  SHA256SUMS.txt          the checksum of each zip

The zip has fixed timestamps: the same sources give the same zip.
"""
import glob
import hashlib
import os
import shutil
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "release")
BUILD = os.path.join(ROOT, "build")
STAMP = (2026, 1, 1, 0, 0, 0)
WOF_DIR = os.path.join(ROOT, "Games", "WheelOfFortune")


def wof_extra():
    """the Wheel of Fortune files beside the parts, as (file in the repo, name in the zip), flattened into WOF/"""
    files = [os.path.join(WOF_DIR, "WOF.CFG"), os.path.join(WOF_DIR, "DOCS.TXT"), os.path.join(WOF_DIR, "BONUS.TXT"),
             os.path.join(WOF_DIR, "out", "GAME.P40"), os.path.join(WOF_DIR, "out", "GAME.P80"),
             os.path.join(WOF_DIR, "out", "TEASER.P40"), os.path.join(WOF_DIR, "out", "TEASER.P80")]
    files += sorted(glob.glob(os.path.join(WOF_DIR, "art", "*.ANS")))
    return [(os.path.relpath(f, ROOT).replace(os.sep, "/"), "WOF/" + os.path.basename(f)) for f in files]


def randimg_extra():
    """RandomImages' pictures and lists, made by its mkindex.py into build/randimg-stage and returned as (file, name in the zip).
    A picture that is left out (too big, name too long) fails the release (--strict)."""
    ri = os.path.join(ROOT, "Media", "RandomImages")
    stage = os.path.join(BUILD, "randimg-stage")
    if os.path.isdir(stage):
        shutil.rmtree(stage)

    def index(folder, out, *opts):
        # the pictures are art/<folder>/, the list to ship is art/<folder>.lst
        cmd = [sys.executable, os.path.join(ri, "tools", "mkindex.py"), os.path.join(ri, "art", folder),
               os.path.join(stage, out), "--source-list", os.path.join(ri, "art", folder + ".lst"), "--strict"] + list(opts)
        if subprocess.run(cmd).returncode:
            raise SystemExit("mkindex failed for RandomImages (%s)" % folder)

    index("ansi", "IMAGES")                                       # IMAGES/*.ANS and IMAGES/PICS.LST
    index("petscii", "PETSCII", "--ext", "P40", "--list", "PETS.LST")
    index("petscii", "PETSCII", "--ext", "P80", "--list", "P80.LST")
    os.remove(os.path.join(stage, "PETSCII", "P80.LST"))          # one list: the board picks .P80 or .P40 by the width
    shutil.move(os.path.join(stage, "IMAGES", "PICS.LST"), os.path.join(stage, "PICS.LST"))
    shutil.move(os.path.join(stage, "PETSCII", "PETS.LST"), os.path.join(stage, "PETS.LST"))
    files = sorted(os.path.join(d, f) for d, _, fs in os.walk(stage) for f in fs)
    return [(os.path.relpath(f, ROOT), "RANDIMG/" + os.path.relpath(f, stage).replace(os.sep, "/")) for f in files]


# the PFiles of this repo: folder name on the board, source, title, the files to ship beside the .PF.
# A game with "parts" is one PFile made of several .PF files (each built on its own, packed beside the main one).
# "extra" is a list of (file in the repo, name in the zip), or a function that makes that list when the PFile is packed.
PFILES = [
    {"name": "MINES", "source": os.path.join("Games", "Minesweeper", "minesweeper.asm"), "title": "Minesweeper",
     "docs": [os.path.join("Games", "Minesweeper", "README.md")]},
    {"name": "SKETCH", "source": os.path.join("Games", "EtchASketch", "SKETCH.ASM"), "title": "CNet-A-Sketch",
     "docs": [os.path.join("Games", "EtchASketch", "README.md")],
     "extra": [(os.path.join("Games", "EtchASketch", "art", "FRAME.ANS"), "SKETCH/ART/FRAME.ANS")]},
    {"name": "WOF", "source": os.path.join("Games", "WheelOfFortune", "WOF.ASM"), "title": "Wheel of Fortune",
     "docs": [os.path.join("Games", "WheelOfFortune", "README.md")],
     "parts": [{"name": "WOF%d" % n, "source": os.path.join("Games", "WheelOfFortune", "WOF%d.ASM" % n)}
               for n in range(1, 8)],
     "extra": wof_extra()},
    {"name": "RANDIMG", "source": os.path.join("Media", "RandomImages", "RANDIMG.ASM"), "title": "Random picture",
     "docs": [os.path.join("Media", "RandomImages", "README.md")],
     "extra": randimg_extra},
]


def sdk_dir():
    sdk = os.environ.get("U64BBS_SDK") or os.path.join(ROOT, "..", "Ultimate64BBS", "sdk")
    if not os.path.isfile(os.path.join(sdk, "pfbuild.py")):
        raise SystemExit("pfbuild.py not found in %s (set U64BBS_SDK to the board repo's sdk folder)" % sdk)
    return sdk


def build_one(name, source, title, sdk, version):
    """builds one .PF into build/<version>/<name>/ and returns that folder"""
    out = os.path.join(BUILD, version)
    os.makedirs(out, exist_ok=True)
    cmd = [sys.executable, os.path.join(sdk, "pfbuild.py"), os.path.join(ROOT, source), name,
           "--out", out, "--title", title, "--version", version]
    r = subprocess.run(cmd, capture_output=True, text=True)
    sys.stdout.write(r.stdout)
    if r.returncode:
        sys.stderr.write(r.stderr)
        raise SystemExit("pfbuild failed for %s" % name)
    return os.path.join(out, name)


def pack(pf, folder, part_folders, version):
    zpath = os.path.join(OUT, "%s-%s.zip" % (pf["name"], version))
    files = [(os.path.join(folder, f), "%s/%s" % (pf["name"], f))
             for f in sorted(os.listdir(folder))]
    for part in part_folders:
        files.append((os.path.join(part, os.path.basename(part) + ".PF"),
                      "%s/%s.PF" % (pf["name"], os.path.basename(part))))
    files += [(os.path.join(ROOT, d), "%s/%s" % (pf["name"], os.path.basename(d))) for d in pf["docs"]]
    extra = pf.get("extra", [])
    if callable(extra):
        extra = extra()
    files += [(os.path.join(ROOT, src), arc) for src, arc in extra]
    files += [(os.path.join(ROOT, "LICENSE"), "LICENSE")]
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED) as z:
        for src, arc in files:
            zi = zipfile.ZipInfo(arc, date_time=STAMP)
            zi.compress_type = zipfile.ZIP_DEFLATED
            with open(src, "rb") as f:
                z.writestr(zi, f.read())
    return zpath


def main():
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    version = sys.argv[1].lstrip("v") if sys.argv[1].startswith("v") else sys.argv[1]
    if not version or any(c in version for c in "/\\ "):
        raise SystemExit("version: a plain word such as 1.0.0 or ci-42")
    sdk = sdk_dir()
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(OUT)
    sums = []
    for pf in PFILES:
        folder = build_one(pf["name"], pf["source"], pf["title"], sdk, version)
        parts = [build_one(p["name"], p["source"], pf["title"], sdk, version) for p in pf.get("parts", [])]
        zpath = pack(pf, folder, parts, version)
        with open(zpath, "rb") as f:
            sums.append("%s  %s" % (hashlib.sha256(f.read()).hexdigest(), os.path.basename(zpath)))
        print("wrote", zpath)
    with open(os.path.join(OUT, "SHA256SUMS.txt"), "w", newline="\n") as f:
        f.write("\n".join(sums) + "\n")


if __name__ == "__main__":
    main()
