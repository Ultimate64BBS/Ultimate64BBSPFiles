# RandomImages (RANDIMG)

A PFile that shows a random ANSI picture and never the same one twice until all of them have been seen (C-Net's
`RandomImage`), with the 139 pictures it ships with. Y or Return shows another, N leaves. ANSI callers get the `.ANS`
pictures, PETSCII callers the `.P40` ones (`PETS.LST`); ASCII callers are not shown anything. It is eye candy for the
logon, not a game: it keeps no score and no records, only the list of pictures a caller has seen in this call.

## Files

| Path | What it is |
| --- | --- |
| `RANDIMG.ASM` | the PFile (ABI 1); built by `scripts/release.py` with the board's SDK |
| `art/ansi/` | the `.ans` pictures, the source of truth: names up to 12 characters, at most 9216 bytes each |
| `art/ansi.lst` | the list of the ANSI pictures to ship, one name per line, in order; `+NAME` marks a picture that uses row 24 itself |
| `art/petscii/` | the `.P40` PETSCII pictures (40 columns) and their centered `.P80` versions |
| `art/petscii.lst` | the list of the PETSCII pictures to ship |
| `tools/mkindex.py` | copies the pictures named in a list to the install folder and writes the index (`PICS.LST` from `ansi.lst`, `PETS.LST` from `petscii.lst`) |
| `tools/p40to80.py` | `python3 Media/RandomImages/tools/p40to80.py` makes the `.P80` versions that are missing |
| `tools/deploy.py` | uploads an unpacked release to the board over FTP |
| `tests/test_pictures.py` | checks that every picture is accepted by the build and that the lists fit the PFile |

## Build

From the root of this repository (needs 64tass, Python 3 and the board's SDK, see the top README):

```
python3 scripts/release.py 1.0.0        # -> release/RANDIMG-1.0.0.zip
python3 -m unittest discover -s Media/RandomImages/tests -v
```

The zip holds one folder, `RANDIMG/`: `RANDIMG.PF`, `PFILE.INF`, `PICS.LST`, `PETS.LST`, `README.md`, the pictures in
`IMAGES/` and the PETSCII pictures in `PETSCII/`. A picture that is too big or has a bad name fails the release.

## Install

`RANDIMG/` goes to `LOCAL/MODULES/PFILES/RANDIMG/` on the board (`/flash/U64BBS/LOCAL/MODULES/PFILES/RANDIMG/` on a
C64 Ultimate). Names are upper case on the device.

1. **FTP** (the Ultimate's FTP server on): unzip the release, then
   `python3 Media/RandomImages/tools/deploy.py --src <unzipped>/RANDIMG --host c64u [--password SECRET]`
2. **c64bridge** (MCP): `c64_deploy` with `localPath` = the unzipped `RANDIMG`, `remotePath` =
   `/flash/U64BBS/LOCAL/MODULES/PFILES/RANDIMG`, `uppercase` true.
3. **By hand**: unzip into `LOCAL/MODULES/PFILES/` with the file browser, a USB stick or a PC.

Then tell the board about the PFile and restart it (or press F5 on its console). A PFile is known by a line in a menu:

```
RI 1 pfile RANDIMG
```

(in `LOCAL/MODULES/MAIN/MAIN.MEN`, or with the PFADM area editor: `A`, folder `RANDIMG`).

### Show it after logon

In `LOCAL/MODULES/LOGON/WELCOME.ASC`, the C-Net `sys.welcome` question works as it is, with the name of this PFile:

```
^Yc6Check out some ^Qk1}ANSI ^Qk0}^YceArt^Yc6 (^Ycay^Yc6/^YcbN^Yc6)? ^Ycf^Yg0^Yn1
^Qt70 #Y}^Qje 1}
^Qja 2}
^Q1}^Q#0 RANDIMG}^Q2}
```

(`^Y` is byte 25 and `^Q` byte 17.) The Golden Temple BBS repo has a complete `WELCOME.ASC`.

## Add a picture

Copy `NAME.ans` into `art/ansi/` (up to 12 characters, a DOS Ctrl-Z at the end is dropped) and add `NAME` (or `+NAME`) to
`art/ansi.lst`; for a PETSCII picture, `NAME.P40` and `NAME.P80` into `art/petscii/` and `NAME` to `art/petscii.lst`. Run the
tests, build, deploy. A picture that is not in its list is not shipped, and the tests say so; the PFile does not change. Each list (`PICS.LST`, `PETS.LST`)
holds 176 pictures at most.

## How it works

`RANDIMG.PF` reads `PICS.LST` from its own folder (`api_read_own`), picks a random name that is not in a 176-bit
"seen" map kept in its state block, clears the screen and shows `NAME.ANS` from the `IMAGES` folder (`api_show`, which
also looks in the PFile's own folder when there is no `IMAGES`). When every picture was shown the map is cleared. It
needs board services 21 to 23 (`api_files`, `api_read_own`, `api_show`), so use an Ultimate64BBS of build 416 or newer
(`IMAGES` needs it; the services alone, 411).

## Known issues

- The release ships both `.P40` and `.P80` files; the PFile itself names only `.P40` (the board picks `.P80` for an
  80 column caller). Not re-checked after the move.
- This PFile was moved here from its own repository (`RandomImages`); its history is there.
