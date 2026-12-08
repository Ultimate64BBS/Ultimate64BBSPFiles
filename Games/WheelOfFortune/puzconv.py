#!/usr/bin/env python3
"""Convert Wheel of Fortune's PuzData (Dotoran, v6.80) into the files the U64BBS port reads.

    python3 puzconv.py PuzData outdir

PuzData: the first 5 bytes are the number of puzzles (ASCII, "16772"), then fixed 90 byte records:
puzzle (50), category/clue (20), author (20), each zero padded; every letter is coded as 159 - byte for the
printable range "!" .. "~" (reverse ASCII order).

A PFile cannot seek in a file (api_read_own brings a whole text file into the 9 KB transient buffer), so the puzzles
are written as small text files, SHARD lines each, one puzzle a line: "CATEGORY|PUZZLE" in upper case ASCII, CR ends a
line. The PFile picks a shard and a line by random.

Output (outdir):
  P000.TXT, P001.TXT ...  the shards (each under 9000 bytes; all have SHARD lines except the last)
  WOFPUZ.INF              "shards N", "lines M" (the total), "per 200"
  SKIPPED.TXT             what was left out and why (more than 50 characters, no letters, characters other than letters,
                          digits, space and ' - & . , ! ? : " / # ( ), unbalanced parentheses, too long for the PETSCII board, duplicates)
"""
import os, re, sys

REC = 90
SHARD = 200
ROWS = (12, 14, 14, 12)             # the tile rows of the 40 column PETSCII board (the ANSI board has more room)


def fits(p):
    """Greedy word wrap of the puzzle into the four tile rows of the PETSCII board."""
    row, used = 0, None                 # used = characters on the current row (None: row empty)
    for w in p.split():
        while True:
            if row >= len(ROWS):
                return False
            if used is None:
                if len(w) <= ROWS[row]:
                    used = len(w)
                    break
                return False
            if used + 1 + len(w) <= ROWS[row]:
                used += 1 + len(w)
                break
            row += 1
            used = None
    return True

ALLOWED = set("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 '-&.,!?:\"/#()")

# Decisions from the review of the output (by record number in PuzData, see the lines below).
# Cut off at 50 characters (the text stops mid-word): records 404, 849, 3332, 8106, 10042.
# Left out by review: records 4956, 5125, 12590 (phrase used as category) and 15560 (attribution looks wrong).
REVIEWED_OUT = {
    "HERE A QUACK THERE A QUACK EVERYWHERE A QUACK QUAC": "cut off",
    "KRISTIN STEWART CHEATS ON ROBERT PATTINSON KRISTEN": "cut off",
    "OF CABBAGES AND KINGS(SOURCE: ALICE IN WONDERLAND)": "cut off",
    "GOING CHRISTMAS CAROLING THROUGHOUT THE NEIGHBORHO": "cut off",
    "SILVER THREADS AND GOLDEN NEEDLES SUNG BY LINDA RO": "cut off",
    "IT WAS THE BEST OF TIMES IT WAS THE WORST OF TIMES": "phrase used as category",
    "I CAN'T TELL YOU HOW GREAT IT IS THAT YOU GUESSED!": "phrase used as category",
    'MEL TORME SAYS: "SHOO-BA-DE-DO-WOP-BOP-BOP-BA-DO!"': "phrase used as category",
    "WE ARE IN A RACE BETWEEN EDUCATION AND CATASTROPHE": "attribution looks wrong",
}
# Category fixes by puzzle text (the category field of 4023 starts with stray letters).
CATEGORY_FIX = {
    "WE'RE GONNA ROCK ROCK ROCK 'TIL THE BROAD DAYLIGHT": "SONG LYRICS",
}


def dec(b):
    b = b.rstrip(b"\0")
    return bytes((159 - c) if 33 <= c <= 126 else c for c in b).decode("latin1")


def main():
    src, out = sys.argv[1:3]
    d = open(src, "rb").read()
    n = int(d[:5].decode().strip("\0"))
    assert (len(d) - 5) // REC == n, (len(d), n)
    os.makedirs(out, exist_ok=True)
    cats, recs, skipped, seen = set(), [], [], set()
    for i in range(n):
        r = d[5 + i * REC:5 + (i + 1) * REC]
        p = re.sub(r"\s+", " ", dec(r[:50]).strip().upper())
        c = re.sub(r"\s+", " ", dec(r[50:70]).strip().upper()).replace("|", "/")
        c = CATEGORY_FIX.get(p, c)
        why = None
        if p in REVIEWED_OUT:
            why = "reviewed: " + REVIEWED_OUT[p]
        elif not p or not any(ch.isalpha() for ch in p):
            why = "no letters"
        elif any(ch not in ALLOWED for ch in p):
            why = "characters: " + "".join(sorted({ch for ch in p if ch not in ALLOWED}))
        elif p.count("(") != p.count(")"):
            why = "unbalanced parentheses (cut off at 50 characters)"
        elif not fits(p):
            why = "does not fit the PETSCII board (12/14/14/12 tiles)"
        elif (p, c) in seen:
            why = "duplicate"
        if why:
            skipped.append(f"{i}\t{why}\t{p}\t{c}")
            continue
        seen.add((p, c))
        cats.add(c)
        recs.append((c, p))
    shards = 0
    for k in range(0, len(recs), SHARD):
        text = "".join(f"{c}|{p}\r" for c, p in recs[k:k + SHARD]).encode("ascii")
        assert len(text) < 9000, len(text)
        open(os.path.join(out, "P%03d.TXT" % shards), "wb").write(text)
        shards += 1
    with open(os.path.join(out, "SKIPPED.TXT"), "w") as f:
        f.write("\n".join(skipped) + "\n")
    with open(os.path.join(out, "WOFPUZ.INF"), "w") as f:
        f.write(f"shards {shards}\nlines {len(recs)}\nper {SHARD}\n")
    print(f"{len(recs)} puzzles kept in {shards} shards, {len(skipped)} skipped, {len(cats)} categories")


main()
