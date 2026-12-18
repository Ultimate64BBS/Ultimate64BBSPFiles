#!/usr/bin/env python3
"""pacsim.py - tests for the Pacman PFile, run on the py65 6502 simulator.

  PACMAN_ANS=path/to/Pac-Man.ans python3 Games/Pacman/tests/pacsim.py -v

Needs 64tass on the PATH and py65 (pip install py65). The sdk/u64bbs.inc of the board repo is found through
$U64BBS_SDK, or else in the sibling folder Ultimate64BBS/sdk. The maze data (build/maze.inc, build/MAZE.ANS) is made
by scripts/mazedata.py from a Pac-Man.ans; this file runs it when PACMAN_ANS is set and the data is not there.

The PFile is assembled the way sdk/pfbuild.py does it, loaded at $E000 and run. The service table ($FC00 and up)
is not code here: when the PFile calls an entry, the test does the service in Python and returns. What the PFile
prints goes through a small ANSI screen (cursor addressing, CP437) so a test can look at the 80x25 picture the
caller would see. api_after is the game clock: tick() fires the timer event the board would send.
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
PAC = os.path.dirname(HERE)
SRC = os.path.join(PAC, os.environ.get("PACSRC", "pacman.asm"))
SRC1 = os.path.join(PAC, "pacman1.asm")
BUILD = os.path.join(PAC, "build")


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
STAY, LEAVE = 0, 1
SENT = 0x0002          # the top-level call returns here (we push 0x0001, RTS adds 1)
ESC = 27
UP, RIGHT, DOWN, LEFT = 0, 1, 2, 3
PACS = "\\(/>"   # the first character of Pac-Man: "\\" (up), "(" (right and shut), "/" (down), ">" (left)
BUDGET = 400           # bytes an event may print (docs/pfile-sdk.md)
PF = None
PF1 = None             # PACMAN1.PF, the part with the table of high scores
LABELS = {}
INC = {}


def ensure_maze():
    if os.path.isfile(os.path.join(BUILD, "maze.inc")) and os.path.isfile(os.path.join(BUILD, "MAZE.ANS")):
        return
    ans = os.environ.get("PACMAN_ANS")
    if not (ans and os.path.isfile(ans)):
        raise unittest.SkipTest("no build/maze.inc: set PACMAN_ANS to a Pac-Man.ans")
    subprocess.run([sys.executable, os.path.join(PAC, "scripts", "mazedata.py"), ans], check=True,
                   cwd=os.path.join(PAC, "scripts"), capture_output=True)


def build():
    """Assemble the PFile; return (bytes, labels)."""
    if not os.path.isfile(os.path.join(SDK, "u64bbs.inc")):
        raise unittest.SkipTest("u64bbs.inc not found in %s (set U64BBS_SDK)" % SDK)
    out = tempfile.mkdtemp(prefix="pacsim-")
    pf = os.path.join(out, "PACMAN.PF")
    lbl = os.path.join(out, "pacman.lbl")
    r = subprocess.run(["64tass", "-b", "-C", "-B", "-I", SDK, "-I", BUILD, "-o", pf, "-l", lbl, SRC],
                       capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError("64tass failed:\n" + r.stdout + r.stderr)
    with open(pf, "rb") as f:
        data = f.read()
    labels = {}
    with open(lbl) as f:
        for line in f:
            m = re.match(r"\s*(\S+)\s*=\s*(\$?)([0-9a-fA-F]+)", line)
            if m:
                labels[m.group(1)] = int(m.group(3), 16) if m.group(2) else int(m.group(3))
    return data, labels


def build_part():
    out = tempfile.mkdtemp(prefix="pacsim1-")
    pf = os.path.join(out, "PACMAN1.PF")
    r = subprocess.run(["64tass", "-b", "-C", "-B", "-I", SDK, "-o", pf, SRC1], capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError("64tass failed (part):\n" + r.stdout + r.stderr)
    with open(pf, "rb") as f:
        return f.read()


def read_inc():
    """The constants of build/maze.inc."""
    consts = {}
    with open(os.path.join(BUILD, "maze.inc")) as f:
        for line in f:
            m = re.match(r"(MZ_\w+) = (\d+)", line)
            if m:
                consts[m.group(1)] = int(m.group(2))
    return consts


def setUpModule():
    global PF, PF1, LABELS, INC
    ensure_maze()
    PF, LABELS = build()
    PF1 = build_part()
    INC = read_inc()


class Screen:
    """An 80x25 ANSI screen: text, cursor addressing, clear. Colours are ignored. CP437."""

    def __init__(self):
        self.rows = [[" "] * 80 for _ in range(25)]
        self.r = self.c = 0
        self.pending = b""          # the start of an escape sequence that has not ended yet

    def feed(self, data):
        data = self.pending + data
        self.pending = b""
        i = 0
        while i < len(data):
            b = data[i]
            if b == ESC:
                m = re.match(rb"\x1b\[([0-9;]*)([A-Za-z])", data[i:])
                if not m:
                    if re.fullmatch(rb"\x1b(\[[0-9;]*)?", data[i:]):
                        self.pending = data[i:]          # wait for the rest
                        return
                    i += 1
                    continue
                args = [int(a) if a else 0 for a in m.group(1).split(b";")] if m.group(1) else []
                cmd = m.group(2)
                if cmd in b"Hf":
                    self.r = (args[0] if len(args) > 0 and args[0] else 1) - 1
                    self.c = (args[1] if len(args) > 1 and args[1] else 1) - 1
                elif cmd == b"J" and args == [2]:
                    self.rows = [[" "] * 80 for _ in range(25)]
                    self.r = self.c = 0
                i += m.end()
                continue
            i += 1
            if b == 13:
                self.c = 0
            elif b == 10:
                self.r = min(self.r + 1, 24)
            elif b == ESC:
                pass
            elif 0 <= self.r < 25 and 0 <= self.c < 80:
                self.rows[self.r][self.c] = bytes([b]).decode("cp437")
                self.c += 1

    def at(self, row, col):
        """The character at a 1-based screen position."""
        return self.rows[row - 1][col - 1]

    def line(self, row):
        return "".join(self.rows[row - 1]).rstrip()


class Board:
    """One caller on the PFile: the 6502, its memory, the service table in Python and the caller's screen."""

    def __init__(self, seed=1):
        self.L = LABELS
        self.mem = ObservableMemory()
        for i, b in enumerate(PF):
            self.mem[0xE000 + i] = b
        self.mpu = MPU(memory=self.mem)
        self.rng = random.Random(seed)
        self.term = 1          # 1 = ANSI
        self.cols = 80
        self.store = {}
        self.out = []          # what the PFile printed during the current event
        self.screen = Screen()
        self.shown = []        # names given to api_show
        self.mode = 0
        self.after = None      # jiffies of the pending api_after, or None
        self.door = 0          # this caller's door flag
        self.ghosts_off = False   # keep the ghosts in the house (tests of Pac-Man alone)
        self.door_other = False   # another caller has a game running
        self.svc = {}
        for name, addr in self.L.items():
            if name.startswith("api_") and 0xFC00 <= addr < 0xFD00:
                self.svc[addr] = name
        self.handlers = {
            "api_term": self._term, "api_mode": self._mode, "api_flush": self._ok,
            "api_print": self._say_str, "api_mci": self._say_str, "api_putc": self._putc,
            "api_num": self._num, "api_rand": self._rand, "api_show": self._show,
            "api_after": self._after, "api_door": self._door,
            "api_user": self._user, "api_store_get": self._sget, "api_store_put": self._sput,
            "api_clock": self._clock, "api_part": self._part, "api_caps": self._caps,
        }
        self.handle = b"TESTER"
        self.clock = b"2026/12/13 22:30:00"
        self.parts_missing = False
        self.caps = 0          # api_caps: 0x40 = ANSI music may play for this caller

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
            if steps > 5_000_000:
                raise RuntimeError("runaway at $%04X" % self.mpu.pc)
        self.steps = steps
        return self.mpu.a

    def carry(self):
        return bool(self.mpu.p & 1)

    def _caps(self):
        self.mpu.a = self.caps
        self.mpu.p = (self.mpu.p & ~2) | (2 if self.caps == 0 else 0)

    def _setc(self, c):
        self.mpu.p = (self.mpu.p | 1) if c else (self.mpu.p & ~1)

    # ---- the service table ----------------------------------------------------------------
    def _ok(self):
        self._setc(False)

    def _emit(self, data):
        self.out.append(data)
        self.screen.feed(data)

    def _term(self):
        self.mpu.a = self.term
        self.mpu.x = self.cols - 1
        self._setc(False)

    def _mode(self):
        self.mode = self.mpu.a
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

    def _say_str(self):
        self._emit(self._str())
        self._setc(False)

    def _putc(self):
        self._emit(bytes([self.mpu.a]))

    def _num(self):
        self._emit(str((self.mpu.y << 8) | self.mpu.a).encode())

    def _rand(self):
        self.mpu.a = self.rng.randrange(256)

    def _show(self):
        name = self._str().decode()
        self.shown.append(name)
        path = os.path.join(BUILD, name + ".ANS")
        if self.term != 1 or not os.path.isfile(path):
            self._setc(True)
            return
        with open(path, "rb") as f:
            self.screen.feed(f.read())
        self._setc(False)

    def _after(self):
        self.after = self.mpu.a
        self._setc(False)

    def _door(self):
        a = self.mpu.a
        old = self.door
        if a == 2:
            if self.door_other:
                self.mpu.a = 1
                self._setc(True)
            else:
                self.door = 1
                self.mpu.a = 0
                self._setc(False)
            return
        self.door = a
        self.mpu.a = old
        self._setc(False)

    def _user(self):
        for i, c in enumerate(self.handle + b"\0"):
            self.mem[0xB400 + i] = c
        self.mpu.a, self.mpu.y, self.mpu.x = 0x00, 0xB4, 5
        self._setc(False)

    def _clock(self):
        for i, c in enumerate(self.clock):
            self.mem[0xB440 + i] = c
        self.mpu.a, self.mpu.y = 0x40, 0xB4
        self._setc(False)

    def _sget(self):
        rec = self.mpu.a
        addr = (self.mpu.y << 8) | self.mpu.x
        data = self.store.get(rec)
        if data is None:
            self._setc(True)
            return
        for i, c in enumerate(data):
            self.mem[addr + i] = c
        self._setc(False)

    def _sput(self):
        rec = self.mpu.a
        addr = (self.mpu.y << 8) | self.mpu.x
        self.store[rec] = bytes(self.mem[addr + i] for i in range(32))
        self._setc(False)

    def _part(self):
        """api_part: part 1 runs its pf_enter with A = X; the main image comes back afterwards."""
        if self.mpu.a != 1 or self.parts_missing:
            self.mpu.a = 0
            self._setc(True)
            return
        fn, yb = self.mpu.x, self.mpu.y
        pc = self.mpu.pc
        saved = [self.mem[0xE000 + i] for i in range(0x1000)]
        for i in range(0x1000):
            self.mem[0xE000 + i] = PF1[i] if i < len(PF1) else 0
        a = self.call(0xE008, a=fn, y=yb)
        c = self.carry()
        for i, v in enumerate(saved):
            self.mem[0xE000 + i] = v
        self.mpu.pc = pc
        self.mpu.a = a
        self._setc(c)

    # ---- the caller ------------------------------------------------------------------------
    def start(self, term=1, play=True):
        """The caller types the command: pf_enter. With play: the table is drawn and a key starts the game.
        Returns A (STAY or LEAVE)."""
        self.term = term
        self.out = []
        r = self.call(self.L["pf_enter"], a=0, y=0)
        if r != STAY or not play or term != 1:
            return r
        while self.byte("ps_dc") < 4 and self.after is not None:
            self.tick()
        return self.key(" ")

    def key(self, ch):
        """One key (after api_mode 1): pf_input with A = the byte, Y = 0."""
        self.out = []
        if isinstance(ch, str):
            ch = ord(ch)
        return self.call(self.L["pf_input"], a=ch, y=0)

    def arrow(self, d):
        """An ANSI cursor key: ESC [ A/B/C/D."""
        self.key(ESC)
        self.key(ord("["))
        return self.key(ord("ABCD"[{UP: 0, DOWN: 1, RIGHT: 2, LEFT: 3}[d]]))

    def tick(self):
        """The board's timer event for the pending api_after. Returns A."""
        assert self.after is not None, "no timer is armed"
        self.after = None
        if self.ghosts_off:
            self.setb("ps_rel", 255)
        self.out = []
        return self.call(self.L["pf_input"], a=0, y=0xFF)

    def ticks(self, n):
        for _ in range(n):
            if self.tick() != STAY:
                break

    def skip_ready(self):
        """Run the READY! wait of a start or a death."""
        while self.byte("ps_wait") or self.byte("ps_dy"):
            self.tick()

    def die_out(self):
        """Run the death animation to its end (the next life, or GAME OVER, starts there)."""
        n = 0
        while self.byte("ps_dy"):
            self.tick()
            n += 1
            assert n < 20, "the death animation does not end"
        return n

    def printed(self):
        return sum(len(p) for p in self.out)

    # ---- the state -------------------------------------------------------------------------
    def byte(self, name):
        return self.mem[self.L[name]]

    def setb(self, name, v):
        self.mem[self.L[name]] = v & 0xFF

    def pos(self):
        return self.byte("ps_x"), self.byte("ps_y")

    def no_ghosts(self):
        """Every ghost waits in the house (a state the board never has), for tests of Pac-Man alone."""
        self.ghosts_off = True
        for i in range(4):
            self.mem[self.L["gst"] + i] = 0

    def gpos(self, i):
        return self.mem[self.L["gx"] + i], self.mem[self.L["gy"] + i]

    def gst(self, i):
        return self.mem[self.L["gst"] + i]

    def gdir(self, i):
        return self.mem[self.L["gdir"] + i]

    def put_ghost(self, i, x, y, d=LEFT, st=2):
        self.mem[self.L["gx"] + i] = x
        self.mem[self.L["gy"] + i] = y
        self.mem[self.L["gdir"] + i] = d
        self.mem[self.L["gst"] + i] = st

    def place(self, x, y, direction=None):
        self.setb("ps_x", x)
        self.setb("ps_y", y)
        if direction is not None:
            self.setb("ps_dir", direction)
            self.setb("ps_want", direction)

    def score(self):
        return self.byte("ps_score") | (self.byte("ps_score") * 0) | (self.mem[self.L["ps_score"] + 1] << 8)

    def dots_left(self):
        return self.byte("ps_dots")

    def map_bit(self, x, y):
        return bool(self.mem[self.L["ps_map"] + y * 4 + (x >> 3)] & (0x80 >> (x & 7)))

    def set_map_bit(self, x, y, on):
        a = self.L["ps_map"] + y * 4 + (x >> 3)
        m = 0x80 >> (x & 7)
        self.mem[a] = (self.mem[a] | m) if on else (self.mem[a] & ~m & 0xFF)

    def clear_map(self):
        for i in range(4 * INC["MZ_H"]):
            self.mem[self.L["ps_map"] + i] = 0

    def cell_screen(self, x, y):
        """The screen position of a cell: (row, column), 1-based."""
        return INC["MZ_SCR_ROW"] + 1 + y, INC["MZ_SCR_COL"] + 1 + 2 * x

    def cell_char(self, x, y):
        return self.screen.at(*self.cell_screen(x, y))

    def cell_text(self, x, y):
        """Both characters of a cell."""
        r, c = self.cell_screen(x, y)
        return self.screen.at(r, c) + self.screen.at(r, c + 1)


