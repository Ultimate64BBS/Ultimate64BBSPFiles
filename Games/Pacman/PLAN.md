# Pac-Man PFile: plan

Status: plan only, nothing built yet (2026-12-13). Decisions below are the owner's; open items need an answer
before the step that depends on them.

## Decisions

- **ANSI first**, 80 columns, one player at a time (door lock, `api_door`). PETSCII 40 columns comes later: a
  28-column maze fits it. ASCII callers get a "needs ANSI" line.
- **Screen: compact box-line maze, fits 80x25.** The spike (2026-12-13) tried true half-blocks first and
  dropped them: walls became fat slabs and dots chunky dashes. What works: every corridor row stays one text row
  (dots as `·`), each wall band shrinks to one row of double-line box characters, two columns per cell. The maze is
  54 columns by 21 rows with its frame, so there is room for a score line above and the lives line below.
  `scripts/compact.py` builds it from the art; `scripts/maze.py` has the cell extractor and the half-block mockups.
- **Maze art: Philippe Majerus' maze** (`Pac-Man.ans`, www.phm.lu) is the base, for this board only. Keep his credit
  on the title screen. Ask him before the PFile is published or put in a release zip.
- **Project folder:** `D:\GitHub\Ultimate64BBSPFiles\Games\Pacman`, built with the SDK in `Ultimate64BBS/sdk`
  (same layout as Minesweeper: `pacman.asm`, `tests/`, `README.md`; add it to the `PFILES` table in
  `scripts/release.py` and the README table when it builds).
- Pac-Man is Bandai Namco's. This is a tribute for the owner's board; do not list it in a public release before
  that is decided (the same rule as for Wheel of Fortune).

## How it plays on this board

A PFile cannot loop or wait, so the game is event driven:

- `api_mode 1` gives single keys: arrows (or `WASD`/`IJKL`) set the wanted direction, `Q` quits, `P` pauses.
- `api_after` is the game clock. Each tick (`pf_input` with A=0, Y=$FF) moves Pac-Man and the four ghosts one
  step, redraws what changed and arms the next tick. Tick length is the speed: about 10 jiffies on level 1,
  shorter on later levels.
- `api_flush` after reading a key, so a held arrow does not queue up a backlog.
- Output budget is 400 bytes per event. A moved sprite is a cursor position, colour and character, about 12
  bytes, so five sprites with erase and draw (about 150 bytes) fit. The maze is drawn once at the start.

## State (`PF_STATE`, 256 bytes per node)

Pac-Man x, y, direction, wanted direction. Four ghosts with x, y, direction, mode and a timer. A dot bitmap of
about 31 bytes (244 dots), score (BCD), lives, level, scatter/chase timer, frightened timer, fruit timer. It fits
with room to spare. Nothing lives in the code area.

## Maze data

The walls are a bitmap of 14 x 31 cells, mirrored to 28 x 31 (about 55 bytes), plus the tunnel row, the ghost
house and the dot and pellet positions. `scripts/maze.py` extracts it from `Pac-Man.ans`, so the art stays the
source. The rendered maze text (half-block) is generated from the same bitmap, not stored twice.

## Code layout

Main part `PACMAN.PF` (4,080 byte limit): events, input, movement, rendering. Ghost AI (the four targeting
rules, scatter and chase, frightened, eaten) goes in `PACMAN1.PF` if the main part gets tight. A third part for
the title, game over and high score screens if needed. Decide the split once the sizes are known.

## High scores and door

Store records 0..9 hold the top ten (handle, score, level) in 32-byte records. The door flag is set when a game
starts and cleared when it ends; a second caller is told the door is in use.

## Steps

1. **Look spike (done 2026-12-13).** The compact layout above, with the walls outlined by joining neighbouring
   border characters (`scripts/compact.py`). Walls, tunnel, ghost house and door come out clean; single-row bars have
   no end caps. Next: turn it into the PFile's maze data.
2. **Maze data (done 2026-12-13).** `scripts/mazedata.py Pac-Man.ans` writes `build/maze.inc` (pass and dot bitmaps,
   4 bytes per row, 26 x 19 cells, 202 dots, 4 pellets, start, house, door, tunnel), `build/MAZE.ANS` (the static maze
   for `api_show`) and `build/maze.txt`. `tests/test_maze.py` checks round trip, reachability, no dead ends, symmetry,
   tunnel and the 80x25 fit; it needs `PACMAN_ANS` and skips without it. `build/` is not in git (the art stays out).
3. **Simulator (done 2026-12-13).** `tests/pacsim.py` runs `pacman.asm` on py65 with the service table in Python and an
   80x25 ANSI screen model, so tests look at the picture the caller sees. `tick()` fires the `api_after` event. 29 tests:
   header and size, non-ANSI and busy door, start, the picture, keys (arrows, WASD, IJKL, Q), movement, corner turning,
   dots and pellets, tunnel, the last dot, output budget per event (start 400, tick 40-80 bytes) and screen against state
   after a random run. Two deliberate bugs (tunnel check, arrow decode) were caught, so the tests bite.
