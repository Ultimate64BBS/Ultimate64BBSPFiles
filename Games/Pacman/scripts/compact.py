"""Compact maze: every corridor row stays one text row, each wall band shrinks to one row of box lines.

Usage: python3 compact.py Pac-Man.ans out_dir
"""
import sys, os
from ansgrid import read_ans
from maze import cells, XN
from PIL import Image, ImageDraw, ImageFont

BLUE, DIM, DOT, PELLET, PINK = 12, 4, 11, 15, 13

def is_corridor_row(row):
    run = best = 0
    for c in row:
        run = run + 1 if c in ' .oD' else 0
        best = max(best, run)
    return best >= 6

def compact(cls):
    groups = []                       # (kind, [row indexes])
    for r, row in enumerate(cls):
        kind = 'C' if is_corridor_row(row) else 'B'
        if groups and groups[-1][0] == kind == 'B':
            groups[-1][1].append(r)
        else:
            groups.append((kind, [r]))
    out = []
    for kind, rs in groups:
        rowcls = []
        for k in range(XN):
            col = [cls[r][k] for r in rs]
            if kind == 'C':
                rowcls.append(col[0])
            elif 'H' in col or 'D' in col:
                rowcls.append('D' if 'D' in col else 'H')
            elif 'W' in col:
                rowcls.append('W')
            elif 'o' in col:
                rowcls.append('o')
            elif '.' in col:
                rowcls.append('.')
            else:
                rowcls.append(' ')
        out.append(rowcls)
    return out

GLYPH = {
    (0,0,0,0): ' ',
    (1,0,0,0): '║', (0,0,1,0): '║', (1,0,1,0): '║',
    (0,1,0,0): '═', (0,0,0,1): '═', (0,1,0,1): '═',
    (0,1,1,0): '╔', (0,0,1,1): '╗', (1,1,0,0): '╚', (1,0,0,1): '╝',
    (1,1,1,0): '╠', (1,0,1,1): '╣', (0,1,1,1): '╦', (1,1,0,1): '╩', (1,1,1,1): '╬',
}
DIRS = ((-1, 0), (0, 1), (1, 0), (0, -1))     # up, right, down, left

def textgrid(cc, wall='box'):
    """Char grid (2 chars per cell, 1 row per compact row) inside a one char frame.

    The wall mask (walls, ghost house, frame) is outlined: a mask char is drawn when a neighbour is empty, and two
    neighbouring outline chars are joined when they border the same empty char."""
    R, C = len(cc), XN * 2
    H, W = R + 2, C + 2
    mask = [[False] * W for _ in range(H)]
    for r in range(H):
        for k in range(W):
            if r in (0, H - 1) or k in (0, W - 1):
                mask[r][k] = True
            else:
                mask[r][k] = cc[r - 1][(k - 1) // 2] in 'WHD'
    for r in range(R):                       # open the frame where the tunnel is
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
            if not m(*x) and x in n8(*q) and (abs(x[0]-p[0]) + abs(x[1]-p[1]) == 1 or abs(x[0]-q[0]) + abs(x[1]-q[1]) == 1):
                return True
        return False
    rows = []
    for r in range(H):
        row = []
        for k in range(W):
            if mask[r][k]:
                if wall == 'solid':
                    row.append(('█', DIM, 0))
                    continue
                if not border[r][k]:
                    row.append((' ', 7, 0))
                    continue
                conn = tuple(int(joined((r, k), (r + dr, k + dk))) for dr, dk in DIRS)
                ch = GLYPH.get(conn, ' ')
                if ch == ' ':
                    ch = '■'
                col = BLUE
                if 1 <= r <= R and 1 <= k <= C and cc[r - 1][(k - 1) // 2] == 'D' and not m(r - 1, k):
                    ch, col = '─', PINK
                row.append((ch, col, 0))
            else:
                if 1 <= r <= R and 1 <= k <= C:
                    c = cc[r - 1][(k - 1) // 2]
                    if c == '.':
                        row.append(('·' if (k - 1) % 2 == 0 else ' ', DOT, 0)); continue
                    if c == 'o':
                        row.append(('■' if (k - 1) % 2 == 0 else ' ', PELLET, 0)); continue
                row.append((' ', 7, 0))
        rows.append(row)
    return rows

PAL = [(0,0,0),(170,0,0),(0,170,0),(170,85,0),(0,0,170),(170,0,170),(0,170,170),(170,170,170),
       (85,85,85),(255,85,85),(85,255,85),(255,255,85),(85,85,255),(255,85,255),(85,255,255),(255,255,255)]

def draw(rows, path, labels=()):
    font = ImageFont.truetype("C:/Windows/Fonts/consola.ttf", 22)
    cw, chh = 13, 26
    img = Image.new('RGB', ((len(rows[0]) + 4) * cw, (len(rows) + 4) * chh), (0, 0, 0))
    d = ImageDraw.Draw(img)
    for r, row in enumerate(rows):
        for c, (ch, fg, bg) in enumerate(row):
            if ch != ' ':
                d.text(((c + 2) * cw, (r + 2) * chh), ch, font=font, fill=PAL[fg])
    img.save(path)

if __name__ == '__main__':
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    cc = compact(cells(read_ans(src)))
    print(len(cc), 'text rows')
    print('\n'.join(''.join(r) for r in cc))
    g = textgrid(cc, 'box')
    W = len(g[0])
    def put(r, k, text, col):
        for i, ch in enumerate(text):
            g[r][k + i] = (ch, col, 0)
    mid = W // 2
    for dk, col in ((-3, 9), (-1, 14), (1, 13), (3, 6)):             # ghosts in the house
        put(9, mid + dk, 'A', col)
    put(15, mid, 'C', 11)                                            # Pac-Man at the start
    head = [(' ', 7, 0)] * W
    foot = [(' ', 7, 0)] * W
    def line(text, col, width=W):
        return [(text[i] if i < len(text) else ' ', col, 0) for i in range(width)]
    head = line(' 1UP        HIGH SCORE', 15)
    head2 = line('  00             00', 15)
    foot = line('  C  C  C                  δ', 11)
    draw([head, head2] + g + [foot], os.path.join(out, 'compact_final.png'))
    draw(g, os.path.join(out, 'compact_box.png'))
    with open(os.path.join(out, 'maze_compact.txt'), 'w', encoding='utf-8') as f:
        for row in g: f.write(''.join(c[0] for c in row) + '\n')
