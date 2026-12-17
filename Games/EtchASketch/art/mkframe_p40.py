#!/usr/bin/env python3
"""mkframe_p40.py - writes FRAME.P40 and FRAME.P80, the PETSCII frames of SKETCH (40 and 80 column PETSCII callers).

Every row is 39 (P40) or 79 (P80) characters and a carriage return: a 40th (80th) character would wrap on a screen of exactly that
width and the carriage return after it would skip a row. The canvas starts at screen row 2, column 2 (SKETCH.ASM: roff_t, coff_t):
35 x 17 cells in P40, 75 x 18 in P80. The wheels are on row 21: columns 3-4 and 34-35 (P40), 3-4 and 74-75 (P80). Red is reverse
spaces; the canvas and the title are plain. The title is centred."""
import os

RED, WHITE, RVS, OFF, CLR = 0x1C, 0x05, 0x12, 0x92, 0x93


def red(n):
    return bytes([RVS, RED]) + b" " * n + bytes([OFF])


def frame(W, canvas_cols, canvas_rows):
    out = bytearray([CLR, WHITE])
    title = b"CNET-A-SKETCH"
    left = (W - len(title)) // 2
    out += b" " * left + title + b" " * (W - len(title) - left) + b"\r"            # row 0
    out += red(W) + b"\r"                                                          # row 1
    for r in range(canvas_rows):                                                   # the canvas
        out += red(2) + b" " * canvas_cols + red(2) + b"\r"
    for r in range(2 + canvas_rows, 24):                                           # the bottom band; the wheels' row is 21
        if r == 21:
            mid = W - 3 - 2 - 2 - 3
            out += (bytes([RVS, RED]) + b"   " + bytes([WHITE]) + b"  " + bytes([RED]) + b" " * mid + bytes([WHITE]) + b"  "
                    + bytes([RED]) + b"   " + bytes([OFF]) + b"\r")
        else:
            out += red(W) + b"\r"
    out += bytes([WHITE])
    return bytes(out)


here = os.path.dirname(os.path.abspath(__file__))
for name, W, cols, rows in (("FRAME.P40", 39, 35, 17), ("FRAME.P80", 79, 75, 18)):
    data = frame(W, cols, rows)
    with open(os.path.join(here, name), "wb") as f:
        f.write(data)
    print(name, len(data), "bytes")
