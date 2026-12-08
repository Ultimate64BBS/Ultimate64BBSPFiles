# Minesweeper (MINES)

A Minesweeper PFile for the Ultimate64 BBS. It is a 6502 port of the C-Net door of the same name, written
against the [PFile SDK](https://github.com/Ultimate64BBS/Ultimate64BBS/blob/main/sdk/README.md) and built with `pfbuild.py`. This PFile is one of the [PFiles of this repository](../../README.md). The source is
`minesweeper.asm`. This README covers how the game plays and why it is built the way it is.

Status: **v0.2 (beta)**, as shown on the title line.

---

## Requirements

- An **ANSI terminal**. Minesweeper is drawn with ANSI colour and cursor positioning. Any other caller
  (ASCII, PETSCII) is told "Minesweeper needs an ANSI terminal." and sent back. See
  [Why ANSI only](#why-ansi-only).
- An 80-column screen (the board is drawn for 80 x 24).

## Install

Build (needs 64tass and Python 3):

```powershell
python3 <Ultimate64BBS>/sdk/pfbuild.py minesweeper.asm MINES --title Minesweeper
```

This writes `addons/MINES/MINES.PF` and `PFILE.INF`. Copy the `MINES` folder to
`LOCAL/MODULES/PFILES/` on the board, add the item line to an area's `.MEN` file, and restart the board
(or press F5 to reload PFiles live):

```
ITEM  1  item MINES Minesweeper
```

Start it from the menu, or type the command the area gives it.

The `sdk/pfbuild.py` above is in the board repo (`Ultimate64BBS/sdk`). To build the release zip from this
repo instead, run `python3 scripts/release.py <version>` at the repo root (see [Tests and releases](#tests-and-releases)).

---

## Playing

The board is **38 columns by 15 rows (570 squares)**. Squares start hidden. Your cursor moves over the
board and you reveal the squares you think are safe. A revealed square is either:

- **blank** (no mines next to it), which also reveals its neighbours automatically, or
- a **number** from 1 to 8 (how many of its eight neighbours hold a mine), or
- a **mine** (`*` when shown at the end), which ends the game.

### Controls

| Key | Action |
| --- | --- |
| Arrow keys | move the cursor (it wraps at the edges) |
| `SPACE` | reveal the square under the cursor |
| `F` | flag or unflag a hidden square (a flag is a marker, see the rules) |
| `L` | show the leaderboard (any key returns to the board) |
| `H` | show the help screen (any key returns) |
| `Q` | quit; answer `Y` to leave, anything else returns to the game |
| `Y` / `N` | at "Play again?" after a game ends: `Y` starts a new board, `N` shows the leaderboard and leaves the PFile |

Flagging a revealed square does nothing. Revealing a flagged square does nothing: unflag it first.

### Winning and losing

- **You lose** when you reveal a mine. Every mine is shown as `*`, the message "BOOM!" appears, and the
  move count and the "mines hit" counter go up.
- **You win** when the squares that are neither revealed nor flagged number no more than the mines
  (the win check in the code). The mines are shown, "Congratulations!" appears, and the game is saved to
  the leaderboard.

After any end you are asked "Play again? (y/N)". `Y` starts a new board at the next mine count.

### Mine count

| Event | Mines on the next board |
| --- | --- |
| First board | 10 |
| You win | +10, up to 110 (a win at 110 or more keeps 110) |
| You hit a mine | -10, but never below 10 |

So the count runs in steps of 10 between 10 and 110. A winning player is given a bigger field, and a
player who keeps blowing up is given a smaller one. The count is per player (it is part of the node state),
so one caller's run does not change another's.

### Moves

Every reveal counts as one move, including the one that hits a mine. Flagging does not count. The move
counter is 16 bits.

---

## The leaderboard and the store

The leaderboard (`L`) uses the PFile store (64 records of 32 bytes, kept on the board's disk). The game
uses three records:

| Record | Holds |
| --- | --- |
| 0 | the **last winner**: mine level, moves, and the winner's handle (up to 27 characters) |
| 1 | the **number of wins** (a 16-bit count) |
| 2 | the **number of mines hit** (a 16-bit count) |

The leaderboard shows the last winner and the two counts. It is a record of the most recent win, not
a ranked table, because a score table needs more records than the store is meant to hold for one game.

---

## The screen

- Row 1: title, "Enlightener!" credit, the **Moves** and **Mines** counters.
- Rows 3 to 17: the frame and the board. Each square is drawn two columns wide, so the board fits in 80
  columns with its frame.
- Rows 19 to 21: the cursor hint, controls, and the messages (BOOM, Congratulations, the play-again question).

The drawing uses C-Net colour codes, passed through `api_mci`: hidden squares are a block in one colour,
revealed squares show their number or a blank in another, a flag is an `F` in a third colour, and at the end
the mines are shown as `*` (one colour when you hit a mine, another when you win). The codes are in the
source (`glyph` and `show_mines`).

---

## Design decisions

### Why ANSI only

The door was built for ANSI. The board is drawn with cursor positioning and colour; ASCII and PETSCII
callers would see a scrambled screen. Rather than give a broken board, the PFile says so and leaves.
(A PETSCII or ASCII version would need its own layout and would not match the door.)

### Why a 38 x 15 board

Each square is two columns, so 38 squares take 76 columns, plus the frame, fits 80 columns. Fifteen rows
fit between the title (row 1) and the messages (rows 19 to 21).

### Why the state is kept in `PF_STATE`

The PFile's code area is restored from the REU every time, and any node may swap it out between two
events. Everything a game needs lives in the node's 256-byte state block:

- three bit maps of 570 squares each (mines, revealed, flagged), 72 bytes each, one bit per square
  (216 bytes in all). A bit map is much smaller than a byte per square and fits the state block;
- the cursor, the move count, the mine count, the current phase (play, help, quit, again);
- the drawing string (`DRAW`, 16 bytes at the top of the block).

Nothing is kept in the code area, so the game survives another caller's events.

### Why flood fill uses a stack in scratch RAM

Revealing a blank square reveals its neighbours, and so on. Recursion would be too deep for the 6502 stack
(shared by all nodes). The game uses an explicit stack in `PF_SCRATCH` with room for 127 squares. If the
stack fills, the game sets an overflow flag and rescans the board for revealed blanks that still border
hidden squares, so a large open area still clears fully.

### Why the mines are placed before the first move

The mines are placed when the board is made, with `api_rand`, before the first move. **There is no safe first
move:** the first square you reveal can be a mine. This is how the door plays. See [Known issues](#known-issues).

### Why the leaderboard is "last winner"

The store is small and per PFile. The last winner and two counters fit in three records, which is what the
game uses. A ranked table with sorting and one entry per player is not built.

### Why `F` does not decide the win

A flag is a marker, so the game's win check counts revealed and flagged squares together and does not
check that the flags are on mines. See [Known issues](#known-issues).

---

## Known issues

These were found by reading the code. The simulator test for the first one is marked as an expected failure. Nothing here has been run on a real board.

- **Flags count toward the win.** The win check counts revealed squares plus flagged squares
  (`popcnt` reads the revealed and flagged maps together). A flag does not have to be on a mine. A player
  could flag squares that are safe and still be shown the win while a safe square is hidden. The fix is to
  count only revealed squares and compare the hidden count, or to check the flags against the mines.
- **No safe first move.** The first reveal can be a mine. A first-move guarantee would move one mine away
  from the first square.

---

## Credits

A port of the C-Net Minesweeper door; the header of `minesweeper.asm` names the door's source. The title line
says "Enlightener!", as the source does.

## Tests and releases

- `python3 Games/Minesweeper/tests/minesim.py -v` (from the root of the PFiles repository) runs the tests on a 6502 simulator (py65). It assembles the PFile with
  64tass, loads it at `$E000` and answers the service table in Python. The tests cover the start, the
  geometry and cursor wrap, reveals and flood fill, mines, flags, the menus, the leaderboard and the store.
  One test is marked as an expected failure: it is the flag problem in [Known issues](#known-issues). When
  that is fixed the test passes and the marker must be removed.
- The `sdk/` folder of the board repo is needed for the build and the tests. `U64BBS_SDK` points at it. Without
  it, the tests look for an `Ultimate64BBS/sdk` folder in each parent folder above this one.
- CI (`.github/workflows/ci.yml`) runs the tests and packs a build on every push and pull request.
- A release (`.github/workflows/release.yml`) starts on a version tag, for example `git tag v1.0.0`. The
  tests run first; then the zip `MINES-<version>.zip` and `SHA256SUMS.txt` are attached to a GitHub release.
  A tag with a `-` in it, such as `v1.0.0-rc1`, is marked as a pre-release.
