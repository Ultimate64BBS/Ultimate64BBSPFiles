; pacman.asm - Pac-Man for the Ultimate64 BBS: the ANSI, 80 column build (PACMAN.PF). The game itself is pacgame.asm.
;
;   Needs build/maze.inc and build/MAZE.ANS from scripts/mazedata.py (the art is not in this repository).
;   64tass -b -C -B -I <sdk> -I build -o PACMAN.PF pacman.asm
PET = 0
WIDE = 0
        .include "pacgame.asm"
