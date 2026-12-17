#!/usr/bin/env python3
"""mkgame.py - writes GAME.P40, the static screen of the 40 column PETSCII board (shown with api_show; WOFP40.INC draws
what changes on it). It builds the same grid as spike/mkmock.py (title, thin frame, green tile slots, wheel strip) and leaves
out everything that changes: the puzzle, the category, the letters' colours, the values of the status lines and the prompt.
The board is all capitals in the mixed case character set ($0E; CCGMS ignores $8E): a letter goes out as $C1..$DA."""
import os
here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, "spike", "mkmock.py"), encoding="utf8").read()
exec(src[:src.index('puzzle = {')])             # title, bands, thin frame, region (the tile slots), helpers

# the tile slots: every slot green; the main part draws the tiles of the puzzle
for k, y in enumerate(rows_y):
    x0 = X0 + 2 if caps[k] == 12 else X0
    for j in range(caps[k]):
        put(y, x0 + 2 * j, 0x20, GRN, True)

# the teaser (shown by the welcome question): the title, the board with its empty slots, and a line under it
import copy
tgrid = copy.deepcopy(grid)
for i, ch in enumerate("PLAY ON THE GOLDEN TEMPLE TODAY?"):
    colr_t = YEL if i < 7 else (WHI if i < 12 else (YEL if i < 18 else (GRN if i < 25 else CYA)))   # PLAY ON yellow, THE white, GOLDEN yellow, TEMPLE green, TODAY? cyan
    tgrid[15][4 + i] = (ord(ch), colr_t, False)

# the letters (white; the board colours them as they are called)
for n, ch in enumerate("ABCDEFGHIJKLMNOPQRSTUVWXYZ"):
    row, k = divmod(n, 13)
    put(14 + row, 7 + 2 * k, ch, WHI)

# the wheel strip: five wedges, the gold pointer bands
wed = ["$700", "BANKRUPT", "$900", "$300", "LOSE"]
col = [CYA, RED, YEL, GRN, ORA]
for c in range(W):
    if 18 <= c <= 21:
        put(16, c, 0xA2, YEL, False)
        put(18, c, 0xA2, YEL, True)
    else:
        put(16, c, 0xA4, LGR, False)
        put(18, c, 0xA3, LGR, False)
# the labels of the status lines
text(19, 1, "PLAYER", CYA); text(19, 22, "ROUND", CYA)
text(20, 1, "TOTAL", CYA); text(20, 17, "FREE SPINS", CYA); text(20, 31, "LTR", CYA)

# --- encode: every cell of the screen in order (the cursor wraps), but not the last cell of the screen
# A full 40 column row is followed by an absolute move: HOME and the downs. A real Kernal screen (CCGMS, a C64) wraps by itself and a
# carriage return after the wrap skips a row (double spacing), while the board ends a full row with cursor-left and CR for the 80
# column screens that do not wrap (mc_rawcol, unless the next byte is a CR): so a CR follows, and the move puts the cursor on the next row
# on every kind of screen. A CR on row 23 or 24 would scroll a real screen: the last cell of row 23 is left out (it is blank).
def row_end(B, r, rows):
    B.append(0x0D)
    B.extend([0x13] + [0x11] * (r + 1))

def encode(g, width, name, rows=H, upper=False):
    B = bytearray([0x0E] if upper else [])             # (the teaser makes sure of the mixed case set)
    rev, colr = False, None
    cr = width > 40         # 80 columns: every row ends with a carriage return (79 cells at most, no blanks at the end):
    for r in range(rows):   # a full 80 cell row that relies on the wrap is shown wrongly by the C128 80 column terminal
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
                cl = colr if colr is not None else WHI      # a blank needs no colour
            if rv != rev:
                B.append(RV if rv else RO)
                rev = rv
            if cl != colr and (rv or ch != 0x20):
                B.append(cl)
                colr = cl
            B.append(ch | 0x80 if 0x41 <= ch <= 0x5A else ch)   # the mixed case set: a capital is $C1-$DA
        if cr and (r < rows - 1 or rows < H):
            B.append(0x0D)
            rev = False                                 # the carriage return ends the reverse mode
        elif not cr:
            if r <= 22:
                row_end(B, r, rows)
            elif r == 23:
                B.extend([0x13] + [0x11] * 24)
            rev = False
    B.extend([RO, WHI])
    open(os.path.join(here, "out", name), "wb").write(B)
    print(name, len(B), "bytes")

encode(grid, W, "GAME.P40")

# the 80 column screen: the same board 20 columns to the right (the main part and the drawers add the 20), and the two thin
# rules around the title run the whole width
W2, OFF = 80, 20
g80 = [[None] * W2 for _ in range(H)]
for r in range(H):
    for c in range(W):
        g80[r][c + OFF] = grid[r][c]
for c in range(W2):
    g80[0][c] = (0xA4, LGR, False)
    g80[2][c] = (0xA3, LGR, False)
encode(g80, W2, "GAME.P80")

# the teaser: rows 0..16 only, so the cursor ends on row 17 and the question (the main part) comes under it
# (tgrid was made before the letters, the wheel and the labels were added)
encode(tgrid, W, "TEASER.P40", rows=17, upper=True)
t80 = [[None] * W2 for _ in range(H)]
for r in range(H):
    for c in range(W):
        t80[r][c] = tgrid[r][c]                  # the board and the title stand on the left, the portrait on the right
import ansipet
art = ansipet.parse(open(os.path.join(here, "art", "TEASER.ANS"), "rb").read())
for (r, c), v in ansipet.convert(art, range(0, 21), range(43, 80)).items():
    if r >= 17 and v[1] == 0x1C:                 # the shoulders: one flat pink (the ANSI art has a dark red line of shading across them)
        v = (v[0], 0x96, v[2])
    t80[r][c] = v
for c in range(43):
    t80[0][c] = (0xA4, LGR, False)
    t80[2][c] = (0xA3, LGR, False)
encode(t80, W2, "TEASER.P80", rows=21, upper=True)
ansipet.preview([[(None if x is None else x) for x in row] for row in t80], W2, H, os.path.join(here, "out", "TEASER80.png"))
