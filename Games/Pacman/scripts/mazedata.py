#!/usr/bin/env python3
"""Build the maze data of the Pacman PFile from a Pac-Man.ans (the art is not in this repository).

  python3 mazedata.py Pac-Man.ans            # or set PACMAN_ANS
  -> Games/Pacman/build/maze.inc    64tass include: bitmaps and positions
     Games/Pacman/build/MAZE.ANS    the static maze (frame, walls, dots) for api_show, CP437, ESC colours
     Games/Pacman/build/MAZE.P40    the PETSCII maze for 40 column callers (petmaze.py), one character to a cell
     Games/Pacman/build/maze.txt    the maze as text, to look at

Cell grid: 26 columns x 19 rows (compact.py). One cell is two screen columns by one row. Screen: the frame's
top-left character is at SCR_ROW, SCR_COL (1-based); cell (x, y) is at row SCR_ROW+1+y, column SCR_COL+1+2x.
"""
import os
import sys

from ansgrid import read_ans
from maze import cells, X0, Y0, XN, YN
from compact import compact, textgrid, BLUE, DOT, PELLET, PINK
from petmaze import pet_p40

SCR_ROW, SCR_COL = 3, 14
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'build')
SGR = {BLUE: '1;34', DOT: '1;33', PELLET: '1;37', PINK: '1;35', 7: '0;37'}
CP437_EXTRA = {'·': 0xFA, '■': 0xFE}


def pac_start(grid):
    """The cell (compact x, in original lattice terms) of the C in the art: returns the original column."""
    for r in range(Y0, Y0 + YN):
        for x in range(X0, X0 + 2 * XN + 1):
            if grid[r][x][0] == 'C' and grid[r][x][1] in (11, 3):
                return r - Y0, x
    raise SystemExit('no Pac-Man in the art')


def build(src):
    grid = read_ans(src)
    full = cells(grid)
    cc = compact(full)
    R = len(cc)
    # ---- compact row index of every original row (for the start positions)
    # compact() merges bands, so redo the grouping to map rows
    from compact import is_corridor_row
    rowmap, n, prev = {}, -1, None
    for r, row in enumerate(full):
        kind = 'C' if is_corridor_row(row) else 'B'
        if not (kind == 'B' and prev == 'B'):
            n += 1
        rowmap[r] = n
        prev = kind
    assert n + 1 == R
    pr, px = pac_start(grid)
    pac_y = rowmap[pr]
    pac_x = (px - X0) // 2 + 1          # the C sits between two cells; start on the right one, moving left
    passable = [[c in ' .o' for c in row] for row in cc]
    dots = [[c in '.o' for c in row] for row in cc]
    pellets = [(x, y) for y, row in enumerate(cc) for x, c in enumerate(row) if c == 'o']
    house = [(x, y) for y, row in enumerate(cc) for x, c in enumerate(row) if c in 'HD']
    door = [(x, y) for y, row in enumerate(cc) for x, c in enumerate(row) if c == 'D']
    tunnel = [y for y, row in enumerate(cc) if row[0] == ' ' and row[-1] == ' ']
    return dict(cc=cc, R=R, passable=passable, dots=dots, pellets=pellets, house=house, door=door,
                tunnel=tunnel, pac=(pac_x, pac_y))


def bitmap(rows):
    """Rows of booleans -> bytes, 4 per row (26 bits, column 0 is the top bit of the first byte)."""
    out = []
    for row in rows:
        v = 0
        for x, b in enumerate(row):
            if b:
                v |= 1 << (31 - x)
        out += [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255]
    return out


def unbitmap(data, rows):
    res = []
    for y in range(rows):
        v = int.from_bytes(bytes(data[4 * y:4 * y + 4]), 'big')
        res.append([bool(v & (1 << (31 - x))) for x in range(XN)])
    return res


def ans_bytes(g):
    out = bytearray(b'\x1b[0m')
    for i, row in enumerate(g):
        out += b'\x1b[%d;%dH' % (SCR_ROW + i, SCR_COL)
        cur = None
        for ch, col, _ in row:
            if ch == ' ':
                out += b' '
                continue
            if col != cur:
                out += b'\x1b[0;' + SGR[col].encode() + b'm'
                cur = col
            out.append(CP437_EXTRA.get(ch) or ord(ch.encode('cp437')))
    out += b'\x1b[0m'
    return bytes(out)


def inc_text(d):
    def table(name, data, per=4):
        lines = [f'{name}:']
        for i in range(0, len(data), per):
            lines.append('    .byte ' + ', '.join('$%02x' % b for b in data[i:i + per]))
        return '\n'.join(lines)
    ndots = sum(map(sum, d['dots']))
    lines = [
        '; maze.inc: made by scripts/mazedata.py, do not edit',
        f'MZ_W = {XN}',
        f'MZ_H = {d["R"]}',
        f'MZ_DOTS = {ndots}',
        f'MZ_SCR_ROW = {SCR_ROW}',
        f'MZ_SCR_COL = {SCR_COL}',
        f'MZ_PAC_X = {d["pac"][0]}',
        f'MZ_PAC_Y = {d["pac"][1]}',
        f'MZ_TUNNEL_Y = {d["tunnel"][0]}',
        f'MZ_HOUSE_X0 = {min(x for x, y in d["house"])}',
        f'MZ_HOUSE_X1 = {max(x for x, y in d["house"])}',
        f'MZ_HOUSE_Y0 = {min(y for x, y in d["house"])}',
        f'MZ_HOUSE_Y1 = {max(y for x, y in d["house"])}',
        f'MZ_DOOR_X0 = {min(x for x, y in d["door"])}',
        f'MZ_DOOR_X1 = {max(x for x, y in d["door"])}',
        f'MZ_DOOR_Y = {d["door"][0][1]}',
        '',
        '; one row = 4 bytes, column 0 is bit 7 of the first byte',
        table('mz_pass', bitmap(d['passable'])),
        table('mz_dots', bitmap(d['dots'])),
        'mz_pellets:',
        '    .byte ' + ', '.join(f'{x}, {y}' for x, y in d['pellets']),
    ]
    return '\n'.join(lines) + '\n'


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else os.environ.get('PACMAN_ANS')
    if not src:
        raise SystemExit(__doc__)
    d = build(src)
    os.makedirs(OUT, exist_ok=True)
    g = textgrid(d['cc'], 'box')
    open(os.path.join(OUT, 'maze.inc'), 'w', encoding='utf-8').write(inc_text(d))
    open(os.path.join(OUT, 'MAZE.ANS'), 'wb').write(ans_bytes(g))
    # the same maze without dots and pellets: the debug key (!) of the game shows it to try the end of a level
    open(os.path.join(OUT, 'MAZED.ANS'), 'wb').write(ans_bytes(g).replace(b'\xfa', b' ').replace(b'\xfe', b' '))
    # the PETSCII maze for 40 column callers (PACMAN2.PF), and its dotless twin
    open(os.path.join(OUT, 'MAZE.P40'), 'wb').write(pet_p40(d['cc']))
    open(os.path.join(OUT, 'MAZED.P40'), 'wb').write(pet_p40(d['cc'], dots=False))
    open(os.path.join(OUT, 'maze.txt'), 'w', encoding='utf-8').write(''.join(''.join(c[0] for c in r) + '\n' for r in g))
    print('cells %dx%d, dots %d (pellets %d), pac start (%d,%d), tunnel rows %s' % (
        XN, d['R'], sum(map(sum, d['dots'])), len(d['pellets']), d['pac'][0], d['pac'][1], d['tunnel']))
    return d


if __name__ == '__main__':
    main()
