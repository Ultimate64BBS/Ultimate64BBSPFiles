#!/usr/bin/env python3
"""minesim.py - tests for the Minesweeper PFile, run on the py65 6502 simulator.

  python3 Games/Minesweeper/tests/minesim.py -v

Needs 64tass on the PATH and py65 (pip install py65). The sdk/u64bbs.inc of the board repo is found through
$U64BBS_SDK, or else in the sibling folder Ultimate64BBS/sdk. The PFile is assembled the way sdk/pfbuild.py does
it, loaded at $E000 and run. The service table ($FC00 and up) is not code here: when the PFile calls an entry,
the test does the service in Python (strings, the store, the caller's terminal, random numbers) and returns.

Some tests set the board by hand (mines, revealed squares, flags) so each case is small and known.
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
MINES = os.path.dirname(HERE)
SRC = os.path.join(MINES, "minesweeper.asm")


def find_sdk():
    """$U64BBS_SDK, or the Ultimate64BBS/sdk of a checkout next to this repo (searched upwards from here)."""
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

W, H = 38, 15
PH_PLAY, PH_ANY, PH_QUIT, PH_AGAIN, PH_DONE = 1, 2, 3, 4, 5
STAY, LEAVE = 0, 1
SENT = 0x0002          # the top-level call returns here (we push 0x0001, RTS adds 1)
ESC = 27
UP, DOWN, RIGHT, LEFT = b"A", b"B", b"C", b"D"


def build(src=None):
    """Assemble the PFile (or the part src); return (bytes, labels)."""
    src = src or SRC
    if not os.path.isfile(os.path.join(SDK, "u64bbs.inc")):
        raise SystemExit("u64bbs.inc not found in %s (set U64BBS_SDK)" % SDK)
    out = tempfile.mkdtemp(prefix="minesim-")
    pf = os.path.join(out, "MINES.PF")
    lbl = os.path.join(out, "mines.lbl")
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
PART1, PART1_LABELS = build(os.path.join(MINES, "MINES1.asm"))
subprocess.run([sys.executable, os.path.join(MINES, "mkmines.py")], check=True, capture_output=True)
SCREENS = {40: open(os.path.join(MINES, "out", "MINES.P40"), "rb").read(),
           80: open(os.path.join(MINES, "out", "MINES.P80"), "rb").read()}

LGR, MGR, YEL, LRD, LGN, LBL, GRN, WHI = 0x9B, 0x98, 0x9E, 0x96, 0x99, 0x9A, 0x1E, 0x05
CYA = 0x9F
HP = 20                 # the rows of the PETSCII board


class Pet:
    """A small PETSCII screen: what the caller's terminal shows (cells of (code, colour, reverse)); width 40 or 80."""
    COLORS = {0x90, 0x05, 0x1C, 0x9F, 0x9C, 0x1E, 0x1F, 0x9E, 0x81, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9A, 0x9B}

    def __init__(self, width=40):
        self.width = width
        self.cells = [[(0x20, WHI, False)] * width for _ in range(25)]
        self.r = self.c = 0
        self.col = WHI
        self.rev = False
        self.bad = []          # bytes that must never be sent ($A0, ESC, a zero)
        self.lower = None      # the last character set code seen ($8E upper, $0E lower)

    def feed(self, data):
        for b in data:
            if b in (0xA0, 27, 0):
                self.bad.append(b)
            if b == 0x93:
                self.cells = [[(0x20, WHI, False)] * self.width for _ in range(25)]
                self.r = self.c = 0
            elif b == 0x13:
                self.r = self.c = 0
            elif b == 0x11:
                self.r = min(24, self.r + 1)
            elif b == 0x91:
                self.r = max(0, self.r - 1)
            elif b == 0x1D:
                self.c = min(self.width - 1, self.c + 1)
            elif b == 0x9D:
                self.c = max(0, self.c - 1)
            elif b in (0x0D, 0x8D):
                self.c = 0
                self.r = min(24, self.r + 1)
            elif b == 0x12:
                self.rev = True
            elif b == 0x92:
                self.rev = False
            elif b in (0x8E, 0x0E):
                self.lower = b
            elif b in self.COLORS:
                self.col = b
            elif b & 0x60:                     # printable: $20-$7F, $A0-$FF
                self.cells[self.r][self.c] = (b, self.col, self.rev)
                self.c += 1
                if self.c >= self.width:
                    self.c = 0
                    self.r = min(24, self.r + 1)

    def row(self, r, a=0, b=None):
        return "".join(chr(x[0]) for x in self.cells[r][a:b])

    def lrow(self, r, a=0, b=None):
        """the same row in the lower case set: $41-$5A are the small letters, $C1-$DA the capitals"""
        out = ""
        for x in self.cells[r][a:b]:
            c = x[0]
            out += chr(c + 32) if 0x41 <= c <= 0x5A else chr(c - 0x80) if 0xC1 <= c <= 0xDA else chr(c)
        return out


