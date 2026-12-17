# Minesweeper (MINES)

A Minesweeper PFile for the Ultimate64 BBS. It is a 6502 port of the C-Net door of the same name, written
against the [PFile SDK](https://github.com/Ultimate64BBS/Ultimate64BBS/blob/main/sdk/README.md) and built with `pfbuild.py`. This PFile is one of the [PFiles of this repository](../../README.md). The source is
`minesweeper.asm`. This README covers how the game plays and why it is built the way it is.

Status: **v0.2 (beta)**, as shown on the title line.

---

## Requirements

- An **ANSI terminal** (80 columns, the board is drawn for 80 x 24) **or a PETSCII terminal** (a C64 or C128, or SyncTERM in
  C64 mode) at **40 or 80 columns**: the PETSCII board is **38 by 20 squares** in the lower case set: a light green frame, cyan
  quarter-block squares, a white block cursor, and a short key line (arrow keys, `SPC` reveal, `Q` quit; no flags, help or
  leaderboard keys: the top ten shows when you leave). At 80 columns it is drawn 20 columns in. An ASCII caller is told "Minesweeper needs an ANSI or PETSCII terminal." and sent back. See
  [Why ANSI only](#why-ansi-only) for the first design.
- The PETSCII board needs three more files next to `MINES.PF`: `MINES1.PF` (part 1: the PETSCII screen routines), `MINES.P40` and
  `MINES.P80` (the static screens, written by `mkmines.py`). Build the part with `pfbuild.py MINES1.asm MINES1`.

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

The board is **38 columns by 15 rows (570 squares)** (PETSCII: 38 by 20, 760 squares). Squares start hidden. Your cursor moves over the
board and you reveal the squares you think are safe. A revealed square is either:

- **blank** (no mines next to it), which also reveals its neighbours automatically, or
- a **number** from 1 to 8 (how many of its eight neighbours hold a mine), or
- a **mine** (`*` when shown at the end), which ends the game.

### Controls

| Key | Action |
| --- | --- |
| Arrow keys | move the cursor (it wraps at the edges); PETSCII callers: the cursor keys, or `W A S D` and `I J K M` on every terminal |
| `SPACE` | reveal the square under the cursor |
| `F` | flag or unflag a hidden square (a flag is a marker, see the rules) |
| `L` | (ANSI only) show the leaderboard (any key returns to the board) |
| `H` | show the help screen (any key returns) |
| `Q` | quit; answer `Y` to leave, anything else returns to the game |
| `Y` / `N` / `RETURN` | at "Play again?" after a game ends: `Y` starts a new board, `N` or `RETURN` shows the leaderboard and leaves the PFile; every other key is ignored |

Flagging a revealed square does nothing. Revealing a flagged square does nothing: unflag it first.

### Winning and losing

- **You lose** when you reveal a mine. Every mine is shown as `*`, the message "BOOM!" appears, and the
  move count and the "mines hit" counter go up.
- **You win** when the squares that are not revealed number no more than the mines (a flag is a marker
  and does not count as cleared). The mines are shown, "Congratulations!" appears, and the game is saved to
  the leaderboard.

After any end you are asked "Play again? (Y/N)". `Y` starts a new board at the next mine count; `N` or `RETURN` leaves; every other key is ignored.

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

The leaderboard is a **top ten**, like the Pac-Man one: rank, name, mine level, moves and (ANSI only) the date. It is ranked by
mine level, highest first, then by fewer moves; a win that ties an older one goes below it. Your newest win is shown bright
(bright yellow in ANSI, yellow in PETSCII; the others are cyan) the first time the table is shown, and then it is a normal row.
It shows when you leave (after `N`, `RETURN` or `Q` and `Y`), and ANSI callers can also press `L` at the board ("Press any key
to return to the game"). The table is drawn in five pieces, one for each timer event, because one event may print only 400 bytes.

It uses the PFile store (64 records of 32 bytes, kept on the board's disk, shared by every caller of the PFile):

| Record | Holds |
| --- | --- |
| 1 | the **number of wins** (a 16-bit count; kept, not shown) |
| 2 | the **number of mines hit** (a 16-bit count; kept, not shown) |
| 8-17 | the **top ten**, best first: +0 used, +1 mine level, +2/+3 moves, +4..+19 handle (16 characters), +20..+29 date `YYYY/MM/DD` from `api_clock`, +31 set on the newest win only |

Record 0 (the old "last winner") is no longer used; a board that played the earlier version keeps it, harmlessly.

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
  PETSCII has 760 squares and no flags: two maps of 95 bytes (the revealed map 23 bytes on, over the unused flag map);
- the cursor, the move count, the mine count, the current phase (play, help, quit, again);
- the drawing string (`DRAW`, 16 bytes at the top of the block).

Nothing is kept in the code area, so the game survives another caller's events.

### Why flood fill uses a stack in scratch RAM

Revealing a blank square reveals its neighbours, and so on. Recursion would be too deep for the 6502 stack
(shared by all nodes). The game uses an explicit stack in `PF_SCRATCH` with room for 127 squares. If the
stack fills, the game sets an overflow flag and rescans the board for revealed blanks that still border
hidden squares, so a large open area still clears fully.

### Why the first reveal is safe

The mines are placed when the board is made, with `api_rand`, before the first move. The first square you reveal is never a
mine: if there is one under it, it moves to the first square (from the top left) that is neither a mine nor that square. The door
did not do this. Later reveals are not protected.

### The leaderboard

The first version showed only the last winner and two counters. The top ten (2026-12-16) uses ten more store records and
takes the same kind of insertion as Pac-Man: the better score goes in, the one it pushes out is carried one place down. A player
can hold several places; there is no one-entry-per-player rule.

### Why `F` does not decide the win

A flag is only a marker: the win check counts revealed squares alone, and compares the squares that are not revealed with the
mines. A flag on the wrong square does not win the game for you.

---

## Known issues

None at the moment. (Until 2026-12-16 two were listed: flags counted toward the win, and the first reveal could be a mine. Both
are fixed; see [Why the first reveal is safe](#why-the-first-reveal-is-safe).)

---

## Credits

A port of the C-Net Minesweeper door; the header of `minesweeper.asm` names the door's source. The title line
says "Enlightener!", as the source does.

## Tests and releases

- `python3 Games/Minesweeper/tests/minesim.py -v` (from the root of the PFiles repository) runs the tests on a 6502 simulator (py65). It assembles the PFile with
  64tass, loads it at `$E000` and answers the service table in Python. The tests cover the start, the
  geometry and cursor wrap, reveals and flood fill, mines, flags, the menus, the leaderboard and the store.
  The tests also cover the flag win check and the safe first reveal.
- The `sdk/` folder of the board repo is needed for the build and the tests. `U64BBS_SDK` points at it. Without
  it, the tests look for an `Ultimate64BBS/sdk` folder in each parent folder above this one.
- CI (`.github/workflows/ci.yml`) runs the tests and packs a build on every push and pull request.
- A release (`.github/workflows/release.yml`) starts on a version tag, for example `git tag v1.0.0`. The
  tests run first; then the zip `MINES-<version>.zip` and `SHA256SUMS.txt` are attached to a GitHub release.
  A tag with a `-` in it, such as `v1.0.0-rc1`, is marked as a pre-release.