def pass_table():
    """The walkable cells from the PFile's own table: set of (x, y)."""
    base = LABELS["mz_pass"] - 0xE000
    cells = set()
    for y in range(INC["MZ_H"]):
        v = int.from_bytes(PF[base + 4 * y: base + 4 * y + 4], "big")
        for x in range(INC["MZ_W"]):
            if v & (1 << (31 - x)):
                cells.add((x, y))
    return cells


def dot_table():
    base = LABELS["mz_dots"] - 0xE000
    cells = set()
    for y in range(INC["MZ_H"]):
        v = int.from_bytes(PF[base + 4 * y: base + 4 * y + 4], "big")
        for x in range(INC["MZ_W"]):
            if v & (1 << (31 - x)):
                cells.add((x, y))
    return cells


def new_board():
    b = Board()
    b.start()
    return b


class Header(unittest.TestCase):
    def test_header_and_abi(self):
        self.assertEqual(PF[0:2], b"PF")
        self.assertEqual(PF[2] | (PF[3] << 8), 1, "ABI must be 1")
        self.assertEqual(PF[8], 0x4C)
        self.assertEqual(PF[9] | (PF[10] << 8), LABELS["pf_enter"])
        self.assertEqual(PF[11], 0x4C)
        self.assertEqual(PF[12] | (PF[13] << 8), LABELS["pf_input"])

    def test_fits_a_part(self):
        self.assertLessEqual(len(PF), 4080 + 16, "a part holds 4080 bytes after the 16 byte header")

    def test_state_fits(self):
        self.assertLessEqual(LABELS["ps_map"] + 4 * INC["MZ_H"], 0xCB00 + 256)


class Start(unittest.TestCase):
    def test_non_ansi_caller_is_sent_away(self):
        for term in (0,):
            b = Board()
            self.assertEqual(b.start(term=term), LEAVE)
            self.assertFalse(b.carry())
            self.assertIn(b"needs an ANSI terminal", b"".join(b.out))
            self.assertEqual(b.door, 0)

    def test_door_in_use(self):
        b = Board()
        b.door_other = True
        self.assertEqual(b.start(), LEAVE)
        self.assertIn(b"another node", b"".join(b.out))
        self.assertEqual(b.door, 0)

    def test_start(self):
        b = Board()
        self.assertEqual(b.start(), STAY)
        self.assertFalse(b.carry())
        self.assertEqual(b.door, 1)
        self.assertEqual(b.mode, 2, "single keys that do not wait for the game clock")
        self.assertEqual(b.shown, ["MAZE"])
        self.assertIsNotNone(b.after, "the game clock is armed")
        self.assertEqual(b.pos(), (INC["MZ_PAC_X"], INC["MZ_PAC_Y"]))
        self.assertEqual(b.dots_left(), INC["MZ_DOTS"])
        self.assertEqual(b.score(), 0)

    def test_dot_map_is_a_copy_of_the_table(self):
        b = new_board()
        got = {(x, y) for y in range(INC["MZ_H"]) for x in range(INC["MZ_W"]) if b.map_bit(x, y)}
        self.assertEqual(got, dot_table())
        self.assertEqual(len(got), INC["MZ_DOTS"])

    def test_the_picture(self):
        b = new_board()
        s = b.screen
        self.assertEqual(s.at(3, 14), "╔")                       # the frame
        self.assertEqual(s.at(INC["MZ_SCR_ROW"] + 20, INC["MZ_SCR_COL"]), "╚")
        self.assertIn("1UP", s.line(1))
        self.assertIn("HIGH SCORE", s.line(1))
        self.assertIn(b.cell_char(*b.pos()), PACS, "Pac-Man at the start")
        dots = sum(row.count("·") for row in map(lambda r: "".join(r), s.rows))
        self.assertEqual(dots, INC["MZ_DOTS"] - 4)               # four of the dots are pellets
        self.assertEqual(sum("".join(r).count("■") for r in s.rows), 4)
        self.assertLessEqual(max(len(s.line(r)) for r in range(1, 26)), 80)

    def test_the_intro_tune_plays_after_the_screen_is_painted_when_music_is_allowed(self):
        b = Board()
        b.caps = 0x40
        b.start()
        text = b"".join(b.out)
        self.assertIn(b"\x1b[|MBT220", text)
        self.assertTrue(text.rstrip(b"\x00").endswith(b"\x0e") or b"\x0e" in text)
        self.assertEqual(text.count(b"\x1b[|MB"), 1)
        self.assertGreater(text.index(b"\x1b[|MB"), text.index(b"READY!"), "the tune comes after the screen and READY!")
        self.assertLessEqual(b.printed(), BUDGET)
        self.assertEqual(b.byte("ps_wait"), 22, "Pac-Man stands still for the whole tune")

    def test_no_music_for_this_caller_no_tune_and_the_old_ready(self):
        b = Board()
        b.start()
        self.assertNotIn(b"\x1b[|", b"".join(b.out))
        self.assertEqual(b.byte("ps_wait"), 15)

    def test_nothing_moves_during_the_tune(self):
        b = Board()
        b.caps = 0x40
        b.start()
        x, y = b.byte("ps_x"), b.byte("ps_y")
        for _ in range(21):
            b.tick()
            self.assertEqual((b.byte("ps_x"), b.byte("ps_y")), (x, y))
        self.assertIn(b.byte("ps_wait"), (0, 1))

    def test_start_prints_little(self):
        b = Board()
        b.start()
        self.assertLessEqual(b.printed(), BUDGET)

    def test_restart_resets_the_state(self):
        b = new_board()
        b.ticks(30)
        self.assertGreater(b.score(), 0)
        b.key("q")
        b.door = 0
        b.start()
        self.assertEqual(b.score(), 0)
        self.assertEqual(b.dots_left(), INC["MZ_DOTS"])
        self.assertEqual(b.pos(), (INC["MZ_PAC_X"], INC["MZ_PAC_Y"]))