class Board:
    """One caller on one PFile: the 6502, its memory, and the service table in Python."""

    def __init__(self, seed=1):
        self.L = LABELS
        self.mem = ObservableMemory()
        for i, b in enumerate(PF):
            self.mem[0xE000 + i] = b
        self.mpu = MPU(memory=self.mem)
        self.rng = random.Random(seed)
        self.term = 1          # 1 = ANSI
        self.cols = 80
        self.store = {}        # record -> 32 bytes
        self.out = []          # text the PFile printed for the current event
        self.svc = {}
        for name, addr in self.L.items():
            if name.startswith("api_") and 0xFC00 <= addr < 0xFD00:
                self.svc[addr] = name
        self.handlers = {
            "api_term": self._term, "api_mode": self._ok, "api_flush": self._ok,
            "api_mci": self._say_str, "api_print": self._say_str, "api_putc": self._putc,
            "api_num": self._num, "api_rand": self._rand, "api_user": self._user,
            "api_store_get": self._store_get, "api_store_put": self._store_put,
            "api_part": self._part, "api_show": self._show, "api_after": self._after, "api_clock": self._clock,
        }
        self.scr = Pet(40)
        self.chunks = []       # every string the PFile printed (api_print is at most 253 bytes a call)

    # ---- the 6502 -------------------------------------------------------------------------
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
        """Run the 6502 from addr until it returns. Returns A; carry is in self.carry()."""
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
            if steps > 50_000_000:
                raise RuntimeError("runaway at $%04X" % self.mpu.pc)
        return self.mpu.a

    def carry(self):
        return bool(self.mpu.p & 1)

    # ---- the service table ----------------------------------------------------------------
    def _ok(self):
        self._setc(False)

    def _setc(self, c):
        self.mpu.p = (self.mpu.p | 1) if c else (self.mpu.p & ~1)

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

    def _emit(self, data):
        self.out.append(data)
        if not getattr(self, '_in_show', False):
            self.chunks.append(data)
        if self.term != 1:
            self.scr.feed(data)

    def _say_str(self):
        self._emit(self._str())
        self._setc(False)

    def _putc(self):
        self._emit(bytes([self.mpu.a]))

    def _num(self):
        self._emit(str((self.mpu.y << 8) | self.mpu.a).encode())

    def _show(self):
        """api_show NAME: the static screen, MINES.P40 or MINES.P80 for this caller."""
        assert self._str() == b"MINES"
        self._in_show = True
        self._emit(SCREENS[80 if self.cols >= 80 else 40])
        self._in_show = False
        self._setc(False)

    def _part(self):
        """api_part: the part's code goes into the window, runs, and the main part is put back."""
        part, fn, y = self.mpu.a, self.mpu.x, self.mpu.y
        assert part == 1, "only part 1 exists"
        saved = [self.mem[0xE000 + i] for i in range(len(PF))]
        for i, b in enumerate(PART1):
            self.mem[0xE000 + i] = b
        self.call(PART1_LABELS["pf_enter"], a=fn, y=y)
        for i, b in enumerate(saved):
            self.mem[0xE000 + i] = b

    def _after(self):
        self.timer = True
        self._setc(False)

    def _clock(self):
        for i, c in enumerate(b"2026/12/16 10:00:00"):
            self.mem[0x0360 + i] = c
        self.mpu.a = 0x60
        self.mpu.y = 0x03
        self._setc(False)

    def _rand(self):
        self.mpu.a = self.rng.randrange(256)

    def _user(self):
        for i, c in enumerate(b"tester\0"):
            self.mem[0x0340 + i] = c
        self.mpu.a = 0x40
        self.mpu.y = 0x03
        self._setc(False)

    def _store_get(self):
        rec = self.mpu.a
        buf = self.mpu.x | (self.mpu.y << 8)
        if rec not in self.store:
            self._setc(True)
            return
        for i, b in enumerate(self.store[rec]):
            self.mem[buf + i] = b
        self._setc(False)

    def _store_put(self):
        rec = self.mpu.a
        buf = self.mpu.x | (self.mpu.y << 8)
        self.store[rec] = bytes(self.mem[buf + i] for i in range(32))
        self._setc(False)

    # ---- the caller ------------------------------------------------------------------------
    def start(self, term=1):
        """The caller types the command: pf_enter. Returns A (STAY or LEAVE)."""
        self.term = term
        self.out = []
        self.scr = Pet(80 if self.cols >= 80 else 40)
        self.chunks = []
        a = self.call(self.L["pf_enter"], a=0, y=0)
        return a

    def key(self, ch):
        """One key (after api_mode 1): pf_input with A = the byte, Y = 0."""
        self.out = []
        if isinstance(ch, str):
            ch = ord(ch)
        self.timer = False
        a = self.call(self.L["pf_input"], a=ch, y=0)
        while self.timer and a != LEAVE:          # api_after: the timer events come at once
            self.timer = False
            a = self.call(self.L["pf_input"], a=0, y=0xFF)
        return a

    def keys(self, s):
        for ch in s:
            self.key(ch)

    def arrow(self, letter):
        """An ANSI cursor key: ESC [ letter."""
        self.key(ESC)
        self.key(ord("["))
        return self.key(letter[0])

    def text(self):
        return b"".join(self.out).decode("latin-1")

    # ---- the board -------------------------------------------------------------------------
    def byte(self, name):
        return self.mem[self.L[name]]

    def setb(self, name, v):
        self.mem[self.L[name]] = v & 0xFF

    def word(self, name):
        base = self.L[name]
        return self.mem[base] | (self.mem[base + 1] << 8)

    def _bit(self, mp, x, y):
        i = y * W + x
        base = self.L[mp] + (23 if mp == "M_REV" and self.byte("term") else 0)    # (PETSCII: the revealed map is 23 bytes on)
        return base + (i >> 3), 1 << (i & 7)

    def get(self, mp, x, y):
        addr, bit = self._bit(mp, x, y)
        return bool(self.mem[addr] & bit)

    def put(self, mp, x, y, on=True):
        addr, bit = self._bit(mp, x, y)
        self.mem[addr] = (self.mem[addr] | bit) if on else (self.mem[addr] & ~bit & 0xFF)

    def layout(self, mines=(), revealed=(), flags=(), first=False):
        """Set the squares: mines, revealed and flagged. Everything else is hidden and safe. A board set by hand is a game
        in progress (the first reveal is no longer protected) unless first=True."""
        self.setb("first", 1 if first else 0)
        for i in range(216):
            self.mem[self.L["M_MINE"] + i] = 0
        for x, y in mines:
            self.put("M_MINE", x, y)
        for x, y in revealed:
            self.put("M_REV", x, y)
        for x, y in flags:
            self.put("M_FLG", x, y)

    def mine_count(self):
        return sum(self.get("M_MINE", x, y) for y in range(self.byte("hgt")) for x in range(W))

    def revealed_count(self):
        return sum(self.get("M_REV", x, y) for y in range(self.byte("hgt")) for x in range(W))

    def place_cursor(self, x, y):
        self.setb("cx", x)
        self.setb("cy", y)

    def store_rec(self, rec):
        return self.store.get(rec)


