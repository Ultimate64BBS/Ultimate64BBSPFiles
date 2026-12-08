#!/usr/bin/env python3
"""mkmock.py - writes mock.inc: the 40 column PETSCII game screen (wofspk.asm, key 6), TV board style.
The screen is composed in a 40x24 grid and written as script bytes: 1 row col = move the cursor, 0 = end of one step
(one timer event), 2 = end; everything else goes out as it is. The same grid can later make a GAME.P40 for api_show."""
import random
W, H = 40, 25
RV, RO = 0x12, 0x92
BLK, WHI, RED, CYA, PUR, GRN, BLU, YEL, ORA, BRN, LRD, DGR, MGR, LGN, LBL, LGR = (
    0x90, 0x05, 0x1C, 0x9F, 0x9C, 0x1E, 0x1F, 0x9E, 0x81, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9A, 0x9B)
grid = [[None] * W for _ in range(H)]          # None = empty, else (char code, colour, reverse)

def put(r, c, ch, col, rev=False):
    if 0 <= r < H and 0 <= c < W - (1 if r == H - 1 else 0):
        grid[r][c] = (ch if isinstance(ch, int) else ord(ch), col, rev)

def text(r, c, s, col):
    for i, ch in enumerate(s):
        put(r, c + i, ch, col)

