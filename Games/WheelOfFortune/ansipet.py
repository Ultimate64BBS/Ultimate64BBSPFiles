#!/usr/bin/env python3
"""ansipet.py - turns a piece of ANSI art (CP437 blocks and shades, 16 colours) into PETSCII cells: flat regions of the nearest
of the 16 PETSCII colours, with the black of the screen as the outline (a PETSCII cell has one colour on black).

Each cell is cut into 2x2 pixels in the VGA colours; the cell becomes the best of: empty, solid, upper half, lower half, left half,
right half, in the PETSCII colour nearest to what is lit. The cells are (PETSCII code, colour code, reverse) like the grid of
mkgame.py. preview() writes a PNG of a grid so the result can be looked at before it goes on the board."""

VGA = [(0, 0, 0), (170, 0, 0), (0, 170, 0), (170, 85, 0), (0, 0, 170), (170, 0, 170), (0, 170, 170), (170, 170, 170),
       (85, 85, 85), (255, 85, 85), (85, 255, 85), (255, 255, 85), (85, 85, 255), (255, 85, 255), (85, 255, 255), (255, 255, 255)]

# the PETSCII colours (Pepto's C64 palette) and their colour codes
PET = [("BLK", 0x90, (0, 0, 0)), ("WHI", 0x05, (255, 255, 255)), ("RED", 0x1C, (136, 57, 50)), ("CYA", 0x9F, (103, 182, 189)),
       ("PUR", 0x9C, (139, 63, 150)), ("GRN", 0x1E, (85, 160, 73)), ("BLU", 0x1F, (64, 49, 141)), ("YEL", 0x9E, (191, 206, 114)),
       ("ORA", 0x81, (139, 84, 41)), ("BRN", 0x95, (87, 66, 0)), ("LRD", 0x96, (184, 105, 98)), ("DGR", 0x97, (80, 80, 80)),
       ("MGR", 0x98, (120, 120, 120)), ("LGN", 0x99, (148, 224, 137)), ("LBL", 0x9A, (120, 105, 196)), ("LGR", 0x9B, (159, 159, 159))]


def parse(data, W=80, H=25):
    """ANSI bytes -> grid[r][c] = (CP437 byte, foreground 0-15, background 0-7)"""
    g = [[(0x20, 7, 0)] * W for _ in range(H)]
    r = c = 0
    fg, bg, bold = 7, 0, False
    i, n = 0, len(data)
    while i < n:
        b = data[i]
        if b == 0x1B and i + 1 < n and data[i + 1] == ord('['):
            j = i + 2
            while j < n and not (0x40 <= data[j] <= 0x7E):
                j += 1
            params = data[i + 2:j].decode('latin1')
            cmd = chr(data[j])
            ps = [int(p) if p else 0 for p in params.split(';')] if params else []
            if cmd == 'm':
                for p in ps or [0]:
                    if p == 0: fg, bg, bold = 7, 0, False
                    elif p == 1: bold = True
                    elif p == 22: bold = False
                    elif 30 <= p <= 37: fg = p - 30
                    elif 40 <= p <= 47: bg = p - 40
            elif cmd == 'C': c += ps[0] if ps else 1
            elif cmd == 'D': c -= ps[0] if ps else 1
            elif cmd == 'A': r -= ps[0] if ps else 1
            elif cmd == 'B': r += ps[0] if ps else 1
            elif cmd in 'Hf':
                r = (ps[0] if ps else 1) - 1
                c = (ps[1] if len(ps) > 1 else 1) - 1
            i = j + 1
            continue
        if b == 13: c = 0
        elif b == 10: r += 1
        elif b == 0x1A: break
        else:
            if 0 <= r < H and 0 <= c < W:
                g[r][c] = (b, (fg | 8) if bold else fg, bg)
            c += 1
            if c >= W:
                c = 0
                r += 1
        i += 1
    return g