def table(b):
    """The table as the screen shows it: a list of (place, name, score, level, date) for the rows that have one."""
    rows = []
    for i in range(10):
        line = b.screen.line(7 + i)
        m = re.match(r"\s*(\d+)\. (\S+)\s+(\d+)\s+L(\d+)\s+(\S+)", line)
        if m:
            rows.append((int(m.group(1)), m.group(2), int(m.group(3)), int(m.group(4)), m.group(5)))
    return rows


def finish_game(b, score, level=1, handle=None, wait=True):
    """End a game with this score: Q leaves (the score is recorded), or lose the last life."""
    if handle:
        b.handle = handle
    b.mem[b.L["ps_score"]] = score & 255
    b.mem[b.L["ps_score"] + 1] = score >> 8
    b.setb("ps_lvl", level)
    return b.key("q")


class Leaderboard(unittest.TestCase):
    def play(self, score, level=1, handle=b"TESTER", b=None, date=b"2026/12/13 22:30:00"):
        if b is None:
            b = Board()
            b.store = self.store
        b.handle = handle
        b.clock = date
        b.start()
        b.door = 0
        finish_game(b, score, level)
        return b

    def setUp(self):
        self.store = {}

    def show(self, start=True):
        b = Board()
        b.store = self.store
        b.start(play=False)
        while b.byte("ps_dc") < 4:
            b.tick()
        return b

    def test_the_start_screen_shows_the_table_before_the_game(self):
        b = Board()
        b.store = self.store
        self.assertEqual(b.start(play=False), STAY)
        self.assertEqual(b.door, 0, "looking at the table does not claim the door")
        self.assertEqual(b.mode, 2)
        self.assertIsNotNone(b.after)
        self.assertEqual(b.shown, [], "the maze is not drawn yet")
        for _ in range(4):
            self.assertIsNotNone(b.after)
            b.tick()
            self.assertLessEqual(b.printed(), BUDGET)
        self.assertIsNone(b.after)
        self.assertIn("HIGH SCORES", b.screen.line(4))
        self.assertIn("Maze art by Philippe Majerus", b.screen.line(19))
        self.assertIn("Press any key to play", b.screen.line(21))
        self.assertEqual(table(b), [])

    def test_keys_wait_while_the_table_is_drawn(self):
        b = Board()
        b.store = self.store
        b.start(play=False)
        self.assertEqual(b.key(" "), STAY)
        self.assertEqual(b.shown, [])
        b.tick()
        self.assertEqual(b.key(" "), STAY)
        self.assertEqual(b.shown, [])

    def test_any_key_starts_the_game_and_q_leaves(self):
        b = self.show()
        self.assertEqual(b.key("x"), STAY)
        self.assertEqual(b.door, 1)
        self.assertEqual(b.shown, ["MAZE"])
        b = self.show()
        self.assertEqual(b.key("q"), LEAVE)
        self.assertEqual(b.door, 0)

    def test_a_score_goes_in_with_name_level_and_date(self):
        self.play(1230, level=3, handle=b"ANNA", date=b"2026/12/13 09:00:00")
        self.assertEqual(table(self.show()), [(1, "ANNA", 1230, 3, "2026/12/13")])

    def test_the_table_is_best_first_and_a_tie_goes_below(self):
        for score, name in ((500, b"A"), (900, b"B"), (500, b"C"), (1500, b"D"), (700, b"E")):
            self.play(score, handle=name)
        got = [(r[1], r[2]) for r in table(self.show())]
        self.assertEqual(got, [("D", 1500), ("B", 900), ("E", 700), ("A", 500), ("C", 500)])

    def test_only_ten_places(self):
        for n in range(1, 13):
            self.play(n * 100, handle=b"P%d" % n)
        rows = table(self.show())
        self.assertEqual(len(rows), 10)
        self.assertEqual([r[2] for r in rows], [1200 - 100 * i for i in range(10)])
        self.assertEqual(rows[-1][0], 10)
        self.play(50, handle=b"LOW")
        self.assertNotIn("LOW", [r[1] for r in table(self.show())], "too low for the table")

    def test_a_score_of_nothing_is_not_recorded(self):
        self.play(0)
        self.assertEqual(table(self.show()), [])

    def test_the_new_score_is_highlighted_at_game_over(self):
        for n in (300, 200, 100):
            self.play(n, handle=b"OLD")
        b = Board()
        b.store = self.store
        b.handle = b"ME"
        b.start()
        b.mem[b.L["ps_score"]] = 250 & 255
        b.mem[b.L["ps_score"] + 1] = 0
        b.setb("ps_lives", 1)
        b.ticks(15)
        b.place(5, 18, RIGHT)
        b.put_ghost(2, 6, 18, LEFT)
        b.tick()
        b.die_out()
        for _ in range(20):
            b.tick()
        self.assertEqual(b.byte("ps_ti"), 2)
        self.assertEqual(b.byte("ps_rk"), 2, "second place")
        while b.byte("ps_dc") < 4:
            b.tick()
        self.assertEqual([(r[0], r[1]) for r in table(b)], [(1, "OLD"), (2, "ME"), (3, "OLD"), (4, "OLD")])
        self.assertIn("Press any key", b.screen.line(21))
        self.assertNotIn("play", b.screen.line(21))
        self.assertEqual(b.key(" "), LEAVE)

    def test_a_long_handle_is_cut(self):
        self.play(100, handle=b"A" * 30)
        self.assertEqual(table(self.show())[0][1], "A" * 16)

    def test_the_table_is_per_game_and_kept_in_the_store(self):
        self.play(777)
        self.assertEqual(sorted(self.store), [0])
        self.assertEqual(self.store[0][0], 1)
        self.assertEqual(self.store[0][1] | (self.store[0][2] << 8), 777)

    def test_without_the_part_the_game_just_starts(self):
        b = Board()
        b.parts_missing = True
        self.assertEqual(b.start(play=False), STAY)
        self.assertEqual(b.tick(), STAY)
        self.assertEqual(b.shown, ["MAZE"])
        self.assertEqual(b.door, 1)

    def test_every_chunk_stays_in_the_budget_with_a_full_table(self):
        for n in range(1, 11):
            self.play(n * 100, handle=b"X" * 16)
        b = Board()
        b.store = self.store
        b.start(play=False)
        worst = 0
        while b.byte("ps_dc") < 4:
            b.tick()
            worst = max(worst, b.printed())
        self.assertLessEqual(worst, BUDGET)


class Keys(unittest.TestCase):
    def test_q_leaves_and_frees_the_door(self):
        for k in ("q", "Q"):
            b = new_board()
            self.assertEqual(b.key(k), LEAVE)
            self.assertEqual(b.door, 0)
            self.assertFalse(b.carry())

    def test_arrows_set_the_wanted_direction(self):
        b = new_board()
        for d in (UP, RIGHT, DOWN, LEFT):
            self.assertEqual(b.arrow(d), STAY)
            self.assertEqual(b.byte("ps_want"), d)
        self.assertEqual(b.byte("ps_esc"), 0)

    def test_an_arrow_whose_escape_was_flushed_away_still_turns_him(self):
        # api_flush after a key can drop the first bytes of the next arrow: the [ and the letter alone must still be that arrow,
        # not 'A' = left or 'D' = right (2026-12-17: arrows needed several presses)
        b = new_board()
        for letter, d in ("A", UP), ("C", RIGHT), ("B", DOWN), ("D", LEFT), ("A", UP), ("D", LEFT):
            b.key(ord("["))
            b.key(ord(letter))
            self.assertEqual(b.byte("ps_want"), d, letter)
            self.assertEqual(b.byte("ps_esc"), 0)

    def test_application_mode_arrows_esc_o_turn_him_too(self):
        b = new_board()
        for letter, d in ("A", UP), ("C", RIGHT), ("B", DOWN), ("D", LEFT):
            b.key(ESC)
            b.key(ord("O"))
            b.key(ord(letter))
            self.assertEqual(b.byte("ps_want"), d, letter)

    def test_a_plain_o_is_not_an_arrow_start(self):
        b = new_board()
        b.arrow(UP)
        b.key(ord("O"))
        b.key(ord("D"))
        self.assertEqual(b.byte("ps_want"), RIGHT, "O then D is the letter D = right")

    def test_two_escapes_in_a_row_still_make_an_arrow(self):
        b = new_board()
        b.key(ESC)
        b.key(ESC)
        b.key(ord("["))
        b.key(ord("C"))
        self.assertEqual(b.byte("ps_want"), RIGHT)

    def test_a_letter_after_a_lone_escape_is_not_an_arrow(self):
        b = new_board()
        b.arrow(UP)
        b.key(ESC)
        b.key(ord("D"))
        self.assertEqual(b.byte("ps_want"), RIGHT, "ESC D is the letter D = right, not left")

    def open_turn(self, b):
        # a cell where he can go left and up: (x, y)
        for (x, y) in sorted(pass_table()):
            if (x - 1, y) in pass_table() and (x, y - 1) in pass_table():
                return x, y
        self.fail("no junction")

    def test_a_turn_that_is_open_brings_the_next_tick_at_once(self):
        b = new_board()
        b.no_ghosts()
        x, y = self.open_turn(b)
        b.setb("ps_wait", 0)
        b.place(x, y, LEFT)
        b.after = 99
        b.arrow(UP)
        self.assertEqual(b.after, 1, "the turn is made on the next jiffy, not up to a tick later")

    def test_a_blocked_turn_or_the_same_way_leaves_the_timer_alone(self):
        b = new_board()
        b.no_ghosts()
        x, y = self.open_turn(b)
        b.setb("ps_wait", 0)
        b.place(x, y, LEFT)
        b.after = 99
        b.arrow(LEFT)
        self.assertEqual(b.after, 99, "the same way: nothing to hurry")
        b.place(x, y, LEFT)
        b.arrow(DOWN) if (x, y + 1) not in pass_table() else b.arrow(RIGHT) if (x + 1, y) not in pass_table() else None
        self.assertEqual(b.after, 99, "a wall: the want waits for a junction")

    def test_no_hurry_while_waiting_paused_or_dying(self):
        b = new_board()
        b.no_ghosts()
        x, y = self.open_turn(b)
        for name in ("ps_wait", "ps_pz", "ps_dy"):
            b.setb("ps_wait", 0)
            b.setb("ps_pz", 0)
            b.setb("ps_dy", 0)
            b.setb(name, 3 if name != "ps_pz" else 1)
            b.place(x, y, LEFT)
            b.after = 99
            b.arrow(UP)
            self.assertEqual(b.after, 99, name)

    def late_corner(self):
        # (O, P): he runs right, P is one cell past O, up is open from O but a wall from P
        pas = pass_table()
        for (x, y) in sorted(pas):
            if (x + 1, y) in pas and (x, y - 1) in pas and (x + 1, y - 1) not in pas and (x - 1, y) in pas:
                return (x, y), (x + 1, y)
        self.fail("no corner")

    def test_a_turn_a_cell_late_still_turns_at_the_corner_behind(self):
        b = new_board()
        b.no_ghosts()
        b.setb("ps_wait", 0)
        (ox, oy), (px, py) = self.late_corner()
        b.place(px, py, RIGHT)
        b.setb("ps_want", UP)
        b.tick()
        self.assertEqual(b.pos(), (ox, oy - 1), "he cuts the corner: up from the cell he just passed")
        self.assertEqual(b.byte("ps_dir"), UP)

    def test_a_blocked_turn_with_no_corner_behind_just_goes_on(self):
        b = new_board()
        b.no_ghosts()
        b.setb("ps_wait", 0)
        (ox, oy), (px, py) = self.late_corner()
        b.place(px, py, RIGHT)
        b.setb("ps_want", DOWN)
        if (ox, oy + 1) in pass_table() or (px, py + 1) in pass_table():
            self.skipTest("down is open there")
        b.tick()
        self.assertEqual(b.pos(), (px + 1, py))
        self.assertEqual(b.byte("ps_dir"), RIGHT)

    def test_letters_set_the_wanted_direction(self):
        b = new_board()
        for ch, d in (("w", UP), ("D", RIGHT), ("s", DOWN), ("A", LEFT), ("i", UP), ("l", RIGHT), ("k", DOWN), ("J", LEFT)):
            b.key(ch)
            self.assertEqual(b.byte("ps_want"), d, ch)

    def test_a_lone_escape_and_junk_change_nothing(self):
        b = new_board()
        b.arrow(UP)
        b.key(ESC)
        b.key("x")
        b.key(ESC)
        b.key(ord("["))
        b.key(ord("Z"))
        self.assertEqual(b.byte("ps_want"), UP)
        self.assertEqual(b.byte("ps_esc"), 0)
        b.key("9")
        self.assertEqual(b.byte("ps_want"), UP)

    def test_keys_print_nothing(self):
        b = new_board()
        b.arrow(RIGHT)
        b.key("w")
        self.assertEqual(b.printed(), 0)


