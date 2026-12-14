#!/usr/bin/env python3
"""Checks the pictures of RANDIMG without the board or 64tass: every picture of art/ is in its list, every listed
picture is accepted by mkindex.py (size and name limits), and the lists fit the 176-bit 'seen' map of RANDIMG.ASM.

  python3 -m unittest discover -s Media/RandomImages/tests -v
"""
import os
import re
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
MKINDEX = os.path.join(ROOT, "tools", "mkindex.py")
ART = os.path.join(ROOT, "art")


def maxpics():
    with open(os.path.join(ROOT, "RANDIMG.ASM")) as f:
        return int(re.search(r"^MAXPICS\s*=\s*(\d+)", f.read(), re.M).group(1))


def index(folder, out, ext, lst):
    r = subprocess.run([sys.executable, MKINDEX, os.path.join(ART, folder), out,
                        "--source-list", os.path.join(ART, folder + ".lst"), "--ext", ext, "--list", lst, "--strict"],
                       capture_output=True, text=True)
    return r, os.path.join(out, lst)


class PicturesTest(unittest.TestCase):
    def check(self, folder, ext, lst):
        with tempfile.TemporaryDirectory() as out:
            r, path = index(folder, out, ext, lst)
            self.assertEqual(r.returncode, 0, "a picture was left out or is not listed:\n" + r.stdout)
            with open(path, "rb") as f:
                names = f.read().decode("latin-1").split("\r\n")[:-1]
            self.assertTrue(names)
            plain = [n.lstrip("+") for n in names]
            self.assertEqual(len(plain), len(set(plain)))
            self.assertLessEqual(len(names), maxpics(), "more pictures than the seen map of RANDIMG.ASM holds")
            for n in plain:
                self.assertTrue(os.path.isfile(os.path.join(out, n + "." + ext)), "missing " + n)
            return names

    def test_ansi(self):
        self.check("ansi", "ANS", "PICS.LST")

    def test_petscii_40(self):
        self.check("petscii", "P40", "PETS.LST")

    def test_petscii_80_matches_40(self):
        a = self.check("petscii", "P40", "PETS.LST")
        b = self.check("petscii", "P80", "P80.LST")
        self.assertEqual(a, b, "every .P40 needs its centered .P80 (tools/p40to80.py makes it)")

    def test_plus_only_in_ansi(self):
        with open(os.path.join(ART, "petscii.lst"), "rb") as f:
            self.assertFalse([l for l in f.read().decode("latin-1").split("\r\n") if l.startswith("+")],
                             "+ (shared row 24) is for ANSI pictures only")


if __name__ == "__main__":
    unittest.main()
