#!/usr/bin/env python3
"""Tests for the maze data (scripts/mazedata.py).

  PACMAN_ANS=path/to/Pac-Man.ans python3 Games/Pacman/tests/test_maze.py -v

The art is not in the repository, so without PACMAN_ANS the tests are skipped.
"""
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), 'scripts'))
SRC = os.environ.get('PACMAN_ANS')


@unittest.skipUnless(SRC and os.path.isfile(SRC), 'set PACMAN_ANS to a Pac-Man.ans')
class MazeData(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        import mazedata
        cls.m = mazedata
        cls.d = mazedata.build(SRC)
        cls.W, cls.H = mazedata.XN, cls.d['R']

    def pas(self, x, y):
        """Passable for Pac-Man, with the tunnel wrapping sideways."""
        return self.d['passable'][y][x % self.W]

    def neighbours(self, x, y):
        out = []
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if not 0 <= ny < self.H:
                continue
            if (nx < 0 or nx >= self.W) and ny not in self.d['tunnel']:
                continue
            if self.pas(nx, ny):
                out.append((nx % self.W, ny))
        return out

    def test_bitmaps_round_trip(self):
        for key in ('passable', 'dots'):
            data = self.m.bitmap(self.d[key])
            self.assertEqual(len(data), 4 * self.H)
            self.assertEqual(self.m.unbitmap(data, self.H), self.d[key])
            for y in range(self.H):                     # the six spare bits of a row are zero
                self.assertEqual(data[4 * y + 3] & 0x3F, 0)

    def test_dots_are_on_passable_cells(self):
        for y in range(self.H):
            for x in range(self.W):
                if self.d['dots'][y][x]:
                    self.assertTrue(self.d['passable'][y][x], (x, y))

    def test_counts(self):
        # the arcade maze has 244; the compact one has fewer because wall bands shrink to one row
        self.assertTrue(150 <= sum(map(sum, self.d['dots'])) <= 250)
        self.assertEqual(len(self.d['pellets']), 4)
        for x, y in self.d['pellets']:
            self.assertTrue(self.d['dots'][y][x])

    def test_start_is_on_a_corridor(self):
        x, y = self.d['pac']
        self.assertTrue(self.pas(x, y))

    def test_everything_is_reachable(self):
        seen, todo = set(), [self.d['pac']]
        while todo:
            c = todo.pop()
            if c in seen:
                continue
            seen.add(c)
            todo += self.neighbours(*c)
        for y in range(self.H):
            for x in range(self.W):
                if self.d['passable'][y][x]:
                    self.assertIn((x, y), seen, 'unreachable cell %d,%d' % (x, y))

    def test_no_dead_ends(self):
        """A ghost never turns back, so a cell with one way out would trap it."""
        for y in range(self.H):
            for x in range(self.W):
                if self.d['passable'][y][x]:
                    self.assertGreaterEqual(len(self.neighbours(x, y)), 2, 'dead end at %d,%d' % (x, y))

    def test_left_right_symmetry(self):
        for y in range(self.H):
            row = self.d['passable'][y]
            self.assertEqual(row, row[::-1], 'row %d is not symmetric' % y)

    def test_tunnel_runs_edge_to_edge(self):
        for y in self.d['tunnel']:
            self.assertTrue(self.d['passable'][y][0] and self.d['passable'][y][self.W - 1])

    def test_screen_fits_80x25(self):
        g = self.m.textgrid(self.d['cc'], 'box')
        self.assertLessEqual(self.m.SCR_ROW + len(g) - 1, 23)       # header rows above, lives line below
        self.assertLessEqual(self.m.SCR_COL + len(g[0]) - 1, 80)

    def test_ans_has_one_dot_per_dot(self):
        data = self.m.ans_bytes(self.m.textgrid(self.d['cc'], 'box'))
        self.assertEqual(data.count(b'\xfa'), sum(map(sum, self.d['dots'])) - len(self.d['pellets']))
        self.assertEqual(data.count(b'\xfe'), len(self.d['pellets']))


if __name__ == '__main__':
    unittest.main()
