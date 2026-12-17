#!/usr/bin/env python3
"""mkstat.py - writes STATUS.P40 and STATUS.P80, the static status page of the PETSCII board (shown with api_show by part 5;
the code adds the last player and the prompt under it). Same look as the game board (mkgame.py): the spaced gold title between
two thin grey rules, thin grey lines, light colours on black, plus two blue shade bands and a thin frame round the entries.
The screen is in the mixed case character set ($0E: CCGMS ignores $8E, the upper case set) and is all capitals in it: a letter goes out as $C1..$DA."""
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

# title and its two thin rules (as GAME.P40)
t = " ".join("WHEEL OF FORTUNE")
for i, ch in enumerate(t):
    put(1, (W - len(t)) // 2 + i, ch, YEL)
for c in range(W):
    put(0, c, 0xA4, LGR)
    put(2, c, 0xA3, LGR)


def band(r, label):
    for c in range(W):
        put(r, c, 0xA6, BLU)
    n = len(label) + 2
    a = (W - n) // 2
    for c in range(a, a + n):
        put(r, c, 0x20, BLK)
    text(r, a + 1, label, WHI)
band(4, "WHEEL OF FORTUNE STATUS")

X1, X2, Y1, Y2 = 1, 38, 6, 13
for c in range(X1 + 1, X2):
    put(Y1, c, 0x60, LGR); put(Y2, c, 0x60, LGR)
for r in range(Y1 + 1, Y2):
    put(r, X1, 0x7D, LGR); put(r, X2, 0x7D, LGR)
put(Y1, X1, 0xB0, LGR); put(Y1, X2, 0xAE, LGR); put(Y2, X1, 0xAD, LGR); put(Y2, X2, 0xBD, LGR)
for r, lab in ((7, "LAST WINNER"), (8, "WON"), (10, "LAST PLAYER"), (12, "CATEGORY")):
    text(r, 3, lab, CYA)
    put(r, 14, ":", LGR)
band(15, "THE PUZZLE")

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
        if not cr and r >= 23:
            assert g[r][39] is None or (g[r][39][0] == 0x20 and not g[r][39][2]), "the 40th cell of row 23/24 must be blank"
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
            B.append(ch | 0x80 if 0x41 <= ch <= 0x5A else ch)   # the mixed case set: a capital is $C1-$DA
        if cr:
            B.append(0x0D); rev = False
        elif not cr:
            if r <= 22:
                row_end(B, r, rows)
            elif r == 23:
                B.extend([0x13] + [0x11] * 24)
            rev = False
    B.extend([RO, WHI])
    open(os.path.join(here, "out", name), "wb").write(B)
    print(name, len(B), "bytes")


ROWS = 16            # rows 0..15: the code writes the names and the puzzle over the screen
encode(grid, W, "STATUS.P40", ROWS)
OFF, W2 = 20, 80
g80 = [[None] * W2 for _ in range(H)]
for r in range(H):
    for c in range(W):
        g80[r][c + OFF] = grid[r][c]
for c in range(W2):
    g80[0][c] = (0xA4, LGR, False); g80[2][c] = (0xA3, LGR, False)
encode(g80, W2, "STATUS.P80", ROWS)
