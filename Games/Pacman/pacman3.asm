; pacman3.asm - part 3 of Pac-Man: the game for 80 column PETSCII callers (a C128): a wide maze, 30 x 10 cells
; (the same source as PACMAN.PF and PACMAN2.PF, PET = 1, WIDE = 1). PACMAN.PF uses it when the caller has 80 columns and
; falls back to part 2 (the small maze in the middle) when there is no part 3.
;   64tass -b -C -B -I <sdk> -I build -o PACMAN3.PF pacman3.asm
DBGK = 0               ; 1: pacmandbg.asm (the last key bytes on row 25)
NOFLUSH = 0             ; 1: no api_flush after a key (an experiment)
PET = 1
WIDE = 1
        .include "pacgame.asm"
