#!/usr/bin/env python3
"""The maze of the PETSCII (40 column) Pac-Man: a small maze of 18 x 10 cells, every cell 2 x 2 characters
(Pac-Man and the ghosts are 2 x 2 characters too), walls outlined with the C64 line characters.

  python3 petmaze2.py     -> build/mazep.inc   the constants and tables (the names of maze.inc)
                             build/MAZE.P40    the maze for api_show (the dots and pellets are in it)
                             build/MAZED.P40   the same without dots and pellets (the debug key)
                             build/MAZE.P80, MAZED.P80   the same 20 columns to the right, for an 80 column screen

Legend: # wall, H wall of the ghost house, D its door, . dot, o power pellet, blank: a way without a dot.
Screen: the frame's top left character is at row 3, column 2 (1-based); cell (x, y) is at row 4 + 2y, column 3 + 2x.
"""
import os

ROWS = [
    "o................o",
    ".##.###.##.###.##.",
    "..................",
    ".##.#.######.#.##.",
    "  ..............  ",
    ".##.#.HHDDHH.#.##.",
    ".##.#.H    H.#.##.",
    ".##.#.HHHHHH.#.##.",
    ".##.#.######.#.##.",
    "o........ .......o",
]
# the wide maze (30 x 10 cells) for an 80 column screen: the left half is written, the right half is its mirror image
HALF = [
    "o..............",
    ".##.###.##.###.",
    "...............",
    ".##.#.##.###.#.",
    "  .............",
    ".##.#.##.#..HHD",
    ".##.#.##.#..H  ",
    ".##.#.##.#..HHH",
    ".##.#.##.#.####",
    "o..............",
]
ROWS_W = [h + h[::-1] for h in HALF]
ROWS_W[9] = ROWS_W[9][:15] + ' ' + ROWS_W[9][16:]
PAC_W = (15, 9)
DBG_W = (13, 9)
PAC = (9, 9)          # where Pac-Man starts, moving left
DBG = (7, 9)          # the debug key leaves this dot (two cells from the start)
SCR_ROW, SCR_COL = 3, 2
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'build')

# PETSCII
WALL, DOT, PELLET, DOOR, TEXT = 0x9A, 0x9B, 0x9E, 0x96, 0x05      # colours: light blue, grey, yellow, light red, white
LINES = {
    (0, 1, 0, 1): 0xC0, (0, 1, 0, 0): 0xC0, (0, 0, 0, 1): 0xC0, (1, 0, 1, 0): 0xDD, (1, 0, 0, 0): 0xDD, (0, 0, 1, 0): 0xDD,
    (0, 1, 1, 0): 0xB0, (0, 0, 1, 1): 0xAE, (1, 1, 0, 0): 0xAD, (1, 0, 0, 1): 0xBD,
    (1, 1, 1, 0): 0xAB, (1, 0, 1, 1): 0xB3, (0, 1, 1, 1): 0xB2, (1, 1, 0, 1): 0xB1, (1, 1, 1, 1): 0xDB,
}
DIRS = ((-1, 0), (0, 1), (1, 0), (0, -1))
RING = ((0xD5, 0xC9), (0xCA, 0xCB))      # the pellet: a ring of four round corners


def check(rows, PAC=PAC):
    """Every way has two exits, everything is connected (the tunnel rows wrap round)."""
    H, W = len(rows), len(rows[0])
    assert all(len(r) == W for r in rows)
    ok = lambda x, y: 0 <= x < W and 0 <= y < H and rows[y][x] in ' .o'
    tun = [y for y, r in enumerate(rows) if r[0] == ' ' and r[-1] == ' ']
    for y in range(H):
        for x in range(W):
            if ok(x, y) and not (rows[y][x] == ' ' and y not in tun):      # (the house is closed)
                n = sum(1 for a, b in DIRS_X if ok(x + a, y + b) or (y in tun and x + a in (-1, W)))
                assert n >= 2, 'dead end at %d,%d' % (x, y)
    seen, st = set(), [PAC]
    while st:
        x, y = st.pop()
        if (x, y) in seen:
            continue
        seen.add((x, y))
        for a, b in DIRS_X:
            nx = x + a
            if y in tun:
                nx %= W
            if ok(nx, y + b):
                st.append((nx, y + b))
    free = {(x, y) for y in range(H) for x in range(W) if ok(x, y)}
    interior = {(x, y) for y in range(H) for x in range(W) if rows[y][x] == ' ' and (y not in tun)}
    assert not (free - seen - interior), sorted(free - seen - interior)
    return tun