class Movement(unittest.TestCase):
    def setUp(self):
        self.pas = pass_table()
        self.dots = dot_table()
        self.b = new_board()
        self.b.no_ghosts()
        self.b.skip_ready()

    def open_cells(self, x, y):
        out = {}
        for d, (dx, dy) in enumerate(((0, -1), (1, 0), (0, 1), (-1, 0))):
            nx, ny = x + dx, y + dy
            if ny == INC["MZ_TUNNEL_Y"]:
                nx %= INC["MZ_W"]
            if (nx, ny) in self.pas:
                out[d] = (nx, ny)
        return out

    def _waka_run(self, caps, ticks=14):
        b = Board()
        b.caps = caps
        b.start()
        b.skip_ready()
        seen, worst = [], 0
        for _ in range(ticks):
            b.tick()
            worst = max(worst, b.printed())
            t = b"".join(b.out)
            for m in (b"O1EO2CD#A#", b"O2BEC#O1F"):
                if m in t:
                    seen.append(m)
        return b, seen, worst

    def test_eating_dots_wakas_wa_then_ka_when_music_is_allowed(self):
        b, seen, worst = self._waka_run(0x40)
        self.assertGreaterEqual(len(seen), 4, "a dot a tick while he runs along the row")
        self.assertEqual(seen[:4], [b"O1EO2CD#A#", b"O2BEC#O1F", b"O1EO2CD#A#", b"O2BEC#O1F"], "wa, ka, wa, ka: four notes each")
        self.assertLessEqual(worst, BUDGET)

    def _bump(self, delta, caps=0x40):
        b = Board()
        b.caps = caps
        b.start()
        b.skip_ready()
        b.tick()                    # (the score and the last sound are level)
        b.out.clear()
        sc = b.score() + delta
        b.mem[b.L["ps_score"]] = sc & 255
        b.mem[b.L["ps_score"] + 1] = sc >> 8
        b.call(b.L["draw_score"])
        return b"".join(b.out)

    def test_a_pellet_warbles(self):
        self.assertIn(b"O2ACACACAC", self._bump(50))

    def test_a_ghost_squeals(self):
        for d in (200, 400, 800, 1600):
            self.assertIn(b"O2CEGO3CEGO4C", self._bump(d), d)

    def test_the_score_drawn_again_is_silent(self):
        t = self._bump(0)
        for m in (b"O2ACACACAC", b"O2CEGO3CEGO4C", b"O1EO2CD#A#", b"O2BEC#O1F"):
            self.assertNotIn(m, t)

    def test_no_ghost_sound_without_music(self):
        self.assertNotIn(b"O2CEGO3CEGO4C", self._bump(200, 0))

    def _ticks_text(self, caps, fr=0, ticks=24):
        b = Board()
        b.caps = caps
        b.start()
        b.skip_ready()
        b.no_ghosts()
        t = b""
        for _ in range(ticks):
            b.setb("ps_fr", fr)
            b.out.clear()
            b.tick()
            t += b"".join(b.out)
        return t

    def test_blue_ghosts_warble_low_then_high(self):
        t = self._ticks_text(0x40, fr=200)
        self.assertIn(b"O4GAGAGAGA", t)
        self.assertIn(b"O5CDCDCDCD", t)

    def test_no_warble_while_the_ghosts_chase_or_without_music(self):
        self.assertNotIn(b"O4GAGAGAGA", self._ticks_text(0x40, fr=0))
        self.assertNotIn(b"O4GAGAGAGA", self._ticks_text(0, fr=200))

    def test_no_waka_without_music(self):
        b, seen, worst = self._waka_run(0)
        self.assertEqual(seen, [])

    def test_the_start_moves_left(self):
        b = self.b
        x, y = b.pos()
        self.assertEqual(b.tick(), STAY)
        self.assertEqual(b.pos(), (x - 1, y))
        self.assertIsNotNone(b.after, "the next tick is armed")

    def test_a_tick_redraws_two_cells_and_stays_in_budget(self):
        b = self.b
        x, y = b.pos()
        b.tick()
        self.assertEqual(b.cell_char(x, y), " ")
        self.assertIn(b.cell_char(x - 1, y), PACS)
        self.assertLessEqual(b.printed(), 40)

    def test_eating_a_dot(self):
        b = self.b
        x, y = 5, 18                                  # bottom row: dots all along
        self.assertIn((x, y), self.dots)
        b.place(x + 1, y, LEFT)
        before = b.dots_left()
        b.tick()
        self.assertEqual(b.pos(), (x, y))
        self.assertEqual(b.dots_left(), before - 1)
        self.assertEqual(b.score(), 10)
        self.assertFalse(b.map_bit(x, y))
        self.assertIn("10", b.screen.line(2))
        self.assertLessEqual(b.printed(), 80)

    def test_a_dot_is_eaten_once(self):
        b = self.b
        b.place(6, 18, LEFT)
        for d, want in ((LEFT, 10), (RIGHT, 20), (LEFT, 20), (RIGHT, 20)):
            b.setb("ps_want", d)
            b.setb("ps_dir", d)
            b.tick()
            self.assertEqual(b.score(), want)

    def test_a_wall_stops_pacman(self):
        b = self.b
        b.place(0, 0, LEFT)                           # the top left corner: walls left and above
        b.tick()
        self.assertEqual(b.pos(), (0, 0))
        self.assertEqual(b.printed(), 0, "nothing moved, nothing printed")
        self.assertIsNotNone(b.after)

    def test_the_wanted_turn_waits_for_an_opening(self):
        b = self.b
        b.place(10, 18, LEFT)                         # bottom row; the way up opens at some columns
        up = [x for x in range(26) if UP in self.open_cells(x, 18)]
        self.assertTrue(up)
        b.setb("ps_want", UP)
        seen = []
        for _ in range(12):
            b.tick()
            seen.append(b.pos())
            if b.pos()[1] < 18:
                break
        self.assertLess(b.pos()[1], 18, "it turned up at the first opening")
        self.assertIn(seen[-1][0], up)
        self.assertEqual(b.byte("ps_dir"), UP)

    def test_it_keeps_going_when_the_wanted_way_is_shut(self):
        b = self.b
        b.place(10, 18, LEFT)
        b.setb("ps_want", DOWN)                       # below the bottom row is the frame
        b.tick()
        self.assertEqual(b.pos(), (9, 18))
        self.assertEqual(b.byte("ps_dir"), LEFT)

    def test_the_tunnel_wraps_both_ways(self):
        b = self.b
        y = INC["MZ_TUNNEL_Y"]
        b.place(0, y, LEFT)
        b.tick()
        self.assertEqual(b.pos(), (INC["MZ_W"] - 1, y))
        b.setb("ps_want", RIGHT)
        b.setb("ps_dir", RIGHT)
        b.tick()
        self.assertEqual(b.pos(), (0, y))

    def test_other_rows_do_not_wrap(self):
        b = self.b
        b.place(0, 18, LEFT)
        b.tick()
        self.assertEqual(b.pos(), (0, 18))

    def test_every_cell_pacman_can_enter_is_in_the_table(self):
        b = self.b
        for (x, y) in list(self.pas)[:60]:
            for d in range(4):
                b.place(x, y, d)
                before = b.pos()
                b.out = []
                if b.after is None:
                    b.after = 1
                b.tick()
                moved = b.pos() != before
                nx, ny = b.pos()
                self.assertIn((nx, ny), self.pas)
                if not moved:
                    self.assertNotIn(d, self.open_cells(x, y), (x, y, d))

    def test_pellets_score_fifty(self):
        b = self.b
        px, py = INC_PELLETS()[0]
        side = next(d for d, c in self.open_cells(px, py).items())
        dx, dy = ((0, -1), (1, 0), (0, 1), (-1, 0))[side]
        back = {UP: DOWN, DOWN: UP, LEFT: RIGHT, RIGHT: LEFT}[side]
        b.place(px + dx, py + dy, back)
        b.tick()
        self.assertEqual(b.pos(), (px, py))
        self.assertEqual(b.score(), 50)

    def test_the_last_dot_starts_the_next_level(self):
        b = self.b
        b.clear_map()
        b.set_map_bit(5, 18, True)
        b.setb("ps_dots", 1)
        b.place(6, 18, LEFT)
        self.assertEqual(b.tick(), STAY)
        self.assertIn("CLEARED!", b.screen.line(2))
        self.assertEqual(b.byte("ps_lvl"), 1)
        for _ in range(19):
            self.assertEqual(b.tick(), STAY)
        self.assertEqual(b.byte("ps_lvl"), 1, "the message is still showing")
        self.assertEqual(b.tick(), STAY)
        self.assertEqual(b.byte("ps_lvl"), 2)
        self.assertEqual(b.dots_left(), INC["MZ_DOTS"])
        self.assertEqual(b.door, 1)
        self.assertEqual(b.pos(), (INC["MZ_PAC_X"], INC["MZ_PAC_Y"]))
        self.assertEqual(b.byte("ps_wait"), 15)
        self.assertIn("READY!", b.screen.line(2))
        self.assertNotIn("CLEARED!", b.screen.line(2))
        self.assertIn("LEVEL 2", b.screen.line(24))
        self.assertEqual(b.shown, ["MAZE", "MAZE"], "the maze is drawn again, with all its dots")
        dots = sum("".join(r).count("·") for r in b.screen.rows)
        self.assertGreaterEqual(dots, INC["MZ_DOTS"] - 4 - 1)
        self.assertEqual(b.after, 11, "the second level is a little faster")
        self.assertEqual(b.score(), 10)

    def test_a_long_run_stays_in_budget_and_in_the_maze(self):
        b = self.b
        rng = random.Random(7)
        for i in range(600):
            if i % 5 == 0:
                b.arrow(rng.randrange(4))
            if b.tick() != STAY:
                break
            self.assertLessEqual(b.printed(), 80)
            self.assertIn(b.pos(), self.pas)
        self.assertGreater(b.score(), 0)

    def test_the_screen_matches_the_state_after_a_run(self):
        b = self.b
        rng = random.Random(3)
        for i in range(300):
            if i % 4 == 0:
                b.arrow(rng.randrange(4))
            b.tick()
        px, py = b.pos()
        pellets = set(map(tuple, INC_PELLETS()))
        for (x, y) in self.dots:
            want = "·" if (x, y) not in pellets else "■"
            ch = b.cell_char(x, y)
            if (x, y) == (px, py):
                self.assertIn(ch, PACS)
            elif b.map_bit(x, y):
                self.assertEqual(ch, want, "dot at %d,%d should still show" % (x, y))
            else:
                self.assertEqual(ch, " ", "eaten dot at %d,%d should be gone" % (x, y))
        eaten = INC["MZ_DOTS"] - b.dots_left()
        self.assertEqual(sum(1 for (x, y) in self.dots if not b.map_bit(x, y)), eaten)


