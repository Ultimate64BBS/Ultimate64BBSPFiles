#!/usr/bin/env python3
"""sketchsim.py - tests for the SKETCH (CNet-A-Sketch) PFile, run on the py65 6502 simulator.

  python3 Games/EtchASketch/tests/sketchsim.py -v

Needs 64tass on the PATH and py65 (pip install py65). The sdk/u64bbs.inc of the board repo is found through
$U64BBS_SDK, or else in a sibling checkout Ultimate64BBS/sdk (searched upwards from this folder).

The PFile is assembled the way sdk/pfbuild.py does it, loaded at $E000 and called: pf_enter for the command,
pf_input for each key. The service table ($FC00 and up) is not code here: the test does the service in Python.

The path is checked against a small reference model written in Python: the 6502 keeps only the path (2 bits a
move), so every cell's lines are recomputed from the path, and the test compares them with a model that walks
the same moves.
"""
import os
import random
import re
import subprocess
import sys
import tempfile
import unittest

from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(os.path.dirname(HERE), "SKETCH.ASM")


def find_sdk():
    env = os.environ.get("U64BBS_SDK")
    if env:
        return env
    d = HERE
    for _ in range(8):
        cand = os.path.join(d, "Ultimate64BBS", "sdk")
        if os.path.isfile(os.path.join(cand, "u64bbs.inc")):
            return cand
        d = os.path.dirname(d)
    return os.path.join(HERE, "..", "..", "..", "..", "Ultimate64BBS", "sdk")


SDK = find_sdk()

ROWS, COLS = 18, 73
START = (8, 35)                 # the pen starts here (row, column), 0 based
MAXMV = 992
STAY, LEAVE = 0, 1
SENT = 0x0002
ESC = 27
N, E, S, W = 0, 1, 2, 3
BIT = {N: 1, E: 2, S: 4, W: 8}  # the lines of a cell: a bit for each side the path leaves or enters by
DELTA = {N: (-1, 0), E: (0, 1), S: (1, 0), W: (0, -1)}
KEY = {"A": N, "B": S, "C": E, "D": W}   # ESC [ A up, B down, C right, D left

PF_STATE = 0xCB00               # the state block (see u64bbs.inc)
PF_SCRATCH = 0xB500
S_ROW, S_COL, S_ESC, S_CNT, S_KNOB, S_SR, S_SC, S_HIST = 0, 1, 2, 3, 5, 6, 7, 8
T_R, T_C, W_M = 241, 242, 245   # offsets into PF_SCRATCH


def build():
    if not os.path.isfile(os.path.join(SDK, "u64bbs.inc")):
        raise SystemExit("u64bbs.inc not found in %s (set U64BBS_SDK)" % SDK)
    out = tempfile.mkdtemp(prefix="sketchsim-")
    # 64tass looks in the source's folder before -I, so the source is copied away from the folder's own
    # u64bbs.inc (an older copy): the board's SDK is the only include file the tests use
    src = os.path.join(out, "SKETCH.ASM")
    with open(SRC, "rb") as f, open(src, "wb") as g:
        g.write(f.read())
    pf = os.path.join(out, "SKETCH.PF")
    lbl = os.path.join(out, "sketch.lbl")
    r = subprocess.run(["64tass", "-b", "-C", "-B", "-I", SDK, "-o", pf, "-l", lbl, src],
                       capture_output=True, text=True)
    if r.returncode:
        raise SystemExit("64tass failed:\n" + r.stdout + r.stderr)
    with open(pf, "rb") as f:
        data = f.read()
    labels = {}
    with open(lbl) as f:
        for line in f:
            m = re.match(r"\s*(\S+)\s*=\s*(\$?)([0-9a-fA-F]+)", line)
            if m:
                labels[m.group(1)] = int(m.group(3), 16) if m.group(2) else int(m.group(3))
    return data, labels


PF, LABELS = build()


