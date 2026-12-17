#!/usr/bin/env python3
"""mkframe_p40.py - writes FRAME.P40, the PETSCII frame of SKETCH (a 40 column frame; an 80 column PETSCII caller gets it too).

Every row is 39 characters and a carriage return: the same file works on a 40 and an 80 column PETSCII screen (a 40th character
would wrap on one and not on the other). The canvas is screen rows 2-18 and columns 2-36 (SKETCH.ASM: ROFF_P, COFF_P, ROWS_P, COLS_P),
the knobs are at row 21, columns 3-4 and 34-35 (KNL, KNR). Red is reverse spaces; the canvas and the title are plain."""
import os

RED, WHITE, RVS, OFF, CLR = 0x1C, 0x05, 0x12, 0x92, 0x93
W = 39


def red(n):
    return bytes([RVS, RED]) + b" " * n + bytes([OFF])


out = bytearray([CLR, WHITE])
title = b"CNET-A-SKETCH"
out += b" " * ((W - len(title)) // 2) + title + b" " * (W - len(title) - (W - len(title)) // 2) + b"\r"   # row 0
out += red(W) + b"\r"                                                                                   # row 1
for r in range(2, 19):                                                                                  # the canvas
    out += red(2) + b" " * 35 + red(2) + b"\r"
out += red(W) + b"\r"                                                                                   # row 19
out += red(W) + b"\r"                                                                                   # row 20
out += (bytes([RVS, RED]) + b"   " + bytes([WHITE]) + b"  " + bytes([RED]) + b" " * 29 + bytes([WHITE]) + b"  " + bytes([RED])
        + b"   " + bytes([OFF]) + b"\r")                                                                 # row 21: the knobs, white
out += red(W) + b"\r"                                                                                   # row 22
out += red(W) + b"\r"                                                                                   # row 23
out += bytes([WHITE])
here = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(here, "FRAME.P40"), "wb") as f:
    f.write(out)
print("FRAME.P40", len(out), "bytes")
