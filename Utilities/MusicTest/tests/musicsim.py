#!/usr/bin/env python3
"""musicsim.py - tests for MUSIC.ASM (the ANSI music test PFile) on the py65 6502 simulator.
   python3 Utilities/MusicTest/tests/musicsim.py -v     (needs 64tass and py65; the board's SDK is found like sketchsim.py does)"""
import os, re, subprocess, sys, tempfile, unittest
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(os.path.dirname(HERE), "MUSIC.ASM")
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "Games", "EtchASketch", "tests"))
import sketchsim                                    # (the SDK folder finder, and the PF_STATE / PF_SCRATCH addresses)

SDK = sketchsim.SDK
SENT = 2


def build():
    out = tempfile.mkdtemp(prefix="musicsim-")
    src = os.path.join(out, "MUSIC.ASM")
    open(src, "wb").write(open(SRC, "rb").read())
    pf, lbl = os.path.join(out, "MUSIC.PF"), os.path.join(out, "m.lbl")
    r = subprocess.run(["64tass", "-b", "-C", "-B", "-I", SDK, "-o", pf, "-l", lbl, src], capture_output=True, text=True)
    if r.returncode:
        raise SystemExit(r.stdout + r.stderr)
    labels = {}
    for line in open(lbl):
        m = re.match(r"\s*(\S+)\s*=\s*(\$?)([0-9a-fA-F]+)", line)
        if m:
            labels[m.group(1)] = int(m.group(3), 16) if m.group(2) else int(m.group(3))
    return open(pf, "rb").read(), labels


PF, L = build()


class Music:
    def __init__(self, term=1, caps=0x40):
        self.mem = ObservableMemory()
        for i, b in enumerate(PF):
            self.mem[0xE000 + i] = b
        self.mpu = MPU(memory=self.mem)
        self.term, self.caps, self.out, self.modes, self.after = term, caps, [], [], []
        self.svc = {a: n for n, a in L.items() if n.startswith("api_") and 0xFC00 <= a < 0xFD00}

    def call(self, addr, a=0, x=0, y=0):
        self.out = []
        m = self.mpu
        m.pc, m.a, m.x, m.y = addr, a, x, y
        for v in (0x00, 0x01):
            self.mem[0x100 + m.sp] = v
            m.sp = (m.sp - 1) & 0xFF
        for _ in range(2_000_000):
            if m.pc == SENT:
                return m.a
            n = self.svc.get(m.pc)
            if n:
                if n == "api_term":
                    m.a, m.x = self.term, 80
                elif n == "api_caps":
                    m.a = self.caps
                    m.p = (m.p & ~2) | (2 if m.a == 0 else 0)
                elif n == "api_print":
                    p, buf = (m.y << 8) | m.a, bytearray()
                    while self.mem[p]:
                        buf.append(self.mem[p]); p += 1
                    self.out.append(bytes(buf))
                elif n == "api_after":
                    self.after.append(m.a)
                elif n == "api_mode":
                    self.modes.append(m.a)
                m.sp = (m.sp + 1) & 0xFF
                lo = self.mem[0x100 + m.sp]
                m.sp = (m.sp + 1) & 0xFF
                m.pc = (((self.mem[0x100 + m.sp] << 8) | lo) + 1) & 0xFFFF
                m.p &= ~1
                continue
            m.step()
        raise RuntimeError("runaway")

    def start(self):
        return self.call(L["pf_enter"])

    def key(self, ch):
        return self.call(L["pf_input"], a=ord(ch) if isinstance(ch, str) else ch)

    def tick(self):
        return self.call(L["pf_input"], a=0, y=0xFF)

    def text(self):
        return b"".join(self.out)