class Sketch:
    """One caller on the PFile: the 6502, its memory and the service table in Python."""

    def __init__(self):
        self.mem = ObservableMemory()
        for i, b in enumerate(PF):
            self.mem[0xE000 + i] = b
        self.mpu = MPU(memory=self.mem)
        self.term = 1
        self.out = []
        self.shown = []
        self.modes = []
        self.svc = {addr: name for name, addr in LABELS.items()
                    if name.startswith("api_") and 0xFC00 <= addr < 0xFD00}
        self.handlers = {
            "api_term": self._term, "api_print": self._print, "api_show": self._show,
            "api_mode": self._mode, "api_flush": self._ok, "api_putc": self._putc,
        }

    # ---- the 6502 ----
    def _push(self, v):
        self.mem[0x100 + self.mpu.sp] = v & 0xFF
        self.mpu.sp = (self.mpu.sp - 1) & 0xFF

    def _pop(self):
        self.mpu.sp = (self.mpu.sp + 1) & 0xFF
        return self.mem[0x100 + self.mpu.sp]

    def _rts(self):
        lo = self._pop()
        hi = self._pop()
        self.mpu.pc = (((hi << 8) | lo) + 1) & 0xFFFF

    def call(self, addr, a=0, x=0, y=0):
        self.mpu.pc = addr
        self.mpu.a, self.mpu.x, self.mpu.y = a & 0xFF, x & 0xFF, y & 0xFF
        self._push(0x00)
        self._push(0x01)
        steps = 0
        while self.mpu.pc != SENT:
            name = self.svc.get(self.mpu.pc)
            if name:
                handler = self.handlers.get(name)
                if handler is None:
                    raise RuntimeError("service not simulated: " + name)
                handler()
                self._rts()
                continue
            self.mpu.step()
            steps += 1
            if steps > 20_000_000:
                raise RuntimeError("runaway at $%04X" % self.mpu.pc)
        return self.mpu.a

    def carry(self):
        return bool(self.mpu.p & 1)

    # ---- the service table ----
    def _setc(self, c):
        self.mpu.p = (self.mpu.p | 1) if c else (self.mpu.p & ~1)

    def _ok(self):
        self._setc(False)

    def _term(self):
        self.mpu.a = self.term
        self.mpu.x = self.cols
        self._setc(False)

    def _str(self):
        addr = (self.mpu.y << 8) | self.mpu.a
        buf = bytearray()
        while True:
            c = self.mem[addr]
            if c == 0:
                break
            buf.append(c)
            addr = (addr + 1) & 0xFFFF
        return bytes(buf)

    def _print(self):
        self.out.append(self._str())
        self._setc(False)

    def _putc(self):
        self.out.append(bytes([self.mpu.a]))

    def _show(self):
        self.shown.append(self._str())
        self._setc(False)

    def _mode(self):
        self.modes.append(self.mpu.a)
        self._setc(False)

    # ---- the caller ----
    def start(self, term=1, cols=80):
        self.term = term
        self.cols = cols
        self.out = []
        return self.call(LABELS["pf_enter"])

    def key(self, ch):
        self.out = []
        if isinstance(ch, str):
            ch = ord(ch)
        return self.call(LABELS["pf_input"], a=ch, y=0)

    def keys(self, s):
        for ch in s:
            self.key(ch)

    def arrow(self, letter):
        """ESC [ letter, as an ANSI terminal sends a cursor key."""
        self.key(ESC)
        self.key("[")
        return self.key(letter)

    def text(self):
        return b"".join(self.out).decode("latin-1")

    # ---- the state ----
    def byte(self, off):
        return self.mem[PF_STATE + off]

    def setb(self, off, v):
        self.mem[PF_STATE + off] = v & 0xFF

    def count(self):
        return self.byte(S_CNT) | (self.byte(S_CNT + 1) << 8)

    def set_count(self, n):
        self.setb(S_CNT, n & 0xFF)
        self.setb(S_CNT + 1, n >> 8)

    def pos(self):
        return (self.byte(S_ROW), self.byte(S_COL))

    def hist(self):
        return bytes(self.byte(S_HIST + i) for i in range(248))

    def mask(self, r, c):
        """The lines of cell (r, c), as the PFile computes them (it replays the path)."""
        self.mem[PF_SCRATCH + T_R] = r
        self.mem[PF_SCRATCH + T_C] = c
        self.call(LABELS["mask_at"])
        return self.mem[PF_SCRATCH + W_M]


