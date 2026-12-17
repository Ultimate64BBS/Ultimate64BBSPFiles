# SKETCH (CNet-A-Sketch)

An Etch-A-Sketch for the Ultimate64 BBS for ANSI and PETSCII callers: arrow keys draw, `E` erases, `Q` leaves.
A PFile port of Dotoran's CNet-A-Sketch v0.50 for C-Net Amiga (the frame, `ART/FRAME.ANS`, is his art, with the
save/load/play labels taken off). The save slots are not ported.

## Keys

| Key | What it does |
| --- | --- |
| Arrow keys (ANSI: `ESC [ A` to `D`, or `ESC O A` to `D`; PETSCII: the cursor keys, `$91 $11 $9D $1D`) | move the pen and draw a line behind it (up, down, left, right) |
| `E` or `e` | erase the picture; the pen stays where it is and the next path starts there |
| `Q` or `q` | leave the PFile (the sign-off is printed) |

Other keys do nothing. A caller on a plain ASCII terminal is told the PFile needs ANSI or PETSCII, and it leaves at once.

## PETSCII

`api_term` tells the PFile the width of a PETSCII caller's screen, and it picks the size (`v_pet`: 0 ANSI, 1 PETSCII 40, 2 PETSCII 80):

| Caller | Canvas | Pen starts | Frame |
| --- | --- | --- | --- |
| ANSI | 73 x 18 | row 8, column 35 | `ART/FRAME.ANS` |
| PETSCII, 40 columns | 35 x 17 | row 8, column 17 | `ART/FRAME.P40` |
| PETSCII, 80 columns (a C128, SyncTERM's C128 mode) | 75 x 18 | row 9, column 37 | `ART/FRAME.P80` |

`art/mkframe_p40.py` writes both PETSCII frames (red frame, title centred, the two wheels at the bottom). Every frame row is 39 or
79 characters and a carriage return, so it does not matter whether the screen wraps at exactly its width. The instructions under
the frame and the sign-off are centred on the frame with cursor-right codes. The pen is yellow (a yellow block on an empty cell),
the trail white, lines are the PETSCII graphics (corners, tees, cross). PETSCII has no cursor addressing, so every move starts
with home and reaches each cell with cursor codes (the program tracks where the cursor is: `cr`, `cc`), and ends with the
cursor on the pen. The terminal is asked at every event, so nothing about it is kept in the 256 byte state: the path model is
the same (992 moves).

## Build

In the Ultimate64BBS repo:

```powershell
python3 sdk/pfbuild.py SKETCH.ASM SKETCH --title "CNet-A-Sketch"
```

Or with 64tass directly: `64tass -b -C -B -I <Ultimate64BBS>/sdk -o SKETCH.PF SKETCH.ASM`.

Install: `LOCAL/MODULES/PFILES/SKETCH/` gets `SKETCH.PF`, `PFILE.INF`, `ART/FRAME.ANS`, `ART/FRAME.P40` and `ART/FRAME.P80`, and the menu gets the line
`SK 1 pfile SKETCH`.

## The wheels

The two knobs are wheels: each is two cells showing a half block that turns a quarter at every move of its knob (left knob:
right arrow clockwise, left arrow back; right knob: down arrow clockwise, up arrow back). The cells show the halves k and k+2 of
the sequence left, top, right, bottom: ANSI `DD DF DE DC` (black on grey, in the middle of the frame's knob), PETSCII `$A1`
left half and `$A2` lower half, with reverse for the other two. The angles are 2 bits each in the state byte `S_KNOB`, so a
wheel keeps its angle between moves; an erase puts both back at 0. A line under the frame says what the keys do.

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

What is checked (48 tests, the PETSCII ones twice: 40 and 80 columns):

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
- PETSCII: the start (pen at 8, 17, no ESC byte, output begins with home), the four cursor keys, the wrap on the 35 x 17 canvas, `Q`/`E` in the letter cases `$41 $C1 $61`, other bytes do nothing, the lines against the reference model, and a small PETSCII screen that is fed everything the PFile prints (cursor codes, colour, reverse): after 250 moves the picture, the pen and the cursor parked on the pen are the model's; the wheels' angles after 60 random moves, on both terminals, and back at 0 after an erase, and no event's output is over the 237 byte buffer.

The tests found a bug, now fixed in `SKETCH.ASM`: the erase loop cleared the history with `bpl`, which stops once X
reaches 128 (it only sees X below 128), so only two bytes were cleared. The old path's bits stayed, and a new move
ORed into them, which drew the wrong lines after an erase. The loop now ends on `cpx #$FF`.

The tests build against the board's SDK. The `u64bbs.inc` in this folder is an older copy of the SDK and is not used
by the build or the tests.

## Files

| File | What it is |
| --- | --- |
| `SKETCH.ASM` | the PFile (6502, assembled for `$E000`) |
| `art/FRAME.ANS`, `art/FRAME.P40`, `art/FRAME.P80`, `art/mkframe_p40.py` | the frames (the PETSCII ones and the script that writes them) |
| `tests/sketchsim.py` | the tests |
| `u64bbs.inc` | an older copy of the SDK's include file (not used; see above) |
