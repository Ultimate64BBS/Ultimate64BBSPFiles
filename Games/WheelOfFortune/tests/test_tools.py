#!/usr/bin/env python3
"""test_tools.py - tests for the host side of the Wheel of Fortune PFile: the converter (puzconv.py), the
ANSI-to-PETSCII converter (ansipet.py), the art maker (mkart.py), and a build check of the eight PFile parts.

  python3 -m unittest discover -s tests -v          (from the Games/WheelOfFortune folder)

Needs Python 3 and, for the build check, 64tass on the PATH and the SDK of the board repo: $U64BBS_SDK, or a sibling
checkout Ultimate64BBS/sdk (searched upwards from this folder). The build check is skipped when there is no SDK.
Pillow (PIL) is needed for the preview test; it is skipped without it.

Nothing here writes into the repository: the converter and the build write into temporary folders.
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, ROOT)

import ansipet  # noqa: E402
import mkart    # noqa: E402

PARTS = ["WOF", "WOF1", "WOF2", "WOF3", "WOF4", "WOF5", "WOF6", "WOF7"]
PART_LIMIT = 4096


def find_sdk():
    env = os.environ.get("U64BBS_SDK")
    if env and os.path.isfile(os.path.join(env, "pfbuild.py")):
        return env
    d = ROOT
    for _ in range(8):
        cand = os.path.join(d, "Ultimate64BBS", "sdk")
        if os.path.isfile(os.path.join(cand, "pfbuild.py")):
            return cand
        d = os.path.dirname(d)
    return None


SDK = find_sdk()


def load_puzconv():
    """puzconv.py calls main() when it is run, not when it is imported: load its definitions with that call removed."""
    src = open(os.path.join(ROOT, "puzconv.py"), encoding="utf8").read()
    assert src.rstrip().endswith("main()"), "puzconv.py ends with main()"
    code = src.rstrip()[: -len("main()")]
    ns = {"__name__": "puzconv"}
    exec(compile(code, "puzconv.py", "exec"), ns)
    return ns


def enc(s):
    """A puzzle text as PuzData stores it: printable characters 33..126 in reverse order (159 - byte)."""
    return bytes((159 - ord(c)) if 33 <= ord(c) <= 126 else ord(c) for c in s)


def record(puzzle, clue, author=""):
    rec = bytearray(90)
    p, c, a = enc(puzzle), enc(clue), enc(author)
    rec[0:len(p)] = p
    rec[50:50 + len(c)] = c
    rec[70:70 + len(a)] = a
    return bytes(rec)


def puzdata(records):
    return ("%05d" % len(records)).encode("ascii") + b"".join(records)


PZ = load_puzconv()


class Converter(unittest.TestCase):
    """puzconv.py: PuzData in, shards and a SKIPPED list out (run as a program, as it is used)."""

    def run_conv(self, records, name="PuzData"):
        tmp = tempfile.mkdtemp(prefix="wof-conv-")
        self.addCleanup(shutil.rmtree, tmp, True)
        src = os.path.join(tmp, name)
        with open(src, "wb") as f:
            f.write(puzdata(records))
        out = os.path.join(tmp, "out")
        r = subprocess.run([sys.executable, os.path.join(ROOT, "puzconv.py"), src, out],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        return out, r.stdout

    def read(self, path):
        """the file as bytes with LF line ends (Windows text files come out with CRLF)"""
        with open(path, "rb") as f:
            return f.read().replace(bytes([13, 10]), bytes([10]))

    def test_decode_reverses_the_code_and_keeps_spaces(self):
        self.assertEqual(PZ["dec"](enc("HELLO WORLD!")), "HELLO WORLD!")
        self.assertEqual(PZ["dec"](enc("A B")), "A B")

    def test_a_clean_puzzle_is_written_as_category_bar_puzzle(self):
        out, msg = self.run_conv([record("FOUR SCORE", "PROVERBS", "LINCOLN")])
        self.assertEqual(self.read(os.path.join(out, "P000.TXT")), b"PROVERBS|FOUR SCORE\r")
        self.assertEqual(self.read(os.path.join(out, "WOFPUZ.INF")), b"shards 1\nlines 1\nper 200\n")
        self.assertIn("1 puzzles kept in 1 shards, 0 skipped", msg)

    def test_the_bar_in_a_category_becomes_a_slash(self):
        out, _ = self.run_conv([record("TWO WORDS", "A|B")])
        self.assertEqual(self.read(os.path.join(out, "P000.TXT")), b"A/B|TWO WORDS\r")

    def test_the_category_fix_is_applied(self):
        p = "WE'RE GONNA ROCK ROCK ROCK 'TIL THE BROAD DAYLIGHT"
        out, _ = self.run_conv([record(p, "STRAY")])
        self.assertEqual(self.read(os.path.join(out, "P000.TXT")), ("SONG LYRICS|" + p + "\r").encode("ascii"))

    def test_each_skip_reason_is_listed(self):
        cases = {                       # the reason the converter writes -> a puzzle that has it
            "no letters": "12345 6789",
            "characters: ~": "HELLO~",
            "unbalanced parentheses (cut off at 50 characters)": "SEE (THE LIST",
            "does not fit the PETSCII board (12/14/14/12 tiles)": "ABCDEFGHIJKLMN",
            "reviewed: cut off": "HERE A QUACK THERE A QUACK EVERYWHERE A QUACK QUAC",
        }
        out, msg = self.run_conv([record(p, "X") for p in cases.values()])
        skipped = self.read(os.path.join(out, "SKIPPED.TXT")).decode("ascii")
        for reason in cases:
            self.assertIn(reason, skipped)
        self.assertIn("0 puzzles kept", msg)

    def test_a_duplicate_is_skipped_once(self):
        out, msg = self.run_conv([record("SAME ONE", "CAT"), record("SAME ONE", "CAT")])
        self.assertIn("duplicate", self.read(os.path.join(out, "SKIPPED.TXT")).decode("ascii"))
        self.assertEqual(self.read(os.path.join(out, "P000.TXT")), b"CAT|SAME ONE\r")

    def test_a_puzzle_with_no_letters_is_not_shown_by_mistake(self):
        out, _ = self.run_conv([record("", "EMPTY"), record("ONE", "CAT")])
        self.assertEqual(self.read(os.path.join(out, "P000.TXT")), b"CAT|ONE\r")

    def test_puzzles_are_cut_into_shards_of_200(self):
        recs = [record("PUZZLE %04d" % i, "CLUES") for i in range(201)]
        out, _ = self.run_conv(recs)
        self.assertEqual(self.read(os.path.join(out, "WOFPUZ.INF")), b"shards 2\nlines 201\nper 200\n")
        first = self.read(os.path.join(out, "P000.TXT")).split(b"\r")
        second = self.read(os.path.join(out, "P001.TXT")).split(b"\r")
        self.assertEqual(len([x for x in first if x]), 200)
        self.assertEqual(second, [b"CLUES|PUZZLE 0200", b""])

    def test_a_full_shard_of_short_puzzles_stays_under_the_buffer(self):
        recs = [record("WORD %04d" % i, "CAT") for i in range(200)]
        out, _ = self.run_conv(recs)
        self.assertLess(os.path.getsize(os.path.join(out, "P000.TXT")), 9000)

    def test_a_shard_over_9000_bytes_stops_the_converter(self):
        # 200 puzzles of the longest kind (50 + 20 characters) would be about 14,000 bytes: puzconv asserts
        # rather than write a shard the PFile cannot read into its 9 KB buffer
        recs = [record("WORD " * 9 + ("%04d" % i), "CATEGORY NAME HERE") for i in range(200)]
        tmp = tempfile.mkdtemp(prefix="wof-conv-")
        self.addCleanup(shutil.rmtree, tmp, True)
        src = os.path.join(tmp, "PuzData")
        with open(src, "wb") as f:
            f.write(puzdata(recs))
        r = subprocess.run([sys.executable, os.path.join(ROOT, "puzconv.py"), src, os.path.join(tmp, "o")],
                           capture_output=True, text=True)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("AssertionError", r.stderr)

    def test_the_count_must_match_the_file(self):
        tmp = tempfile.mkdtemp(prefix="wof-conv-")
        self.addCleanup(shutil.rmtree, tmp, True)
        src = os.path.join(tmp, "PuzData")
        with open(src, "wb") as f:
            f.write(b"00002" + record("ONE", "C"))
        r = subprocess.run([sys.executable, os.path.join(ROOT, "puzconv.py"), src, os.path.join(tmp, "o")],
                           capture_output=True, text=True)
        self.assertNotEqual(r.returncode, 0)

    def test_fits_uses_the_four_tile_rows(self):
        fits = PZ["fits"]
        self.assertTrue(fits("AAAAAAAAAAAA BBBBBBBBBBBBBB CCCCCCCCCCCCCC DDDDDDDDDDDD"))
        self.assertFalse(fits("AAAAAAAAAAAA BBBBBBBBBBBBBB CCCCCCCCCCCCCC DDDDDDDDDDDD EEEE"))
        self.assertFalse(fits("ABCDEFGHIJKLM"), "a word longer than 12 does not fit row 1")


class AnsiPet(unittest.TestCase):
    """ansipet.py: ANSI cells -> PETSCII cells (the parse, the colours and the half blocks)."""

    def test_parse_reads_colours_and_positions(self):
        g = ansipet.parse(b"\x1b[31mA\x1b[0mB\x1b[2;3HC", W=10, H=5)
        self.assertEqual(g[0][0], (0x41, 1, 0))
        self.assertEqual(g[0][1], (0x42, 7, 0))
        self.assertEqual(g[1][2], (0x43, 7, 0))

    def test_a_blank_screen_is_blank(self):
        cell = ansipet.convert_cell((0x20, 7, 0))
        self.assertEqual(cell[0], 0x20)
        self.assertFalse(cell[2])

    def test_a_solid_block_becomes_a_reversed_space(self):
        code, colour, rev, _ = ansipet.convert_cell((0xDB, 15, 0))
        self.assertEqual((code, rev), (0x20, True))
        self.assertIn(colour, [c for (_, c, _) in ansipet.PET])

    def test_a_lower_half_block_becomes_the_lower_half_shape(self):
        code, colour, rev, _ = ansipet.convert_cell((0xDC, 15, 0))
        self.assertEqual((code, rev), (0xA2, False))
        self.assertEqual(colour, 0x05, "white, the nearest PETSCII colour")

    def test_nearest_skips_black_unless_asked(self):
        self.assertNotEqual(ansipet.nearest((0, 0, 0))[1], 0x90)
        self.assertEqual(ansipet.nearest((0, 0, 0), skip_black=False)[1], 0x90)

    def test_average_is_the_mean_of_the_pixels(self):
        self.assertEqual(ansipet.average([(0, 0, 0), (255, 255, 255)]), (127, 127, 127))

    def test_convert_covers_the_window(self):
        grid = [[(0x20, 7, 0)] * 5 for _ in range(3)]
        out = ansipet.convert(grid, range(3), range(5))
        self.assertEqual(len(out), 15)
        self.assertEqual(out[(0, 0)], (0x20, out[(0, 0)][1], False))

    def test_preview_writes_a_png(self):
        try:
            import PIL  # noqa: F401
        except ImportError:
            self.skipTest("Pillow is not installed")
        tmp = tempfile.mkdtemp(prefix="wof-pv-")
        self.addCleanup(shutil.rmtree, tmp, True)
        path = os.path.join(tmp, "p.png")
        cells = [[(0xA2, 0x05, True)] * 4]
        ansipet.preview(cells, 4, 1, path)
        self.assertGreater(os.path.getsize(path), 0)


class ArtMaker(unittest.TestCase):
    """mkart.py: the C-Net codes of the original turned into ANSI escape sequences."""

    def test_plain_text_passes_through(self):
        self.assertEqual(mkart.conv("HELLO"), "HELLO")

    def test_colours_normal_and_intense(self):
        self.assertEqual(mkart.conv("\x19c1"), "\x1b[22;31m")
        self.assertEqual(mkart.conv("\x19c9"), "\x1b[1;31m")

    def test_background_reverse_clear_and_newlines(self):
        self.assertEqual(mkart.conv("\x19z2"), "\x1b[42m")
        self.assertEqual(mkart.conv("\x19r1"), "\x1b[7m")
        self.assertEqual(mkart.conv("\x19r0"), "\x1b[27m")
        self.assertEqual(mkart.conv("\x19f0"), "\x1b[2J\x1b[H")
        self.assertEqual(mkart.conv("\x19n2"), "\r\n\r\n")

    def test_cursor_moves(self):
        self.assertEqual(mkart.conv("\x19!3"), "\x1b[3B")
        self.assertEqual(mkart.conv("\x19<4"), "\x1b[4D")
        self.assertEqual(mkart.conv("\x19>5"), "\x1b[5C")

    def test_an_unknown_code_stops_the_maker(self):
        with self.assertRaises(SystemExit):
            mkart.conv("\x19x0")

    def test_strings_of_reads_tr_and_se_lines(self):
        self.assertEqual(mkart.strings_of('  tr "HELLO"'), ("HELLO", True))
        self.assertEqual(mkart.strings_of('  se "A" copies(" ",3) "B"'), ("A   B", False))
        self.assertIsNone(mkart.strings_of("  say 'not output'"))

    def test_source_lines_take_the_lines_between_two_labels(self):
        tmp = tempfile.mkdtemp(prefix="wof-art-")
        self.addCleanup(shutil.rmtree, tmp, True)
        path = os.path.join(tmp, "Game.IBM")
        with open(path, "wb") as f:
            f.write(b"D19:\r\n  tr \"one\"\r\n  se \"two\"\r\nSPIN:\r\n  tr \"three\"\r\n")
        self.assertEqual(mkart.source_lines(path, "D19", "SPIN"), ['  tr "one"', '  se "two"'])


@unittest.skipUnless(SDK, "the SDK of the board repo (Ultimate64BBS/sdk) is not found; set U64BBS_SDK")
class BuildCheck(unittest.TestCase):
    """Every part of the PFile assembles with the SDK and fits in one part (4096 bytes with the header)."""

    def test_each_part_builds_and_fits(self):
        out = tempfile.mkdtemp(prefix="wof-build-")
        self.addCleanup(shutil.rmtree, out, True)
        for name in PARTS:
            with self.subTest(part=name):
                r = subprocess.run([sys.executable, os.path.join(SDK, "pfbuild.py"), name + ".ASM", name,
                                    "--title", "Wheel of Fortune", "--out", out],
                                   cwd=ROOT, capture_output=True, text=True)
                self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
                pf = os.path.join(out, name, name + ".PF")
                self.assertTrue(os.path.isfile(pf), "no " + pf)
                size = os.path.getsize(pf)
                self.assertLess(size, PART_LIMIT, "%s is %d bytes" % (name, size))
                with open(pf, "rb") as f:
                    self.assertEqual(f.read(2), b"PF")


if __name__ == "__main__":
    unittest.main(verbosity=2)