def move_of(hist, i):
    """The direction of move i, decoded from the history bytes (2 bits a move, lowest bits first)."""
    return (hist[i >> 2] >> ((i & 3) * 2)) & 3


def step(p, d, rows=None, cols=None):
    r, c = p
    dr, dc = DELTA[d]
    return ((r + dr) % (rows or ROWS), (c + dc) % (cols or COLS))


def reference(start, moves, rows=None, cols=None):
    """The lines of every cell after a walk, computed without the 6502."""
    lines = {}
    p = start
    for d in moves:
        lines[p] = lines.get(p, 0) | BIT[d]
        q = step(p, d, rows, cols)
        lines[q] = lines.get(q, 0) | BIT[(d + 2) % 4]
        p = q
    return lines, p


def fresh():
    s = Sketch()
    s.start()
    return s


class Header(unittest.TestCase):
    def test_magic_abi_and_entry_points(self):
        self.assertEqual(PF[0:2], b"PF")
        self.assertEqual(PF[2] | (PF[3] << 8), 1, "ABI must be 1")
        self.assertEqual(PF[8], 0x4C)
        self.assertEqual(PF[9] | (PF[10] << 8), LABELS["pf_enter"])
        self.assertEqual(PF[11], 0x4C)
        self.assertEqual(PF[12] | (PF[13] << 8), LABELS["pf_input"])

    def test_fits_a_part(self):
        self.assertLess(len(PF), 4096, "a part must be under 4096 bytes")

    def test_state_and_scratch_fit_the_sdk_blocks(self):
        self.assertEqual(S_HIST + 248, 256, "the history must end at the end of PF_STATE")
        self.assertEqual(MAXMV, 248 * 4, "992 moves is 248 bytes of two bits")


class Start(unittest.TestCase):
    def test_an_ascii_caller_is_sent_away_without_a_frame(self):
        for term in (0,):
            s = Sketch()
            self.assertEqual(s.start(term=term), LEAVE, "term %d" % term)
            self.assertTrue(s.out, "a message is printed for term %d" % term)
            self.assertEqual(s.shown, [], "no frame for term %d" % term)

    def test_ansi_start_places_the_pen_and_draws_the_frame(self):
        s = Sketch()
        self.assertEqual(s.start(term=1), STAY)
        self.assertEqual(s.pos(), START)
        self.assertEqual(s.count(), 0)
        self.assertEqual(s.shown, [b"ART/FRAME"])
        self.assertEqual(s.modes[-1], 1, "single keys: api_mode 1")

    def test_the_instructions_are_printed_under_the_frame(self):
        s = Sketch()
        s.start(term=1)
        self.assertIn(b"Arrow keys draw", b"".join(s.out))
        self.assertIn(b"E erases", b"".join(s.out))
        self.assertIn(b"Q quits", b"".join(s.out))
        s.key("E")
        self.assertIn(b"Arrow keys draw", b"".join(s.out), "an erase draws the frame again, so the instructions again")

    def test_the_wheels_turn_on_an_ansi_screen_too(self):
        HB = [0xDD, 0xDF, 0xDE, 0xDC]
        LEFT, RIGHT = b"\x1b[21;4H\x1b[0;47;30m", b"\x1b[21;75H\x1b[0;47;30m"
        s = Sketch()
        s.start(term=1)
        out = b"".join(s.out)
        self.assertIn(LEFT + bytes([HB[0], HB[2]]), out, "both wheels are drawn at 0 after the frame")
        self.assertIn(RIGHT + bytes([HB[0], HB[2]]), out)
        ang = [0, 0]
        for d, letter in ((E, "C"), (E, "C"), (W, "D"), (S, "B"), (N, "A"), (N, "A"), (W, "D")):
            s.arrow(letter)
            out = b"".join(s.out)
            if d in (E, W):
                ang[0] = (ang[0] + (1 if d == E else -1)) % 4
                self.assertIn(LEFT + bytes([HB[ang[0]], HB[(ang[0] + 2) % 4]]), out, "left wheel after move %d" % d)
                self.assertNotIn(RIGHT, out)
            else:
                ang[1] = (ang[1] + (1 if d == S else -1)) % 4
                self.assertIn(RIGHT + bytes([HB[ang[1]], HB[(ang[1] + 2) % 4]]), out, "right wheel after move %d" % d)
                self.assertNotIn(LEFT, out)

    def test_the_path_starts_where_the_pen_starts(self):
        s = fresh()
        self.assertEqual((s.byte(S_SR), s.byte(S_SC)), START)