def ghost_cells(b):
    return [b.gpos(i) for i in range(4)]


class Ghosts(unittest.TestCase):
    def setUp(self):
        self.pas = pass_table()
        self.b = new_board()

    def freeze_pac(self):
        """Pac-Man stands in the bottom left corner, blocked, so ticks leave him where he is."""
        self.b.place(0, 18, LEFT)

    def test_start_positions(self):
        b = self.b
        self.assertEqual([b.gst(i) for i in range(4)], [2, 0, 0, 0])
        for i, (x, y) in enumerate(ghost_cells(b)):
            self.assertEqual(b.cell_char(x, y), "A", "ghost %d" % i)
        self.assertEqual(b.gpos(0), (INC["MZ_DOOR_X0"], INC["MZ_DOOR_Y"] - 1), "Blinky waits above the door")
        for i in (1, 2, 3):
            x, y = b.gpos(i)
            self.assertTrue(INC["MZ_HOUSE_X0"] <= x <= INC["MZ_HOUSE_X1"])
            self.assertTrue(INC["MZ_HOUSE_Y0"] <= y <= INC["MZ_HOUSE_Y1"])

    def test_nothing_moves_during_ready(self):
        b = self.b
        before = ghost_cells(b), b.pos()
        for _ in range(14):
            b.tick()
        self.assertEqual((ghost_cells(b), b.pos()), before)
        self.assertIn("READY!", b.screen.line(2))
        b.tick()
        self.assertNotIn("READY!", b.screen.line(2))

    def test_pinky_leaves_first_then_inky_and_clyde_after_dots(self):
        b = self.b
        self.freeze_pac()
        b.ticks(15)                                    # READY!
        left = None
        for n in range(1, 12):
            b.tick()
            if b.gst(1) == 2 and left is None:
                left = n
        self.assertIsNotNone(left, "Pinky is out")
        self.assertLessEqual(left, 8)
        self.assertEqual(b.gst(2), 0, "Inky waits for ten dots")
        self.assertEqual(b.gst(3), 0)
        b.setb("ps_dots", INC["MZ_DOTS"] - 10)
        b.ticks(14)
        self.assertEqual(b.gst(2), 2, "Inky is out after ten dots")
        self.assertEqual(b.gst(3), 0)
        b.setb("ps_dots", INC["MZ_DOTS"] - 25)
        b.ticks(14)
        self.assertEqual(b.gst(3), 2, "Clyde is out after twenty-five")

    def test_a_ghost_leaves_through_the_door(self):
        b = self.b
        self.freeze_pac()
        b.ticks(15)
        seen = []
        for _ in range(8):
            b.tick()
            seen.append(b.gpos(1))
        self.assertIn((INC["MZ_DOOR_X0"], INC["MZ_DOOR_Y"]), seen)
        self.assertIn((INC["MZ_DOOR_X0"], INC["MZ_DOOR_Y"] - 1), seen)

    def run_checked(self, ticks, seed, fright_every=None):
        """Random play; every ghost that is out stays on corridor cells and never turns back."""
        b = self.b
        b.setb("ps_lives", 100)
        rng = random.Random(seed)
        last = {}
        states = set()
        for t in range(ticks):
            if t % 6 == 0:
                b.arrow(rng.randrange(4))
            if fright_every and t % fright_every == fright_every - 1:
                b.out = []
                b.call(b.L["fright_on"])
                last = {}
            lives = b.byte("ps_lives")
            mode = b.byte("ps_mode")
            turning = b.byte("ps_rvf")                 # ghosts that owe a turn round (they may be slow to make it)
            b.tick()
            if b.byte("ps_lives") != lives or b.byte("ps_wait") or b.byte("ps_mode") != mode:
                last = {}
                continue
            for i in range(4):
                st = b.gst(i)
                states.add(st)
                if st not in (2, 3, 4):
                    last.pop(i, None)
                    continue
                pos = b.gpos(i)
                self.assertIn(pos, self.pas, "ghost %d (state %d) in a wall at tick %d" % (i, st, t))
                if i in last and pos != last[i][0] and last[i][2] == st and st != 4 and not turning >> i & 1:   # (eyes make two moves a tick)
                    self.assertNotEqual(b.gdir(i), last[i][1] ^ 2, "ghost %d turned back at tick %d" % (i, t))
                last[i] = (pos, b.gdir(i), st)
        return states

    def test_ghosts_stay_in_the_corridors_and_never_turn_back(self):
        self.run_checked(700, 11)

    def test_the_same_when_they_are_frightened_and_when_they_are_eyes(self):
        states = self.run_checked(900, 13, fright_every=40)
        self.assertIn(3, states)
        self.assertIn(4, states, "some were eaten on the way")

    def test_ghosts_step_one_cell_at_a_time(self):
        b = self.b
        b.setb("ps_lives", 100)
        W = INC["MZ_W"]
        rng = random.Random(5)
        prev = None
        for t in range(500):
            if t % 6 == 0:
                b.arrow(rng.randrange(4))
            lives = b.byte("ps_lives")
            dying = b.byte("ps_dy")
            b.tick()
            if b.byte("ps_lives") != lives or dying or b.byte("ps_dy"):
                prev = None
                continue
            now = ghost_cells(b)
            if prev:
                for i in range(4):
                    dx = min(abs(now[i][0] - prev[i][0]), W - abs(now[i][0] - prev[i][0]))
                    dy = abs(now[i][1] - prev[i][1])
                    self.assertLessEqual(dx + dy, 2 if b.gst(i) == 4 else 1, "ghost %d moved more than a cell at tick %d" % (i, t))   # (eyes make two moves)
            prev = now

    def test_the_schedule(self):
        b = self.b
        b.no_ghosts()
        b.ticks(15)                                    # READY!
        modes = []
        for t in range(1, 300):
            b.tick()
            modes.append(b.byte("ps_mode"))
        self.assertEqual(modes[:34], [0] * 34)
        self.assertEqual(modes[34:134], [1] * 100, "chase starts after 35 ticks and lasts 100")
        self.assertEqual(modes[134], 0)
        self.assertEqual(b.byte("ps_ph") >= 3, True)

    def target(self, i, mode=1, pac=(10, 18), pdir=RIGHT):
        b = self.b
        b.setb("ps_mode", mode)
        b.setb("ps_i", i)
        b.place(pac[0], pac[1], pdir)
        b.call(b.L["target"])
        return b.byte("ps_tx"), b.byte("ps_ty")

    def test_scatter_targets_are_the_corners(self):
        W, H = INC["MZ_W"], INC["MZ_H"]
        got = [self.target(i, mode=0) for i in range(4)]
        self.assertEqual(got, [(W - 1, 0), (0, 0), (W - 1, H - 1), (0, H - 1)])

    def test_blinky_chases_pacman(self):
        self.assertEqual(self.target(0), (10, 18))

    def test_pinky_aims_four_ahead(self):
        self.assertEqual(self.target(1, pac=(10, 18), pdir=RIGHT), (14, 18))
        self.assertEqual(self.target(1, pac=(10, 10), pdir=UP), (10, 6))
        self.assertEqual(self.target(1, pac=(24, 18), pdir=RIGHT), (INC["MZ_W"] - 1, 18), "kept inside the maze")
        self.assertEqual(self.target(1, pac=(10, 1), pdir=UP), (10, 0))

    def test_inky_uses_blinky(self):
        b = self.b
        b.put_ghost(0, 20, 10)
        self.assertEqual(self.target(2, pac=(10, 18), pdir=RIGHT), (4, INC["MZ_H"] - 1))      # 2*12-20, 2*18-10 clamped
        b.put_ghost(0, 2, 18)
        self.assertEqual(self.target(2, pac=(10, 18), pdir=RIGHT), (22, 18))

    def test_clyde_runs_home_when_close(self):
        b = self.b
        b.put_ghost(3, 4, 18)
        self.assertEqual(self.target(3, pac=(10, 18)), (0, INC["MZ_H"] - 1), "six cells away: his corner")
        b.put_ghost(3, 1, 18)
        self.assertEqual(self.target(3, pac=(10, 18)), (10, 18), "nine cells away: Pac-Man")

    def test_choose_takes_the_nearest_way_and_never_the_reverse(self):
        b = self.b
        pas = self.pas
        # a ghost on the bottom row heading right, target far to the left: it may not turn round
        b.put_ghost(0, 10, 18, RIGHT)
        b.setb("ps_i", 0)
        b.setb("ps_tx", 0)
        b.setb("ps_ty", 18)
        d = b.call(b.L["choose"])
        self.assertNotEqual(d, LEFT)
        # at a fork: up and right are open, the target is up and to the right: up wins a tie, nearer wins otherwise
        for (x, y) in sorted(pas):
            ways = [d for d, (dx, dy) in enumerate(((0, -1), (1, 0), (0, 1), (-1, 0))) if (x + dx, y + dy) in pas]
            if (UP in ways and LEFT in ways and RIGHT in ways and DOWN not in ways and y != INC["MZ_TUNNEL_Y"]
                    and 6 <= x <= 19):
                b.put_ghost(0, x, y, DOWN)             # arriving from above... (reverse is up)
                break
        b.setb("ps_tx", x - 5)
        b.setb("ps_ty", y)
        self.assertEqual(b.call(b.L["choose"]), LEFT)
        b.setb("ps_tx", x + 5)
        self.assertEqual(b.call(b.L["choose"]), RIGHT)

    def test_ties_go_up_then_left_then_down_then_right(self):
        b = self.b
        vec = {UP: (0, -1), RIGHT: (1, 0), DOWN: (0, 1), LEFT: (-1, 0)}
        for first, second in ((UP, LEFT), (LEFT, DOWN), (DOWN, RIGHT)):
            cell = next(((x, y) for (x, y) in sorted(self.pas)
                         if 2 <= x <= 23 and 2 <= y <= 16 and y != INC["MZ_TUNNEL_Y"]
                         and all((x + vec[d][0], y + vec[d][1]) in self.pas for d in (first, second))), None)
            self.assertIsNotNone(cell, (first, second))
            x, y = cell
            heading = next(g for g in range(4) if g ^ 2 not in (first, second))
            b.put_ghost(0, x, y, heading)
            b.setb("ps_i", 0)
            b.setb("ps_tx", x + vec[first][0] + vec[second][0])
            b.setb("ps_ty", y + vec[first][1] + vec[second][1])
            self.assertEqual(b.call(b.L["choose"]), first, "a tie between %d and %d at %d,%d" % (first, second, x, y))

    def test_blinky_catches_a_pacman_who_stands_still(self):
        b = self.b
        self.freeze_pac()
        for t in range(400):
            b.tick()
            if b.byte("ps_lives") < 3:
                break
        self.assertEqual(b.byte("ps_lives"), 2, "caught")
        b.die_out()
        self.assertEqual(b.pos(), (INC["MZ_PAC_X"], INC["MZ_PAC_Y"]))
        self.assertEqual([b.gst(i) for i in range(4)], [2, 0, 0, 0])
        self.assertEqual(b.byte("ps_wait"), 15)
        self.assertIn("READY!", b.screen.line(2))
        self.assertEqual(b.byte("ps_mode"), 0, "the schedule starts again")
        self.assertEqual(b.door, 1)
        for x, y in ghost_cells(b) + [b.pos()]:
            self.assertIn(b.cell_char(x, y), "A" + PACS)
        self.assertEqual(b.screen.line(24).count("(<"), 2, "two lives left")

    def test_the_door_is_still_there_after_a_ghost_has_gone_through(self):
        b = self.b
        self.freeze_pac()
        b.skip_ready()
        row = INC["MZ_SCR_ROW"] + 1 + INC["MZ_DOOR_Y"]
        col0 = INC["MZ_SCR_COL"] + 1 + 2 * INC["MZ_DOOR_X0"]
        want = "".join(b.screen.at(row, col0 + i) for i in range(4))
        self.assertEqual(want, "────")
        for _ in range(8):
            b.tick()
        self.assertEqual(b.gst(1), 2)
        self.assertEqual("".join(b.screen.at(row, col0 + i) for i in range(4)), "────")

    def test_a_ghost_on_pacman_costs_a_life_at_once(self):
        b = self.b
        b.ticks(15)
        b.place(5, 18, RIGHT)
        b.put_ghost(2, 6, 18, LEFT)
        b.tick()                                       # he walks into it
        self.assertEqual(b.byte("ps_lives"), 2)

    def test_the_death_tune_plays_when_he_is_caught_and_music_is_allowed(self):
        b = self.b
        b.caps = 0x40
        b.ticks(15)
        b.place(5, 18, RIGHT)
        b.put_ghost(2, 6, 18, LEFT)
        b.tick()
        text = b"".join(b.out)
        self.assertEqual(b.byte("ps_lives"), 2)
        self.assertEqual(text.count(b"\x1b[|MBT100L64"), 1)
        self.assertIn(b"\x0e", text)
        self.assertLessEqual(b.printed(), BUDGET)

    def test_no_death_tune_without_music(self):
        b = self.b
        b.ticks(15)
        b.place(5, 18, RIGHT)
        b.put_ghost(2, 6, 18, LEFT)
        b.tick()
        self.assertEqual(b.byte("ps_lives"), 2)
        self.assertNotIn(b"\x1b[|", b"".join(b.out))

    def test_a_ghost_that_walks_into_pacman_catches_him(self):
        b = self.b
        b.ticks(15)
        b.place(0, 18, LEFT)                           # blocked, standing
        b.put_ghost(0, 2, 18, LEFT)
        b.setb("ps_ticks", 0)
        b.setb("ps_mode", 1)
        for _ in range(3):
            b.tick()
            if b.byte("ps_lives") < 3:
                break
        self.assertEqual(b.byte("ps_lives"), 2)

    def test_the_third_life_is_the_last(self):
        b = self.b
        b.setb("ps_lives", 1)
        b.ticks(15)
        b.place(5, 18, RIGHT)
        b.put_ghost(2, 6, 18, LEFT)
        self.assertEqual(b.tick(), STAY)
        self.assertEqual(b.byte("ps_lives"), 0)
        self.assertNotIn("GAME OVER", b.screen.line(2), "the death comes first")
        b.die_out()
        self.assertIn("GAME OVER", b.screen.line(2))
        self.assertEqual(b.door, 1)
        for _ in range(19):
            self.assertEqual(b.tick(), STAY)
        self.assertEqual(b.tick(), STAY, "the table of high scores comes next")
        self.assertEqual(b.door, 1)
        while b.byte("ps_dc") < 4:
            b.tick()
        self.assertEqual(b.key("x"), LEAVE)
        self.assertEqual(b.door, 0)

    def test_ghost_ticks_stay_in_budget(self):
        b = self.b
        b.setb("ps_lives", 100)
        rng = random.Random(2)
        worst = 0
        for t in range(600):
            if t % 5 == 0:
                b.arrow(rng.randrange(4))
            b.tick()
            worst = max(worst, b.printed())
        self.assertLessEqual(worst, BUDGET, "bytes printed in the busiest tick (a death redraws everything)")

    def test_the_screen_shows_every_actor_and_every_dot(self):
        b = self.b
        b.setb("ps_lives", 100)
        rng = random.Random(9)
        pellets = set(map(tuple, INC_PELLETS()))
        dots = dot_table()
        for t in range(500):
            if t % 4 == 0:
                b.arrow(rng.randrange(4))
            b.tick()
            if t % 50 != 49 or b.byte("ps_dy"):
                continue
            ghosts = ghost_cells(b)
            actors = set(ghosts) | {b.pos()}
            for (x, y) in dots - actors:
                want = ("■" if (x, y) in pellets else "·") if b.map_bit(x, y) else " "
                if any(abs(gx - x) + abs(gy - y) <= 1 for gx, gy in ghosts):
                    continue                           # (a ghost just left it: see the note in pacman.asm)
                self.assertEqual(b.cell_char(x, y), want, "cell %d,%d at tick %d" % (x, y, t))
            for i, (x, y) in enumerate(ghosts):
                if ghosts.count((x, y)) == 1 and (x, y) != b.pos():
                    self.assertEqual(b.cell_char(x, y), "o" if b.gst(i) >= 4 else "A", "ghost %d at tick %d" % (i, t))
            if b.pos() not in ghosts:
                self.assertIn(b.cell_char(*b.pos()), PACS)


