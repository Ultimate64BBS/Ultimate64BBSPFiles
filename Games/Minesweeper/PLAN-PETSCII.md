# Minesweeper: a PETSCII mode (plan)

> **Status (2026-12-16): built and deployed; the owner tests it in SyncTERM at 40 and 80 columns.** (Plan agreed, built from step (a).) The owner's answers are in "Decisions" at the end.
> The ANSI game is `minesweeper.asm` (v0.2 beta, [README.md](README.md)). This plan adds the 40 and 80 column PETSCII board.

## Goal

A caller on a C64, C128 or SyncTERM in PETSCII mode plays the same game as the ANSI caller: the same rules, the same 38 x 15 board, the
same mine levels (10 to 110 in steps of 10), the same leaderboard records. Today such a caller is told "Minesweeper needs an ANSI
terminal." and sent back (`pf_en2`, `api_term` = 2).

## What there is to build on

- **The ANSI port** (`minesweeper.asm`, 1,000 lines): all game logic (bit maps, flood fill, win and lose, levels, store) is
  independent of the screen. It builds to **3,586 of 4,080 bytes**, so there are only about 490 bytes free in the one part.
- **The door's own PETSCII build** (`D:\GitHub\Minesweeper\MinesweeperCGFX.c` and `gameboard.seq`): the same game with a 40 column
  screen: row 0 has the title and the Moves and Mines counters, rows 1 to 17 hold a frame with the 38 x 15 board inside it (one column per
  square, so 38 squares plus two frame columns are exactly 40 columns), and the last row says `H=HELP  CURSOR  SPACE=REVEAL  Q=QUIT`.
  The door paints the frame from `gameboard.seq` and then only updates single squares.
- **40 column rows (2026-12-17):** a full 40 cell row double-spaces on a real Kernal screen (CCGMS), because the board adds cursor-left plus CR after the 40th byte. `mkmines.py` ends each full row with CR plus HOME and cursor-downs (`row_end`), and draws the last cell of row 23 alone.
- **What Wheel of Fortune already proved on this board** (see `Games/WheelOfFortune`): raw PETSCII cursor codes through `api_print`
  work; the upper case set (`$8E`, put back with `$0E` on exit); `api_show` shows `NAME.P40` or `NAME.P80` (the 80 column board draws
  the 40 column screen 20 columns in); the C-Net colour codes of `api_mci` are turned into PETSCII colours; `api_term` gives the
  columns in X; `mkmenu.py` / `mkgame.py` write the static screens; `RandomImages/tools/p40to80.py` has a small 40 x 25 PETSCII screen
  model that the tests can use.

## Design

### 1. One game, two screen layers

Keep the game code as it is and put the screen behind a few routines that `pf_enter` selects once (ANSI or PETSCII), the way
`welcome`/`menu` do in WOF: `draw_sq` (one square), `paint_board`, `show_mines`, `set_counters`, `msg` (a message line), the help and
leaderboard screens, `park_cursor`. The state block, bit maps, flood fill, mine levels, store and phases do not change. The terminal
type goes into the state block (`term`), and the 80 column offset (0 or 20) with it.

### 2. Screen (40 columns; 80 columns the same, 20 columns in)

| Row | Content |
| --- | --- |
| 0 | `MINESWEEPER!`, `MOVES: 000`, `MINES: 010` (as the door) |
| 1 to 17 | thin frame; board rows 2 to 16, one column per square, columns 1 to 38 |
| 19 | the key hint |
| 21 to 23 | messages (BOOM, Congratulations, Quit?, Play again?), cleared between uses |

Hidden square: a reverse space (blue or grey); revealed blank: a black space; a number: the digit in its own colour (1 light blue,
2 green, 3 light red, 4 purple, 5 orange, ...); a flag: a light-red `F` or the `$5E` arrow; a mine: `*`; the cursor: a reverse
highlight in white or yellow over whatever the square is. The static part (frame, title, hint) is a screen file `MINES.P40` and `MINES.P80`
written by a small tool (`mkmines.py`, in the style of `mkmenu.py`) and shown with `api_show`; the code then fills in the counters and
the squares. `$A0` is not blank in SyncTERM (lesson from WOF), so every blank is a reverse space or a plain space, never `$A0`.

### 3. Drawing cost

Moving to a square is `home`, then down, then right: up to 1 + 17 + 39 = 57 bytes. That is fine for a cursor move (two squares), but a
flood fill can open hundreds of squares at once. So PETSCII does **not** draw each opened square by itself: the reveal marks the rows it
touched in a 15 bit "dirty rows" word and, when it is done, repaints those rows (one positioning and 38 characters each, about 45 bytes,
at most 15 rows). The ANSI path stays as it is. `api_flush` after a cursor move stays (a held key must stop when it is let go).