class Moves(unittest.TestCase):
    def test_each_arrow_moves_the_pen_one_cell(self):
        for letter, d in KEY.items():
            s = fresh()
            s.arrow(letter)
            self.assertEqual(s.pos(), step(START, d), "arrow %s" % letter)
            self.assertEqual(s.count(), 1)
            self.assertEqual(move_of(s.hist(), 0), d)

    def test_the_pen_wraps_at_every_edge(self):
        s = Sketch()
        s.start()
        s.setb(S_ROW, 0)
        s.setb(S_COL, 40)
        s.arrow("A")                        # up from row 0
        self.assertEqual(s.pos(), (ROWS - 1, 40))
        s.arrow("B")                        # down from row 17
        self.assertEqual(s.pos(), (0, 40))
        s.setb(S_COL, COLS - 1)
        s.arrow("C")                        # right from the last column
        self.assertEqual(s.pos(), (0, 0))
        s.arrow("D")                        # left from the first column
        self.assertEqual(s.pos(), (0, COLS - 1))

    def test_plain_letters_and_stray_escapes_do_not_move(self):
        s = fresh()
        s.keys("xyzABCD")                   # letters, not arrows
        self.assertEqual(s.pos(), START)
        self.assertEqual(s.count(), 0)
        s.key(ESC)
        s.key("x")                          # ESC then a key that is not a cursor key
        s.key("A")                          # a plain A after that is not an arrow either
        self.assertEqual(s.pos(), START)
        self.assertEqual(s.count(), 0)

    def test_application_cursor_keys_also_move(self):
        s = fresh()
        s.key(ESC)
        s.key("O")
        s.key("C")
        self.assertEqual(s.pos(), step(START, E))

    def test_lower_case_keys_work_too(self):
        s = fresh()
        s.arrow("C")
        s.key("e")
        self.assertEqual(s.count(), 0)
        self.assertEqual(s.key("q"), LEAVE)
        self.assertIn(b"Dotoran", b"".join(s.out))


class Lines(unittest.TestCase):
    def test_a_move_gives_the_cell_it_leaves_and_enters_their_lines(self):
        s = fresh()
        s.arrow("C")                        # right: leaves (8,35) to the east, enters (8,36) from the west
        self.assertEqual(s.mask(8, 35), BIT[E])
        self.assertEqual(s.mask(8, 36), BIT[W])

    def test_a_loop_closes_with_a_corner_at_the_start(self):
        s = fresh()
        s.arrow("C")                        # right
        s.arrow("B")                        # down
        s.arrow("D")                        # left
        s.arrow("A")                        # up, back to the start
        self.assertEqual(s.pos(), START)
        self.assertEqual(s.mask(*START), BIT[E] | BIT[S], "a corner: east and south")

    def test_the_lines_of_every_cell_match_the_reference_model(self):
        rng = random.Random(7)
        moves = [rng.randrange(4) for _ in range(300)]
        s = fresh()
        for d in moves:
            s.arrow({v: k for k, v in KEY.items()}[d])
        lines, end = reference(START, moves)
        self.assertEqual(s.pos(), end)
        cells = list(lines) + [(rng.randrange(ROWS), rng.randrange(COLS)) for _ in range(40)]
        for cell in cells:
            self.assertEqual(s.mask(*cell), lines.get(cell, 0), "cell %r" % (cell,))

    def test_an_edge_crossing_draws_the_wrapped_cell(self):
        s = Sketch()
        s.start()
        s.setb(S_ROW, 0)
        s.setb(S_COL, 10)
        s.setb(S_SR, 0)
        s.setb(S_SC, 10)
        s.arrow("A")                        # up from row 0 to row 17
        self.assertEqual(s.mask(0, 10), BIT[N])
        self.assertEqual(s.mask(ROWS - 1, 10), BIT[S])