def trec(level, moves, name=b"tester", date=b"2026/12/01", flag=0):
    """a record of the top ten (records 8-17)"""
    r = bytearray(32)
    r[0] = 1
    r[1] = level
    r[2] = moves & 255
    r[3] = moves >> 8
    r[4:4 + len(name)] = name
    r[20:30] = date
    r[31] = flag
    return bytes(r)


def new_board(**kw):
    b = Board()
    b.start()
    return b


class Header(unittest.TestCase):
    def test_header_and_abi(self):
        self.assertEqual(PF[0:2], b"PF")
        self.assertEqual(PF[2] | (PF[3] << 8), 1, "ABI must be 1")
        self.assertEqual(PF[8], 0x4C)
        self.assertEqual(PF[8 + 1] | (PF[8 + 2] << 8), LABELS["pf_enter"])
        self.assertEqual(PF[11], 0x4C)
        self.assertEqual(PF[11 + 1] | (PF[11 + 2] << 8), LABELS["pf_input"])

    def test_fits_a_part(self):
        self.assertLess(len(PF), 4096, "a part must be under 4096 bytes")
        self.assertLessEqual(len(PF), 4080 + 16)


class Start(unittest.TestCase):
    def test_non_ansi_caller_is_sent_away(self):
        b = Board()
        self.assertEqual(b.start(term=0), LEAVE)
        self.assertIn("needs an ANSI or PETSCII terminal", b.text())

    def test_ansi_start_places_ten_mines_and_draws_the_board(self):
        b = Board()
        self.assertEqual(b.start(term=1), STAY)
        self.assertFalse(b.carry())
        self.assertEqual(b.byte("phase"), PH_PLAY)
        self.assertEqual(b.byte("mines"), 10)
        self.assertEqual(b.mine_count(), 10)
        self.assertEqual(b.revealed_count(), 0)
        self.assertEqual(b.word("moves"), 0)
        self.assertIn("ARROW KEYS", b.text())  # the control line is drawn at start

    def test_the_frame_is_drawn(self):
        b = Board()
        b.start()
        self.assertIn("Minesweeper!", b.text())


class Geometry(unittest.TestCase):
    def test_neighbour_count(self):
        b = new_board()
        b.layout(mines=[(0, 0), (1, 0), (0, 1)])
        for (x, y), want in [((1, 1), 3), ((5, 5), 0), ((2, 0), 1), ((0, 2), 1)]:
            b.setb("ax", x)
            b.setb("ay", y)
            self.assertEqual(b.call(b.L["count_adj"]), want, "count at (%d,%d)" % (x, y))

    def test_cursor_wraps_at_every_edge(self):
        b = new_board()
        b.place_cursor(0, 0)
        b.arrow(LEFT)
        self.assertEqual((b.byte("cx"), b.byte("cy")), (W - 1, 0))
        b.arrow(UP)
        self.assertEqual((b.byte("cx"), b.byte("cy")), (W - 1, H - 1))
        b.arrow(RIGHT)
        self.assertEqual((b.byte("cx"), b.byte("cy")), (0, H - 1))
        b.arrow(DOWN)
        self.assertEqual((b.byte("cx"), b.byte("cy")), (0, 0))

    def test_plain_letters_are_not_arrows(self):
        b = new_board()
        b.place_cursor(3, 3)
        b.keys("dwsa")
        self.assertEqual((b.byte("cx"), b.byte("cy")), (3, 3))