### 4. Keys

- PETSCII cursor keys: up `$91`, down `$11`, left `$9D`, right `$1D` (the cursor wraps at the edges as in ANSI).
- `SPACE` and `RETURN` reveal, `F` flags, `H` help, `L` leaderboard, `Q` quit, `Y`/`N` at the questions.
- Letters arrive as `$41`-`$5A` (unshifted), `$C1`-`$DA` (shifted) or `$61`-`$7A` (ASCII-like terminals): fold all three to `$41`-`$5A`.
- **Conflict to fix first:** the ANSI code turns an arrow into `$C1`-`$C4` (`ora #$80` on `A`-`D`), which are exactly the shifted PETSCII
  letters A to D. The internal arrow codes move to values no key produces (`$01`-`$04`), for both terminals.

### 5. Size

PETSCII needs a goto that emits cursor keys, a PETSCII glyph table, the row repaint, 40 column texts for help, leaderboard and
messages (upper case source text that goes out in lower case for the upper case set (WOF's `lowr` is gone: it uses the mixed set now)), and the 80 column offset.
That is more than the 490 free bytes, so the game becomes two parts with `api_part`: the main part (game logic and the ANSI screens)
and a PETSCII part (drawing, texts, help, leaderboard), as Wheel of Fortune is built. Parts are 4,080 bytes at most, and a part may not
return into itself after the prompt's overlay replaced it, so the PETSCII part only draws and returns.

### 6. Texts

The funny messages stay ("BOOM! Your body parts are everywhere." and the yellow-bellied-coward quit question). The quit and again
questions go on row 21 to 23, centred as WOF's quit question is now. Help is the door's one page cut to 40 columns; the leaderboard is
the same three records.

### 7. Tests

`tests/minesim.py` already assembles the PFile and answers the service table. Add: `api_term` = 2 with 39 and 79 columns; key
mapping (cursor keys, shifted letters, RETURN); a PETSCII screen model (the `Screen` of `p40to80.py`) fed with what the PFile prints, to
check board positions, the counters, the dirty row repaint after a flood fill, the 80 column offset, and that `$A0` is never sent.
The ANSI tests must keep passing unchanged.

## Steps (each can be deployed alone)

1. **(a)** Move the arrow codes to `$01`-`$04`; fix the flag win check and add the safe first move; ANSI tests green (the expected-failure test now passes).
2. **(b)** `mkmines.py` and the static screens `MINES.P40` / `MINES.P80`; preview image like WOF's `MENU40.png`.
3. **(c)** The screen layer: `term` in the state, `pf_enter` accepts PETSCII, board painted once, cursor moves, reveal of one
   square (no flood fill yet), counters.
4. **(d)** Flood fill with the dirty rows repaint, flag, win and lose with the messages.
5. **(e)** Help, leaderboard, quit and again screens; the part split if (c) to (d) did not already force it.
6. **(f)** 80 columns (offset 20), and the test model for it.
7. **(g)** Real test by the owner on the board in PETSCII (SyncTERM C128 mode, then a real C64 with CCGMS if available); README
   ("Why ANSI only" becomes "ANSI and PETSCII"; the requirements section changes); release notes.

## Decisions (owner, 2026-12-16)

1. **Look:** a **new thin-line frame** like the Wheel of Fortune PETSCII board (not the door's `gameboard.seq`): thin lines, half
   blocks, no ornament. The title row and the key hint stay as planned.
2. **Keys:** cursor keys, `SPACE`/`RETURN` reveal, `F` flag, plus `W A S D` and `I J K M` for callers without cursor keys.
3. **80 columns:** in the first release (step f).
4. **Character set:** the upper case set only (`$8E`, back to `$0E` on exit). Note (2026-12-17): WOF moved to the mixed set for CCGMS; any PFile that sends `$8E` must send `$0E` when it leaves (Pac-Man now does), or the area prompt shows graphics.
5. **Known bugs:** both are fixed in this work: only revealed squares count toward the win (the expected-failure test is turned into a
   normal one), and the first reveal is never a mine (a mine under it moves to the first free square).
6. **ASCII callers:** still refused.

## Risks

- Speed: the flood fill is the only heavy case (hence the dirty rows). If a big open area still feels slow on the real board, repaint
  only the rows that changed and only the changed span.
- The two parts may need a second look at the state block (256 bytes: 216 are the bit maps, so about 40 free for `term`, the offset,
  the dirty rows and the PETSCII scratch).
- Not verified: how the board treats a PETSCII caller's raw `$8D` (shifted RETURN); the real C64 behaviour, only SyncTERM in C128 mode
  has been tried with WOF.
