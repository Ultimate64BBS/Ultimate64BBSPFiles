# Wheel of Fortune (PFile port, in progress)

A port of **Wheel of Fortune v6.80 by Dotoran of Frontiers** (a C-Net 5 ARexx door) to a U64BBS PFile.
Dotoran has approved the quality of the port (confirmed by the owner, 2026-12-08). Publishing was held until then;
see [Material from the original](#material-from-the-original) for what the repo holds.

`PLAN.md` holds the plan, the decisions and the progress by step; `SPEC.md` holds the rules of the original, routine by
routine. `DOCS.TXT` and `BONUS.TXT` are the player's notes of the original.

## Status

The game runs on the board as a main part and seven parts (the progress by step is in `PLAN.md`):

| Part | What it is |
| --- | --- |
| `WOF.ASM` (main) | the menu, the keys, the shared puzzle, the status page; calls parts 1 to 7 with `api_part` |
| `WOF1.ASM` | the ANSI board (80 columns) |
| `WOF2.ASM` | the rules: spin, consonant, vowel, solve, free spin |
| `WOF3.ASM` | the records: the player, winners, hall of fame, millionaires, counters |
| `WOF4.ASM` | the main menu's keys and the lists (hall of fame, your stats, all scores, last winners) |
| `WOF5.ASM` | the bonus round |
| `WOF6.ASM` | the status page of the original's loader |
| `WOF7.ASM` | the lists: your stats, all scores, bonus puzzle winners, millionaires |

ANSI 80 columns is the main target. A 40 column PETSCII board (`GAME.P40`, `WOFP40.INC`) and an 80 column PETSCII
board (`GAME.P80`) are in progress; the PETSCII screens of the bonus round and the menu are not done. The CLUE
sub-puzzle, the game logs (V), user preferences (U), making a puzzle (M), head to head (2) and the "All Time Best"
list are not done (see `PLAN.md`).

## Files

| File | What it is |
| --- | --- |
| `WOF*.ASM`, `WOF*.INC` | the PFile: the main part and parts 1 to 7 (`WOFDEF.INC` holds the shared definitions) |
| `puzconv.py` | decodes `PuzData` (16,772 puzzles, reverse-ASCII coded, 90 byte records) into shards `P000.TXT` ... of 200 puzzles, each under 9,000 bytes (a PFile reads a whole text file with `api_read_own`; it cannot seek) |
| `mkart.py` | turns the original's ARexx-embedded board (`Game.IBM`, routine D19) and its graphics into ANSI files (`GAME.ANS`, `VANNA.ANS`, `PRIZE01.ANS` ...) |
| `ansipet.py` | turns ANSI art into PETSCII cells (for the 40 and 80 column PETSCII screens) and previews a grid as a PNG |
| `mkgame.py` | writes the PETSCII screens `GAME.P40`, `GAME.P80`, `TEASER.P40`, `TEASER.P80` (it uses `spike/mkmock.py` and `ansipet.py`) |
| `build.sh` | builds the eight PFile parts with the SDK of the board repo |
| `tests/test_tools.py` | the tests of the tools and of the build (see below) |
| `spike/` | the mock-ups and the spike of the board layout, before the real game |

## Build

The parts need the SDK of the board repo (`Ultimate64BBS/sdk`, found through `$U64BBS_SDK` or a sibling checkout):

```bash
bash build.sh                       # WOF.PF and WOF1.PF .. WOF7.PF into build/<NAME>/
```

Deploy: the `build/*/*.PF` files, `PFILE.INF` of each, `BONUS.TXT`, `DOCS.TXT`, `WOF.CFG`, the `art/` screens, the
`out/` screens and the puzzle shards `out/P*.TXT` go into `LOCAL/MODULES/PFILES/WOF/` on the board (the parts are
named `WOF1.PF` ...). The PFile is built to fit one part of 4,096 bytes, and the main part (`WOF.PF`) is 4,080 bytes.

Puzzle shards: `python3 puzconv.py PuzData out` (the input is the original's `PuzData`; the output is not kept in git,
see `.gitignore`).

## Tests

`tests/test_tools.py` has 28 tests, in four groups:

- **The converter** (`puzconv.py`, run as a program on a synthetic `PuzData`): the decoding, the category bar, the
  category fix, each skip reason, duplicates, the shards of 200, the 9,000 byte limit of a shard, and the count check.
- **The ANSI converter** (`ansipet.py`): the parse of colours and positions, the solid, half and blank cells, the
  nearest PETSCII colour, the window, and the PNG preview (skipped without Pillow).
- **The art maker** (`mkart.py`): the C-Net codes (colours, background, reverse, clear, newlines, cursor moves), an
  unknown code, the `tr`/`se` strings, and the source lines between two labels.
- **The build**: each of the eight parts builds with the SDK and is under 4,096 bytes (skipped without the SDK).

```bash
python3 -m unittest discover -s tests -v
```

The tests write only into temporary folders. They do not test the 6502 game itself: there is no simulator for it yet
(the Minesweeper and EtchASketch PFiles have one, `Games/Minesweeper/tests/minesim.py` and `Games/EtchASketch/tests/sketchsim.py`, built on py65).

## Material from the original

Dotoran has approved the port, so his puzzles, screens and player notes may stay in the repo. The tracked files
that come from his data are:

- `out/SKIPPED.TXT`: the puzzles that `puzconv.py` left out, with their text;
- `art/*.ANS` (`GAME.ANS`, `VANNA.ANS`, `BUSY.ANS`, `CLOSED.ANS`, `PRIZE01..20.ANS`) and `out/GAME.*`, `out/TEASER.*`:
  converted from his graphics and board;
- `DOCS.TXT`, `BONUS.TXT`, `out/DOCS.TXT`, `out/BONUS.TXT`: his player notes.

The shards `out/P*.TXT` are ignored by git and stay that way.

## Notes for working on it

- The board's SDK is the only include file to build against; the `u64bbs.inc` of a PFile folder is not used by the
  tests (a copy there can be older).
- Each part is built with `pfbuild.py`. The build test in `tests/test_tools.py` fails for a part of 4,096 bytes or more.
