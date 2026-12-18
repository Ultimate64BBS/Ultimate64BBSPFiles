; pacmandbg.asm - the ANSI build of Pac-Man with a debug line: the last six bytes it received (row 25). Not shipped.
;   64tass -b -C -B -I <sdk> -I build -o PACMAN.PF pacmandbg.asm
DBGK = 1
NOFLUSH = 0             ; 1: no api_flush after a key (an experiment)
PET = 0
WIDE = 0
        .include "pacgame.asm"
