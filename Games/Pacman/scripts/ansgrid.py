"""Read a CP437 .ANS file into a grid of (char, fg, bg) with the ANSI 16 colour indices (fg 0-15)."""
import re

def read_ans(path, width=80, height=60):
    with open(path, 'rb') as f:
        data = f.read()
    i = data.find(b'\x1a')
    if i >= 0:
        data = data[:i]
    data = re.sub(rb'\x1b\]8;;.*?\x1b\\', b'', data)
    data = re.sub(rb'\x1b\]8;;[^\x1b]*?(?=\x1b|$)', b'', data)
    grid = [[(' ', 7, 0)] * width for _ in range(height)]
    x = y = 0
    fg, bg, bold = 7, 0, False
    pos = 0
    while pos < len(data):
        b = data[pos]
        if b == 0x1b and data[pos + 1:pos + 2] == b'[':
            m = re.match(rb'\x1b\[([0-9;]*)([A-Za-z])', data[pos:])
            if m:
                pos += m.end()
                args = [int(a) if a else 0 for a in m.group(1).split(b';')] if m.group(1) else [0]
                if m.group(2) == b'm':
                    for a in args:
                        if a == 0: fg, bg, bold = 7, 0, False
                        elif a == 1: bold = True
                        elif a == 22: bold = False
                        elif 30 <= a <= 37: fg = a - 30
                        elif 40 <= a <= 47: bg = a - 40
                        elif 90 <= a <= 97: fg = a - 90 + 8
                        elif 100 <= a <= 107: bg = a - 100 + 8
                continue
        if b == 0x1b:
            pos += 1
            continue
        pos += 1
        if b == 10: y += 1; x = 0; continue
        if b == 13: x = 0; continue
        if y < height and x < width:
            grid[y][x] = (bytes([b]).decode('cp437'), fg + (8 if bold and fg < 8 else 0), bg)
        x += 1
        if x >= width: x = 0; y += 1
    return grid
