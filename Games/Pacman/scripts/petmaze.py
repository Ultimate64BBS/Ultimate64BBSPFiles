"""The PETSCII maze for 40 column callers: one character per maze cell (26 x 19 cells), walls outlined with the C64 line
characters, joined by what they border, like compact.textgrid but one character wide.

  pet_p40(cc, dots=True) -> the bytes of MAZE.P40 (MAZED.P40 without dots and pellets): clear, upper case set, then the frame
  and the cells from screen row 3, column 7 (1-based); cell (x, y) is at row 4+y, column 8+x.
"""

DIRS = ((-1, 0), (0, 1), (1, 0), (0, -1))     # up, right, down, left
# PETSCII (upper case / graphics set) codes
LINES = {
    (0, 1, 0, 1): 0xC0, (0, 1, 0, 0): 0xC0, (0, 0, 0, 1): 0xC0,                 # horizontal
    (1, 0, 1, 0): 0xDD, (1, 0, 0, 0): 0xDD, (0, 0, 1, 0): 0xDD,                 # vertical
    (0, 1, 1, 0): 0xB0, (0, 0, 1, 1): 0xAE, (1, 1, 0, 0): 0xAD, (1, 0, 0, 1): 0xBD,   # corners
    (1, 1, 1, 0): 0xAB, (1, 0, 1, 1): 0xB3, (0, 1, 1, 1): 0xB2, (1, 1, 0, 1): 0xB1,   # tees
    (1, 1, 1, 1): 0xDB,
}
WALL, DOT, PELLET, DOOR, TEXT = 0x9A, 0x9B, 0x9E, 0x96, 0x05      # light blue, light grey, white, light red
BALL, PERIOD, HLINE = 0xA0, 0x2E, 0xC0      # marks a pellet: drawn as a solid yellow block (reverse on, space, reverse off)


def pet_grid(cc):
    """Rows of (code, colour) for the frame and the cells: (R + 2) x (C + 2)."""
    R, C = len(cc), len(cc[0])
    H, W = R + 2, C + 2
    mask = [[False] * W for _ in range(H)]
    for r in range(H):
        for k in range(W):
            if r in (0, H - 1) or k in (0, W - 1):
                mask[r][k] = True
            else:
                mask[r][k] = cc[r - 1][k - 1] in 'WHD'
    for r in range(R):
        if cc[r][0] == ' ' and cc[r][-1] == ' ':
            mask[r + 1][0] = mask[r + 1][W - 1] = False

    def m(r, k):
        return mask[r][k] if 0 <= r < H and 0 <= k < W else False

    def n8(r, k):
        return [(r + dr, k + dk) for dr in (-1, 0, 1) for dk in (-1, 0, 1) if dr or dk]
    border = [[mask[r][k] and any(not m(*q) for q in n8(r, k)) for k in range(W)] for r in range(H)]

    def joined(p, q):
        if not (border[q[0]][q[1]] if 0 <= q[0] < H and 0 <= q[1] < W else False):
            return False
        for x in n8(*p):
            if not m(*x) and x in n8(*q) and (abs(x[0] - p[0]) + abs(x[1] - p[1]) == 1 or abs(x[0] - q[0]) + abs(x[1] - q[1]) == 1):
                return True
        return False
    rows = []
    for r in range(H):
        row = []
        for k in range(W):
            if mask[r][k]:
                if not border[r][k]:
                    row.append((0x20, TEXT))
                    continue
                if 1 <= r <= R and 1 <= k <= C and cc[r - 1][k - 1] == 'D' and not m(r - 1, k):
                    row.append((HLINE, DOOR))
                    continue
                conn = tuple(int(joined((r, k), (r + dr, k + dk))) for dr, dk in DIRS)
                row.append((LINES.get(conn, 0xDB), WALL))
            elif 1 <= r <= R and 1 <= k <= C and cc[r - 1][k - 1] == '.':
                row.append((PERIOD, DOT))
            elif 1 <= r <= R and 1 <= k <= C and cc[r - 1][k - 1] == 'o':
                row.append((BALL, PELLET))
            else:
                row.append((0x20, TEXT))
        rows.append(row)
    return rows


def pet_p40(cc, dots=True, first_row=3, first_col=7):
    out = bytearray([0x93, 0x8E])
    out += bytes([0x11] * (first_row - 1))                 # down to the first row (the clear leaves the cursor at the top)
    colour = None
    for i, row in enumerate(pet_grid(cc)):
        if i:
            out += bytes([0x0D])
        out += bytes([0x1D] * (first_col - 1))
        for code, col in row:
            if not dots and code in (PERIOD, BALL) and col in (DOT, PELLET):
                code, col = 0x20, TEXT
            if code != 0x20 and col != colour:
                out.append(col)
                colour = col
            if code == BALL and col == PELLET:      # a pellet: a reversed space, a solid block
                out += bytes([0x12, 0x20, 0x92])
            else:
                out.append(code)
    return bytes(out)