class Recording(unittest.TestCase):
    def test_moves_are_packed_two_bits_each_from_the_first_byte(self):
        s = fresh()
        seq = [E, E, S, W, N, N, N, W, S]
        for d in seq:
            s.arrow({v: k for k, v in KEY.items()}[d])
        h = s.hist()
        self.assertEqual([move_of(h, i) for i in range(len(seq))], seq)
        self.assertEqual(s.count(), len(seq))

    def test_the_count_carries_from_the_low_byte_into_the_high_byte(self):
        s = fresh()
        rng = random.Random(3)
        # moves 0..254 are recorded: bytes 0..62 full, byte 63 holds moves 252..254 in its low six bits.
        # Slots beyond the count must be empty, because a move ORs its bits into its slot.
        for i in range(63):
            s.setb(S_HIST + i, rng.randrange(256))
        s.setb(S_HIST + 63, rng.randrange(64))
        s.set_count(255)
        s.arrow("C")
        s.arrow("C")
        s.arrow("A")
        self.assertEqual(s.count(), 258)
        h = s.hist()
        self.assertEqual([move_of(h, i) for i in (255, 256, 257)], [E, E, N])

    def test_a_full_path_is_not_recorded_past_992_moves(self):
        s = fresh()
        s.set_count(MAXMV)
        before = s.hist()
        s.arrow("C")
        self.assertEqual(s.count(), MAXMV)
        self.assertEqual(s.hist(), before, "the history is not overwritten")
        self.assertEqual(s.pos(), step(START, E), "the pen still moves")


class Erase(unittest.TestCase):
    def test_e_clears_the_path_and_keeps_the_pen(self):
        s = fresh()
        for letter in "CCBBDA":
            s.arrow(letter)
        here = s.pos()
        self.assertGreater(s.count(), 0)
        s.key("E")
        self.assertEqual(s.count(), 0)
        self.assertEqual(s.pos(), here)
        self.assertEqual((s.byte(S_SR), s.byte(S_SC)), here, "the new path starts where the pen is")
        self.assertEqual(s.hist(), bytes(248), "the history is cleared")
        self.assertEqual(s.mask(*START), 0, "the old lines are gone")

    def test_a_move_after_erase_starts_a_new_picture(self):
        s = fresh()
        s.arrow("C")
        s.key("E")
        s.arrow("B")
        self.assertEqual(s.count(), 1)
        self.assertEqual(s.mask(8, 36), BIT[S], "only the new move's line: the old west line is gone")
        self.assertEqual(s.mask(9, 36), BIT[N])


class Quit(unittest.TestCase):
    def test_q_leaves_with_the_sign_off(self):
        s = fresh()
        self.assertEqual(s.key("Q"), LEAVE)
        self.assertIn(b"Dotoran", b"".join(s.out))

    def test_quitting_after_moves_still_leaves(self):
        s = fresh()
        s.arrow("C")
        self.assertEqual(s.key("q"), LEAVE)


# ---- PETSCII ----
PKEY = {N: 0x91, E: 0x1D, S: 0x11, W: 0x9D}     # cursor up, right, down, left
GLYPH_P = bytes([0x20, 0xDD, 0xC0, 0xAD, 0xDD, 0xDD, 0xB0, 0xAB, 0xC0, 0xBD, 0xC0, 0xB1, 0xAE, 0xB3, 0xB2, 0x7B])
WHITE, YELLOW, RVS_ON, RVS_OFF = 0x05, 0x9E, 0x12, 0x92
OUT_MAX = 237                   # the output buffer of one event (SKETCH.ASM: v_pet is at PF_SCRATCH+237)
HALF = [(0xA1, False), (0xA2, True), (0xA1, True), (0xA2, False)]     # the wheel's halves: left, top (reverse lower), right (reverse left), bottom


