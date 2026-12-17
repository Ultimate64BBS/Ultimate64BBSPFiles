; MSDEF.INC - the constants and the state block of Minesweeper, shared by minesweeper.asm and MINES1.asm
WIDTH   = 38
HEIGHT  = 15
SQS     = $FE

PH_PLAY  = 1
PH_ANY   = 2                    ; help or leaderboard: any key returns
PH_QUIT  = 3
PH_AGAIN = 4
PH_DONE  = 5
PH_LB    = 6                    ; the leaderboard is being drawn, a piece for each timer event: 6-10 when leaving, 11-15 when the L key asked for it

; the state (256 bytes per node)
cx      = PF_STATE+0
cy      = PF_STATE+1
moves   = PF_STATE+2            ; word
mines   = PF_STATE+4
phase   = PF_STATE+5
esc     = PF_STATE+6
ax      = PF_STATE+7            ; the square the helpers work on
ay      = PF_STATE+8
dcol    = PF_STATE+9
dsym    = PF_STATE+10
cnt     = PF_STATE+11
ix      = PF_STATE+12           ; the neighbour iterator
iy      = PF_STATE+13
ddx     = PF_STATE+14
ddy     = PF_STATE+15
sp      = PF_STATE+16           ; the flood fill stack (in PF_SCRATCH, 2 bytes an entry)
ovf     = PF_STATE+17
reck    = PF_STATE+18
bi      = PF_STATE+19
tcol    = PF_STATE+20           ; (ANSI drawing only)
akey    = PF_STATE+21           ; the arrow being handled (cnt is used by the drawing)
first   = PF_STATE+22           ; 1 until the first reveal of a board: that square is never a mine
term    = PF_STATE+23           ; 0 ANSI, 1 PETSCII 40 columns, 2 PETSCII 80 columns (the board stands 20 columns in)
hgt     = PF_STATE+24           ; the rows of the board: 15 (ANSI), 20 (PETSCII)
dirm    = PF_STATE+25           ; (PETSCII) the dirty rows 16-19
M_MINE  = PF_STATE+26           ; ANSI: three bit maps of 570 squares (72 bytes each). PETSCII: 760 squares (95 bytes), a mine map and a revealed map
M_REV   = M_MINE+72             ; (PETSCII: M_REV+23, see rvo; there are no flags, so M_FLG is not used and the maps may overlap it)
M_FLG   = M_REV+72
DRAW    = PF_STATE+$F3          ; 13 bytes: one square's string

; the PETSCII screen (MINES1.asm draws it): the ANSI temporaries bi, tcol and esc are free in PETSCII mode
dirl    = bi                    ; the rows (0-14) the next repaint draws: bit 0-7 in dirl, 8-14 in dirh
dirh    = tcol
showm   = esc                   ; 0, or the colour the mines are shown in at the end of a game
