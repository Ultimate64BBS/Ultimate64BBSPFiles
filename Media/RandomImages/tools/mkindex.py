#!/usr/bin/env python3
"""mkindex.py - copy a folder of ANSI pictures into the folder RANDIMG is installed from, and write its index.

  python3 tools/mkindex.py <pictures folder> <out folder> [--ext ANS]

Copies every <pictures>/*.<ext> (any case) to <out> under its upper-cased name and writes <out>/PICS.LST: one
picture per line, the name without the extension, CR LF ended. RANDIMG reads PICS.LST, so adding a picture is
copying the file into pictures/ and building again; the PFile itself does not change. A trailing Ctrl-Z (DOS end
of file) is dropped. Left out, with a message: files over 9216 bytes (the most the board shows), names over 12
characters or with a space (the board looks a name and its ending up in 16 characters), a second file whose name
differs only in case. Exit status 1 when anything was left out and --strict is given."""
import argparse, os, sys

LIMIT = 9216
MAXNAME = 12


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("out")
    ap.add_argument("--ext", default="ANS")
    ap.add_argument("--list", default="PICS.LST", help="the name of the index (PETS.LST for the PETSCII pictures)")
    ap.add_argument("--strict", action="store_true", help="exit 1 when a picture was left out (the CI uses this)")
    a = ap.parse_args()
    ext = a.ext.upper()
    names = sorted((n for n in os.listdir(a.src) if n.upper().endswith("." + ext)), key=str.upper)
    os.makedirs(a.out, exist_ok=True)
    seen, rows, skipped = set(), [], 0
    for n in names:
        base = n[:-(len(ext) + 1)].upper()
        d = open(os.path.join(a.src, n), "rb").read()
        if d.endswith(b"\x1a"):
            d = d[:-1]
        why = None
        if len(d) > LIMIT:
            why = "%d bytes, over %d" % (len(d), LIMIT)
        elif len(base) > MAXNAME or " " in base:
            why = "name over %d characters or with a space" % MAXNAME
        elif base in seen:
            why = "same name in another case"
        if why:
            print("left out (%s): %s" % (why, n))
            skipped += 1
            continue
        seen.add(base)
        open(os.path.join(a.out, base + "." + ext), "wb").write(d)
        rows.append(base)
    open(os.path.join(a.out, a.list), "wb").write(b"".join(r.encode() + b"\r\n" for r in rows))
    print("%d pictures in %s" % (len(rows), a.out))
    if skipped and a.strict:
        sys.exit(1)


main()
