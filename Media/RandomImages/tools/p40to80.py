#!/usr/bin/env python3
"""p40to80.py - make 80 column PETSCII pictures from the 40 column ones by centering them.

  python3 tools/p40to80.py [<pictures/petscii folder>] [--margin 20] [--force]

Every NAME.P40 gets a NAME.P80 next to it (an existing .P80 is left alone unless --force). The picture is played on a
model of a 40x25 PETSCII screen (colours, reverse, cursor keys, clear, home, insert/delete, the wrap at column 40), then
written out again row by row with <margin> spaces in front of every row and a CR at the end of the row, so that an
80 column caller (C128 mode) sees the same picture in the middle of the screen. Pictures that only fill part of the
screen keep their shape; the row of a full 40 character line gets its CR (the 40 column screen wrapped by itself).
The result is checked by playing it on an 80 column model: the cells must be the same, shifted by the margin."""
import argparse, os, sys

COLORS = {0x05, 0x1C, 0x1E, 0x1F, 0x81, 0x90, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9A, 0x9B, 0x9C, 0x9E, 0x9F}
BLANK = (0x20, None, False)


class Screen:
    def __init__(self, cols, rows=25):
        self.cols, self.rows = cols, rows
        self.cells = [[BLANK] * cols for _ in range(rows)]
        self.r = self.c = 0
        self.color = None
        self.rev = False
        self.charset = None
        self.cleared = False

    def scroll(self):
        self.cells.pop(0)
        self.cells.append([BLANK] * self.cols)

    def down(self):
        if self.r == self.rows - 1:
            self.scroll()
        else:
            self.r += 1

    def put(self, code):
        self.cells[self.r][self.c] = (code, self.color, self.rev)
        self.c += 1
        if self.c == self.cols:
            self.c = 0
            self.down()

    def feed(self, data):
        for b in data:
            if b in COLORS:
                self.color = b
            elif b in (0x0D, 0x8D):
                self.c = 0
                self.rev = False
                self.down()
            elif b == 0x12:
                self.rev = True
            elif b == 0x92:
                self.rev = False
            elif b == 0x93:
                self.cells = [[BLANK] * self.cols for _ in range(self.rows)]
                self.r = self.c = 0
                if not any(x for x in ()):
                    self.cleared = True
            elif b == 0x13:
                self.r = self.c = 0
            elif b == 0x11:
                self.down()
            elif b == 0x91:
                self.r = max(0, self.r - 1)
            elif b == 0x1D:
                self.c += 1
                if self.c == self.cols:
                    self.c = 0
                    self.down()
            elif b == 0x9D:
                if self.c:
                    self.c -= 1
                elif self.r:
                    self.r -= 1
                    self.c = self.cols - 1
            elif b == 0x14:
                if self.c:
                    self.c -= 1
                    row = self.cells[self.r]
                    del row[self.c]
                    row.append(BLANK)
            elif b == 0x94:
                row = self.cells[self.r]
                row.insert(self.c, BLANK)
                row.pop()
            elif b in (0x0E, 0x8E):
                self.charset = b
            elif b < 0x20 or 0x80 <= b < 0xA0:
                pass                    # other control codes: nothing on the screen
            else:
                self.put(b)


def emit(scr, margin):
    """the bytes that draw scr's cells with <margin> columns in front of every row, ending where the cursor is."""
    last = scr.r
    for r in range(scr.rows):
        if any(c != BLANK for c in scr.cells[r]):
            last = max(last, r)
    out = bytearray()
    if scr.cleared:
        out.append(0x93)
    if scr.charset:
        out.append(scr.charset)
    color, rev = None, False
    for r in range(last + 1):
        row = scr.cells[r]
        n = max([i + 1 for i, c in enumerate(row) if c != BLANK] + [scr.c if r == scr.r else 0])
        if rev and (margin or n):
            out.append(0x92)
            rev = False
        out += b" " * margin
        for i in range(n):
            code, col, rv = row[i]
            if col is not None and col != color:
                out.append(col)
                color = col
            if rv != rev:
                out.append(0x12 if rv else 0x92)
                rev = rv
            out.append(code)
        if r < last:
            out.append(0x0D)
            rev = False
    return bytes(out)


def convert(data, margin):
    s = Screen(40)
    s.feed(data)
    out = emit(s, margin)
    t = Screen(40 + 2 * margin)         # the check: the same cells, in the middle of an 80 column screen
    t.feed(out)
    for r in range(25):
        for c in range(40):
            if s.cells[r][c] != t.cells[r][c + margin]:
                a, b = s.cells[r][c], t.cells[r][c + margin]
                if not (a[0] == 0x20 and b[0] == 0x20 and not a[2] and not b[2]):
                    return out, "row %d col %d: %r became %r" % (r, c, a, b)
    return out, None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder", nargs="?", default=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "pictures", "petscii"))
    ap.add_argument("--margin", type=int, default=20)
    ap.add_argument("--force", action="store_true")
    a = ap.parse_args()
    done = bad = skipped = 0
    for n in sorted(os.listdir(a.folder)):
        if not n.upper().endswith(".P40"):
            continue
        dst = os.path.join(a.folder, n[:-4] + ".P80")
        if os.path.exists(dst) and not a.force:
            skipped += 1
            continue
        out, err = convert(open(os.path.join(a.folder, n), "rb").read(), a.margin)
        if err:
            print("NOT converted: %s: %s" % (n, err))
            bad += 1
            continue
        open(dst, "wb").write(out)
        done += 1
    print("%d converted, %d left alone, %d failed" % (done, skipped, bad))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