class T(unittest.TestCase):
    def test_no_music_for_this_caller_leaves_at_once_and_plays_nothing(self):
        m = Music(caps=0)
        self.assertEqual(m.start(), 1)
        self.assertIn(b"Music is off", m.text())
        self.assertNotIn(b"\x0e", m.text())
        self.assertEqual(m.modes, [])

    def test_music_allowed_gives_the_menu(self):
        m = Music(caps=0x40)
        self.assertEqual(m.start(), 0)
        self.assertNotIn(b"Music is off", m.text())

    def test_a_caller_without_ansi_is_sent_away(self):
        for term in (0, 2):
            m = Music(term)
            self.assertEqual(m.start(), 1)
            self.assertIn(b"needs an ANSI terminal", m.text())

    def test_the_menu_shows_all_keys_and_single_keys_are_on(self):
        m = Music()
        self.assertEqual(m.start(), 0)
        t = m.text()
        for s in (b"CSI |", b"CSI N", b"CSI M", b"note numbers", b"legato", b"tempos", b"foreground", b"background", b"device attributes", b"version", b"background show", b"Q  quit"):
            self.assertIn(s, t)
        self.assertEqual(m.modes, [1])

    def test_each_key_plays_its_music_string(self):
        want = {"1": b"\x1b[|MFT120O4L8CDEFGAB>C\x0e",
                "2": b"\x1b[=1M\x1b[NMFT120O4L8CDEFGAB>C\x0e",
                "3": b"\x1b[=2M\x1b[MMFT120O4L8CDEFGAB>C\x0e",
                "4": b"\x1b[|MBT140O4L8CCGGAAL4GL8FFEEDDL4C\x0e",
                "5": b"\x1b[|MFT120L8N12N36N60N71N72N83\x0e",
                "6": b"\x1b[|MFT120O4L8MNCDEC MLCDEC MSCDEC\x0e",
                "7": b"\x1b[|MFO4L8T60CDEC T120CDEC T200CDEC\x0e",
                "8": b"\x1b[|MFT120O4L8CDEFGAB>C\x0eTEXT AFTER THE NOTES",
                "9": b"\x1b[|MBT120O4L8CDEFGAB>C\x0eTEXT AT ONCE"}
        for k, s in want.items():
            m = Music()
            m.start()
            self.assertEqual(m.key(k), 0)
            self.assertIn(s, m.text(), k)

    def test_the_music_strings_use_only_characters_a_terminal_accepts(self):
        ok = set(b"ABCDEFGabcdefgMFBNLSTOP0123456789.-+#<> ")
        for m_ in re.finditer(rb"\x1b\[(?:\||N|M)([^\x0e]*)\x0e", PF):
            self.assertTrue(set(m_.group(1)) <= ok, m_.group(1))

    def answer(self, key, query, reply):
        m = Music()
        m.start()
        m.key(key)
        self.assertIn(query, m.text())
        shown = b""
        for b in reply:                              # the digits of the answer must not play the scales
            self.assertEqual(m.key(b), 0)
            shown += m.text()
        self.assertNotIn(b"\x0e", shown)
        self.assertNotIn(b"playing", shown)
        m.key(13)
        self.assertIn(b"Key:", m.text(), "Return ends the answer")
        m.key("1")                                   # and the keys work again
        self.assertIn(b"\x1b[|MF", m.text())
        return shown

    def test_the_device_attributes_query(self):
        self.assertIn(b"<ESC>[=67;84;101;114;109;1c", self.answer("D", b"\x1b[c", b"\x1b[=67;84;101;114;109;1c"))

    def test_the_version_query_whose_answer_contains_n_and_c(self):
        self.assertIn(b"SyncTERM 1.3", self.answer("V", b"\x1b_SyncTERM:VER\x1b\\", b"\x1b_SyncTERM 1.3\x1b\\"))

    def test_no_print_is_over_the_400_byte_limit_of_one_event(self):
        m = Music()
        m.start()
        for chunk in m.out:
            self.assertLess(len(chunk), 400)
        for k in "123456789BDV":
            m.key(k)
            for chunk in m.out:
                self.assertLess(len(chunk), 400, k)

    def test_the_background_show_starts_a_song_and_prints_a_line_per_second_until_the_end(self):
        m = Music()
        m.start()
        self.assertEqual(m.key("b"), 0)
        self.assertIn(b"\x1b[|MBT120O4L4CCGGAAG2FFEEDDC2 GGFFEEDC2\x0e", m.text())
        self.assertEqual(m.after, [60], "the first timer: one second")
        for n in range(1, 10):
            self.assertEqual(m.tick(), 0)
            self.assertIn(("tick %d  text keeps coming" % n).encode(), m.text())
            self.assertEqual(m.after[-1], 60)
        self.assertEqual(len(m.after), 10)
        self.assertEqual(m.tick(), 0)
        self.assertIn(b"end of the show", m.text())
        self.assertIn(b"Key:", m.text())
        self.assertEqual(len(m.after), 10, "no timer after the last event")
        self.assertEqual(m.tick(), 0)
        self.assertEqual(m.text(), b"", "a stray timer event does nothing")
        m.key("1")
        self.assertIn(b"\x1b[|MF", m.text(), "the keys work again")

    def test_the_song_is_about_twelve_seconds(self):
        # T120: a quarter note is 0.5 s, L4 notes are quarters, "2" is a half note
        import re as _re
        song = _re.search(rb"MBT120O4L4([^\x0e]*)", PF).group(1).replace(b" ", b"")
        secs = 0.0
        for note, ln in _re.findall(rb"([A-GP])(\d*)", song):
            secs += 2.0 / (int(ln) if ln else 4)
        self.assertTrue(11 <= secs <= 13, secs)

    def test_q_leaves(self):
        m = Music()
        m.start()
        self.assertEqual(m.key("q"), 1)
        self.assertIn(b"Bye", m.text())

    def test_other_keys_do_nothing(self):
        m = Music()
        m.start()
        for k in "0xyz\r ":
            self.assertEqual(m.key(k), 0)
            self.assertEqual(m.text(), b"")


if __name__ == "__main__":
    unittest.main(verbosity=2)
