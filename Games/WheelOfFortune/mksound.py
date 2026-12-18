#!/usr/bin/env python3
"""mksound.py - the short sounds of the game, one file each in out/ (a plain ANSI music string, ESC [ | ... ^N). WOF2 snd plays S<n>.M for a caller api_caps lets hear it.
C4 = O3 C (the board's mapping). T150 L16: a sixteenth is 0.1 s. Rough reductions by ear/FFT of the owner's sound files, not exact transcriptions.
  S1  Puzzle solved (from 'Puzzle Solved - Wheel of Fortune - QuickSounds.com.mp3'; the drum roll at the start (0.26-0.9 s) is left out: bass G, A, C#, then the G#/A trill over the A7 chord, then the final D)"""
def from_midi(path, speed=1):
    """a one voice MIDI (the owner's) as a PLAY string on the 48ths grid: a sixteenth = 1/48 of a whole note, tempo bpm/3; lengths 48/d are plain"""
    import struct
    d = open(path, "rb").read(); div = struct.unpack(">H", d[12:14])[0]; q = div // 4
    p = 14; tempo = 500000; ns = []
    def vl(p):
        v = 0
        while True:
            b = d[p]; p += 1; v = v << 7 | b & 127
            if not b & 128: return v, p
    while p < len(d):
        ln = struct.unpack(">I", d[p+4:p+8])[0]; p += 8; e = p + ln; t = 0; run = 0; on = {}
        while p < e:
            dt, p = vl(p); t += dt; b = d[p]
            if b == 0xFF:
                ty = d[p+1]; l = d[p+2]; data = d[p+3:p+3+l]; p += 3 + l
                if ty == 0x51: tempo = int.from_bytes(data, "big")
                continue
            if b & 128: run = b; p += 1
            k = run & 0xF0
            if k in (0xC0, 0xD0): p += 1; continue
            a, c = d[p], d[p+1]; p += 2
            if k == 0x90 and c: on[a] = t
            elif k in (0x80, 0x90) and a in on: ns.append((on.pop(a), t, a))
    ns.sort()
    NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    out = "MBT%dL48" % round(60e6 / tempo / 3 * speed); pos = 0; octv = None
    for a, b, n in ns:
        r = round((a - pos) / q); dur = max(1, round((b - a) / q))
        for v in (r, dur):
            assert v == 0 or 48 % v == 0 or v in (3, 6, 12, 16), v
        if r > 0: out += "P%d" % (48 // r)
        o = n // 12 - 2
        if o != octv: out += "O%d" % o; octv = o
        out += NAMES[n % 12] + str(48 // dur); pos = max(a + dur * q, b)
    return out

def wheel(first=3, last=22, grow=1.2, pitch="O4C"):
    """the wheel's clicker: a short tick every `gap` units (1/48 s at T240), the gap growing from `first` to `last`: fast, then slower"""
    out = "MBT240L48MS"; g = float(first); total = 0
    while g <= last:
        k = max(2, round(g)); out += pitch + "48"; total += k
        rest = k - 1
        for v in (24, 16, 12, 8, 6, 4, 3, 2, 1):
            while rest >= v: out += "P%d" % (48 // v); rest -= v
        g *= grow
    return out, total / 48.0


S = {
    # 1: the owner's own transcription (solve.mid, 2026-12-18): G A A# A A# C, D, G
    1: from_midi("D:/WOF-MIDI/solve.mid", 2),   # twice as fast as the MIDI (owner, 2026-12-18)
    # 2: Bankrupt, an invented placeholder (G3, F#3, F3, then a long E3 (owner)), not from a recording
    2: "MBT120L48O2G8F#8F8E3",
    # 3: the wheel spinning: clicks that start fast and slow down (a draft)
    3: wheel()[0],
    # 4: a letter is in the puzzle: a short rising ding, C then G (a draft)
    4: "MBT240L48O4C12G6",
    # 5: a letter is not in the puzzle: a low buzz, two close low notes alternating (a draft)
    5: "MBT240L48O1C16C#16C16C#16C16C#16",
}
for n, s in S.items():
    open("out/S%d.M" % n, "wb").write(b"\x1b[|" + s.encode() + b"\x0e")
    print("S%d.M" % n, len(s) + 4, "bytes", s)