class Play(unittest.TestCase):
    def test_reveal_a_safe_square_counts_a_move(self):
        b = new_board()
        # (5,5) has a mine next to it, so it is a number: no flood, the game goes on
        b.layout(mines=[(6, 5), (30, 10), (31, 10), (32, 10), (33, 10), (34, 10),
                        (30, 11), (31, 11), (32, 11), (33, 11)])
        b.setb("mines", 10)
        b.place_cursor(5, 5)
        b.key(" ")
        self.assertTrue(b.get("M_REV", 5, 5))
        self.assertEqual(b.revealed_count(), 1)
        self.assertEqual(b.word("moves"), 1)
        self.assertEqual(b.byte("phase"), PH_PLAY)
        self.assertNotIn("BOOM", b.text())

    def test_a_blank_square_floods_the_field(self):
        # one mine in the far corner: revealing the opposite corner clears every other square
        b = new_board()
        b.layout(mines=[(W - 1, H - 1)])
        b.setb("mines", 1)
        b.place_cursor(0, 0)
        b.key(" ")
        self.assertEqual(b.revealed_count(), W * H - 1, "every square but the mine is revealed")
        self.assertEqual(b.byte("phase"), PH_AGAIN, "the last mine left hidden wins the game")
        self.assertIn("Congratulations", b.text())

    def test_the_flood_fill_clears_a_field_with_mines_scattered(self):
        rng = random.Random(7)
        cells = [(x, y) for y in range(H) for x in range(W)]
        mines = rng.sample(cells[1:], 40)               # keep (0,0) free
        b = new_board()
        b.layout(mines=mines)
        b.setb("mines", 40)
        b.place_cursor(0, 0)
        b.key(" ")
        self.assertGreater(b.revealed_count(), 0)
        for y in range(H):
            for x in range(W):
                if b.get("M_REV", x, y):
                    self.assertFalse(b.get("M_MINE", x, y), "a mine was revealed at (%d,%d)" % (x, y))
        if b.byte("phase") == PH_AGAIN:
            self.assertEqual(b.revealed_count(), W * H - 40)

    def test_a_mine_ends_the_game_and_costs_ten_from_the_count(self):
        b = new_board()
        b.layout(mines=[(3, 3), (20, 9)])
        b.setb("mines", 30)
        b.place_cursor(3, 3)
        b.key(" ")
        self.assertEqual(b.byte("phase"), PH_AGAIN)
        self.assertIn("BOOM", b.text())
        self.assertEqual(b.byte("mines"), 20)
        self.assertEqual(b.store_rec(2)[1], 1, "one mine hit in record 2")

    def test_the_mine_count_never_goes_below_ten(self):
        b = new_board()
        b.layout(mines=[(3, 3)])
        b.setb("mines", 10)
        b.place_cursor(3, 3)
        b.key(" ")
        self.assertEqual(b.byte("mines"), 10)

    def test_the_mine_count_steps_of_ten_on_a_win(self):
        b = new_board()
        mines = [(x, 14) for x in range(10)]
        b.layout(mines=mines)
        b.setb("mines", 10)
        # reveal every square that is not a mine, leave the cursor on a safe one
        revealed = [(x, y) for y in range(H) for x in range(W) if (x, y) not in mines]
        for x, y in revealed[:-1]:
            b.put("M_REV", x, y)
        last = revealed[-1]
        b.place_cursor(*last)
        b.key(" ")
        self.assertEqual(b.byte("phase"), PH_AGAIN)
        self.assertEqual(b.byte("mines"), 20)

    def test_a_win_at_the_top_keeps_110(self):
        b = new_board()
        mines = [(x, 14) for x in range(10)]
        b.layout(mines=mines)
        b.setb("mines", 110)
        revealed = [(x, y) for y in range(H) for x in range(W) if (x, y) not in mines]
        for x, y in revealed[:-1]:
            b.put("M_REV", x, y)
        b.place_cursor(*revealed[-1])
        b.key(" ")
        self.assertEqual(b.byte("mines"), 110)


class Flags(unittest.TestCase):
    def test_f_flags_and_unflags_a_hidden_square(self):
        b = new_board()
        b.layout()
        b.place_cursor(4, 4)
        b.key("F")
        self.assertTrue(b.get("M_FLG", 4, 4))
        b.key("F")
        self.assertFalse(b.get("M_FLG", 4, 4))

    def test_a_flag_blocks_a_reveal(self):
        b = new_board()
        b.layout(mines=[(30, 10)], flags=[(4, 4)])
        b.place_cursor(4, 4)
        b.key(" ")
        self.assertEqual(b.word("moves"), 0)
        self.assertFalse(b.get("M_REV", 4, 4))

    def test_a_revealed_square_cannot_be_flagged(self):
        b = new_board()
        b.layout(mines=[(30, 10)], revealed=[(4, 4)])
        b.place_cursor(4, 4)
        b.key("F")
        self.assertFalse(b.get("M_FLG", 4, 4))