4. **The game (done 2026-12-13).** `pacman.asm` is 3,464 bytes of 4,080 (one part): Pac-Man, dots, pellets, score,
   tunnel, three lives, READY!, GAME OVER, pause (P), four ghosts with the arcade targets (Blinky chases, Pinky four
   ahead, Inky from Blinky's vector, Clyde runs home inside eight cells), scatter and chase on the level 1 schedule with
   the turn round at each switch, no turning back, up-left-down-right tie break, release from the house by dots eaten
   (0, 10, 25) one at a time, ghosts a little slower than Pac-Man and slower in the tunnel. Power pellets: ghosts turn
   round and run (blue, random, every other tick, flashing at the end, the schedule waits), 200/400/800/1600 for eating
   them, eyes (twice as fast, harmless) go home through the door and come out again. Levels: the pace (12 to 8
   jiffies a tick) and the fright time (30 to 3 ticks) change with the level up to 8; the maze is drawn again with all
   its dots. Fruit after 50 and 120 dots at Pac-Man's start cell, 45 ticks, eight kinds scoring 100 to 5,000. An extra
   life at 10,000 (five lives at most). 79 tests in `pacsim.py`; 23 deliberate bugs were caught.
5. **Not built from the arcade:** Blinky speeding up near the end of a level, the fruit's score popup, the ghosts'
   per-level scatter schedule, the freeze when a ghost is eaten, a death animation. Add if the board test says so.
6. **Screens and scores:** title with his credit, game over, high score table, door lock, `api_origin` greeting.
7. **Real board test** with SyncTERM, then a PETSCII 40 column layout.

## Open items

- Does the terminal at 80x25 leave a row for the status line below the maze? (Half-block maze is 16 rows plus two
  or three of header and footer, so yes on paper; confirm in the spike.)
- Tick rate that feels right over telnet, set from a real test.
- Whether the arrow keys arrive as ANSI sequences (`ESC [ A`) in single key mode or the board folds them to one
  byte; read `docs/pfile-sdk.md` and Minesweeper's input code before step 4.

## Easter eggs (owner, 2026-12-13)
Two keys are not listed on any screen or in the help: `!` leaves one dot on a dotless maze (`MAZED.ANS`) two cells from the start, to see a level end; `@` sets the lives back to three. Keep them out of the title screen and the manual.

## Done since: death animation, chomping, leaderboard, PETSCII
- Death animation (9 frames), two-character chomping Pac-Man with V shapes for up and down, top ten in PACMAN1.PF (kept in the PFile's store).
- **PETSCII (40 columns), 2026-12-13.** The same source (`pacgame.asm`) builds twice: `pacman.asm` (PET = 0, ANSI, PACMAN.PF) and `pacman2.asm` (PET = 1, PACMAN2.PF).
  PACMAN.PF on `api_term` 2 starts part 2 with `api_part` (function 0), sets `ps_pet` and forwards every key (function 1, byte in Y) and timer event (function 2).
  One character to a cell (screen column 8 + x, row 4 + y), walls with the C64 line characters (`scripts/petmaze.py` makes `MAZE.P40`, `MAZED.P40`),
  Pac-Man a ball that blinks to a ring, ghosts spades (red, light red, cyan, orange; blue or white when frightened; eyes a ring), the cursor moves relative
  to where `goto` last left it (`ps_pr`, `ps_pc`; reset at the start of every event). No title or table in PETSCII yet: the game starts at once, the score is recorded.
  Tests: `tests/petsim.py` (27 tests, a 40x25 screen model that flags wraps and scrolls, and checks every cell against the state after each tick).
- Open: ghost glyph (spade, club or ring), the ball/ring blink, PETSCII leaderboard display, 80 column PETSCII.

## PETSCII version (part 2, PACMAN2.PF) — done
- Same game source (`pacgame.asm`, `PET = 1`), 18x10 maze with 2x2 character sprites, top and bottom bar, output batched into one api_print per event.
- Own high score table (store records 16..25, separate from the ANSI 0..9), drawn by PACMAN1.PF function 3; shown before and after the game.
- 80 columns (C128 mode): the 40 column picture is centred (`ps_co` = 20; `MAZE.P80`/`MAZED.P80`). `api_term` returns columns minus one.
- Lesson: PF_SCRATCH is 256 bytes and the board's command tables follow at $B600; output buffers must never run past it (tests: petsim Wide).
- Tests: `python3 tests/petsim.py` (45), `python3 tests/pacsim.py` (100).
- Wide maze for 80 columns: PACMAN3.PF (`pacman3.asm`, `WIDE = 1`), 30 x 10 cells, `MAZEW.P80`/`MAZEWD.P80`, made by `scripts/petmaze2.py`; PACMAN.PF tries part 3 first and falls back to part 2 (`ps_pet` holds the part number). `PETWIDE=1 python3 tests/petsim.py` tests it.