class Pellets(unittest.TestCase):
    def setUp(self):
        self.pas = pass_table()
        self.b = new_board()
        self.b.skip_ready()
        self.px, self.py = INC_PELLETS()[0]
        self.side = next(d for d, (dx, dy) in enumerate(((0, -1), (1, 0), (0, 1), (-1, 0)))
                         if (self.px + dx, self.py + dy) in self.pas)

    def out_ghosts(self, n=4):
        """The ghosts are out and far from the top left pellet, spread along the bottom row."""
        b = self.b
        for i in range(n):
            b.put_ghost(i, 14 + 3 * i, 18, LEFT, 2)

    def eat_pellet(self):
        b = self.b
        dx, dy = ((0, -1), (1, 0), (0, 1), (-1, 0))[self.side]
        back = {UP: DOWN, DOWN: UP, LEFT: RIGHT, RIGHT: LEFT}[self.side]
        b.place(self.px + dx, self.py + dy, back)
        b.tick()
        self.assertEqual(b.pos(), (self.px, self.py))

    def test_a_pellet_frightens_the_ghosts_that_are_out(self):
        b = self.b
        self.out_ghosts(2)
        dirs = [b.gdir(0), b.gdir(1)]
        b.put_ghost(2, 12, 8, UP, 0)
        b.put_ghost(3, 13, 8, UP, 0)
        self.eat_pellet()
        self.assertEqual(b.byte("ps_fr"), 29, "thirty ticks, this one counted")
        self.assertEqual(b.byte("ps_ec"), 0)
        self.assertEqual([b.gst(i) for i in range(4)], [3, 3, 0, 0], "the ones in the house wait")
        self.assertEqual([b.gdir(0), b.gdir(1)], [d ^ 2 for d in dirs], "they turn round")
        self.assertEqual(b.score(), 50)
        self.assertIn(b"\x1b[1;34m", b"".join(b.out), "drawn in blue")

    def test_frightened_ghosts_wander_slowly_on_the_corridors(self):
        b = self.b
        self.out_ghosts(2)
        self.eat_pellet()
        b.place(self.px, self.py, UP if self.side != UP else DOWN)       # keep him busy at the pellet
        moves = 0
        prev = b.gpos(0)
        for _ in range(20):
            b.setb("ps_lives", 3)
            b.tick()
            now = b.gpos(0)
            self.assertIn(now, self.pas)
            if now != prev:
                moves += 1
            prev = now
        self.assertTrue(8 <= moves <= 11, "about every other tick, not %d of 20" % moves)

    def test_frightened_mode_ends_and_the_schedule_waits(self):
        b = self.b
        self.out_ghosts(2)
        b.setb("ps_lives", 100)
        mt, ph = b.byte("ps_mt"), b.byte("ps_ph")
        self.eat_pellet()
        b.place(0, 18, LEFT)                           # stand in the corner, out of the way
        b.put_ghost(0, 25, 0, LEFT, 3)
        b.put_ghost(1, 25, 18, LEFT, 3)
        frozen_mt = b.byte("ps_mt")
        for n in range(28):
            b.tick()
            self.assertEqual(b.byte("ps_mt"), frozen_mt, "the schedule is paused")
        self.assertEqual(b.byte("ps_fr"), 1)
        b.tick()
        self.assertEqual(b.byte("ps_fr"), 0)
        self.assertEqual([b.gst(0), b.gst(1)], [2, 2], "ordinary again")
        b.tick()
        self.assertEqual(b.byte("ps_mt"), frozen_mt - 1, "and the schedule goes on")

    def test_the_last_two_seconds_flash(self):
        b = self.b
        self.out_ghosts(2)
        self.eat_pellet()
        b.place(0, 18, LEFT)
        b.put_ghost(0, 25, 0, LEFT, 3)
        b.put_ghost(1, 25, 18, LEFT, 3)
        for _ in range(18):
            b.tick()
        self.assertGreater(b.byte("ps_fr"), 10)
        quiet = b.printed()
        b.tick()
        b.tick()
        b.tick()
        # from ten ticks left the ghosts are redrawn every tick, in white and blue in turn
        colours = []
        for _ in range(4):
            b.tick()
            data = b"".join(b.out)
            colours.append((bool(re.search(rb"\x1b\[1;37m\x1b\[\d+;\d+HA", data)),
                            bool(re.search(rb"\x1b\[1;34m\x1b\[\d+;\d+HA", data))))
        self.assertTrue(any(w for w, _ in colours) and any(bl for _, bl in colours), colours)

    def test_eating_ghosts_scores_200_400_800_1600(self):
        b = self.b
        b.clear_map()
        b.setb("ps_dots", 99)
        b.setb("ps_fr", 30)
        b.setb("ps_ec", 0)
        total = 0
        for i, pts in enumerate((200, 400, 800, 1600)):
            b.place(5, 18, RIGHT)
            b.put_ghost(i, 6, 18, LEFT, 3)
            b.tick()
            total += pts
            self.assertEqual(b.score(), total, "ghost %d" % i)
            self.assertEqual(b.gst(i), 4, "eyes")
            self.assertEqual(b.byte("ps_lives"), 3, "he is not hurt")
            self.assertIn(b.cell_char(6, 18), PACS)
        b.place(5, 18, RIGHT)
        b.put_ghost(0, 6, 18, LEFT, 3)
        b.tick()
        self.assertEqual(b.score(), total + 1600, "it stays at 1600")

    def test_a_new_pellet_starts_the_count_again(self):
        b = self.b
        self.out_ghosts(1)
        b.setb("ps_ec", 3)
        self.eat_pellet()
        self.assertEqual(b.byte("ps_ec"), 0)

    def test_eyes_do_no_harm(self):
        b = self.b
        b.clear_map()
        b.setb("ps_dots", 99)
        b.place(5, 18, RIGHT)
        b.put_ghost(1, 6, 18, LEFT, 4)
        b.tick()
        self.assertEqual(b.byte("ps_lives"), 3)
        self.assertEqual(b.score(), 0)

    def test_eyes_go_home_through_the_door_and_the_ghost_comes_out_again(self):
        b = self.b
        b.no_ghosts()
        b.place(0, 18, LEFT)
        b.put_ghost(1, 5, 18, LEFT, 4)
        seen = []
        for _ in range(150):
            b.tick()
            seen.append((b.gpos(1), b.gst(1)))
            if b.gst(1) == 0:
                break
        self.assertEqual(b.gst(1), 0, "home")
        self.assertEqual(b.gpos(1), (INC["MZ_DOOR_X0"], INC["MZ_DOOR_Y"] + 1))
        door = (INC["MZ_DOOR_X0"], INC["MZ_DOOR_Y"])
        above = (INC["MZ_DOOR_X0"], INC["MZ_DOOR_Y"] - 1)
        cells = [c for c, st in seen]
        self.assertIn(above, cells)
        self.assertIn(door, cells)
        self.assertEqual([st for c, st in seen if c in (above,)][0], 5, "eyes that reach the door go in")
        for c, st in seen:
            self.assertTrue(c in self.pas or (c[0] in (INC["MZ_DOOR_X0"],) and INC["MZ_DOOR_Y"] <= c[1]), c)
        b.ghosts_off = False
        b.setb("ps_rel", 0)
        b.setb("ps_dots", INC["MZ_DOTS"] - 30)
        for _ in range(12):
            b.tick()
            if b.gst(1) == 2:
                break
        self.assertEqual(b.gst(1), 2, "out again, ordinary")

    def test_a_ghost_that_leaves_the_house_while_they_run_is_frightened_too(self):
        b = self.b
        b.place(0, 18, LEFT)
        b.put_ghost(0, 25, 0, LEFT, 3)
        for i in (1, 2, 3):
            b.put_ghost(i, 25, 18 - i, LEFT, 3)
        b.put_ghost(1, 12, 8, UP, 1)
        b.setb("ps_fr", 30)
        for _ in range(8):
            b.tick()
            if b.gst(1) != 1:
                break
        self.assertEqual(b.gst(1), 3)

    def test_a_death_ends_the_fright(self):
        b = self.b
        b.setb("ps_fr", 20)
        b.setb("ps_ec", 2)
        b.place(5, 18, RIGHT)
        b.put_ghost(2, 6, 18, LEFT, 2)
        b.tick()
        self.assertEqual(b.byte("ps_lives"), 2)
        b.die_out()
        self.assertEqual(b.byte("ps_fr"), 0)
        self.assertEqual(b.byte("ps_ec"), 0)

    def test_eyes_and_frightened_ghosts_have_their_own_picture(self):
        b = self.b
        b.place(0, 18, LEFT)
        b.put_ghost(0, 5, 18, LEFT, 4)
        b.put_ghost(1, 18, 18, LEFT, 3)
        b.setb("ps_fr", 30)
        b.setb("ps_ticks", 1)                          # the frightened ghost moves on the next, even, tick
        b.setb("ps_lives", 100)
        b.tick()
        self.assertEqual(b.cell_char(*b.gpos(0)), "o")
        self.assertEqual(b.cell_char(*b.gpos(1)), "A")

    def test_busy_ticks_with_pellets_stay_in_budget(self):
        b = self.b
        b.setb("ps_lives", 100)
        rng = random.Random(21)
        worst = 0
        for t in range(500):
            if t % 5 == 0:
                b.arrow(rng.randrange(4))
            if t % 37 == 36:
                b.out = []
                b.call(b.L["fright_on"])
                worst = max(worst, b.printed())
            b.tick()
            worst = max(worst, b.printed())
        self.assertLessEqual(worst, BUDGET)