class Menus(unittest.TestCase):
    def test_help_returns_on_any_key(self):
        b = new_board()
        b.key("H")
        self.assertEqual(b.byte("phase"), PH_ANY)
        self.assertIn("Minesweeper Help", b.text())
        b.key("x")
        self.assertEqual(b.byte("phase"), PH_PLAY)

    def test_quit_asks_and_n_goes_back(self):
        b = new_board()
        b.key("Q")
        self.assertEqual(b.byte("phase"), PH_QUIT)
        self.assertIn("Are you sure", b.text())
        b.key("N")
        self.assertEqual(b.byte("phase"), PH_PLAY)

    def test_quit_y_leaves_the_pfile(self):
        b = new_board()
        b.key("Q")
        a = b.key("Y")
        self.assertEqual(a, LEAVE)
        self.assertEqual(b.byte("phase"), PH_DONE)

    def test_play_again_n_shows_the_board_and_leaves(self):
        # N at "Play again?" is the way out of the PFile (exit_game): the leaderboard is shown, then it leaves
        b = new_board()
        b.layout(mines=[(3, 3)])
        b.place_cursor(3, 3)
        b.key(" ")
        a = b.key("N")
        self.assertEqual(a, LEAVE)
        self.assertEqual(b.byte("phase"), PH_DONE)
        self.assertIn("LEADERBOARD", b.text())

    def test_play_again_ignores_every_key_but_y_n_and_return(self):
        for term in (1, 2):
            b = new_board() if term == 1 else self.pet_board()
            b.layout(mines=[(3, 3)])
            b.place_cursor(3, 3)
            b.key(" ")
            self.assertEqual(b.byte("phase"), PH_AGAIN)
            for k in ("x", "q", "f", 0x1D, 0x91):
                if term == 1 and k == " ":
                    continue
                self.assertEqual(b.key(k), STAY, repr(k))
                self.assertEqual(b.byte("phase"), PH_AGAIN, repr(k))
            self.assertEqual(b.key(13 if term == 1 else 13), LEAVE, "RETURN is a no")

    def pet_board(self):
        b = Board()
        b.cols = 40
        b.start(term=2)
        return b

    def test_play_again_y_starts_a_new_board(self):
        b = new_board()
        b.layout(mines=[(3, 3)])
        b.place_cursor(3, 3)
        b.key(" ")
        b.key("Y")
        self.assertEqual(b.byte("phase"), PH_PLAY)
        self.assertEqual(b.word("moves"), 0)
        self.assertEqual(b.mine_count(), b.byte("mines"))


class Leaderboard(unittest.TestCase):
    def _win_once(self, b):
        mines = [(x, 14) for x in range(10)]
        b.layout(mines=mines)
        b.setb("mines", 10)
        revealed = [(x, y) for y in range(H) for x in range(W) if (x, y) not in mines]
        for x, y in revealed[:-1]:
            b.put("M_REV", x, y)
        b.place_cursor(*revealed[-1])
        b.key(" ")

    def test_empty_table_shows_the_head_and_dashes(self):
        b = new_board()
        b.key("L")
        self.assertIn("M I N E S W E E P E R", b.text())
        self.assertIn("LEADERBOARD", b.text())
        self.assertEqual(b.text().count("---"), 10, "ten empty places")
        self.assertIn("Press any key to return", b.text())
        self.assertEqual(b.byte("phase"), PH_ANY)
        b.key("x")
        self.assertEqual(b.byte("phase"), PH_PLAY)

    def test_every_piece_fits_one_event(self):
        b = new_board()
        for i in range(10):
            b.store[8 + i] = trec(50 - i, 100 + i, b"abcdefghijklmnop")
        b.chunks = []
        b.key("L")
        self.assertEqual(len(b.chunks), 5, "a piece for each timer event")
        self.assertTrue(all(len(c) <= 253 for c in b.chunks), [len(c) for c in b.chunks])
        self.assertIn("abcdefghijklmnop", b.text())

    def test_a_win_is_saved_and_shown(self):
        b = new_board()
        self._win_once(b)
        rec = b.store_rec(8)
        self.assertIsNotNone(rec)
        self.assertEqual(rec[0], 1)
        self.assertEqual(rec[1], 10, "the mine level of the win")
        self.assertEqual(rec[2] | rec[3] << 8, 1, "the moves")
        self.assertEqual(rec[4:10], b"tester")
        self.assertEqual(rec[20:30], b"2026/12/16")
        self.assertEqual(rec[31], 1, "the newest win")
        self.assertEqual(b.store_rec(1)[1], 1, "one win in record 1")
        self.assertEqual(b.key("N"), LEAVE)        # (leaving shows the leaderboard)
        txt = b.text()
        self.assertIn("tester", txt)
        self.assertIn("2026/12/16", txt)
        self.assertLess(txt.index("\x1b[1;33m", txt.index("LEADERBOARD")), txt.index("tester"), "the newest win is bright")
        self.assertEqual(b.store_rec(8)[31], 0, "shown once: not new any more")

    def test_the_table_is_ordered_by_level_then_moves(self):
        b = new_board()
        b.store[8] = trec(30, 20, b"a")
        b.store[9] = trec(10, 5, b"b")
        b.store[10] = trec(10, 90, b"c", flag=1)      # (the last win of an earlier visit)
        self._win_once(b)                              # level 10 in one move: above b
        got = [(b.store_rec(i)[1], b.store_rec(i)[2], bytes(b.store_rec(i)[4:5]), b.store_rec(i)[31]) for i in range(8, 12)]
        self.assertEqual(got, [(30, 20, b"a", 0), (10, 1, b"t", 1), (10, 5, b"b", 0), (10, 90, b"c", 0)])

    def test_a_tie_is_carried_down_not_lost(self):
        b = new_board()
        b.store[8] = trec(10, 1, b"a")
        b.store[9] = trec(10, 1, b"b")
        b.store[10] = trec(10, 1, b"c")
        self._win_once(b)                              # the same level and moves: it goes below a, b and c
        names = [bytes(b.store_rec(i)[4:5]) for i in range(8, 12) if b.store_rec(i)]
        self.assertEqual(names, [b"a", b"b", b"c", b"t"])

    def test_a_full_table_drops_the_last_and_a_bad_win_does_not_enter(self):
        b = new_board()
        for i in range(10):
            b.store[8 + i] = trec(100, 10 + i, b"x%d" % i, flag=1 if i == 3 else 0)
        self._win_once(b)                              # level 10: worse than all ten
        self.assertEqual([bytes(b.store_rec(i)[4:6]) for i in range(8, 18)], [b"x%d" % i for i in range(10)])
        self.assertEqual([b.store_rec(i)[31] for i in range(8, 18)], [0] * 10, "the old mark is gone")
        b = new_board()
        for i in range(10):
            b.store[8 + i] = trec(5, 10 + i, b"y%d" % i)
        self._win_once(b)                              # level 10: the best
        self.assertEqual(bytes(b.store_rec(8)[4:10]), b"tester")
        self.assertEqual(bytes(b.store_rec(17)[4:6]), b"y8", "the last one fell off")

    def test_the_wins_count_goes_up_each_win(self):
        b = new_board()
        self._win_once(b)
        b.key("Y")
        self._win_once(b)
        self.assertEqual(b.store_rec(1)[1], 2)


