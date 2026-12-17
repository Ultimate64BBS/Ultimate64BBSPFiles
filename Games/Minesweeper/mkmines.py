#!/usr/bin/env python3
"""mkmines.py - writes MINES.P40 and MINES.P80, the static PETSCII screen of Minesweeper (shown with api_show by MINES1.asm, part 1; the code fills
in the counters, the board squares and the messages). The look is the earlier PETSCII Minesweeper's: a light green frame, cyan squares (a quarter block each), white
title and keys, green counter labels. Row 0 has the title and the two counters, rows 1-22 the frame (the board is inside it, one column per
square: 38 squares by 20 rows), row 23 the keys. The screen is in the lower case character set ($0E; mixed case: a to z are the codes $41-$5A,
A to Z $C1-$DA). The 80 column screen is the same 20 columns in.
  python3 mkmines.py   -> out/MINES.P40, out/MINES.P80 (copy them next to MINES.pf on the board, as MINES.p40 / MINES.p80)"""
import os
here = os.path.dirname(os.path.abspath(__file__))
W, H = 40, 25
BOARD_ROWS = 20
RV, RO = 0x12, 0x92
BLK, WHI, RED, CYA, PUR, GRN, BLU, YEL, ORA, BRN, LRD, DGR, MGR, LGN, LBL, LGR = (
    0x90, 0x05, 0x1C, 0x9F, 0x9C, 0x1E, 0x1F, 0x9E, 0x81, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9A, 0x9B)
grid = [[None] * W for _ in range(H)]

def code(ch):
    if "a" <= ch <= "z":
        return ord(ch) - 32          # lower case letters: $41-$5A
    if "A" <= ch <= "Z":
        return ord(ch) + 0x80        # capitals: $C1-$DA
    return ord(ch)

def put(r, c, ch, col, rev=False):
    grid[r][c] = (ch if isinstance(ch, int) else code(ch), col, rev)

def text(r, c, s, col):
    for i, ch in enumerate(s):
        put(r, c + i, ch, col)

# row 0: the title and the counters (their numbers are drawn by the code: moves at column 20, mines at column 30)
text(0, 0, "Minesweeper!", WHI)
text(0, 13, "Moves:", GRN)
text(0, 23, "Mines:", GRN)

# the thin frame round the board: rows 1-22, columns 0-39 (the squares are rows 2-21, columns 1-38)
FR = BOARD_ROWS + 2
for c in range(1, W - 1):
    put(1, c, 0x60, LGN); put(FR, c, 0x60, LGN)
for r in range(2, FR):
    put(r, 0, 0x7D, LGN); put(r, W - 1, 0x7D, LGN)
put(1, 0, 0xB0, LGN); put(1, W - 1, 0xAE, LGN); put(FR, 0, 0xAD, LGN); put(FR, W - 1, 0xBD, LGN)

# the keys (row 23): the key white, its meaning cyan
def key(c, k, t):
    text(23, c, k, WHI); text(23, c + len(k), "=" + t, CYA)
key(0, "ARROW KEYS", "Move Cursor")
key(23, "SPC", "Reveal")
key(34, "Q", "Quit")

# A full 40 column row is followed by an absolute move: HOME and the downs. A real Kernal screen (CCGMS, a C64) wraps by itself and a
# carriage return after the wrap skips a row (double spacing), while the board ends a full row with cursor-left and CR for the 80
# column screens that do not wrap (mc_rawcol, unless the next byte is a CR): so a CR follows, and the move puts the cursor on the next row
# on every kind of screen. A CR on row 23 or 24 would scroll a real screen: the last cell of row 23 is left out (it is blank).
def row_end(B, r, rows):
    B.append(0x0D)
    B.extend([0x13] + [0x11] * (r + 1))

def encode(g, width, name, rows):
    B = bytearray([0x0E])
    rev, colr = False, None
    cr = width > 40         # 80 columns: rows end with a carriage return (79 cells at most), the wrap is not trusted
    for r in range(rows):
        last = width
        if cr:
            last = min(width, 79)
            while last > 0 and (g[r][last - 1] is None or (g[r][last - 1][0] == 0x20 and not g[r][last - 1][2])):
                last -= 1
        lastcell = None
        if not cr and r >= 23:
            assert r == 23 and rows == 24, "the screen ends on row 23"
            if g[r][39] is not None and not (g[r][39][0] == 0x20 and not g[r][39][2]):
                lastcell = g[r][39]         # drawn after the row, on its own (see below)
            last = 39
        for c in range(last):
            cell = g[r][c]
            ch, cl, rv = cell if cell else (0x20, WHI, False)
            if ch == 0x20 and not rv:
                cl = colr if colr is not None else WHI
            if rv != rev:
                B.append(RV if rv else RO); rev = rv
            if cl != colr and (rv or ch != 0x20):
                B.append(cl); colr = cl
            B.append(ch)
        if cr:
            B.append(0x0D); rev = False
        elif not cr:
            if r <= 22:
                row_end(B, r, rows)
            elif r == 23:
                if lastcell:                # the 40th cell of row 23 alone: one printable byte after a HOME, so the board's end-of-row rule
                    ch, cl, rv = lastcell   # does not fire, and the wrap goes to row 24 (a CR there would scroll a real screen)
                    if rv != rev:
                        B.append(RV if rv else RO); rev = rv
                    B.extend([0x13] + [0x11] * 23 + [0x1D] * 39 + ([cl] if cl != colr else []) + [ch])
                    colr = cl
                B.extend([0x13] + [0x11] * 24)
            rev = False
    B.extend([RO, WHI])
    os.makedirs(os.path.join(here, "out"), exist_ok=True)
    open(os.path.join(here, "out", name), "wb").write(B)
    print(name, len(B), "bytes")

ROWS = 24            # rows 0..23; the code puts everything else at absolute positions
encode(grid, W, "MINES.P40", ROWS)
OFF, W2 = 20, 80
g80 = [[None] * W2 for _ in range(H)]
for r in range(H):
    for c in range(W):
        g80[r][c + OFF] = grid[r][c]
encode(g80, W2, "MINES.P80", ROWS)
