#!/usr/bin/env python3
"""mkmusic.py - turns the owner's theme MIDI (one voice) into out/THEME.MUS: ANSI music for the main menu.
Usage: python3 mkmusic.py "D:/WOF-MIDI/theme-stripped-Flute.mid" [out/THEME.MUS]
SyncTERM cannot stop a song once it is sent (no sequence does, cterm.txt), so the theme is sent in chunks of about two seconds and a
command just stops sending. One file per chunk, THEME1.MUS ..: <delay byte: timer events to wait, 1..15>  ESC [ |  MB T<bpm> L16 O<n> ... ^N
(C4 = MIDI 60 = O3 C, the owner's PLAY mapping). WOF1 th_step reads the next file at each chunk; a missing file ends the song.
Durations are in sixteenths; a duration that is not a plain note length is split into plain ones (the same pitch struck again)."""
import struct, sys
src = sys.argv[1]
dst = sys.argv[2] if len(sys.argv) > 2 else "out/THEME.MUS"   # only the folder of this name is used: out/THEME1.MUS .. THEME8.MUS
d = open(src, "rb").read()
div = struct.unpack(">H", d[12:14])[0]
p = 22; end = p + struct.unpack(">I", d[18:22])[0]
t = 0; run = 0; tempo = 500000; ev = []
def vl(p):
    v = 0
    while True:
        b = d[p]; p += 1; v = v << 7 | b & 127
        if not b & 128: return v, p
while p < end:
    dt, p = vl(p); t += dt; b = d[p]
    if b == 0xFF:
        ty = d[p+1]; l = d[p+2]; data = d[p+3:p+3+l]; p += 3 + l
        if ty == 0x51: tempo = int.from_bytes(data, "big")
        continue
    if b & 128: run = b; p += 1
    k = run & 0xF0
    if k in (0xC0, 0xD0): p += 1; continue
    a, c = d[p], d[p+1]; p += 2
    if k == 0x90 and c: ev.append((t, 1, a))
    elif k in (0x80, 0x90): ev.append((t, 0, a))
bpm = round(60e6 / tempo)
q = div // 4                                   # ticks of a sixteenth
notes = []; on = {}
for t, kind, n in ev:
    if kind: on[n] = t
    elif n in on: notes.append((on.pop(n), t, n))
notes.sort()
LEN = {16: "1", 12: "2.", 8: "2", 6: "4.", 4: "4", 3: "8.", 2: "8", 1: ""}
def lens(n):                                   # n sixteenths as plain lengths
    out = []
    for v in (16, 8, 4, 2, 1):
        while n >= v: out.append(LEN[v]); n -= v
    return out
NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
PER = 30                                       # a chunk is at least this many sixteenths (about 2 s)
LEAD = 15                                      # jiffies: the next chunk is sent this long before the last one ends (the terminal queues it)
toks = []; octv = None; pos = 0                # (start in sixteenths, duration, text without the octave, octave)
for a, b, n in notes:
    r = round((a - pos) / q)
    while r > 0:
        v = min(r, 16)
        if v not in LEN: raise SystemExit("rest %d" % v)
        toks.append((pos // q, v, "P" + LEN[v], None)); pos += v * q; r -= v
    dur = max(1, round((b - a) / q))
    for L in lens(dur):
        v = {"": 1, "8": 2, "4": 4, "2": 8, "1": 16}[L]
        toks.append((pos // q, v, NAMES[n % 12] + L, n // 12 - 2)); pos += v * q
    pos = max(pos, b)
chunks = []; cur = []; curdur = 0; octv = None
def close():
    global cur, curdur
    if cur: chunks.append((curdur, cur)); cur = []; curdur = 0
for st, v, text, o in toks:
    if curdur >= PER and text[0] != "P": close()
    cur.append((text, o)); curdur += v
close()
import glob, os
for f in glob.glob(os.path.join(os.path.dirname(dst) or ".", "THEME*.MUS")): os.remove(f)
TICK = 10                                      # jiffies per timer event in WOF1 (a caller's keys wait for the timer, so it must be short)
sizes = []
for k, (dur, items) in enumerate(chunks, 1):
    o0 = next((o for _, o in items if o is not None), 3)
    s = "MBT%dL16O%d" % (bpm, o0); oc = o0
    for text, o in items:
        if o is not None and o != oc: s += "O%d" % o; oc = o
        s += text
    jif = dur * 60 * 60 / bpm / 4              # the chunk lasts this long; the next is sent LEAD jiffies early
    delay = max(1, min(15, round((jif - LEAD) / TICK) - 1))   # timer events to wait: the next chunk goes out after (delay + 1) of them
    data = bytes([delay]) + b"\x1b[|" + s.encode() + b"\x0e"
    open(os.path.join(os.path.dirname(dst) or ".", "THEME%d.MUS" % k), "wb").write(data); sizes.append(len(data))
print(len(notes), "notes,", len(chunks), "chunks (THEME1.MUS ..),", bpm, "bpm,", sizes, "bytes")
