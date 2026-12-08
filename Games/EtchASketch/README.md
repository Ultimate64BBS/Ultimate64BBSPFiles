# SKETCH (CNet-A-Sketch)

An Etch-A-Sketch for the Ultimate64 BBS, ANSI callers only: arrow keys draw, `E` erases, `Q` leaves.
A PFile port of Dotoran's CNet-A-Sketch v0.50 for C-Net Amiga (the frame, `ART/FRAME.ANS`, is his art, with the
save/load/play labels taken off). The save slots are not ported.

## Keys

| Key | What it does |
| --- | --- |
| Arrow keys (`ESC [ A` to `D`, or `ESC O A` to `D`) | move the pen and draw a line behind it (up, down, left, right) |
| `E` or `e` | erase the picture; the pen stays where it is and the next path starts there |
| `Q` or `q` | leave the PFile (the sign-off is printed) |

Other keys do nothing. A caller who is not on an ANSI terminal is told the PFile needs one, and it leaves at once.

## Build

In the Ultimate64BBS repo:

```powershell
python3 sdk/pfbuild.py SKETCH.ASM SKETCH --title "CNet-A-Sketch"
```

Or with 64tass directly: `64tass -b -C -B -I <Ultimate64BBS>/sdk -o SKETCH.PF SKETCH.ASM`.

Install: `LOCAL/MODULES/PFILES/SKETCH/` gets `SKETCH.PF`, `PFILE.INF` and `ART/FRAME.ANS`, and the menu gets the line
`SK 1 pfile SKETCH`.

## How the picture is kept

The canvas is 73 x 18 cells and the pen starts at row 8, column 35. A cell holds up to four lines (north, east,
south, west), which makes 1314 cells. A PFile has 256 bytes of state, not enough for the cells, so it keeps the
**path** instead:

- each move is 2 bits (0 north, 1 east, 2 south, 3 west), so 992 moves fit in the 248 bytes after the state header;
- move `i` is in byte `i / 4`, at shift `(i mod 4) * 2`;
- a cell's lines are found by replaying the path from the start: a cell gets the side a move leaves by, and the
  opposite side of the move that enters it.

Limits that follow from this:

- after 992 moves the path is full: the pen goes on moving and drawing, but the new moves are not recorded, so a
  crossing of the new moves is not merged into the picture;
- every cell drawn replays the whole path, so a long path makes each move slower.

## Tests

`tests/sketchsim.py` runs the PFile on the py65 6502 simulator. The service table (terminal type, printing, showing
the frame, single key mode, flush) is simulated in Python. It needs 64tass on the PATH, py65 (`pip install py65`),
and the SDK of the board repo: `$U64BBS_SDK`, or a sibling checkout `Ultimate64BBS/sdk`.

```powershell
python3 Games/EtchASketch/tests/sketchsim.py -v
```

What is checked (22 tests):

- the header: the `PF` magic, ABI 1, both entry points, and a part under 4096 bytes;
- a caller who is not on an ANSI terminal is sent away with no frame;
- the start: the pen at its place, the frame shown, single key mode;
- each arrow moves the pen and records its direction; the pen wraps at all four edges;
- plain letters, a stray `ESC`, and `A` to `D` without `ESC` do nothing; `ESC O` keys work too;
- the lines of every cell agree with a reference model that walks the same moves (300 random moves, sampled cells);
- the packing: the first moves' bits, and a count that carries from the low byte into the high byte;
- a full path (992 moves) is not written over;
- `E` clears all 248 history bytes, starts a new path at the pen, and the old lines are gone;
- `Q` and `q` leave.

The tests found a bug, now fixed in `SKETCH.ASM`: the erase loop cleared the history with `bpl`, which stops once X
reaches 128 (it only sees X below 128), so only two bytes were cleared. The old path's bits stayed, and a new move
ORed into them, which drew the wrong lines after an erase. The loop now ends on `cpx #$FF`.

The tests build against the board's SDK. The `u64bbs.inc` in this folder is an older copy of the SDK and is not used
by the build or the tests.

## Files

| File | What it is |
| --- | --- |
| `SKETCH.ASM` | the PFile (6502, assembled for `$E000`) |
| `tests/sketchsim.py` | the tests |
| `u64bbs.inc` | an older copy of the SDK's include file (not used; see above) |