class PetScreen:
    """A small PETSCII screen (40 or 80 columns): home, cursor codes, reverse, colour; a cell is (code, colour, reverse)."""

    def __init__(self, width=40, roff=2, coff=2):
        self.w = width
        self.roff, self.coff = roff, coff
        self.g = [[(0x20, WHITE, False)] * width for _ in range(25)]
        self.r = self.c = 0
        self.col = WHITE
        self.rvs = False

    def feed(self, data):
        for b in data:
            if b == 0x13:
                self.r = self.c = 0
            elif b == 0x11:
                self.r = min(24, self.r + 1)
            elif b == 0x91:
                self.r = max(0, self.r - 1)
            elif b == 0x1D:
                self.c += 1
                assert self.c < self.w, "the cursor ran off the right edge"
            elif b == 0x9D:
                self.c = max(0, self.c - 1)
            elif b == RVS_ON:
                self.rvs = True
            elif b == RVS_OFF:
                self.rvs = False
            elif b in (0x05, 0x1C, 0x9E, 0x90, 0x97, 0x98, 0x9B):
                self.col = b
            elif b == 0x0D:
                self.r, self.c = min(24, self.r + 1), 0
            elif b >= 0x20:
                self.g[self.r][self.c] = (b, self.col, self.rvs)
                self.c += 1
                assert self.c <= self.w - 1, "a character past the right edge"

    def cell(self, r, c):
        return self.g[r + self.roff][c + self.coff]


def pkey(s, d):
    return s.key(PKEY[d])