class Fixed(unittest.TestCase):
    def test_flags_do_not_count_as_cleared_squares(self):
        # (was a known issue) the win check counted flagged squares as done. Here every square but one mine is flagged
        # and nothing is revealed, so no safe square is cleared and the game must not be won.
        b = new_board()
        mine = (W - 1, H - 1)
        b.layout(mines=[mine], flags=[(x, y) for y in range(H) for x in range(W) if (x, y) != mine])
        b.setb("mines", 1)
        b.place_cursor(0, 0)
        b.arrow(RIGHT)
        self.assertNotEqual(b.byte("phase"), PH_AGAIN)


    def test_the_first_reveal_is_never_a_mine(self):
        b = new_board()
        b.layout(mines=[(5, 5), (6, 6)], first=True)      # (5,5) has a mine next to it, so it is a number once it is safe: no flood fill
        b.place_cursor(5, 5)
        b.key(" ")
        self.assertEqual(b.byte("phase"), PH_PLAY, "the first square was a mine (or the board was won at once)")
        self.assertEqual(b.mine_count(), 2, "the mine moved, it was not lost")
        self.assertFalse(b.get("M_MINE", 5, 5))
        self.assertTrue(b.get("M_MINE", 0, 0), "it goes to the first free square")
        self.assertTrue(b.get("M_REV", 5, 5))
        self.assertEqual(b.mine_count(), 2)

    def test_the_first_reveal_moves_the_mine_past_a_mine_in_the_corner(self):
        b = new_board()
        b.layout(mines=[(5, 5), (6, 6), (0, 0)], first=True)
        b.place_cursor(5, 5)
        b.key(" ")
        self.assertEqual(b.byte("phase"), PH_PLAY)
        self.assertEqual(b.mine_count(), 3)
        self.assertTrue(b.get("M_MINE", 1, 0), "(0,0) is a mine already: the next free square")

    def test_the_second_reveal_can_hit_a_mine(self):
        b = new_board()
        b.layout(mines=[(5, 5), (9, 9), (4, 4)], first=True)
        b.place_cursor(5, 4)                              # touches two mines: a number, no flood fill
        b.key(" ")
        self.assertEqual(b.byte("phase"), PH_PLAY)
        b.place_cursor(9, 9)
        b.key(" ")
        self.assertEqual(b.byte("phase"), PH_AGAIN, "the second reveal is not protected")

    def test_a_fresh_board_protects_the_first_square(self):
        for _ in range(5):
            b = new_board()
            b.key(" ")
            self.assertNotEqual(b.byte("phase"), PH_AGAIN)


