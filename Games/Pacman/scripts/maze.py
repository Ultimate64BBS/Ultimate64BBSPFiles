"""Turn Pac-Man.ans (Philippe Majerus) into a cell grid and render half-block mockups.

Usage: python3 maze.py Pac-Man.ans out_dir
The art is not stored in this repository; point the script at your own copy.
"""
import sys, os
from ansgrid import read_ans
from PIL import Image, ImageDraw, ImageFont

BOX = set('┌┐└┘│─╔╗╚╝║═╤╧╟╢╖╜╕╛╞╡╪╫┬┴├┤┼╠╣╦╩╬╒╓╘╙')
X0, XN = 4, 26          # first lattice column, number of cells across
Y0, YN = 3, 29          # first lattice row, number of cell rows
DOOR_ROW = 14

def cells(grid):
    """Return rows of cell classes: W wall, . dot, o pellet, ' ' empty, H ghost house, D door."""
    ch = lambda r, k: grid[Y0 + r][X0 + 2 * k][0]
    cls = [[None] * XN for _ in range(YN)]
    for r in range(YN):
        for k in range(XN):
            c = ch(r, k)
            if c in BOX:
                cls[r][k] = 'W'
            elif c == '·' or c == '∙' or c == '\xfa':
                cls[r][k] = '.'
            elif c == 'o':
                cls[r][k] = 'o'
    # the door is the '─' run inside the ghost house top (row 14)
    dr = DOOR_ROW - Y0
    for k in range(XN):
        if ch(dr, k) == '─' and grid[Y0 + dr][X0 + 2 * k - 2][0] in '═─' and grid[Y0 + dr][X0 + 2 * k + 2][0] in '═─':
            cls[dr][k] = 'D'
    # corridor: unmarked cells reachable from a dot
    seed = next((r, k) for r in range(YN) for k in range(XN) if cls[r][k] == '.')
    seen = set()
    st = [seed]
    while st:
        r, k = st.pop()
        if (r, k) in seen or not (0 <= r < YN and 0 <= k < XN) or cls[r][k] in ('W', 'D'):
            continue
        seen.add((r, k))
        if cls[r][k] is None:
            cls[r][k] = ' '
        st += [(r + 1, k), (r - 1, k), (r, k + 1), (r, k - 1)]
    # ghost house: cells holding the A glyphs, flood the unmarked cells around them
    a = [(r, (x - X0) // 2) for r in range(YN) for x in range(X0, X0 + 2 * XN)
         if grid[Y0 + r][x][0] == 'A' and cls[r][(x - X0) // 2] is None]
    st = list(a)
    while st:
        r, k = st.pop()
        if not (0 <= r < YN and 0 <= k < XN) or cls[r][k] is not None:
            continue
        cls[r][k] = 'H'
        st += [(r + 1, k), (r - 1, k), (r, k + 1), (r, k - 1)]
    for r in range(YN):
        for k in range(XN):
            if cls[r][k] is None:
                cls[r][k] = 'W'      # enclosed by walls: solid mass
    return cls

PAL = [(0,0,0),(170,0,0),(0,170,0),(170,85,0),(0,0,170),(170,0,170),(0,170,170),(170,170,170),
       (85,85,85),(255,85,85),(85,255,85),(255,255,85),(85,85,255),(255,85,255),(85,255,255),(255,255,255)]
BLUE, WBLUE, DOT, PELLET, PINK = 4, 12, 3, 11, 13

def halves(cls, outline, dotcol):
    """Per cell: list of 2 (left,right) colour index or None for each cell row."""
    H = len(cls)
    def is_wall(r, k):
        return 0 <= r < H and 0 <= k < XN and cls[r][k] == 'W'
    def colour(r, k):
        c = cls[r][k]
        if c == 'W':
            if outline:
                edge = not (is_wall(r-1,k) and is_wall(r+1,k) and is_wall(r,k-1) and is_wall(r,k+1))
                return (WBLUE, WBLUE) if edge else (None, None)
            return (BLUE, BLUE)
        if c == 'D': return (PINK, PINK)
        if c == '.': return (dotcol, None)
        if c == 'o': return (PELLET, PELLET)
        return (None, None)
    return [[colour(r, k) for k in range(XN)] for r in range(H)]

def textrows(cls, outline, dotcol):
    hv = halves(cls, outline, dotcol)
    rows = []
    for t in range(0, len(cls), 2):
        top = hv[t]
        bot = hv[t + 1] if t + 1 < len(cls) else [(None, None)] * XN
        row = []
        for k in range(XN):
            for side in (0, 1):
                a, b = top[k][side], bot[k][side]
                if a is None and b is None: row.append((' ', 7, 0))
                elif a == b: row.append(('█', a, 0))
                elif b is None: row.append(('▀', a, 0))
                elif a is None: row.append(('▄', b, 0))
                else: row.append(('▀', a, b))
        rows.append(row)
    return rows

def draw(rows, path, sprites=()):
    W = len(rows[0]) * 16
    img = Image.new('RGB', (W + 32, (len(rows) + 4) * 32), (0, 0, 0))
    d = ImageDraw.Draw(img)
    cw, chh = 16, 32
    ox, oy = 16, 32
    for r, row in enumerate(rows):
        for c, (ch, fg, bg) in enumerate(row):
            x, y = ox + c * cw, oy + r * chh
            if bg: d.rectangle([x, y, x + cw - 1, y + chh - 1], fill=PAL[bg])
            if ch == '█': d.rectangle([x, y, x + cw - 1, y + chh - 1], fill=PAL[fg])
            elif ch == '▀': d.rectangle([x, y, x + cw - 1, y + chh // 2 - 1], fill=PAL[fg])
            elif ch == '▄': d.rectangle([x, y + chh // 2, x + cw - 1, y + chh - 1], fill=PAL[fg])
    img.save(path)

if __name__ == '__main__':
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    g = read_ans(src)
    cls = cells(g)
    with open(os.path.join(out, 'cells.txt'), 'w', encoding='utf-8') as f:
        for row in cls: f.write(''.join(row) + '\n')
    for name, outline, dotc in (('solid', False, DOT), ('outline', True, DOT), ('outline_bright', True, PELLET)):
        draw(textrows(cls, outline, dotc), os.path.join(out, name + '.png'))
    print('\n'.join(''.join(r) for r in cls))
