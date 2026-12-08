#!/usr/bin/env python3
"""release.py - build the PFiles of this repo and pack them into one zip per version.

  python3 scripts/release.py v1.0.0          (or any version text, e.g. ci-42)

Needs 64tass on the PATH and Python 3. The board's SDK (sdk/pfbuild.py and sdk/u64bbs.inc) is found through
$U64BBS_SDK, or else in the sibling folder Ultimate64BBS/sdk. Output, in release/:

  MINES-<version>.zip     one folder, MINES/, to copy into LOCAL/MODULES/PFILES/ on the board:
                            MINES/MINES.PF        the PFile (checked by pfbuild.py)
                            MINES/PFILE.INF       title, ABI, size and CRC-32
                            MINES/README.md      what the game is, how to play, the design
                            LICENSE
  SHA256SUMS.txt          the checksum of each zip

The zip has fixed timestamps: the same sources give the same zip.
"""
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

# the PFiles of this repo: folder name on the board, source, title, the files to ship beside the .PF
PFILES = [
    {"name": "MINES", "source": os.path.join("Games", "Minesweeper", "minesweeper.asm"), "title": "Minesweeper",
     "docs": [os.path.join("Games", "Minesweeper", "README.md")]},
]


def sdk_dir():
    sdk = os.environ.get("U64BBS_SDK") or os.path.join(ROOT, "..", "Ultimate64BBS", "sdk")
    if not os.path.isfile(os.path.join(sdk, "pfbuild.py")):
        raise SystemExit("pfbuild.py not found in %s (set U64BBS_SDK to the board repo's sdk folder)" % sdk)
    return sdk


def build_one(pf, sdk, version):
    out = os.path.join(BUILD, version)
    os.makedirs(out, exist_ok=True)
    cmd = [sys.executable, os.path.join(sdk, "pfbuild.py"), os.path.join(ROOT, pf["source"]), pf["name"],
           "--out", out, "--title", pf["title"], "--version", version]
    r = subprocess.run(cmd, capture_output=True, text=True)
    sys.stdout.write(r.stdout)
    if r.returncode:
        sys.stderr.write(r.stderr)
        raise SystemExit("pfbuild failed for %s" % pf["name"])
    return os.path.join(out, pf["name"])


def pack(pf, folder, version):
    zpath = os.path.join(OUT, "%s-%s.zip" % (pf["name"], version))
    files = [(os.path.join(folder, f), "%s/%s" % (pf["name"], f))
             for f in sorted(os.listdir(folder))]
    files += [(os.path.join(ROOT, d), "%s/%s" % (pf["name"], os.path.basename(d))) for d in pf["docs"]]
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
        folder = build_one(pf, sdk, version)
        zpath = pack(pf, folder, version)
        with open(zpath, "rb") as f:
            sums.append("%s  %s" % (hashlib.sha256(f.read()).hexdigest(), os.path.basename(zpath)))
        print("wrote", zpath)
    with open(os.path.join(OUT, "SHA256SUMS.txt"), "w", newline="\n") as f:
        f.write("\n".join(sums) + "\n")


if __name__ == "__main__":
    main()
