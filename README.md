# Ultimate64BBS PFiles

This repository holds **PFiles** for the [Ultimate64 BBS](https://github.com/Ultimate64BBS/Ultimate64BBS):
programs that run on a board as games, file areas, polls and doors. Each PFile is one folder with its own
README, tests and release. They are built with the PFile SDK that lives in the board repository.

PFiles are grouped in category folders: `Games/` for games and `Media/` for things that show pictures or play media
(a new category is a new top-level folder; see [Adding a PFile](#adding-a-pfile)).

## What is here

| PFile | Folder | What it is |
| --- | --- | --- |
| Minesweeper | [Games/Minesweeper/](Games/Minesweeper/README.md) | a 6502 port of the C-Net Minesweeper door, ANSI terminals only; tests, CI and releases |
| EtchASketch | [Games/EtchASketch/](Games/EtchASketch/README.md) | CNet-A-Sketch, a port of Dotoran's Etch-A-Sketch for ANSI and PETSCII terminals; simulator tests |
| Wheel of Fortune | [Games/WheelOfFortune/](Games/WheelOfFortune/README.md) | a port of Dotoran's Wheel of Fortune v6.80, in progress; the tools and the build are tested, the game logic is not yet |
| RandomImages | [Media/RandomImages/](Media/RandomImages/README.md) | RANDIMG: shows a random ANSI or PETSCII picture, never the same one twice until all were seen; 139 ANSI pictures; picture and list tests |

## PFiles and the SDK

A **PFile** is a program that runs on the board: a game, a file area, a poll, a door. It is 6502 assembly that a
sysop copies onto the board as one folder. The menu that lists them on the board is called **P-Files**; the
programs themselves are PFiles.

| Part | Where | What it is |
| --- | --- | --- |
| The board | [Ultimate64BBS](https://github.com/Ultimate64BBS/Ultimate64BBS) | the BBS itself: the program, the screens, the menus and the shipped PFiles |
| The PFile SDK | Ultimate64BBS, `sdk/` | the build and check tools (`pfbuild.py`, `pfcheck.py`) and `u64bbs.inc`. The contract is [docs/pfile-sdk.md](https://github.com/Ultimate64BBS/Ultimate64BBS/blob/main/docs/pfile-sdk.md) |
| Sample PFiles | Ultimate64BBS, `examples/` | small commented PFiles that teach the SDK: `hello.asm`, and `pfadm.asm` (the area editor, which the board ships as `PFADM`) |
| Shipped PFiles | Ultimate64BBS, `system/modules/pfiles/` | PFiles that come with the board |
| Other PFiles | this repository | PFiles by their authors, one folder each under a category (`Games/`, `Media/`) |

The **ABI** is the version of the SDK's service table that a PFile was written for. `PFILE.INF` in every package
states it. The board refuses a PFile whose ABI is newer than its own, and ABI 1 runs on every later board.

Samples in `examples/` show the SDK; PFiles in this repository are real programs that depend on it.

## Building a PFile from this repository

You need 64tass on your PATH, Python 3, and a copy of the board's
SDK. Point `U64BBS_SDK` at its `sdk/` folder; without it the scripts look for `../Ultimate64BBS/sdk`, a sibling
checkout.

```powershell
python3 Games/Minesweeper/tests/minesim.py -v        # run the PFile's tests (Minesweeper)
python3 scripts/release.py 1.0.0                    # build every PFile and pack release/<NAME>-1.0.0.zip
```

`scripts/release.py` lists the PFiles it builds in its `PFILES` table; add a new PFile there.

## Continuous integration and releases

- `.github/workflows/ci.yml` runs on every push to `main` and every pull request. It checks out the board's SDK, runs
  each PFile's tests, builds and packs the release, and keeps the zip as a build artifact.
- `.github/workflows/release.yml` runs when you push a version tag, for example `git tag v1.0.0 && git push origin v1.0.0`.
  The tests run first; a failure publishes nothing. Otherwise the zips and `SHA256SUMS.txt` go to a GitHub release.
  A tag with a `-` in it, such as `v1.0.0-rc1`, becomes a pre-release.
- If the board repository is private, the workflows need a token with read access stored as the secret `SDK_READ_TOKEN`.

## Adding a PFile

1. Pick the category folder (`Games/`, `Media/`, or a new one when neither fits) and make a folder in it named after
   the PFile (letters and digits, up to 8 characters), for example `Games/MYGAME/`.
2. Put the source in it, starting from a sample in the board's `examples/` folder, and keep `.include "u64bbs.inc"`
   working through `pfbuild.py`.
3. Write a `README.md` in the folder with: what it is, how to play, how to install (the `ITEM` line for an area's
   `.MEN` file), the design decisions, and the known issues. Follow [Games/Minesweeper/README.md](Games/Minesweeper/README.md).
4. Add tests. For the 6502 code, see `Games/Minesweeper/tests/minesim.py` for a simulator harness that needs only py65 and 64tass.
5. Add the PFile to the `PFILES` table in `scripts/release.py` and to the table at the top of this README.
6. Check the release on a board before tagging it. Test on every terminal type the PFile claims to support
   (ASCII, ANSI, PETSCII at 40 and 80 columns). The SDK document lists the checks.

## Licence

See [LICENSE](LICENSE).