class Game(unittest.TestCase):
    """Pause, levels, fruit, the extra life and the finer ghost rules."""

    def setUp(self):
        self.pas = pass_table()
        self.b = new_board()
        self.b.skip_ready()

    # ---- pause
    def test_pause_stops_everything_and_p_goes_on(self):
        b = self.b
        b.tick()
        pos, ghosts = b.pos(), ghost_cells(b)
        b.key("p")
        self.assertIn("PAUSED", b.screen.line(2))
        for _ in range(20):
            self.assertEqual(b.tick(), STAY)
            self.assertEqual(b.printed(), 0)
            self.assertIsNotNone(b.after, "the clock keeps running")
        self.assertEqual((b.pos(), ghost_cells(b)), (pos, ghosts))
        b.key("P")
        self.assertNotIn("PAUSED", b.screen.line(2))
        b.tick()
        self.assertNotEqual(b.pos(), pos)

    def test_q_leaves_from_a_pause(self):
        b = self.b
        b.key("p")
        self.assertEqual(b.key("q"), LEAVE)
        self.assertEqual(b.door, 0)

    # ---- levels
    def test_the_pace_by_level(self):
        b = self.b
        want = [12, 11, 10, 10, 9, 9, 8, 8, 8, 8]
        for lvl, jiffies in enumerate(want, start=1):
            b.setb("ps_lvl", lvl)
            b.tick()
            self.assertEqual(b.after, jiffies, "level %d" % lvl)

    def test_fright_gets_shorter(self):
        b = self.b
        want = [30, 24, 18, 12, 8, 6, 4, 3, 3]
        for lvl, ticks in enumerate(want, start=1):
            b.setb("ps_lvl", lvl)
            b.out = []
            b.call(b.L["fright_on"])
            self.assertEqual(b.byte("ps_fr"), ticks, "level %d" % lvl)

    def test_the_level_is_shown(self):
        b = new_board()
        self.assertIn("LEVEL 1", b.screen.line(24))

    # ---- extra life
    def test_an_extra_life_at_ten_thousand_once(self):
        b = self.b
        b.mem[b.L["ps_score"]] = 9990 & 255
        b.mem[b.L["ps_score"] + 1] = 9990 >> 8
        b.place(6, 18, LEFT)
        self.assertEqual(b.byte("ps_lives"), 3)
        b.tick()                                       # a dot: 10,000
        self.assertEqual(b.score(), 10000)
        self.assertEqual(b.byte("ps_lives"), 4)
        self.assertEqual(b.screen.line(24).count("(<"), 4)
        b.tick()
        self.assertEqual(b.byte("ps_lives"), 4, "only once")

    def test_no_more_than_five_lives(self):
        b = self.b
        b.setb("ps_lives", 5)
        b.mem[b.L["ps_score"] + 1] = 0x27
        b.mem[b.L["ps_score"]] = 0x0F
        b.place(6, 18, LEFT)
        b.tick()
        self.assertEqual(b.byte("ps_lives"), 5)

    # ---- fruit
    def fruit_cell(self):
        return INC["MZ_PAC_X"], INC["MZ_PAC_Y"]

    def eat_dots_until(self, n):
        """Eat one dot with n - 1 already eaten."""
        b = self.b
        b.setb("ps_dots", INC["MZ_DOTS"] - (n - 1))
        b.set_map_bit(5, 18, True)
        b.place(6, 18, LEFT)
        b.tick()
        self.assertEqual(INC["MZ_DOTS"] - b.dots_left(), n)

    def test_fruit_comes_after_50_and_120_dots_and_goes_again(self):
        b = self.b
        b.no_ghosts()
        self.assertEqual(b.byte("ps_ft"), 0)
        self.eat_dots_until(50)
        fx, fy = self.fruit_cell()
        self.assertEqual(b.byte("ps_ft"), 45)
        self.assertEqual(b.cell_char(fx, fy), "δ", "the cherry of level 1")
        b.place(0, 18, LEFT)
        for _ in range(44):
            b.tick()
        self.assertEqual(b.cell_char(fx, fy), "δ")
        b.tick()
        self.assertEqual(b.byte("ps_ft"), 0)
        self.assertEqual(b.cell_char(fx, fy), " ", "gone")
        self.eat_dots_until(120)
        self.assertEqual(b.byte("ps_ft"), 45, "the second one")

    def test_no_third_fruit(self):
        b = self.b
        b.no_ghosts()
        self.eat_dots_until(150)
        self.assertEqual(b.byte("ps_ft"), 0)

    def test_eating_the_fruit_scores_by_level(self):
        b = self.b
        b.no_ghosts()
        for lvl, pts in ((1, 100), (2, 300), (3, 500), (4, 700), (5, 1000), (6, 2000), (7, 3000), (8, 5000), (9, 5000)):
            b.setb("ps_lvl", lvl)
            b.setb("ps_ft", 40)
            b.clear_map()
            b.setb("ps_dots", 99)
            before = b.score()
            fx, fy = self.fruit_cell()
            b.place(fx + 1, fy, LEFT)
            b.tick()
            self.assertEqual(b.pos(), (fx, fy))
            self.assertEqual(b.score(), before + pts, "level %d" % lvl)
            self.assertEqual(b.byte("ps_ft"), 0)

    def test_the_fruit_is_a_different_one_each_level(self):
        seen = set()
        for lvl in range(1, 9):
            b = new_board()
            b.setb("ps_lvl", lvl)
            b.skip_ready()
            b.no_ghosts()
            b.setb("ps_dots", INC["MZ_DOTS"] - 49)
            b.place(6, 18, LEFT)
            b.tick()
            seen.add(b.cell_char(*self.fruit_cell()))
        self.assertEqual(len(seen), 8)

    def test_a_ghost_passing_over_the_fruit_does_not_erase_it(self):
        b = self.b
        b.no_ghosts()
        self.eat_dots_until(50)
        fx, fy = self.fruit_cell()
        b.place(0, 18, LEFT)
        b.ghosts_off = False
        b.put_ghost(0, fx, fy, LEFT, 2)
        b.setb("ps_ticks", 0)
        b.tick()
        self.assertNotEqual(b.gpos(0), (fx, fy))
        self.assertEqual(b.cell_char(fx, fy), "δ")

    # ---- the last dot (the debug keys ! and @ are gone: the main part needs the room)
    def test_the_last_dot_clears_the_level(self):
        b = self.b
        b.no_ghosts()
        b.clear_map()
        b.set_map_bit(11, 14, True)       # one dot, two cells from where he starts
        b.setb("ps_dots", 1)
        b.setb("ps_ft", 0)
        b.tick()
        b.tick()
        self.assertIn("CLEARED!", b.screen.line(2))
        for _ in range(21):
            b.tick()
        self.assertEqual(b.byte("ps_lvl"), 2)

    # ---- chomping
    def test_he_chomps_as_he_moves(self):
        b = self.b
        b.no_ghosts()
        b.place(5, 18, RIGHT)
        b.setb("ps_want", RIGHT)
        seen = []
        for _ in range(6):
            b.tick()
            seen.append(b.cell_text(*b.pos()))
        self.assertEqual(seen[0] + seen[2] + seen[4], seen[0] * 3)
        self.assertEqual(set(seen), {"(<", "()"})
        self.assertNotEqual(seen[0], seen[1], "open, shut, open, shut: " + " ".join(seen))

    def test_the_open_mouth_faces_the_way_he_goes(self):
        b = self.b
        b.no_ghosts()
        faces = {}
        for d in (UP, RIGHT, DOWN, LEFT):
            b.setb("ps_ticks", 0)
            b.setb("ps_dir", d)
            b.call(b.L["draw_pac"])
            faces[d] = b.cell_text(*b.pos())
            b.setb("ps_ticks", 1)
            b.call(b.L["draw_pac"])
            self.assertEqual(b.cell_text(*b.pos()), "()", "shut")
        self.assertEqual(faces, {UP: "\\/", RIGHT: "(<", DOWN: "/\\", LEFT: ">)"})

    def test_he_leaves_no_second_half_behind(self):
        b = self.b
        b.no_ghosts()
        b.place(5, 18, RIGHT)
        b.setb("ps_want", RIGHT)
        b.tick()
        b.tick()
        for x in (5, 6):
            self.assertEqual(b.cell_text(x, 18)[1], " ", "the second half of cell %d is clean" % x)
            self.assertNotIn(b.cell_char(x, 18), PACS)

    # ---- the death animation
    def caught(self, lives=3):
        b = self.b
        b.setb("ps_lives", lives)
        b.place(5, 18, RIGHT)
        b.put_ghost(2, 6, 18, LEFT, 2)
        b.tick()
        return b

    def test_the_death_plays_before_the_next_life(self):
        b = self.caught()
        self.assertEqual(b.byte("ps_lives"), 2)
        self.assertEqual(b.byte("ps_dy"), 1)
        where = b.pos()
        self.assertNotIn("READY", b.screen.line(2))
        self.assertEqual(b.cell_char(6, 18), " ", "the ghosts are gone")
        for g in range(4):
            self.assertNotEqual(b.cell_char(*b.gpos(g)), "A")
        seen = []
        for n in range(10):
            b.tick()
            if n < 9:
                self.assertEqual(b.pos(), where, "he stays where he was caught")
                seen.append(b.cell_char(*where))
            self.assertLessEqual(b.printed(), BUDGET)
        self.assertEqual("".join(seen[:8]), "((\\\\'*+x", "he spins smaller, bursts and fades: " + "".join(seen))
        self.assertEqual(b.byte("ps_dy"), 0)
        self.assertEqual(b.pos(), (INC["MZ_PAC_X"], INC["MZ_PAC_Y"]))
        self.assertIn("READY!", b.screen.line(2))
        self.assertEqual(b.byte("ps_wait"), 15)

    def test_the_death_takes_ten_ticks_and_leaves_nothing_behind(self):
        b = self.caught()
        where = b.pos()
        n = b.die_out()
        self.assertEqual(n, 10)
        self.assertEqual(b.cell_char(*where), " " if not b.map_bit(*where) else "·")
        self.assertEqual(b.screen.line(24).count("(<"), 2, "two lives are left")

    def test_the_last_death_plays_too(self):
        b = self.caught(lives=1)
        self.assertEqual(b.byte("ps_lives"), 0)
        self.assertNotIn("GAME OVER", b.screen.line(2))
        b.die_out()
        self.assertIn("GAME OVER", b.screen.line(2))

    def test_pause_holds_the_death(self):
        b = self.caught()
        b.tick()
        frame = b.byte("ps_dy")
        b.key("p")
        for _ in range(5):
            b.tick()
        self.assertEqual(b.byte("ps_dy"), frame)
        b.key("p")
        b.tick()
        self.assertEqual(b.byte("ps_dy"), frame + 1)

    # ---- the finer ghost rules
    def test_ghosts_turn_round_when_the_mode_changes(self):
        b = self.b
        b.place(0, 18, LEFT)
        b.put_ghost(0, 8, 18, RIGHT, 2)
        b.setb("ps_mt", 1)                             # the next tick ends this phase
        b.setb("ps_ticks", 0)
        b.tick()
        self.assertEqual(b.byte("ps_mode"), 1)
        self.assertEqual(b.gpos(0), (7, 18), "back the way it came")
        self.assertEqual(b.gdir(0), LEFT)
        b.setb("ps_ticks", 0)
        b.tick()
        self.assertNotEqual(b.gpos(0), (8, 18), "and then on by the usual rules")

    def test_the_turn_is_made_once(self):
        b = self.b
        b.place(0, 18, LEFT)
        b.put_ghost(0, 8, 18, RIGHT, 2)
        b.setb("ps_mt", 1)
        b.setb("ps_ticks", 0)
        b.tick()
        self.assertEqual(b.byte("ps_rvf") & 1, 0)

    def test_ghosts_are_slower_in_the_tunnel(self):
        y = INC["MZ_TUNNEL_Y"]

        def moves(x, y_, d, n=8):
            b = new_board()
            b.skip_ready()
            b.place(0, 18, LEFT)
            b.put_ghost(0, x, y_, d, 2)
            prev, count = b.gpos(0), 0
            for _ in range(n):
                b.tick()
                now = b.gpos(0)
                count += now != prev
                prev = now
            return count

        self.assertGreaterEqual(moves(20, 18, LEFT), 6, "an ordinary corridor: every tick but one in eight")
        self.assertLessEqual(moves(3, y, LEFT, 6), 4, "the tunnel: every other tick")

    def test_eyes_move_two_cells_a_tick(self):
        b = self.b
        b.no_ghosts()
        b.place(0, 18, LEFT)
        b.put_ghost(1, 3, 18, RIGHT, 4)
        b.setb("ps_ticks", 0)
        before = b.gpos(1)
        b.tick()
        after = b.gpos(1)
        self.assertEqual(abs(after[0] - before[0]) + abs(after[1] - before[1]), 2)
        self.assertEqual(b.byte("ps_lives"), 3)


def INC_PELLETS():
    base = LABELS["mz_pellets"] - 0xE000
    return [(PF[base + 2 * i], PF[base + 2 * i + 1]) for i in range(4)]


if __name__ == "__main__":
    unittest.main()
