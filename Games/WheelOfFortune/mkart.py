#!/usr/bin/env python3
"""mkart.py - makes the ANSI art files of the Wheel of Fortune PFile from Dotoran's v6.80 original.

usage: python mkart.py <WOF680 folder> <output folder>

The original draws its board with C-Net codes (^Y c f ...) in the ARexx script Game.IBM (routine D19/D19B). api_show
shows a file as it is, so the codes are turned into ANSI escape sequences here (colours as the Ultimate64 BBS does
them: C-Net colour 0-7 normal, 8-15 intense, Z = background). Files that already are ANSI (Vanna.IBM, Prize*.IBM,
...) are copied as they are under their new names.
"""
import os
import re
import sys

ESC = "\x1b"
Y = "\x19"


def col(h):
    v = int(h, 16)
    return ESC + ("[1;3%dm" % (v & 7) if v & 8 else "[22;3%dm" % (v & 7))


def conv(s):
    """C-Net ^Y codes of a string -> ANSI"""
    out = []
    i = 0
    while i < len(s):
        c = s[i]
        if c != Y:
            out.append(c)
            i += 1
            continue
        cmd, arg = s[i + 1], s[i + 2]
        i += 3
        if cmd == "c":
            out.append(col(arg))
        elif cmd == "z":
            out.append(ESC + "[4%dm" % (int(arg, 16) & 7))
        elif cmd == "r":
            out.append(ESC + ("[7m" if arg == "1" else "[27m"))
        elif cmd == "f":
            out.append(ESC + "[2J" + ESC + "[H")
        elif cmd == "n":
            out.append("\r\n" * int(arg))
        elif cmd == "!":
            out.append(ESC + "[%sB" % arg)
        elif cmd == "<":
            out.append(ESC + "[%sD" % arg)
        elif cmd == ">":
            out.append(ESC + "[%sC" % arg)
        else:
            raise SystemExit("unknown code ^Y %s %s" % (cmd, arg))
    return "".join(out)


def source_lines(path, label, end_label):
    """the lines of a routine of the ARexx source, between 'label:' and the next label"""
    d = open(path, "rb").read().decode("cp437").replace("\r", "")
    lines = d.split("\n")
    a = next(i for i, l in enumerate(lines) if l.startswith(label + ":"))
    b = next(i for i, l in enumerate(lines) if l.startswith(end_label + ":"))
    return lines[a + 1:b]


def strings_of(line):
    """the string pieces of  tr "..."  /  se "..."  with copies(" ",n) expanded; returns (text, newline_after)"""
    m = re.match(r'\s*(tr|se)\s+(.*)$', line)
    if not m:
        return None
    nl = m.group(1) == "tr"
    rest = m.group(2)
    out = []
    pos = 0
    while pos < len(rest):
        if rest[pos] in "\"'":
            q = rest[pos]
            e = rest.index(q, pos + 1)
            out.append(rest[pos + 1:e])
            pos = e + 1
        elif rest.startswith("copies(", pos):
            e = rest.index(")", pos)
            args = rest[pos + 7:e]
            ch, n = args.rsplit(",", 1)
            out.append(ch.strip().strip("\"'") * int(n))
            pos = e + 1
        else:
            pos += 1
    return "".join(out), nl


def make_game(src, dst):
    """GAME.ANS: the empty board frame, menu labels and the message box (D19 + D19B)"""
    lines = source_lines(os.path.join(src, "Game.IBM"), "D19", "SPIN")
    out = []
    for l in lines:
        if l.strip().startswith("D19B:"):
            continue
        r = strings_of(l)
        if not r:
            continue
        text, nl = r
        out.append(conv(text.replace("ESC", ESC)) + ("\r\n" if nl else ""))
    data = "".join(out) + ESC + "[0m"
    open(os.path.join(dst, "GAME.ANS"), "wb").write(data.encode("cp437"))


def main():
    src, dst = sys.argv[1:3]
    os.makedirs(dst, exist_ok=True)
    make_game(src, dst)
    g = os.path.join(src, "Graphics")
    for name, new in (("Vanna.IBM", "VANNA.ANS"), ("Busy.IBM", "BUSY.ANS"), ("Closed.IBM", "CLOSED.ANS")):
        open(os.path.join(dst, new), "wb").write(open(os.path.join(g, name), "rb").read())
    for n in range(1, 21):
        open(os.path.join(dst, "PRIZE%02d.ANS" % n), "wb").write(open(os.path.join(g, "Prize%02d.IBM" % n), "rb").read())
    print("written to", dst, sorted(os.listdir(dst))[:5], "...")


if __name__ == "__main__":
    main()
