; pacman2.asm - part 2 of Pac-Man: the whole game for 40 column PETSCII callers (the same source as PACMAN.PF, PET = 1).
; PACMAN.PF hands every event of a PETSCII caller to it with api_part.
;   64tass -b -C -B -I <sdk> -I build -o PACMAN2.PF pacman2.asm
DBGK = 0               ; 1: pacmandbg.asm (the last key bytes on row 25)
NOFLUSH = 0             ; 1: no api_flush after a key (an experiment)
PET = 1
WIDE = 0
        .include "pacgame.asm"