def pixels(cell):
    """a cell -> its four pixels (upper left, upper right, lower left, lower right) as RGB"""
    ch, fg, bg = cell
    F, B = VGA[fg], VGA[bg]
    mix = lambda a: tuple(int(round(F[k] * a + B[k] * (1 - a))) for k in range(3))
    if ch == 0xDB: return [F] * 4
    if ch == 0xDF: return [F, F, B, B]
    if ch == 0xDC: return [B, B, F, F]
    if ch == 0xDD: return [B, F, B, F]
    if ch == 0xDE: return [F, B, F, B]
    if ch == 0xB0: return [mix(.25)] * 4
    if ch == 0xB1: return [mix(.5)] * 4
    if ch == 0xB2: return [mix(.75)] * 4
    if ch == 0x20: return [B] * 4
    return [F, B, B, B] if ch not in (0xC4, 0xB3) else [B] * 4         # a letter or a line: a dot at most


def dist(a, b):
    return sum((a[k] - b[k]) ** 2 for k in range(3))


def nearest(rgb, skip_black=True):
    best = None
    for idx, (nm, code, c) in enumerate(PET):
        if skip_black and idx == 0:
            continue
        d = dist(rgb, c)
        if best is None or d < best[0]:
            best = (d, code, c)
    return best


def average(px):
    return tuple(sum(p[k] for p in px) // len(px) for k in range(3))


# the shapes: which of the four pixels are lit -> (PETSCII code, reverse)
SHAPES = {(0, 1, 2, 3): (0x20, True), (0, 1): (0xA2, True), (2, 3): (0xA2, False), (0, 2): (0xA1, False), (1, 3): (0xA1, True), (): (0x20, False)}


def convert_cell(cell, black_limit=60 * 60 * 3):
    """-> (code, colour code, reverse, the four pixels as shown)"""
    px = pixels(cell)
    best = None
    for lit, (code, rev) in SHAPES.items():
        if lit:
            col = nearest(average([px[i] for i in lit]))
        else:
            col = (0, 0x05, (0, 0, 0))
        err = 0
        shown = []
        for i in range(4):
            s = col[2] if i in lit else (0, 0, 0)
            shown.append(s)
            err += dist(px[i], s)
        err += 1500 * (0 if len(lit) in (0, 4) else 1)          # a little against the half blocks
        if best is None or err < best[0]:
            best = (err, code, col[1], rev, shown)
    return best[1], best[2], best[3], best[4]


def convert(grid, rows, cols):
    """-> {(r, c): (code, colour, reverse)} for the cells of the window"""
    out = {}
    for r in rows:
        for c in cols:
            code, colour, rev, _ = convert_cell(grid[r][c])
            out[(r, c)] = (code, colour, rev)
    return out


def preview(cells, W, H, path, scale=8):
    """cells: grid[r][c] = (code, colour, reverse) or None -> a PNG (a cell is 8x16, the half blocks are drawn as they are)"""
    from PIL import Image, ImageDraw
    rgb = {code: c for (_, code, c) in PET}
    img = Image.new("RGB", (W * 8 * scale // 4, H * 16 * scale // 4), (0, 0, 0))
    d = ImageDraw.Draw(img)
    cw, ch = 8 * scale // 4, 16 * scale // 4
    for r in range(H):
        for c in range(W):
            cell = cells[r][c]
            if not cell:
                continue
            code, colour, rev = cell
            x, y = c * cw, r * ch
            col = rgb.get(colour, (255, 255, 255))
            if code == 0x20 and rev:
                d.rectangle([x, y, x + cw - 1, y + ch - 1], fill=col)
            elif code == 0xA2:
                d.rectangle([x, y + (0 if rev else ch // 2), x + cw - 1, y + (ch // 2 - 1 if rev else ch - 1)], fill=col)
            elif code == 0xA1:
                d.rectangle([x + (cw // 2 if rev else 0), y, x + (cw - 1 if rev else cw // 2 - 1), y + ch - 1], fill=col)
            elif 0x30 <= code <= 0x5A:                       # text: a coloured dot block is enough for a preview
                d.rectangle([x + 1, y + 3, x + cw - 2, y + ch - 4], fill=col)
            elif code != 0x20:
                d.rectangle([x + 1, y + 3, x + cw - 2, y + ch - 4], fill=col)
    img.save(path)
