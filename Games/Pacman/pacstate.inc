; pacstate.inc - the state block (PF_STATE) of Pac-Man, shared by pacman.asm and its part pacman1.asm
; ---- state (PF_STATE, 256 bytes per node) -----------------------------------------------------------------
ps_x      = PF_STATE+0      ; Pac-Man's cell
ps_y      = PF_STATE+1
ps_dir    = PF_STATE+2      ; 0 up, 1 right, 2 down, 3 left
ps_want   = PF_STATE+3      ; the direction the player asked for
ps_esc    = PF_STATE+4      ; arrow key parser: 0 none, 1 after ESC, 2 after ESC [
ps_score  = PF_STATE+5      ; 16 bit
ps_dots   = PF_STATE+7      ; dots left
ps_ox     = PF_STATE+8      ; where Pac-Man was (to erase, and to see a swap with a ghost)
ps_oy     = PF_STATE+9
ps_lives  = PF_STATE+10
ps_nx     = PF_STATE+11     ; the cell being tested
ps_ny     = PF_STATE+12
ps_gr     = PF_STATE+13     ; goto row and column
ps_gc     = PF_STATE+14
ps_map    = PF_STATE+16     ; the dots that are still there: 4 bytes a row, like mz_dots (76 bytes)
ps_ticks  = PF_STATE+92     ; ticks since the start
ps_mode   = PF_STATE+93     ; 0 scatter, 1 chase
ps_mt     = PF_STATE+94     ; ticks left in this phase
ps_ph     = PF_STATE+95     ; phase 0..7 of the schedule (even: scatter, odd: chase)
ps_wait   = PF_STATE+96     ; ticks to stand still (READY!, GAME OVER)
ps_over   = PF_STATE+97     ; 1: the game is over, leave when the wait ends
ps_rel    = PF_STATE+98     ; ticks until the next ghost may leave the house
ps_i      = PF_STATE+99     ; the ghost being handled
ps_tx     = PF_STATE+100    ; its target
ps_ty     = PF_STATE+101
ps_cx     = PF_STATE+102    ; the cell a step starts from
ps_cy     = PF_STATE+103
ps_bl     = PF_STATE+104    ; best distance so far (16 bit); also a string pointer while drawing
ps_bh     = PF_STATE+105
ps_bd     = PF_STATE+106    ; best direction
ps_k      = PF_STATE+107
ps_rv     = PF_STATE+108    ; the reverse of the ghost's direction (not allowed)
ps_rx     = PF_STATE+109    ; the cell being redrawn
ps_ry     = PF_STATE+110
ps_n      = PF_STATE+111
gx        = PF_STATE+112    ; the four ghosts (Blinky, Pinky, Inky, Clyde): x, y, direction, state, old x, old y
gy        = PF_STATE+116
gdir      = PF_STATE+120
gst       = PF_STATE+124    ; 0 in the house, 1 leaving it, 2 out
gox       = PF_STATE+128
goy       = PF_STATE+132
ps_fr     = PF_STATE+136    ; ticks of frightened mode left
ps_ec     = PF_STATE+137    ; ghosts eaten on this pellet (0..3)
ps_lvl    = PF_STATE+138    ; the level, from 1
ps_pz     = PF_STATE+139    ; 1: paused
ps_nl     = PF_STATE+140    ; 1: the level is cleared, the next one starts when the wait ends
ps_ft     = PF_STATE+141    ; ticks the fruit stays
ps_xl     = PF_STATE+142    ; 1: the extra life has been given
ps_rvf    = PF_STATE+143    ; ghosts (bit per ghost) that must turn round on their next move
ps_dy     = PF_STATE+144    ; the death animation: 0 none, else the frame (1..10)
ps_ti     = PF_STATE+145    ; 0 playing, 1 the start screen (the table), 2 the end screen
ps_dc     = PF_STATE+146    ; chunks of the table drawn so far (4 = done: keys count)
ps_rk     = PF_STATE+147    ; the new score's place in the table, 1..10 (0: none)
ps_pet    = PF_STATE+148    ; 1: a PETSCII caller: every event goes to PACMAN2.PF
ps_rc     = PF_STATE+149    ; PETSCII: how many cursor codes are left to send
ps_pr     = PF_STATE+150    ; PETSCII: the row the cursor is on (0: not known)
ps_pc     = PF_STATE+151    ; PETSCII: the column
ps_oc     = PF_STATE+152    ; PETSCII: bytes waiting in the output buffer (PF_SCRATCH)
ps_k2     = PF_STATE+153    ; PETSCII: an index kept across a call
ps_sl     = PF_STATE+154    ; PETSCII: the next string of a sprite
ps_sh     = PF_STATE+155
ps_co     = PF_STATE+156    ; PETSCII: columns to the right of the 40 column picture (20 on an 80 column screen, else 0)
ps_g2     = PF_STATE+157    ; PETSCII: the screen column of the last goto
ps_t1     = PF_STATE+159    ; scratch
ps_t2     = PF_STATE+160
ps_t3     = PF_STATE+161
ps_wk     = PF_STATE+162    ; the waka sound: which half comes next (0 wa, 1 ka)
ps_ls     = PF_STATE+170    ; the score at the last sound (2 bytes)
ps_cols   = PF_STATE+158    ; the caller's columns (40 or 80), for the start of the game

; PETSCII: the codes that put the cursor on row, column (1-based) from the top left
pgoto   .macro row, col
        .byte $13
        .if WIDE                ; (compact: $FD n = n times down, $FE n = n times right: o_print writes them out)
        .if \row>1
        .byte $FD, \row-1
        .endif
        .if \col>1
        .byte $FE, \col-1
        .endif
        .else
        .rept \row-1
        .byte $11
        .next
        .rept \col-1
        .byte $1D
        .next
        .endif
.endm
