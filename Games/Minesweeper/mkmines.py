#!/usr/bin/env python3
"""mkmines.py - writes MINES.P40 and MINES.P80, the static PETSCII screen of Minesweeper (shown with api_show by MINES1.asm, part 1; the code fills
in the counters, the board squares and the messages). The look is the Wheel of Fortune board's: thin grey lines, light colours on black. Row 0 has the
title and the two counters, rows 1-17 the frame (the board is inside it, one column per square: 38 squares), rows 19-20 the keys.
The screen is in the upper case character set ($8E). The 80 column screen is the same 20 columns in.
  python3 mkmines.py   -> out/MINES.P40, out/MINES.P80 (copy them next to MINES.pf on the board, as MINES.p40 / MINES.p80)"""
import os
here = os.path.dirname(os.path.abspath(__file__))
W, H = 40, 25
RV, RO = 0x12, 0x92
BLK, WHI, RED, CYA, PUR, GRN, BLU, YEL, ORA, BRN, LRD, DGR, MGR, LGN, LBL, LGR = (
    0x90, 0x05, 0x1C, 0x9F, 0x9C, 0x1E, 0x1F, 0x9E, 0x81, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9A, 0x9B)
grid = [[None] * W for _ in range(H)]

def put(r, c, ch, col, rev=False):
    grid[r][c] = (ch if isinstance(ch, int) else ord(ch), col, rev)

def text(r, c, s, col):
    for i, ch in enumerate(s):
        put(r, c + i, ch, col)

# row 0: the title and the counters (their numbers are drawn by the code: moves at column 22, mines at column 36)
text(0, 1, "MINESWEEPER!", YEL)
text(0, 15, "MOVES:", LGR)
text(0, 29, "MINES:", LGR)

# the thin frame round the board: rows 1-17, columns 0-39 (the squares are rows 2-16, columns 1-38)
for c in range(1, W - 1):
    put(1, c, 0x60, LGR); put(17, c, 0x60, LGR)
for r in range(2, 17):
    put(r, 0, 0x7D, LGR); put(r, W - 1, 0x7D, LGR)
put(1, 0, 0xB0, LGR); put(1, W - 1, 0xAE, LGR); put(17, 0, 0xAD, LGR); put(17, W - 1, 0xBD, LGR)

# the keys: the key light red, its meaning cyan
def keys(r, items):
    n = sum(len(k) + 1 + len(t) for k, t in items) + 2 * (len(items) - 1)
    c = (W - n) // 2
    for i, (k, t) in enumerate(items):
        text(r, c, k, LRD); c += len(k)
        text(r, c, " " + t, CYA); c += 1 + len(t)
        c += 2
keys(19, [("CURSOR/WASD/IJKM", "MOVE"), ("SPACE", "REVEAL")])
keys(20, [("F", "FLAG"), ("L", "LEADERS"), ("H", "HELP"), ("Q", "QUIT")])

def encode(g, width, name, rows):
    B = bytearray([0x8E])
    rev, colr = False, None
    cr = width > 40         # 80 columns: rows end with a carriage return (79 cells at most), the wrap is not trusted
    for r in range(rows):
        last = width
        if cr:
            last = min(width, 79)
            while last > 0 and (g[r][last - 1] is None or (g[r][last - 1][0] == 0x20 and not g[r][last - 1][2])):
                last -= 1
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
    B.extend([RO, WHI])
    os.makedirs(os.path.join(here, "out"), exist_ok=True)
    open(os.path.join(here, "out", name), "wb").write(B)
    print(name, len(B), "bytes")

ROWS = 21            # rows 0..20; the code puts everything else at absolute positions
encode(grid, W, "MINES.P40", ROWS)
OFF, W2 = 20, 80
g80 = [[None] * W2 for _ in range(H)]
for r in range(H):
    for c in range(W):
        g80[r][c + OFF] = grid[r][c]
encode(g80, W2, "MINES.P80", ROWS)