class Petscii(unittest.TestCase):
    """The PETSCII board: 40 columns, or 80 with the screen 20 columns in (MINES1.asm, part 1)."""
    CTAB = {1: 0x9A, 2: 0x1E, 3: 0x96, 4: 0x9C, 5: 0x81, 6: 0x9F, 7: 0x05, 8: 0x9B}

    def pet(self, cols=40):
        b = Board()
        b.cols = cols
        self.assertEqual(b.start(term=2), STAY)
        return b

    def sq(self, b, x, y):
        """the cell of square x,y on the terminal"""
        off = 20 if b.cols >= 80 else 0
        return b.scr.cells[y + 2][x + 1 + off]

    def repaint(self, b):
        b.out = []
        b.call(b.L["paint_board"])

    def test_the_start_paints_the_screen(self):
        b = self.pet()
        self.assertEqual(b.byte("term"), 1)
        self.assertEqual(b.byte("hgt"), HP)
        self.assertEqual(b.byte("phase"), PH_PLAY)
        self.assertEqual(b.scr.lrow(0, 0, 12), "Minesweeper!")
        self.assertEqual(b.scr.lrow(0, 13, 19), "Moves:")
        self.assertEqual(b.scr.lrow(0, 23, 29), "Mines:")
        self.assertEqual(b.scr.cells[1][0][0], 0xB0)
        self.assertEqual(b.scr.cells[HP + 2][39][0], 0xBD)
        self.assertEqual(b.scr.cells[1][5], (0x60, LGN, False), "the frame is light green")
        self.assertEqual(self.sq(b, 5, 5), (0xBE, CYA, False), "a hidden square: a cyan quarter block")
        self.assertEqual(self.sq(b, 37, HP - 1), (0xBE, CYA, False), "38 by 20 squares")
        self.assertEqual(self.sq(b, 0, 0), (0x20, WHI, True), "the cursor: a white block")
        self.assertEqual(b.scr.row(0, 20, 22), "00", "the moves")
        self.assertEqual(b.scr.row(0, 30, 32), "10", "the mines")
        self.assertEqual(b.scr.lrow(HP + 3, 0, 40), "ARROW KEYS=Move Cursor SPC=Reveal Q=Quit", "the keys")
        self.assertEqual(b.scr.lower, 0x0E, "the lower case set")

    def test_nothing_forbidden_is_sent(self):
        b = self.pet()
        for k in (0x1D, 0x11, " ", "f", 0x9D, "h", "x", "l", "x", "q", "n"):
            b.key(k)
        self.assertEqual(b.scr.bad, [], "no $A0, no ESC, no zero byte")
        self.assertTrue(all(len(c) <= 253 for c in b.chunks), "api_print takes 253 bytes at most")

    def test_cursor_keys_move_the_highlight(self):
        b = self.pet()
        b.key(0x1D)
        self.assertEqual((b.byte("cx"), b.byte("cy")), (1, 0))
        self.assertEqual(self.sq(b, 0, 0), (0xBE, CYA, False))
        self.assertEqual(self.sq(b, 1, 0), (0x20, WHI, True))
        b.key(0x11)
        self.assertEqual((b.byte("cx"), b.byte("cy")), (1, 1))
        b.key(0x91)
        b.key(0x91)
        self.assertEqual(b.byte("cy"), HP - 1, "wraps at the top")
        self.assertEqual(self.sq(b, 1, HP - 1), (0x20, WHI, True), "the cursor on the last row")
        b.key(0x9D)
        b.key(0x9D)
        self.assertEqual(b.byte("cx"), W - 1, "wraps at the left")
        b.key(0x11)
        self.assertEqual(b.byte("cy"), 0, "wraps at the bottom")

    def test_wasd_ijkm_and_the_shifted_letters(self):
        b = self.pet()
        for k, want in (("d", (1, 0)), (0x44, (2, 0)), (0xC4, (3, 0)), ("a", (2, 0)), (0x57, (2, HP - 1)), ("s", (2, 0)),
                        ("k", (3, 0)), ("m", (3, 1)), ("j", (2, 1)), ("i", (2, 0)), (0xCD, (2, 1)), (0xD7, (2, 0))):
            b.key(k)
            self.assertEqual((b.byte("cx"), b.byte("cy")), want, hex(k) if isinstance(k, int) else k)

    def test_return_reveals_and_a_number_has_its_colour(self):
        b = self.pet()
        b.layout(mines=[(5, 5), (6, 6)])
        self.repaint(b)
        b.place_cursor(4, 4)
        b.key(13)
        self.assertEqual(b.revealed_count(), 1)
        self.assertEqual(self.sq(b, 4, 4), (ord("1"), WHI, True), "the cursor is still on it: a white block")
        b.key(0x1D)
        self.assertEqual(self.sq(b, 4, 4), (ord("1"), self.CTAB[1], False))
        self.assertEqual(b.scr.row(0, 20, 22), "01", "the moves counter")

    def test_a_square_on_the_last_rows_is_revealed_in_its_own_map(self):
        b = self.pet()
        b.layout(mines=[(5, HP - 2), (30, HP - 1)])
        self.repaint(b)
        b.place_cursor(6, HP - 1)
        b.key(" ")
        self.assertEqual(b.revealed_count(), 1)
        self.assertEqual(self.sq(b, 6, HP - 1)[0], ord("1"))
        self.assertEqual(b.mine_count(), 2)
        self.assertFalse(b.get("M_MINE", 6, HP - 1))

    def test_f_h_and_l_do_nothing(self):
        b = self.pet()
        b.layout(mines=[(5, 5)])
        self.repaint(b)
        b.place_cursor(2, 2)
        before = [row[:] for row in b.scr.cells]
        for k in "fhl":
            self.assertEqual(b.key(k), STAY)
            self.assertEqual(b.byte("phase"), PH_PLAY)
        b.key(0x1D)
        self.assertEqual(self.sq(b, 2, 2), (0xBE, CYA, False), "no flag")
        self.assertEqual(b.revealed_count(), 0)
        self.assertEqual(b.scr.lrow(HP + 3, 0, 10), "ARROW KEYS", "no help screen")

    def test_a_flood_fill_draws_each_row_once_and_fits_the_calls(self):
        b = self.pet()
        b.layout(mines=[(10, y) for y in range(HP)])       # a wall of mines: the right side stays hidden, so the game is not won
        self.repaint(b)
        b.place_cursor(0, 0)
        b.out = []
        b.chunks = []
        b.key(" ")
        self.assertEqual(b.revealed_count(), 10 * HP)
        self.assertEqual(self.sq(b, 5, 7)[0], 0x20)
        self.assertFalse(self.sq(b, 5, 7)[2], "an empty square is not reverse")
        self.assertEqual(self.sq(b, 9, 7)[0], ord("3"), "next to the wall")
        self.assertEqual(self.sq(b, 15, 7), (0xBE, CYA, False), "the far side stays hidden")
        self.assertEqual(self.sq(b, 5, 19)[0], 0x20, "the last row is drawn too")
        rows = [c for c in b.chunks if len(c) > 100]
        self.assertEqual(len(rows), HP, "one string for each row, not one for each square")
        self.assertTrue(all(len(c) <= 253 for c in b.chunks))

    def test_a_mine_ends_the_game_and_shows_all_of_them(self):
        b = self.pet()
        b.layout(mines=[(5, 5), (9, 9)])
        self.repaint(b)
        b.place_cursor(5, 5)
        b.key(" ")
        self.assertEqual(b.byte("phase"), PH_AGAIN)
        self.assertEqual(self.sq(b, 5, 5)[:2], (ord("*"), WHI), "the cursor is on this mine")
        self.assertEqual(self.sq(b, 9, 9)[:3], (ord("*"), LRD, False))
        self.assertIn("BOOM!", b.scr.lrow(HP + 3))
        self.assertIn("Play again", b.scr.lrow(HP + 4))
        self.assertEqual(b.key("n"), LEAVE)
        self.assertIn(0x0E, b"".join(b.out), "the lower case set is back")

    def test_a_win_shows_the_mines_green_and_saves_the_winner(self):
        b = self.pet()
        sq = [(x, y) for y in range(HP) for x in range(W)]
        mines = [(0, 0)]
        b.layout(mines=mines, revealed=[p for p in sq if p not in mines and p != (37, HP - 1)])
        self.repaint(b)
        b.place_cursor(37, HP - 1)
        b.key(" ")
        self.assertIn("Congratulations!", b.scr.lrow(HP + 3))
        self.assertIn("Minefield cleared!", b.scr.lrow(HP + 3))
        self.assertEqual(self.sq(b, 0, 0)[:3], (ord("*"), GRN, False))
        self.assertIn(8, b.store, "the winner is saved")

    def test_quit_asks_and_no_goes_back_to_the_board(self):
        b = self.pet()
        b.key("q")
        self.assertEqual(b.byte("phase"), PH_QUIT)
        self.assertIn("Are you sure you wish to quit you", b.scr.lrow(HP + 3))
        self.assertIn("yellow bellied coward", b.scr.lrow(HP + 4))
        self.assertEqual(b.scr.bad, [])
        b.key("n")
        self.assertEqual(b.byte("phase"), PH_PLAY)
        self.assertEqual(b.scr.lrow(HP + 4).strip(), "", "the question is gone")
        self.assertEqual(b.scr.lrow(HP + 3, 0, 40), "ARROW KEYS=Move Cursor SPC=Reveal Q=Quit", "the keys are back")
        self.assertEqual(self.sq(b, 0, 0), (0x20, WHI, True))

    def test_leaving_shows_the_leaderboard_without_the_press_a_key_line(self):
        b = self.pet()
        b.key("q")
        self.assertEqual(b.key("y"), LEAVE)
        self.assertIn("Minesweeper Leaderboard", b.scr.lrow(1))
        self.assertIn("Name", b.scr.lrow(3))
        self.assertIn("1. ---", b.scr.lrow(4))
        self.assertIn("10. ---", b.scr.lrow(13))
        self.assertNotIn("Press any key", b.scr.lrow(22))
        self.assertEqual(b.scr.bad, [])
        self.assertTrue(all(len(c) <= 253 for c in b.chunks))

    def test_the_leaderboard_shows_the_places(self):
        b = self.pet()
        b.store[8] = trec(30, 12, b"Enlightener", flag=1)
        b.store[9] = trec(10, 345, b"tester")
        b.key("q")
        b.key("y")
        self.assertEqual(b.scr.lrow(4)[1:33], " 1. %-16s %5d %5d" % ("Enlightener", 30, 12))
        self.assertEqual(b.scr.lrow(5)[1:33], " 2. %-16s %5d %5d" % ("tester", 10, 345))
        self.assertIn("3. ---", b.scr.lrow(6))
        self.assertEqual(b.scr.cells[4][1][1], 0x9E, "the newest win is yellow")
        self.assertEqual(b.scr.cells[5][1][1], 0x9F, "the others cyan")
        self.assertEqual(b.store_rec(8)[31], 0, "shown once")
        self.assertEqual(b.scr.bad, [])

    def test_80_columns_stand_20_columns_in(self):
        b = self.pet(80)
        self.assertEqual(b.byte("term"), 2)
        self.assertEqual(b.scr.cells[1][20][0], 0xB0)
        self.assertEqual(b.scr.lrow(0, 20, 32), "Minesweeper!")
        self.assertEqual(self.sq(b, 0, 0), (0x20, WHI, True))
        self.assertEqual(b.scr.row(0, 40, 42), "00")
        self.assertEqual(b.scr.row(0, 50, 52), "10")
        self.assertEqual(b.scr.lrow(HP + 3, 20, 60), "ARROW KEYS=Move Cursor SPC=Reveal Q=Quit")
        b.place_cursor(3, 3)
        b.layout(mines=[(4, 4)])
        self.repaint(b)
        b.place_cursor(3, 3)
        b.key(13)
        self.assertEqual(self.sq(b, 3, 3)[0], ord("1"))
        self.assertEqual(b.scr.bad, [])
        self.assertTrue(all(len(c) <= 253 for c in b.chunks))

    def test_the_parts_fit(self):
        self.assertLessEqual(len(PF), 4080 + 16)
        self.assertLessEqual(len(PART1), 4080 + 16)


if __name__ == "__main__":
    unittest.main(verbosity=2)