# --- title: the spaced title in gold on black, a half-height peach rule under it
t = " ".join("WHEEL OF FORTUNE")                   # W H E E L   O F   F O R T U N E
for i, ch in enumerate(t):
    put(1, (W - len(t)) // 2 + i, ch, YEL, False)
for c in range(W):
    put(0, c, 0xA4, LGR, False)                     # lower eighth of row 0: hugs the title below

# --- stars (outside the board)
random.seed(64)
stars = []
for _ in range(0):                                 # no stars
    r = random.randint(1, 12); c = random.randint(0, 39)
    stars.append((r, c, random.choice([LBL, WHI, YEL, LBL, CYA]), random.choice(".*.+*")))

# --- the TV board: rows of 12, 14, 14, 12 tiles, tile slots 2 columns apart, 2 rows apart
X0 = 6
rows_y = [4, 6, 8, 10]
caps = [12, 14, 14, 12]
region = set()                                      # the tile ink: tiles and the gaps between them (no trailing gap)
for k, y in enumerate(rows_y):
    x0, x1 = (X0 + 2, X0 + 24) if caps[k] == 12 else (X0, X0 + 26)
    for x in range(x0, x1 + 1):
        region.add((y, x))
    if k < 3:
        for x in range(X0, X0 + 27):               # the gap rows between: the wider width
            region.add((y + 1, x))
RING = LGR                                          # light grey
def dist(r, c):
    best = 9
    for (y, x) in region:
        best = min(best, max(abs(y - r), abs(x - c)))
    return best
ringcells = set()
for r in range(1, 14):
    for c in range(W):
        if (r, c) in region:
            put(r, c, 0x20, BLK, False)
        elif dist(r, c) == 1:
            ringcells.add((r, c))
# every ring cell is a set of quarters (UL UR LL LR): a horizontal run hugs the tiles (half height), a vertical run keeps half a
# column from them; a corner cell is the union of its two pieces (a three quarter block)
def quarters(r, c):
    """The ring is a thin line: horizontal runs are half a row high (hugging the tiles), vertical runs half a column wide.
    A cell holds the part of each line that leads to its ring neighbours, and the quarter where the two lines meet."""
    N, S = (r - 1, c) in ringcells, (r + 1, c) in ringcells
    E, W = (r, c + 1) in ringcells, (r, c - 1) in ringcells
    H = V = None
    if E or W:
        if (r + 1, c) in region: H = {"LL", "LR"}
        elif (r - 1, c) in region: H = {"UL", "UR"}
        elif any((r + 1, c + k) in region for k in (-1, 1)): H = {"LL", "LR"}
        elif any((r - 1, c + k) in region for k in (-1, 1)): H = {"UL", "UR"}
    if N or S:
        if (r, c + 1) in region: V = {"UL", "LL"}
        elif (r, c - 1) in region: V = {"UR", "LR"}
        elif any((r + k, c + 1) in region for k in (-1, 1)): V = {"UL", "LL"}
        elif any((r + k, c - 1) in region for k in (-1, 1)): V = {"UR", "LR"}
    q = set()
    if H:
        q |= H if (E and W) else (H & {"UR", "LR"} if E else H & {"UL", "LL"})
    if V:
        q |= V if (N and S) else (V & {"UL", "UR"} if N else V & {"LL", "LR"})
    if H and V:
        q |= H & V
    return frozenset(q)
# quarter set -> (PETSCII code, reverse)
GLYPH = {
    frozenset({"UL", "LL"}): (0xA1, False), frozenset({"UR", "LR"}): (0xA1, True),
    frozenset({"LL", "LR"}): (0xA2, False), frozenset({"UL", "UR"}): (0xA2, True),
    frozenset({"UL"}): (0xBE, False), frozenset({"UR"}): (0xBC, False),
    frozenset({"LL"}): (0xBB, False), frozenset({"LR"}): (0xAC, False),
    frozenset({"UL", "LL", "LR"}): (0xBC, True),      # three quarters = the reverse of the missing quarter
    frozenset({"UR", "LR", "LL"}): (0xBE, True),
    frozenset({"UL", "UR", "LL"}): (0xAC, True),
    frozenset({"UL", "UR", "LR"}): (0xBB, True),
    frozenset({"UL", "UR", "LL", "LR"}): (0x20, True),
}
THIN = {(0,0,1,1): 0x60, (1,1,0,0): 0x7D, (0,1,1,0): 0xB0, (0,1,0,1): 0xAE, (1,0,1,0): 0xAD, (1,0,0,1): 0xBD}
for (r, c) in sorted(ringcells):
    N, S = (r - 1, c) in ringcells, (r + 1, c) in ringcells
    E, Wn = (r, c + 1) in ringcells, (r, c - 1) in ringcells
    key = (int(N), int(S), int(E), int(Wn))
    # key order N,S,E,W -> thin line glyph
    ch = {(0,0,1,1): 0x60, (1,1,0,0): 0x7D, (0,1,1,0): 0xB0, (0,1,0,1): 0xAE, (1,0,1,0): 0xAD, (1,0,0,1): 0xBD}.get(key)
    if ch is None:
        ch = 0x60 if (E or Wn) else 0x7D
    put(r, c, ch, RING, False)
for c in range(W):                                   # upper eighth of row 2: hugs the title above (replaces the frame's top run)
    put(2, c, 0xA3, LGR, False)
puzzle = {0: "?UCK ?E", 1: "IN THE", 2: "A??", 3: "TONIGHT"}
shown = set("UCKEINTHAOG")
for k, y in enumerate(rows_y):
    x0 = X0 + 2 if caps[k] == 12 else X0
    for j in range(caps[k]):
        put(y, x0 + 2 * j, 0x20, GRN, True)       # every slot is green
    line = puzzle.get(k)
    if line:
        start = (caps[k] - len(line)) // 2
        for i, ch in enumerate(line):
            x = x0 + 2 * (start + i)
            if ch == " ":
                continue
            if ch in shown:
                put(y, x, ch, WHI, True)           # a called letter: white tile, black letter
            else:
                put(y, x, 0x20, WHI, True)         # a hidden letter: a white blank tile (as on the show)
for (r, c, col, ch) in stars:
    if grid[r][c] is None:
        put(r, c, ch, col)

# --- clue and letters used
text(12, 12, "CATEGORY:", CYA); text(12, 22, "THING", WHI)

# --- the letter board: all 26 letters in two rows of 13; called letters go dark, vowels are cyan
used = set("UCKEINTHAOG")
for n, ch in enumerate("ABCDEFGHIJKLMNOPQRSTUVWXYZ"):
    row, k = divmod(n, 13)
    colr = DGR if ch in used else (CYA if ch in "AEIOU" else WHI)
    put(14 + row, 7 + 2 * k, ch, colr)

# --- the wheel: the ribbon at rest as the board draws it: 8 columns of text and a black gap, the chosen wedge at 16..23
wedges = [("$250", YEL), ("BANKRUPT", RED), ("$500", CYA), ("$300", GRN), ("LOSETURN", ORA)]
for c in range(W):
    if 18 <= c <= 21:
        put(16, c, 0xA2, YEL, False)
        put(18, c, 0xA2, YEL, True)
    else:
        put(16, c, 0xA4, LGR, False)
        put(18, c, 0xA3, LGR, False)
for (start, (lab, colr)) in zip((-2, 7, 16, 25, 34), wedges):
    lab = lab.center(8)
    for k in range(8):
        if 0 <= start + k < W:
            put(17, start + k, lab[k], colr, True)

# --- status lines, message and prompt (as the board draws them)
text(19, 1, "PLAYER", CYA); text(19, 8, "ENLIGHTENER", WHI); text(19, 22, "ROUND", CYA); text(19, 28, "$0", YEL)
text(20, 1, "TOTAL", CYA); text(20, 7, "$9300", YEL); text(20, 17, "FREE SPINS", CYA); text(20, 28, "0", WHI)
text(20, 31, "LTR", CYA); text(20, 35, "???", WHI)
text(21, 1, "YOU SPIN FOR $500", YEL)
text(24, 1, "[PLAY]", YEL)
x = 8
for key, rest in (("S", ")PIN "), ("B", ")UY VOWEL "), ("G", ")UESS "), ("Q", ")UIT")):
    text(24, x, key, CYA); text(24, x + 1, rest, WHI); x += 1 + len(rest)

# --- encode
B = bytearray()
step_start = 0
def emit_rows():
    global step_start
    for r in range(H):
        c = 0
        while c < W:
            if grid[r][c] is None:
                c += 1
                continue
            # a segment: runs until 4 empty cells in a row
            end = c
            gap = 0
            k = c
            while k < W:
                if grid[r][k] is None:
                    gap += 1
                    if gap > 3:
                        break
                else:
                    gap = 0
                    end = k
                k += 1
            B.extend([1, r, c])
            rev, colr = False, None
            for x in range(c, end + 1):
                cell = grid[r][x]
                if cell is None:
                    if rev:
                        B.append(RO); rev = False
                    B.append(0x20)
                    continue
                ch, cl, rv = cell
                if rv != rev:
                    B.append(RV if rv else RO); rev = rv
                if cl != colr and (rv or ch != 0x20):
                    B.append(cl); colr = cl
                B.append(ch)
            if rev:
                B.append(RO)
            c = end + 1
            if len(B) - step_start > 270:
                B.append(0); step_start = len(B)
emit_rows()
B.extend([WHI, 0, 2])
with open("mock.inc", "w") as f:
    f.write("; made by mkmock.py\nmock\n")
    for i in range(0, len(B), 16):
        f.write("        .byte " + ",".join(str(x) for x in B[i:i + 16]) + "\n")
print(len(B), "bytes,", B.count(0) - 0, "zero bytes (steps + position args)")