DIRS_X = ((0, 1), (0, -1), (1, 0), (-1, 0))


def char_grid(rows):
    """The frame and the walls at character resolution: rows of (code, colour) for walls and the door, None elsewhere."""
    H, W = len(rows), len(rows[0])
    R, C = 2 * H, 2 * W
    tun = [y for y, r in enumerate(rows) if r[0] == ' ' and r[-1] == ' ']

    def kind(r, k):                       # r, k: character row and column inside the maze
        return rows[r // 2][k // 2]
    HH, WW = R + 2, C + 2
    mask = [[False] * WW for _ in range(HH)]
    for r in range(HH):
        for k in range(WW):
            if r in (0, HH - 1) or k in (0, WW - 1):
                mask[r][k] = True
            else:
                mask[r][k] = kind(r - 1, k - 1) in '#HD'
    for y in tun:
        for r in (2 * y + 1, 2 * y + 2):
            mask[r][0] = mask[r][WW - 1] = False

    def m(r, k):
        return mask[r][k] if 0 <= r < HH and 0 <= k < WW else False

    def n8(r, k):
        return [(r + a, k + b) for a in (-1, 0, 1) for b in (-1, 0, 1) if a or b]
    border = [[mask[r][k] and any(not m(*q) for q in n8(r, k)) for k in range(WW)] for r in range(HH)]

    def joined(p, q):
        if not (0 <= q[0] < HH and 0 <= q[1] < WW and border[q[0]][q[1]]):
            return False
        for x in n8(*p):
            if not m(*x) and x in n8(*q) and (abs(x[0] - p[0]) + abs(x[1] - p[1]) == 1 or abs(x[0] - q[0]) + abs(x[1] - q[1]) == 1):
                return True
        return False
    out = [[None] * WW for _ in range(HH)]
    for r in range(HH):
        for k in range(WW):
            if not (mask[r][k] and border[r][k]):
                continue
            inside = 1 <= r <= R and 1 <= k <= C
            if inside and kind(r - 1, k - 1) == 'D':
                if not m(r - 1, k):                 # the top row of the door cell: the gate
                    out[r][k] = (0xC0, DOOR)
                continue                            # (its lower row stays open)
            conn = tuple(int(joined((r, k), (r + a, k + b))) for a, b in DIRS)
            out[r][k] = (LINES.get(conn, 0xDB), WALL)
    return out


def p40(rows, dots=True, left=SCR_COL):
    H, W = len(rows), len(rows[0])
    g = char_grid(rows)
    out = bytearray([0x93, 0x8E])
    out += bytes([0x11] * (SCR_ROW - 1))
    colour = None
    for r in range(len(g)):
        if r:
            out.append(0x0D)
        out += bytes([0x1D] * (left - 1))
        for k in range(len(g[0])):
            cell = g[r][k]
            if cell is None and 1 <= r <= 2 * H and 1 <= k <= 2 * W and dots:
                y, x = (r - 1) // 2, (k - 1) // 2
                sy, sx = (r - 1) % 2, (k - 1) % 2
                c = rows[y][x]
                if c == '.' and sy == 0 and sx == 0:
                    cell = (0x2E, DOT)
                elif c == 'o':
                    cell = (RING[sy][sx], PELLET)
            if cell is None:
                cell = (0x20, TEXT)
            code, col = cell
            if code != 0x20 and col != colour:
                out.append(col)
                colour = col
            out.append(code)
    return bytes(out)


def bitmap(rows, pick):
    out = []
    for row in rows:
        v = 0
        for x, c in enumerate(row):
            if pick(c):
                v |= 1 << (31 - x)
        out += [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255]
    return out


def inc_text(rows, PAC=PAC, DBG=DBG):
    H, W = len(rows), len(rows[0])
    tun = check(rows, PAC)
    dots = sum(r.count('.') + r.count('o') for r in rows)
    house = [(x, y) for y in range(H) for x in range(W) if rows[y][x] in 'HD']
    door = [(x, y) for y in range(H) for x in range(W) if rows[y][x] == 'D']
    pellets = [(x, y) for y in range(H) for x in range(W) if rows[y][x] == 'o']

    def table(name, data):
        return name + ':\n' + '\n'.join('    .byte ' + ', '.join('$%02x' % b for b in data[i:i + 4]) for i in range(0, len(data), 4))
    dx, dy = DBG
    lines = [
        '; maze include: made by scripts/petmaze2.py, do not edit',
        f'MZ_W = {W}', f'MZ_H = {H}', f'MZ_DOTS = {dots}',
        f'MZ_SCR_ROW = {SCR_ROW}', f'MZ_SCR_COL = {SCR_COL}',
        f'MZ_PAC_X = {PAC[0]}', f'MZ_PAC_Y = {PAC[1]}', f'MZ_TUNNEL_Y = {tun[0]}',
        f'MZ_HOUSE_X0 = {min(x for x, y in house)}', f'MZ_HOUSE_X1 = {max(x for x, y in house)}',
        f'MZ_HOUSE_Y0 = {min(y for x, y in house)}', f'MZ_HOUSE_Y1 = {max(y for x, y in house)}',
        f'MZ_DOOR_X0 = {min(x for x, y in door)}', f'MZ_DOOR_X1 = {max(x for x, y in door)}', f'MZ_DOOR_Y = {door[0][1]}',
        f'MZ_FR1 = {dots * 3 // 10}', f'MZ_FR2 = {dots * 7 // 10}',
        f'MZ_DBG_X = {dx}', f'MZ_DBG_Y = {dy}', f'MZ_DBG_O = {4 * dy + (dx >> 3)}', f'MZ_DBG_M = {0x80 >> (dx & 7)}',
        '', '; one row = 4 bytes, column 0 is bit 7 of the first byte',
        table('mz_pass', bitmap(rows, lambda c: c in ' .o')),
        table('mz_dots', bitmap(rows, lambda c: c in '.o')),
        'mz_pellets:', '    .byte ' + ', '.join(f'{x}, {y}' for x, y in pellets),
    ]
    return '\n'.join(lines) + '\n'


def main_wide():
    open(os.path.join(OUT, 'mazew.inc'), 'w').write(inc_text(ROWS_W, PAC_W, DBG_W))
    open(os.path.join(OUT, 'MAZEW.P80'), 'wb').write(p40(ROWS_W))
    open(os.path.join(OUT, 'MAZEWD.P80'), 'wb').write(p40(ROWS_W, dots=False))
    print('wide maze %dx%d, dots %d, ok' % (len(ROWS_W[0]), len(ROWS_W), sum(r.count('.') + r.count('o') for r in ROWS_W)))


def main():
    os.makedirs(OUT, exist_ok=True)
    open(os.path.join(OUT, 'mazep.inc'), 'w').write(inc_text(ROWS))
    open(os.path.join(OUT, 'MAZE.P40'), 'wb').write(p40(ROWS))
    open(os.path.join(OUT, 'MAZED.P40'), 'wb').write(p40(ROWS, dots=False))
    # 80 columns: the same picture 20 columns further right, in the middle (the game adds 20 to every column)
    open(os.path.join(OUT, 'MAZE.P80'), 'wb').write(p40(ROWS, left=SCR_COL + 20))
    open(os.path.join(OUT, 'MAZED.P80'), 'wb').write(p40(ROWS, dots=False, left=SCR_COL + 20))
    print('maze %dx%d, dots %d, %s' % (len(ROWS[0]), len(ROWS), sum(r.count('.') + r.count('o') for r in ROWS), 'ok'))


if __name__ == '__main__':
    main()
    main_wide()