class PetCases:
    """the PETSCII tests; run for 40 and for 80 columns (the subclasses give the numbers)"""
    TCOLS = 40
    ROWS = COLS = 0
    START = (0, 0)
    KNL, KNR, KROW = 3, 34, 21
    ROFF = COFF = 2

    def fresh(self):
        s = Sketch()
        s.start(term=2, cols=self.TCOLS)
        return s

    def stp(self, p, d):
        return step(p, d, self.ROWS, self.COLS)

    def test_start_places_the_pen_and_shows_the_frame(self):
        s = Sketch()
        self.assertEqual(s.start(term=2, cols=self.TCOLS), STAY)
        self.assertEqual(s.pos(), self.START)
        self.assertEqual((s.byte(S_SR), s.byte(S_SC)), self.START)
        self.assertEqual(s.shown, [b"ART/FRAME"])
        self.assertEqual(s.modes[-1], 1)
        out = b"".join(s.out)
        self.assertNotIn(ESC, out, "no ANSI escape for a PETSCII caller")
        self.assertIn(b"ARROWS DRAW", out, "the instructions are printed under the frame")
        self.assertEqual(out[out.index(b"ARROWS DRAW") + 30:][:1], b"\x13", "the pen starts from home: the cursor is anywhere after the frame")

    def test_the_instructions_are_in_the_middle_of_the_last_row(self):
        scr = PetScreen(self.TCOLS)
        s = self.fresh()
        scr.feed(b"".join(s.out))
        row = bytes(c[0] for c in scr.g[24]).rstrip(b" ")
        text = b"ARROWS DRAW   E ERASE   Q QUIT"
        self.assertEqual(row.strip(b" "), text)
        left = len(row) - len(text)
        width = 79 if self.TCOLS == 80 else 39
        self.assertLessEqual(abs(left - (width - len(text)) // 2), 1, "centred on the frame (%d columns)" % width)

    def test_the_sign_off_is_in_the_middle_of_the_last_row(self):
        scr = PetScreen(self.TCOLS)
        s = self.fresh()
        s.key(0x51)
        scr.feed(b"".join(s.out))
        row = bytes(c[0] for c in scr.g[24]).rstrip(b" ")
        text = b"CNET-A-SKETCH BY DOTORAN (PFILE PORT)"
        self.assertEqual(row.strip(b" "), text)
        width = 79 if self.TCOLS == 80 else 39
        self.assertLessEqual(abs((len(row) - len(text)) - (width - len(text)) // 2), 1)

    def test_each_cursor_key_moves_the_pen_and_records_the_direction(self):
        for d in (N, E, S, W):
            s = self.fresh()
            pkey(s, d)
            self.assertEqual(s.pos(), self.stp(self.START, d), "key %d" % d)
            self.assertEqual(s.count(), 1)
            self.assertEqual(move_of(s.hist(), 0), d)

    def test_the_pen_wraps_at_every_edge_of_the_canvas(self):
        s = self.fresh()
        s.setb(S_ROW, 0)
        s.setb(S_COL, 20)
        pkey(s, N)
        self.assertEqual(s.pos(), (self.ROWS - 1, 20))
        pkey(s, S)
        self.assertEqual(s.pos(), (0, 20))
        s.setb(S_COL, self.COLS - 1)
        pkey(s, E)
        self.assertEqual(s.pos(), (0, 0))
        pkey(s, W)
        self.assertEqual(s.pos(), (0, self.COLS - 1))

    def test_other_bytes_do_nothing(self):
        s = self.fresh()
        for b in (ESC, ord("["), ord("A"), ord("B"), 0x41, 0xC1, 0x20, 0x0D, 0x14):
            s.key(b)
        self.assertEqual(s.pos(), self.START)
        self.assertEqual(s.count(), 0)

    def test_q_in_every_case_leaves_with_the_petscii_sign_off(self):
        for b in (0x51, 0xD1, 0x71):
            s = self.fresh()
            self.assertEqual(s.key(b), LEAVE, hex(b))
            out = b"".join(s.out)
            self.assertIn(b"DOTORAN", out)
            self.assertNotIn(ESC, out)

    def test_e_in_every_case_erases(self):
        for b in (0x45, 0xC5, 0x65):
            s = self.fresh()
            pkey(s, E)
            pkey(s, S)
            self.assertEqual(s.count(), 2)
            self.assertEqual(s.key(b), STAY)
            self.assertEqual(s.count(), 0, hex(b))
            self.assertEqual((s.byte(S_SR), s.byte(S_SC)), s.pos())

    def test_the_lines_of_every_cell_match_the_reference_model(self):
        rng = random.Random(11)
        moves = [rng.randrange(4) for _ in range(300)]
        s = self.fresh()
        for d in moves:
            pkey(s, d)
        lines, end = reference(self.START, moves, self.ROWS, self.COLS)
        self.assertEqual(s.pos(), end)
        for cell in list(lines) + [(rng.randrange(self.ROWS), rng.randrange(self.COLS)) for _ in range(40)]:
            self.assertEqual(s.mask(*cell), lines.get(cell, 0), "cell %r" % (cell,))

    def test_the_screen_shows_the_picture_and_the_cursor_ends_on_the_pen(self):
        """a PETSCII screen is fed everything the PFile prints (cursor codes, colours, reverse): the picture on it is the model's"""
        rng = random.Random(5)
        scr = PetScreen(self.TCOLS)
        s = self.fresh()
        scr.feed(b"".join(s.out))
        moves = []
        longest = 0
        for _ in range(250):
            d = rng.randrange(4)
            moves.append(d)
            pkey(s, d)
            data = b"".join(s.out)
            longest = max(longest, len(data))
            scr.feed(data)
        lines, end = reference(self.START, moves, self.ROWS, self.COLS)
        self.assertLessEqual(longest, OUT_MAX, "an event must fit the output buffer")
        self.assertEqual((scr.r, scr.c), (end[0] + self.ROFF, end[1] + self.COFF), "the cursor is parked on the pen")
        for r in range(self.ROWS):
            for c in range(self.COLS):
                m = lines.get((r, c), 0)
                code, col, rvs = scr.cell(r, c)
                if (r, c) == end:
                    if m:
                        self.assertEqual((code, col, rvs), (GLYPH_P[m], YELLOW, False), "pen cell")
                    else:
                        self.assertEqual((col, rvs), (YELLOW, True), "pen on an empty cell is a block")
                elif m:
                    self.assertEqual((code, col, rvs), (GLYPH_P[m], WHITE, False), "cell %r" % ((r, c),))
                else:
                    self.assertEqual(code, 0x20, "cell %r is empty" % ((r, c),))
                    self.assertFalse(rvs)

    def test_the_wheels_turn_a_quarter_for_each_move_of_their_knob(self):
        """left knob: E +1, W -1; right knob: S +1, N -1 (mod 4); the cells show half blocks H(k) and H(k+2)"""
        scr = PetScreen(self.TCOLS)
        s = self.fresh()
        scr.feed(b"".join(s.out))
        ang = [0, 0]

        def check(what):
            for kc, a in ((self.KNL, ang[0]), (self.KNR, ang[1])):
                for i, k in enumerate((a, (a + 2) % 4)):
                    code, col, rvs = scr.g[self.KROW][kc + i]
                    self.assertEqual((code, rvs), HALF[k], "%s: knob at %d, cell %d" % (what, kc, i))
                    self.assertEqual(col, WHITE)
        check("at the start")
        rng = random.Random(9)
        for n in range(60):
            d = rng.randrange(4)
            pkey(s, d)
            scr.feed(b"".join(s.out))
            if d in (E, W):
                ang[0] = (ang[0] + (1 if d == E else -1)) % 4
            else:
                ang[1] = (ang[1] + (1 if d == S else -1)) % 4
            check("move %d" % n)
        self.assertEqual(s.byte(S_KNOB), ang[0] | (ang[1] << 2), "the angles are kept in the state byte")
        s.key(0x45)                                         # E: erase
        scr.feed(b"".join(s.out))
        ang[:] = [0, 0]
        check("after an erase the wheels are back at 0")

    def test_the_longest_moves_still_fit_the_buffer(self):
        """a wrap from one edge to the other with the pen at the far corner: the trail and the pen are at the two ends"""
        for row, col, d in ((0, self.COLS - 1, N), (0, self.COLS - 1, E), (self.ROWS - 1, 0, S), (self.ROWS - 1, 0, W), (0, 0, N), (0, 0, W)):
            scr = PetScreen(self.TCOLS)
            s = self.fresh()
            scr.feed(b"".join(s.out))
            s.setb(S_ROW, row)
            s.setb(S_COL, col)
            s.setb(S_SR, row)
            s.setb(S_SC, col)
            for k in range(2):
                pkey(s, d)
                data = b"".join(s.out)
                scr.feed(data)
                self.assertLessEqual(len(data), OUT_MAX, "from %r going %d" % ((row, col), d))
            self.assertEqual((scr.r, scr.c), (s.pos()[0] + self.ROFF, s.pos()[1] + self.COFF))


class Petscii40(PetCases, unittest.TestCase):
    TCOLS = 40
    ROWS, COLS = 17, 35
    START = (8, 17)
    KNL, KNR = 3, 34


class Petscii80(PetCases, unittest.TestCase):
    TCOLS = 80                  # (the board's ncols may be any value from 60 up: see the test below)
    ROWS, COLS = 18, 75
    START = (9, 37)
    KNL, KNR = 3, 74


class PetsciiWidth(unittest.TestCase):
    def test_sixty_columns_or_more_is_the_80_column_layout(self):
        """the board's api_show shows .P80 from 60 columns up, so the PFile must draw the 80 column canvas for the same callers"""
        for cols, mode80 in ((40, False), (59, False), (60, True), (64, True), (79, True), (80, True)):
            s = Sketch()
            s.start(term=2, cols=cols)
            self.assertEqual(s.pos(), (9, 37) if mode80 else (8, 17), "%d columns" % cols)

if __name__ == "__main__":
    unittest.main(verbosity=2)
