#!/usr/bin/env python3
"""mkindex.py - copy the pictures of a list into the folder RANDIMG is installed from, and write the index there.

  python3 tools/mkindex.py <art folder> <out folder> --source-list art/ansi.lst [--ext ANS] [--list PICS.LST] [--strict]

The list (art/ansi.lst, art/petscii.lst) is the source: one picture per line, the name without the extension, in the
order to ship. A line may start with + (ANSI only: the picture uses row 24 itself, see RANDIMG.ASM); the + is not part
of the file name. For each line, <art folder>/<name>.<ext> (any case) is copied to <out> under its upper-cased name, and
the list is written to <out>/<--list> as it is (CR LF ended). A trailing Ctrl-Z (DOS end of file) is dropped from a
picture. Left out, with a message: a picture that is not there, a file over 9216 bytes (the most the board shows), a name
over 12 characters or with a space (the board looks a name and its ending up in 16 characters), a name listed twice.
A picture in the folder that is not in the list is reported too: it would not be shipped. Exit status 1 when anything
was left out or reported and --strict is given."""
import argparse, os, sys

LIMIT = 9216
MAXNAME = 12


def read_list(path):
    with open(path, "rb") as f:
        text = f.read().decode("latin-1")
    return [ln.strip() for ln in text.replace("\r\n", "\n").split("\n") if ln.strip()]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src", help="the folder of the pictures (art/ansi or art/petscii)")
    ap.add_argument("out")
    ap.add_argument("--source-list", required=True, help="the list of the pictures to ship (art/ansi.lst or art/petscii.lst)")
    ap.add_argument("--ext", default="ANS")
    ap.add_argument("--list", default="PICS.LST", help="the name of the index written to <out> (PETS.LST for the PETSCII pictures)")
    ap.add_argument("--strict", action="store_true", help="exit 1 when a picture was left out or is not listed (the CI uses this)")
    a = ap.parse_args()
    ext = a.ext.upper()
    files = {}                                            # upper-cased name -> file name, for the pictures in the folder
    for n in os.listdir(a.src):
        if n.upper().endswith("." + ext):
            files.setdefault(n[:-(len(ext) + 1)].upper(), n)
    os.makedirs(a.out, exist_ok=True)
    seen, rows, problems = set(), [], 0
    for line in read_list(a.source_list):
        base = (line[1:] if line.startswith("+") else line).upper()
        why = None
        if base in seen:
            why = "listed twice"
        elif len(base) > MAXNAME or " " in base:
            why = "name over %d characters or with a space" % MAXNAME
        elif base not in files:
            why = "no such picture"
        else:
            with open(os.path.join(a.src, files[base]), "rb") as f:
                d = f.read()
            if d.endswith(b"\x1a"):
                d = d[:-1]
            if len(d) > LIMIT:
                why = "%d bytes, over %d" % (len(d), LIMIT)
        if why:
            print("left out (%s): %s" % (why, line))
            problems += 1
            continue
        seen.add(base)
        with open(os.path.join(a.out, base + "." + ext), "wb") as f:
            f.write(d)
        rows.append(line.upper())
    for base in sorted(set(files) - seen):
        if base not in {r.lstrip("+") for r in rows}:
            print("not in the list, not shipped: %s" % files[base])
            problems += 1
    with open(os.path.join(a.out, a.list), "wb") as f:
        f.write(b"".join(r.encode("latin-1") + b"\r\n" for r in rows))
    print("%d pictures in %s" % (len(rows), a.out))
    if problems and a.strict:
        sys.exit(1)


main()
