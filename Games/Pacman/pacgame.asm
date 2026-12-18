; pacgame.asm - the game of Pac-Man (included by pacman.asm with PET = 0 and by pacman2.asm with PET = 1).
; Pac-Man for the Ultimate64 BBS (ANSI, 80 columns; with PET = 1 the PETSCII build, 40 columns).
; Pac-Man, the maze, dots and pellets, four ghosts (scatter and chase, the arcade targets), lives.
; Power pellets (frightened ghosts, 200/400/800/1600, eyes that go home), levels that get faster, fruit,
; an extra life at 10,000, pause (P). Not yet: title screen and high scores.
;
;   Needs build/maze.inc and build/MAZE.ANS from scripts/mazedata.py (the art is not in this repository).
;   64tass -b -C -B -I <sdk> -I build -o PACMAN.PF pacman.asm
;
; The game clock is api_after: every tick (pf_input with A = 0, Y = $FF) moves Pac-Man one cell, then the ghosts,
; and arms the next tick. Keys arrive in between (api_mode 1): arrows, W A S D, I J K L; Q leaves. Everything that
; has to survive an event lives in PF_STATE.
        .enc "none"
        .include "u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input

        .include "pacstate.inc"

; the cursor is not where goto thinks it is (PETSCII only)
unk     .macro
        .if PET
        lda #0
        sta ps_pr
        .endif
.endm

DELAY     = 12              ; jiffies per tick
        .if PET
GHOST     = $D5             ; (only a marker: a ghost is the sprite s_gh, its eyes s_ey)
EYES      = $D7
LVLROW    = 25
WS        = 14*WIDE         ; (the wide maze: texts that sit over the middle or the right move by this)
LVLCOL    = 34+2*WS         ; where the fruit of the level is drawn, bottom right (row 25)
FR1       = MZ_FR1          ; dots eaten when the fruit comes, the first and the second time
FR2       = MZ_FR2
        .else
GHOST     = 'A'
EYES      = 'o'
LVLROW    = 24
LVLCOL    = 66
FR1       = 50
FR2       = 120
        .endif
LEFT      = 3
READY     = 15              ; ticks of READY! after a start or a death
SCATTER1  = 35              ; ticks of the first scatter phase

        .if PET
; a part of PACMAN.PF: A = the function (0 start, 1 a key in Y, 2 the timer), Y = the byte
pf_enter:
        cmp #1
        beq _pk
        cmp #2
        beq _pt
        jsr game_enter
        jmp _out
_pk     lda #0
        sta ps_pr
        tya
        ldy #0
        jsr key
        jmp _out
_pt     lda #0
        sta ps_pr
        jsr tick
_out    php                     ; what the event printed goes out in one piece
        pha
        jsr o_flush
        pla
        plp
        rts

pf_input:
        clc
        lda #PF_LEAVE
        rts

game_enter:
        ldx #0
        lda #0
_clr    sta PF_STATE,x
        inx
        bne _clr
        sty ps_cols             ; Y = the caller's columns less one (79 on 80, 39 on 40)
        .if !WIDE
        cpy #60                 ; on 80 the 40 column picture goes to the middle
        bcc _40
        lda #20
        sta ps_co
_40     .endif
        lda #2                  ; single keys that are read while the game clock runs
        jsr api_mode
        jmp begin
        .else
pf_enter:
        jsr api_term
        cmp #1
        beq game_enter
        cmp #2
        beq _pet
        lda #<s_need
        ldy #>s_need
        jsr o_print
        lda #PF_LEAVE
        clc
        rts
_pet    txa                     ; a PETSCII caller: the table first (as for ANSI), then the game, which is PACMAN2.PF
        pha
        jsr game_enter
        pla
        sta ps_cols
        ldx #0
        cmp #60
        bcc _c40
        ldx #20                 ; (80 columns: the 40 column picture goes to the middle)
_c40    stx ps_co
        lda #1
        sta ps_pet
        lda #PF_STAY
        clc
        rts

; PETSCII: any key on the table: PACMAN2.PF starts the game (it clears the state: the flag is set again here)
petbegin:
        ldy ps_cols
        cpy #60
        bcc _two
        lda #3                  ; 80 columns: part 3 (the wide maze), or part 2 (the small one in the middle)
        pha                     ; (the part number is kept on the stack: the board puts this image back from its
        ldx #0                  ; own copy after the call, so nothing written in the code would survive)
        jsr api_part
        bcc _got
        pla
        ldy ps_cols
_two    lda #2
        pha
        ldx #0
        jsr api_part
        bcc _got
        pla
        lda #PF_LEAVE
        clc
        rts
_got    tax
        pla
        sta ps_pet              ; the part that has the game (the table does not need it)
        txa
        clc
        rts

game_enter:
        ldx #0
        lda #0
_clr    sta PF_STATE,x
        inx
        bne _clr
        lda #2                  ; single keys that are read while the game clock runs
        jsr api_mode
        lda #1                  ; first the table of high scores (PACMAN1.PF, drawn a piece per timer event)
        sta ps_ti
        lda #2
        jsr api_after
        jmp key._stay
        .endif

; a key was pressed on the start screen: the game begins (or he leaves)
begin:  lda #2                  ; one player at a time
        jsr api_door
        bcc _mine
        lda #<s_busy
        ldy #>s_busy
        jsr o_print
        lda #PF_LEAVE
        clc
        rts
_mine   lda #0
        sta ps_ti
        ldx #4*MZ_H-1
_cp     lda mz_dots,x
        sta ps_map,x
        dex
        bpl _cp
        lda #MZ_DOTS
        sta ps_dots
        lda #3
        sta ps_lives
        lda #1
        sta ps_lvl
        jsr reset_actors
        lda #<s_cls
        ldy #>s_cls
        jsr o_print
        lda #<s_maze
        ldy #>s_maze
        jsr o_show
        #unk
        lda #<s_head
        ldy #>s_head
        jsr o_print
        jsr draw_score
        jsr draw_lives
        jsr draw_level
        jsr draw_actors
        jsr ready
        .if !PET
        ldx #2                  ; the intro tune (PACMAN1.PF, function 2: only if the caller may have music; it lengthens READY)
        jsr snd1
        .endif
        jsr arm
        jmp key._stay           ; (A = PF_STAY, clc, rts: shared, the main part is full)

        .if !PET
pf_input:
        ldx ps_pet
        beq _in
        ldx ps_ti
        beq _fwd                ; PETSCII, in the game
_in     cpy #$FF
        bne key
        cmp #0
        bne key
        jmp tick
_fwd    cpy #$FF                ; a PETSCII caller: the event goes to part 2
        bne _fk
        cmp #0
        bne _fk
        ldx #2
        ldy #0
        beq _go
_fk     tay
        ldx #1
_go     lda ps_pet              ; (the part that has the game)
        jsr api_part
        bcs _gone
        cmp #PF_LEAVE           ; the game is over: the table
        bne _ok
        ldx #0                  ; (the game cleared the state: the table is in the middle on 80 columns)
        ldy ps_cols
        cpy #60
        bcc _t40
        ldx #20
_t40    stx ps_co
        lda #2
        sta ps_ti
        lda #0
        sta ps_dc
        lda #2
        jsr api_after
        lda #PF_STAY
_ok     clc
        rts
_gone   lda #PF_LEAVE
        clc
        rts
        .endif

; ---- keys -------------------------------------------------------------------------------------------------
        .if DBGK                ; debug build (pacmandbg.asm): the last six bytes the game received, in hex, on row 25
ps_kl   = PF_STATE+164
dbg_key:
        ldx #0
_dk     lda ps_kl+1,x
        sta ps_kl,x
        inx
        cpx #5
        bne _dk
        tsx                     ; the byte was pushed by key
        lda $0103,x
        sta ps_kl+5
        lda #<s_dbg
        ldy #>s_dbg
        jsr o_print
        lda #0
        sta ps_t1
_dp     ldx ps_t1
        lda ps_kl,x
        pha
        lsr
        lsr
        lsr
        lsr
        jsr dbg_hex
        pla
        and #15
        jsr dbg_hex
        lda #' '
        jsr o_putc
        inc ps_t1
        lda ps_t1
        cmp #6
        bne _dp
        rts
dbg_hex cmp #10
        bcc _dh
        adc #6
_dh     adc #'0'
        jmp o_putc
s_dbg   .text 27, "[22H", 0
        .endif
key:
        .if DBGK
        pha
        jsr dbg_key
        pla
        .endif
        .if !PET
        ldx ps_ti
        beq _k0
        jmp title_key
        .endif
_k0     cmp #27                 ; an arrow is ESC [ A-D; a flush can drop its first bytes, so the [ starts it by itself too
        bne _nesc
        lda #1
        bne _sx
_nesc   cmp #'['
        beq _br
        cmp #'O'                ; ESC O A-D: the cursor keys in application mode (SyncTERM after ESC [ ? 1 h)
        bne _nbr
        ldy ps_esc
        dey
        bne _nbr
_br     lda #2
_sx     sta ps_esc
        bne _stay
_nbr    ldy ps_esc
        ldx #0
        stx ps_esc
        cpy #2
        bne _plain
_final  sec
        sbc #'A'                ; A B C D = up down right left
        cmp #4
        bcs _stay
        tax
        lda arrowdir,x
        jmp _pg1
_plain
        .if PET
        ldx #3
_pa     cmp petkeys,x           ; the cursor keys: up, right, down, left
        beq _pg
        dex
        bpl _pa
        .endif
        and #$DF
        cmp #'Q'
        beq _quit
        .if !DBGK
        cmp #'P'
        beq _pause
        .endif
        ldx #7
_find   cmp keytab,x
        beq _got
        dex
        bpl _find
        jmp _stay
_got    txa
        and #3
_pg1    sta ps_want
        .if !NOFLUSH
        jsr api_flush           ; like Minesweeper: a held key repeats faster than the board runs, so the rest of the queue is dropped
        .endif
        jsr early
_stay   lda #PF_STAY
        clc
        rts
        .if PET
_pg     txa
        jmp _pg1
        .endif
_quit   jsr record
        jsr leave
        lda #PF_LEAVE
        clc
        rts
        .if !DBGK
_pause  lda ps_pz
        eor #1
        sta ps_pz
        beq _unp
        lda #<s_paused
        ldy #>s_paused
        jsr o_print
        jmp _stay
_unp    jsr pnr
        jmp _stay
        .endif

; a key that turns him: if the new way is open now, the next tick comes at once instead of up to a tick later (the wire adds to that wait)
early:  lda ps_pz              ; (not while paused, dying or waiting: those ticks count)
        ora ps_dy
        ora ps_wait
        bne _er
        lda ps_want
        cmp ps_dir
        beq _er
        ldx ps_x
        stx ps_cx
        ldx ps_y
        stx ps_cy
        jsr step
        bcs _er
        lda #1
        jmp api_after
_er     rts

leave:  lda #0
        jsr api_door
        .if PET
        rts                     ; (the table follows)
        .else
        lda ps_pet              ; (a PETSCII caller has no ANSI goodbye)
        bne _p
        lda #<s_bye
        ldy #>s_bye
        jmp o_print
_p      lda #<s_mixed           ; the game and its table play in the upper case set: the mixed case set again for the board's prompt
        ldy #>s_mixed
        jmp api_print
        .endif

        .if !PET
; ---- the table of high scores (PACMAN1.PF) -----------------------------------------------------------------
; a key on the start or end screen: nothing while the table is still being drawn
title_key:
        ldx ps_dc
        cpx #4
        bcc _w
        ldx ps_ti
        cpx #2
        beq _l                  ; the end screen: any key leaves
        and #$DF
        cmp #'Q'
        beq _l
        jmp title_go
_l      jsr leave
        lda #PF_LEAVE
        clc
        rts
_w      lda #PF_STAY
        clc
        rts

; the timer while the table is drawn: one chunk (of four) per event
title_tick:
        lda ps_dc
        cmp #4
        bcs _tw
        tay
        ldx #1
        lda ps_pet
        beq _a
        ldx #3                  ; PETSCII: its own screen, function 3
_a      lda #1
        jsr api_part
        bcs _nopart             ; no PACMAN1.PF on the board: straight to the game
        inc ps_dc
        lda ps_dc
        cmp #4
        bcs _tw
        lda #2
        jsr api_after
_tw      lda #PF_STAY
        clc
        rts
_nopart lda #4
        sta ps_dc
        lda ps_ti
        cmp #1
        bne _tw
        jmp title_go

title_go:
        lda ps_pet
        bne petbegin
        jmp begin

        .endif

; the score of this game into the table (nothing for a score of 0)
record: lda ps_score
        ora ps_score+1
        beq _n
        .if PET
        jsr o_flush             ; (the table's part uses the scratch page too)
        .endif
        lda #1
        ldx #0
        ldy #0
        jsr api_part
_n      rts

; ---- one tick ---------------------------------------------------------------------------------------------
tick:
        .if !PET
        lda ps_ti
        beq _t0
        jmp title_tick
        .endif
_t0     lda ps_pz
        bne _rearm
        lda ps_dy
        beq _nd
        jsr dying
        jmp _rearm
_nd     lda ps_wait
        beq _go
        dec ps_wait
        bne _rearm
        lda ps_over
        bne _bye
        lda ps_nl
        beq _clr
        jsr next_level
        jmp _rearm
_bye    jsr record              ; the score goes into the table, and the table is shown
        .if PET
        jsr leave
        lda #PF_LEAVE
        clc
        rts
        .endif
        lda #2
        sta ps_ti
        lda #0
        sta ps_dc
        lda #2
        jsr api_after
        jmp key._stay
_clr    jsr pnr
        jmp _rearm
_go     inc ps_ticks
        .if !PET
        jsr snd                 ; the siren of the ghosts (the same call as the score's)
        .endif
        lda ps_ft               ; the fruit goes away
        beq _nofruit
        dec ps_ft
        bne _nofruit
        ldx #MZ_PAC_X
        lda #MZ_PAC_Y
        jsr redraw_cell
_nofruit
        lda ps_x
        sta ps_ox
        lda ps_y
        sta ps_oy
        lda ps_want
        jsr try_move
        bcs _late
_wok    lda ps_want
        sta ps_dir
        jmp _moved
_late   lda ps_want             ; a turn that came a cell late (the wire and the tick take a few tenths of a second): if the way was open
        cmp ps_dir              ; one cell back, he cuts the corner: back a cell, then the turn
        beq _cur
        lda ps_dir
        eor #2
        jsr try_move
        bcs _cur
        lda ps_want
        jsr try_move
        bcc _wok
        lda ps_dir              ; (a wall: forward again to where he was)
        jsr try_move
_cur    lda ps_dir
        jsr try_move
        bcs _ghosts
_moved  jsr eat
        lda ps_ox
        ldx ps_oy
        jsr erase_old
        jsr draw_pac
        lda ps_ft
        beq _nf
        lda ps_x
        cmp #MZ_PAC_X
        bne _nf
        lda ps_y
        cmp #MZ_PAC_Y
        bne _nf
        jsr eat_fruit
_nf     lda ps_dots
        bne _hit1
        lda #<s_win
        ldy #>s_win
        jsr o_print
        lda #1
        sta ps_nl
        lda #20
        sta ps_wait
        jmp _rearm
_hit1   jsr hit_check
        bcc _ghosts
        jsr die
        jmp _rearm
_ghosts jsr mode_tick
        lda ps_ticks            ; the ghosts rest every eighth tick: a little slower than Pac-Man
        and #7
        cmp #7
        beq _rearm
        jsr ghost_phase
        jsr hit_check
        bcc _rearm
        jsr die
_rearm  jsr api_flush           ; keys queued up while the board was busy are stale: the held key sends more
        lda #0
        sta ps_esc
        jsr arm
        jmp key._stay

; arm the next tick: the level sets the pace
arm:    jsr lidx
        lda delays,x
        jmp api_after

; X = the level 1..8 as 0..7 (level 8 goes on from there)
lidx:   lda ps_lvl
        cmp #8
        bcc _s
        lda #8
_s      tax
        dex
        rts

; a cleared level: the dots come back, the next level starts
next_level:
        lda #0
        sta ps_nl
        sta ps_ft
        inc ps_lvl
        ldx #4*MZ_H-1
_cp     lda mz_dots,x
        sta ps_map,x
        dex
        bpl _cp
        lda #MZ_DOTS
        sta ps_dots
        lda #<s_maze
        ldy #>s_maze
        jsr o_show
        jsr pnr
        #unk
        jsr reset_actors
        jsr draw_actors
        jsr draw_level
        jmp ready

; the scatter / chase schedule (arcade level 1, in ticks of 0.2 s); it waits while the ghosts are frightened
mode_tick:
        lda ps_fr
        beq _norm
        dec ps_fr
        beq _end
        lda ps_fr
        cmp #11
        bcs _x
        jmp redraw_out          ; the last two seconds: the ghosts flash
_x      rts
_end    ldx #3                  ; frightened no more
_e      lda gst,x
        cmp #3
        bne _n
        lda #2
        sta gst,x
_n      dex
        bpl _e
        jmp redraw_out
_norm   lda ps_ph
        cmp #7
        beq _done
        dec ps_mt
        bne _done
        inc ps_ph
        ldx ps_ph
        lda sched,x
        sta ps_mt
        txa
        and #1
        sta ps_mode
        lda #15                 ; every ghost turns round
        sta ps_rvf
_done   rts

; ---- Pac-Man's step ---------------------------------------------------------------------------------------
; A = direction. Moves Pac-Man one cell when that cell is open (C=0), else C=1 and nothing changes.
try_move:
        pha
        lda ps_x
        sta ps_cx
        lda ps_y
        sta ps_cy
        pla
        jsr step
        bcs _no
        lda ps_nx
        sta ps_x
        lda ps_ny
        sta ps_y
        clc
        rts
_no     sec
        rts

; A = direction: the cell next to (ps_cx, ps_cy) in ps_nx, ps_ny (the tunnel row wraps round). C=1: a wall.
step:   tax
        lda ps_cx
        clc
        adc dx,x
        sta ps_nx
        lda ps_cy
        clc
        adc dy,x
        sta ps_ny
        cmp #MZ_TUNNEL_Y
        bne _chk
        lda ps_nx
        cmp #$FF
        bne _r
        lda #MZ_W-1
        sta ps_nx
        bne _chk
_r      cmp #MZ_W
        bne _chk
        lda #0
        sta ps_nx
_chk    lda ps_ny
        cmp #MZ_H
        bcs _no
        lda ps_nx
        cmp #MZ_W
        bcs _no
        jsr cellbit
        and mz_pass,x
        beq _no
        clc
        rts
_no     sec
        rts

; the bit of cell (ps_nx, ps_ny): X = byte index in a 4 bytes a row bitmap, A = mask
cellbit:
        lda ps_ny
        asl
        asl
        sta $FB
        lda ps_nx
        lsr
        lsr
        lsr
        clc
        adc $FB
        tax
        lda ps_nx
        and #7
        tay
        lda masks,y
        rts

; C=1 when (ps_nx, ps_ny) is one of the four pellets
is_pellet:
        ldy #6
_l      lda mz_pellets,y
        cmp ps_nx
        bne _n
        lda mz_pellets+1,y
        cmp ps_ny
        bne _n
        sec
        rts
_n      dey
        dey
        bpl _l
        clc
        rts

; PACMAN1.PF: function 5 (the sounds: what was eaten, the siren) from snd, any other function from snd1 (X)
snd:    ldx #5
snd1:   lda #1
        jmp api_part

; clear the READY! (shared: the main part is full)
pnr:    lda #<s_noready
        ldy #>s_noready
        jmp o_print

; Pac-Man is on (ps_nx, ps_ny): eat what is there
eat:    jsr cellbit
        sta $FD
        and ps_map,x
        beq _none
        lda ps_map,x
        eor $FD
        sta ps_map,x
        dec ps_dots
        jsr fruit_check
        jsr is_pellet
        lda #10
        bcc _add
        lda #50
_add    clc
        adc ps_score
        sta ps_score
        bcc _ns
        inc ps_score+1
_ns     jsr is_pellet
        bcc _plain
        jsr fright_on
_plain  jmp draw_score
_none   rts

; ---- the ghosts -------------------------------------------------------------------------------------------
; Pac-Man and the ghosts: a frightened one that is on him is eaten, an ordinary one catches him (C=1).
; Eyes and ghosts in the house are harmless.
hit_check:
        lda #0
        sta ps_i
_l      ldx ps_i
        lda gst,x
        cmp #2
        bcc _n
        cmp #4
        bcs _n
        lda gx,x
        cmp ps_x
        bne _n
        lda gy,x
        cmp ps_y
        bne _n
        lda gst,x
        cmp #3
        bne _dead
        jsr eat_ghost
_n      inc ps_i
        lda ps_i
        cmp #4
        bne _l
        clc
        rts
_dead   sec
        rts

; ghost ps_i is eaten: 200, 400, 800, 1600 for the ghosts of one pellet; it goes home as eyes
eat_ghost:
        ldx ps_i
        lda #4
        sta gst,x
        ldy ps_ec
        lda pts_lo,y
        clc
        adc ps_score
        sta ps_score
        lda pts_hi,y
        adc ps_score+1
        sta ps_score+1
        lda ps_ec
        cmp #3
        beq _top
        inc ps_ec
_top    jsr draw_score
        jmp draw_pac            ; (the ghost was drawn on top of him)

; a pellet: the ghosts that are out turn round and run
fright_on:
        jsr lidx
        lda frt,x
        sta ps_fr
        lda #0
        sta ps_ec
        ldx #3
_l      lda gst,x
        cmp #2
        bne _n
        lda #3
        sta gst,x
        lda gdir,x
        eor #2
        sta gdir,x
_n      dex
        bpl _l
        jmp redraw_out

; draw every ghost that is out (after its colour changed)
redraw_out:
        lda #0
        sta ps_i
_l      ldx ps_i
        lda gst,x
        cmp #2
        bcc _n
        jsr draw_ghost
_n      inc ps_i
        lda ps_i
        cmp #4
        bne _l
        rts

; one move of every ghost
ghost_phase:
        lda ps_rel              ; one ghost leaves the house at a time
        beq _try
        dec ps_rel
        jmp _move
_try    lda #MZ_DOTS
        sec
        sbc ps_dots             ; dots eaten so far
        sta $FB
        ldx #1
_r1     lda gst,x
        bne _rn
        lda $FB
        cmp thr,x
        bcc _rn
        lda #1
        sta gst,x
        lda #8
        sta ps_rel
        bne _move
_rn     inx
        cpx #4
        bne _r1
_move   ldx #0
        stx ps_i
_gl     ldx ps_i
        lda gst,x
        beq _next
        cmp #1
        beq _lv
        cmp #5
        beq _en
        cmp #4
        beq _ey
        lda gy,x                ; slower in the tunnel
        cmp #MZ_TUNNEL_Y
        bne _nt
        lda gx,x
        cmp #5
        bcc _slow
        cmp #MZ_W-5
        bcc _nt
_slow   lda ps_ticks
        and #1
        bne _next
_nt     lda gst,x
        cmp #3
        beq _fr
        jsr ai_move
        jmp _drawm
_ey     jsr ai_move             ; eyes go home twice as fast
        jsr move_draw
        jsr arrive
        ldx ps_i
        lda gst,x
        cmp #4
        bne _next
        jsr ai_move
        jmp _drawm
_lv     jsr leave_move
        jmp _drawm
_en     jsr enter_move
        jmp _drawm
_fr     lda ps_ticks            ; frightened ghosts move every other tick
        and #1
        bne _next
        jsr fright_move
_drawm  jsr move_draw
        jsr arrive
_next   inc ps_i
        lda ps_i
        cmp #4
        bne _gl
        rts

; a ghost in the house walks to the door column and up to the corridor above it
leave_move:
        ldx ps_i
        lda gx,x
        sta gox,x
        lda gy,x
        sta goy,x
        lda gx,x
        cmp #MZ_DOOR_X0
        beq _up
        bcc _r
        dec gx,x
        rts
_r      inc gx,x
        rts
_up     dec gy,x
        lda gy,x
        cmp #MZ_DOOR_Y-1
        bne _d
        lda #2
        ldy ps_fr
        beq _s
        lda #3
_s      sta gst,x
        lda #LEFT
        sta gdir,x
_d      rts

; eyes at the cell above the door go in
arrive: ldx ps_i
        lda gst,x
        cmp #4
        bne _d
        lda gx,x
        cmp #MZ_DOOR_X0
        bne _d
        lda gy,x
        cmp #MZ_DOOR_Y-1
        bne _d
        lda #5
        sta gst,x
_d      rts

; ... down through the door into the house, where they wait to be let out again
enter_move:
        ldx ps_i
        lda gx,x
        sta gox,x
        lda gy,x
        sta goy,x
        inc gy,x
        lda gy,x
        cmp #MZ_DOOR_Y+1
        bne _d
        lda #0
        sta gst,x
        sta gdir,x
_d      rts

; a frightened ghost takes a random open way, not back
fright_move:
        ldx ps_i
        lda gx,x
        sta gox,x
        sta ps_cx
        lda gy,x
        sta goy,x
        sta ps_cy
        lda gdir,x
        eor #2
        sta ps_rv
        jsr api_rand
        and #3
        sta ps_k
        lda #4
        sta ps_n
_lp     lda ps_k
        and #3
        cmp ps_rv
        beq _nx
        sta ps_bd
        jsr step
        bcc _go
_nx     inc ps_k
        dec ps_n
        bne _lp
        lda ps_rv               ; (a dead end: turn back)
        sta ps_bd
        jsr step
_go     ldx ps_i
        lda ps_bd
        sta gdir,x
        lda ps_nx
        sta gx,x
        lda ps_ny
        sta gy,x
        rts

; a ghost that is out: pick the next cell by its target (or turn round, when the mode has just changed)
ai_move:
        ldx ps_i
        lda gx,x
        sta gox,x
        lda gy,x
        sta goy,x
        lda ps_rvf
        and bits,x
        beq _norm
        eor ps_rvf
        sta ps_rvf
        lda gst,x
        cmp #2
        bne _norm
        lda gx,x
        sta ps_cx
        lda gy,x
        sta ps_cy
        lda gdir,x
        eor #2
        sta ps_bd
        jsr step
        bcs _norm
        lda ps_bd
        jmp _set
_norm   jsr target
        jsr choose
_set    ldx ps_i
        sta gdir,x
        lda ps_nx
        sta gx,x
        lda ps_ny
        sta gy,x
        rts

; the target cell of ghost ps_i in ps_tx, ps_ty
target: ldx ps_i
        lda gst,x
        cmp #4
        bne _norm
        lda #MZ_DOOR_X0
        sta ps_tx
        lda #MZ_DOOR_Y-1
        sta ps_ty
        rts
_norm   lda ps_mode
        beq _scat
        ldx ps_i
        beq _pac                ; Blinky goes for Pac-Man
        cpx #1
        beq _pinky
        cpx #2
        beq _inky
        lda gx,x                ; Clyde: Pac-Man when further than 8 cells, else his corner
        sta ps_nx
        lda gy,x
        sta ps_ny
        lda ps_x
        sta ps_tx
        lda ps_y
        sta ps_ty
        jsr dist2
        lda $FC
        bne _pac
        lda $FB
        cmp #64
        bcs _pac
_scat   ldx ps_i
        lda scx,x
        sta ps_tx
        lda scy,x
        sta ps_ty
        rts
_pac    lda ps_x
        sta ps_tx
        lda ps_y
        sta ps_ty
        rts
_pinky  lda #4                  ; four cells ahead of Pac-Man
        jmp ahead
_inky   lda #2                  ; twice the way from Blinky to the cell two ahead of Pac-Man
        jsr ahead
        lda ps_tx
        asl
        sec
        sbc gx
        bcs _a
        lda #0
_a      cmp #MZ_W
        bcc _b
        lda #MZ_W-1
_b      sta ps_tx
        lda ps_ty
        asl
        sec
        sbc gy
        bcs _c
        lda #0
_c      cmp #MZ_H
        bcc _d
        lda #MZ_H-1
_d      sta ps_ty
        rts

; A cells ahead of Pac-Man in the way he faces, kept inside the maze: ps_tx, ps_ty
ahead:  sta ps_n
        lda ps_x
        sta ps_tx
        lda ps_y
        sta ps_ty
_al     ldy ps_dir
        lda ps_tx
        clc
        adc dx,y
        cmp #$FF
        bne _x1
        lda #0
_x1     cmp #MZ_W
        bcc _x2
        lda #MZ_W-1
_x2     sta ps_tx
        lda ps_ty
        clc
        adc dy,y
        cmp #$FF
        bne _y1
        lda #0
_y1     cmp #MZ_H
        bcc _y2
        lda #MZ_H-1
_y2     sta ps_ty
        dec ps_n
        bne _al
        rts

; squared distance from (ps_nx, ps_ny) to (ps_tx, ps_ty) in $FB (low), $FC (high)
dist2:  lda ps_nx
        sec
        sbc ps_tx
        bcs _p1
        eor #$FF
        clc
        adc #1
_p1     tax
        lda sqlo,x
        sta $FB
        lda sqhi,x
        sta $FC
        lda ps_ny
        sec
        sbc ps_ty
        bcs _p2
        eor #$FF
        clc
        adc #1
_p2     tax
        lda sqlo,x
        clc
        adc $FB
        sta $FB
        lda sqhi,x
        adc $FC
        sta $FC
        rts

; the direction ghost ps_i takes: of the open ways (not back the way it came) the one that ends nearest its
; target, up before left before down before right. A = the direction, ps_nx and ps_ny = the cell
choose: ldx ps_i
        lda gx,x
        sta ps_cx
        lda gy,x
        sta ps_cy
        lda gdir,x
        eor #2
        sta ps_rv
        lda #$FF
        sta ps_bl
        sta ps_bh
        sta ps_bd
        lda #0
        sta ps_k
_lp     ldy ps_k
        lda order,y
        cmp ps_rv
        beq _skip
        sta ps_n
        jsr step
        bcs _skip
        jsr dist2
        lda $FC
        cmp ps_bh
        bcc _better
        bne _skip
        lda $FB
        cmp ps_bl
        bcs _skip
_better lda $FB
        sta ps_bl
        lda $FC
        sta ps_bh
        lda ps_n
        sta ps_bd
_skip   inc ps_k
        lda ps_k
        cmp #4
        bne _lp
        lda ps_bd
        cmp #$FF
        bne _ok
        lda ps_rv               ; (a dead end: turn back)
        sta ps_bd
_ok     lda ps_bd
        jsr step
        lda ps_bd
        rts

; ---- losing a life ----------------------------------------------------------------------------------------
die:    dec ps_lives
        lda #0                  ; the ghosts vanish; Pac-Man stays where he was caught
        sta ps_i
_e      ldx ps_i
        lda gy,x
        pha
        lda gx,x
        tax
        pla
        jsr redraw_cell
        inc ps_i
        lda ps_i
        cmp #4
        bne _e
        lda #1
        sta ps_dy
        .if !PET
        ldx #4                  ; the death tune (PACMAN1.PF, function 4: only if the caller may have music); A = 1 is the part
        jmp api_part
        .else
        rts
        .endif

; one frame of the death animation per tick: he flashes, spins smaller, bursts and fades out; then the next life
dying:  ldx ps_dy
        dex
        cpx #9
        beq _end
        stx ps_k
        .if PET
        ldx ps_x
        lda ps_y
        jsr cell_goto
        ldx ps_k
        lda dsl,x
        ldy dsh,x
        jsr spr
        .else
        lda dattr,x
        jsr sgr
        ldx ps_x
        lda ps_y
        jsr cell_goto
        ldx ps_k
        lda dglyph,x
        jsr o_putc
        ldx ps_k
        lda dglyph2,x
        jsr o_putc
        .endif
        inc ps_dy
        rts
_end    lda #0
        sta ps_dy
        lda ps_y
        ldx ps_x
        jsr redraw_cell
        lda ps_lives
        bne _again
        lda #<s_over
        ldy #>s_over
        jmp finish
_again  jsr reset_actors
        jsr draw_actors
        jsr draw_lives
        jmp ready

        .if !PET
; A = the colour or attribute number: ESC [ n m
sgr:    pha
        lda #27
        jsr o_putc
        lda #'['
        jsr o_putc
        pla
        ldy #0
        jsr o_num
        lda #'m'
        jmp o_putc

dglyph  .byte '(', '(', $5C, $5C, 39, '*', '+', 'x', $FA
dglyph2 .byte ')', ')', '/', '/', 39, '*', '+', 'x', ' '
dattr   .byte 97, 93, 93, 33, 33, 91, 91, 31, 90

        .endif

; the end of a game: AY = the message; the caller leaves when the wait is over
finish: jsr o_print
        lda #1
        sta ps_over
        lda #20
        sta ps_wait
        rts

ready:  lda #<s_ready
        ldy #>s_ready
        jsr o_print
        lda #READY
        sta ps_wait
        rts

; Pac-Man, the ghosts and the schedule back to the start
reset_actors:
        lda #MZ_PAC_X
        sta ps_x
        lda #MZ_PAC_Y
        sta ps_y
        lda #LEFT
        sta ps_dir
        sta ps_want
        ldx #3
_g      lda gsx,x
        sta gx,x
        lda gsy,x
        sta gy,x
        lda gsd,x
        sta gdir,x
        lda gss,x
        sta gst,x
        dex
        bpl _g
        lda #0
        sta ps_mode
        sta ps_ph
        sta ps_rel
        sta ps_fr
        sta ps_ec
        sta ps_rvf
        lda #SCATTER1
        sta ps_mt
        rts

; ---- drawing ---------------------------------------------------------------------------------------------
        .if PET
; A = screen row, X = screen column (1-based): the cursor codes that take the cursor there. From where it is when that is
; known (ps_pr), else from the top left. Every glyph drawn after a goto is one character wide.
goto:   sta ps_gr
        stx ps_gc
        txa                     ; (the column on the screen: 20 more on an 80 column one)
        clc
        adc ps_co
        sta ps_g2
        lda ps_pr
        bne _rel
        lda #$13
        jsr o_putc
        lda #1
        sta ps_pr
        sta ps_pc
_rel    lda ps_gr
        sec
        sbc ps_pr
        beq _cols
        bcs _dn
        eor #$FF
        adc #1
        tax
        lda #$91
        bne _rr
_dn     tax
        lda #$11
_rr     jsr rep
_cols   lda ps_g2
        sec
        sbc ps_pc
        beq _done
        bcs _rt
        eor #$FF
        adc #1
        tax
        lda #$9D
        bne _cr
_rt     tax
        lda #$1D
_cr     jsr rep
_done   lda ps_gr
        sta ps_pr
        lda ps_g2
        clc
        adc #1
        sta ps_pc
        rts

; A = a code, X = how many times
rep:    stx ps_rc
_r      jsr o_putc
        dec ps_rc
        bne _r
        rts

; A = cell row, X = cell column: the top left character of the cell (a cell is 2 x 2 characters)
cell_goto:
        asl
        clc
        adc #MZ_SCR_ROW+1
        pha
        txa
        asl
        clc
        adc #MZ_SCR_COL+1
        tax
        pla
        jmp goto

; AY = a sprite: the strings of its two rows, each two characters wide (the colour code is in the string), the cursor
; is at the cell's top left (cell_goto)
spr:    jsr o_print
        tya                     ; the next string follows the zero
        sec
        adc ZPS
        sta ps_sl
        lda ZPS+1
        adc #0
        sta ps_sh
        inc ps_pc               ; two characters were printed
        lda ps_gr
        clc
        adc #1
        ldx ps_gc
        jsr goto
        lda ps_sl
        ldy ps_sh
        jsr o_print
        inc ps_pc
        rts

        .else
; A = screen row, X = screen column
goto:   sta ps_gr
        stx ps_gc
        lda #27
        jsr o_putc
        lda #'['
        jsr o_putc
        lda ps_gr
        ldy #0
        jsr o_num
        lda #';'
        jsr o_putc
        lda ps_gc
        ldy #0
        jsr o_num
        lda #'H'
        jmp o_putc

; A = cell row, X = cell column
cell_goto:
        clc
        adc #MZ_SCR_ROW+1
        pha
        txa
        asl
        clc
        adc #MZ_SCR_COL+1
        tax
        pla
        jmp goto

        .endif

; put back what belongs in a cell: a dot, a pellet or nothing. A = cell row, X = cell column
redraw_cell:
        stx ps_rx
        stx ps_nx
        sta ps_ry
        sta ps_ny
        jsr cellbit
        and ps_map,x
        beq _blank
        jsr is_pellet
        bcs _p
        lda #<s_dot
        ldy #>s_dot
        bne _go
_p      lda #<s_pel
        ldy #>s_pel
        bne _go
_blank  lda ps_ft               ; the fruit stays when something passes over its cell
        beq _door
        lda ps_rx
        cmp #MZ_PAC_X
        bne _door
        lda ps_ry
        cmp #MZ_PAC_Y
        bne _door
        ldx ps_rx
        lda ps_ry
        jsr cell_goto
        jmp fruit_here
_door   lda ps_ry               ; the door of the house is drawn in the cell's first character
        cmp #MZ_DOOR_Y
        bne _bl
        lda ps_rx
        cmp #MZ_DOOR_X0
        bcc _bl
        cmp #MZ_DOOR_X1+1
        bcs _bl
        lda #<s_door
        ldy #>s_door
        bne _go
_bl     lda #<s_blank
        ldy #>s_blank
_go     sta ps_bl
        sty ps_bh
        ldx ps_rx
        lda ps_ry
        jsr cell_goto
        lda ps_bl
        ldy ps_bh
        .if PET
        jmp spr
        .else
        jmp o_print
        .endif

; A = the cell column, X = the cell row of where Pac-Man was
erase_old:
        stx ps_ry
        tax
        lda ps_ry
        jmp redraw_cell

draw_pac:
        .if PET
        ldx ps_x
        lda ps_y
        jsr cell_goto
        lda ps_ticks            ; chomping: his half shows the way he faces on one tick, the whole of him on the next
        and #1
        beq _o
        ldx #4
        bne _s
_o      ldx ps_dir
_s      lda pacl,x
        ldy pach,x
        jmp spr

        .else
        lda #<s_pac
        ldy #>s_pac
        jsr o_print
        ldx ps_x
        lda ps_y
        jsr cell_goto
        lda ps_ticks            ; chomping: the mouth opens the way he faces on one tick, shuts on the next
        and #1
        bne _shut
        ldx ps_dir
        lda pac2,x
        pha
        lda pac1,x
        jmp _two
_shut   lda #')'
        pha
        lda #'('
_two    jsr o_putc
        pla
        jmp o_putc

; his two characters (a cell is two wide): up "\/", down "/\", right "(<", left ">)", shut "()"
pac1    .byte $5C, '(', '/', '>'
pac2    .byte '/', '<', $5C, ')'

        .endif

draw_ghost:
        ldx ps_i
        lda #GHOST
        sta ps_n
        lda gst,x
        cmp #3
        beq _fr
        cmp #4
        bcs _eyes
        lda gcolo,x
        ldy gcohi,x
        jmp _pr
_fr     lda ps_fr               ; blue; white and blue in turn for the last two seconds
        cmp #11
        bcs _blue
        and #1
        beq _blue
        lda #<s_fwhite
        ldy #>s_fwhite
        jmp _pr
_blue   lda #<s_fblue
        ldy #>s_fblue
        jmp _pr
_eyes   lda #EYES
        sta ps_n
        lda #<s_eyes
        ldy #>s_eyes
_pr     jsr o_print
        ldx ps_i
        lda gy,x
        pha
        lda gx,x
        tax
        pla
        jsr cell_goto
        .if PET
        lda ps_n
        cmp #EYES
        beq _ey
        lda #<s_gh
        ldy #>s_gh
        jmp spr
_ey     lda #<s_ey
        ldy #>s_ey
        jmp spr
        .else
        lda ps_n
        jmp o_putc
        .endif

; the ghost ps_i has moved: put back its old cell and draw it in the new one
move_draw:
        ldx ps_i
        lda goy,x
        pha
        lda gox,x
        tax
        pla
        jsr redraw_cell
        ldx ps_i                ; (an eaten ghost leaves the cell Pac-Man is on: he is drawn again)
        lda gox,x
        cmp ps_x
        bne _d
        lda goy,x
        cmp ps_y
        bne _d
        jsr draw_pac
_d      .if WIDE                ; (another ghost on the cell it left is drawn again; part 2 and the ANSI game have no room for this)
        ldx ps_i
        stx ps_t3
        lda gox,x
        sta ps_t1
        lda goy,x
        sta ps_t2
        lda #3
        sta ps_i
_o      lda ps_i
        cmp ps_t3
        beq _s
        tax
        lda gx,x
        cmp ps_t1
        bne _s
        lda gy,x
        cmp ps_t2
        bne _s
        jsr draw_ghost
_s      dec ps_i
        bpl _o
        lda ps_t3
        sta ps_i
        .endif
        jmp draw_ghost

draw_actors:
        jsr draw_pac
        lda #0
        sta ps_i
_l      jsr draw_ghost
        inc ps_i
        lda ps_i
        cmp #4
        bne _l
        rts

draw_score:
        .if !PET
        jsr snd
        .endif
        jsr check_life
        #unk
        lda #<s_sc
        ldy #>s_sc
        jsr o_print
        lda ps_score
        ldy ps_score+1
        jsr o_num
        lda #<s_pad
        ldy #>s_pad
        jmp o_print

draw_lives:
        #unk
        .if PET
        lda #<s_lv
        ldy #>s_lv
        jsr o_print
        lda #0
        sta ps_k
_l      ldx ps_k
        cpx ps_lives
        lda #<s_life
        ldy #>s_life
        bcc _p
        lda #<s_nolife
        ldy #>s_nolife
_p      jsr o_print
        inc ps_k
        lda ps_k
        cmp #5
        bne _l
        rts
        .else
        lda #<s_lv
        ldy #>s_lv
        jsr o_print
        lda #0
        sta ps_k
_l      ldx ps_k
        cpx ps_lives
        ldx #' '
        stx ps_n
        lda #' '
        bcs _p
        lda #'<'
        sta ps_n
        lda #'('
_p      jsr o_putc
        lda ps_n
        jsr o_putc
        lda #' '
        jsr o_putc
        inc ps_k
        lda ps_k
        cmp #5
        bne _l
        rts
        .endif

; the extra life at 10,000 points
check_life:
        lda ps_xl
        bne _d
        lda ps_score+1
        cmp #>10000
        bcc _d
        bne _g
        lda ps_score
        cmp #<10000
        bcc _d
_g      lda #1
        sta ps_xl
        lda ps_lives
        cmp #5
        bcs _d
        inc ps_lives
        jmp draw_lives
_d      rts

; ---- fruit ------------------------------------------------------------------------------------------------
; the fruit comes after 50 dots and again after 120, at Pac-Man's start cell
fruit_check:
        lda #MZ_DOTS
        sec
        sbc ps_dots
        cmp #FR1
        beq _go
        cmp #FR2
        bne _no
_go     lda #45
        sta ps_ft
        ldx #MZ_PAC_X
        lda #MZ_PAC_Y
        jsr cell_goto
        jmp fruit_here
_no     rts

; the fruit of this level, drawn where the cursor is
fruit_here:
        jsr fruit_col
        .if PET
        lda ps_n                ; the glyph four times, 2 x 2 characters
        jsr o_putc
        lda ps_n
        jsr o_putc
        inc ps_pc
        lda ps_gr
        clc
        adc #1
        ldx ps_gc
        jsr goto
        lda ps_n
        jsr o_putc
        lda ps_n
        jsr o_putc
        inc ps_pc
        rts
        .else
        lda ps_n
        jmp o_putc
        .endif

; the colour of the fruit of this level is printed, its glyph is in ps_n
fruit_col:
        jsr lidx
        lda fgl,x
        sta ps_n
        lda fcol,x
        tay
        lda colslo,y
        pha
        lda colshi,y
        tay
        pla
        jmp o_print

eat_fruit:
        lda #0
        sta ps_ft
        jsr lidx
        lda fpts_lo,x
        clc
        adc ps_score
        sta ps_score
        lda fpts_hi,x
        adc ps_score+1
        sta ps_score+1
        jmp draw_score

; LEVEL n and its fruit, at the bottom right
draw_level:
        #unk
        lda #<s_lvl
        ldy #>s_lvl
        jsr o_print
        lda ps_lvl
        ldy #0
        jsr o_num
        lda #<s_pad
        ldy #>s_pad
        jsr o_print
        lda #LVLROW
        ldx #LVLCOL
        jsr goto
        .if PET
        jsr fruit_col           ; (one glyph: the bottom row is one character high)
        lda ps_n
        jmp o_putc
        .else
        jmp fruit_here
        .endif

; ---- output ----------------------------------------------------------------------------------------------
        .if PET
; A PETSCII event prints many one byte codes (the cursor moves). Every service call is a frame on the link and a burst
; of them is lost on the real board, so the output is gathered in PF_SCRATCH and goes out in one api_print: at the
; end of the event (pf_enter), when 250 bytes are there, and before anything that prints by itself.
OBUF    = PF_SCRATCH
ZPS     = $FB

o_putc: jsr o_put
        cpx #250
        bcc _r
        jmp o_flush
_r      rts

o_put:  ldx ps_oc
        sta OBUF,x
        inx
        stx ps_oc
        pha
        lda #0
        sta OBUF,x
        pla
        rts

; AY = a zero ended string (at most 40 bytes: it is not split)
o_print:
        pha
        lda ps_oc
        cmp #120
        bcc _go
        tya
        pha
        jsr o_flush             ; (it may use the zero page: the pointer is set after it)
        pla
        tay
_go     pla
        sta ZPS
        sty ZPS+1
        ldy #0
_l      lda (ZPS),y
        beq _d
        .if WIDE
        cmp #$FD                ; $FD n: n times down, $FE n: n times right (see pgoto)
        bcc _p
        pha
        iny
        lda (ZPS),y
        sta ps_rc
        sty ps_k2
        pla
        ldx #$11
        cmp #$FD
        beq _m
        ldx #$1D
_m      txa
        pha
_w      jsr o_put
        dec ps_rc
        bne _w
        pla
        jmp _n
        .endif
_p      sty ps_k2
        jsr o_put
        .if !WIDE
        cmp #$13                ; a home inside a string: on an 80 column screen go to the middle first
        bne _n
        ldx ps_co
        beq _n
        stx ps_rc
_h      lda #$1D
        jsr o_put
        dec ps_rc
        bne _h
        .endif
_n      ldy ps_k2
        iny
        bne _l
_d      rts

o_flush:
        lda ps_oc
        beq _r
        lda #0
        sta ps_oc
        lda #<OBUF
        ldy #>OBUF
        jmp api_print
_r      rts

o_num:  pha
        tya
        pha
        jsr o_flush
        pla
        tay
        pla
        jmp api_num

o_show: pha
        tya
        pha
        jsr o_flush
        pla
        tay
        pla
        jmp api_show
        .else
o_putc  = api_putc
o_print = api_print
o_num   = api_num
o_show  = api_show
        .endif

; ---- data -------------------------------------------------------------------------------------------------
delays  .byte 12, 11, 10, 10, 9, 9, 8, 8      ; jiffies a tick, by level
frt     .byte 30, 24, 18, 12, 8, 6, 4, 3      ; ticks of fright, by level
bits    .byte 1, 2, 4, 8
        .if PET
fgl     .byte $D3, $DA, $D8, $2A, $2B, $24, $23, $26      ; the fruit of levels 1..8 (PETSCII): heart, diamond, club, then * + $ # &
        .else
fgl     .byte $EB, $ED, $E9, $EA, $E3, $F0, $F8, $E5      ; the fruit of levels 1..8 (CP437)
        .endif
fcol    .byte 0, 1, 2, 0, 3, 2, 3, 1                      ; their colours: index into colslo
colslo  .byte <gc0, <gc1, <s_pac, <s_green
colshi  .byte >gc0, >gc1, >s_pac, >s_green
fpts_lo .byte <100, <300, <500, <700, <1000, <2000, <3000, <5000
fpts_hi .byte >100, >300, >500, >700, >1000, >2000, >3000, >5000
dx      .byte 0, 1, 0, $FF          ; up right down left
dy      .byte $FF, 0, 1, 0
order   .byte 0, 3, 2, 1            ; the ghosts' preference when two ways are as good: up left down right
arrowdir .byte 0, 2, 1, 3           ; ESC [ A B C D
        .if PET
petkeys .byte $91, $1D, $11, $9D       ; PETSCII cursor keys: up, right, down, left
        .endif
keytab  .text "WDSAILKJ"            ; index and 3 is the direction
masks   .byte $80, $40, $20, $10, $08, $04, $02, $01
sched   .byte SCATTER1, 100, 35, 100, 25, 100, 25, 0
        .if PET
thr     .byte 0, 0, 6, 15
        .else
thr     .byte 0, 0, 10, 25          ; dots to eat before Blinky, Pinky, Inky, Clyde leave the house
        .endif
scx     .byte MZ_W-1, 0, MZ_W-1, 0  ; their corners
scy     .byte 0, 0, MZ_H-1, MZ_H-1
gsx     .byte MZ_DOOR_X0, MZ_DOOR_X0, MZ_DOOR_X0-1, MZ_DOOR_X1+1   ; where they start
gsy     .byte MZ_DOOR_Y-1, MZ_DOOR_Y+1, MZ_DOOR_Y+1, MZ_DOOR_Y+1
gsd     .byte LEFT, 0, 0, 0
gss     .byte 2, 0, 0, 0
gcolo   .byte <gc0, <gc1, <gc2, <gc3
gcohi   .byte >gc0, >gc1, >gc2, >gc3
        .if PET
gc0     .byte $1C, 0                ; red
gc1     .byte $96, 0                ; light red (pink)
gc2     .byte $9F, 0                ; cyan
gc3     .byte $81, 0                ; orange
s_fblue .byte $1F, 0                ; frightened
s_fwhite .byte $05, 0
s_eyes  .byte $05, 0
s_busy  .text "PAC-MAN IS IN USE.", 13, 10, 0
        .if WIDE
s_maze  .text "MAZEW", 0
        .else
s_maze  .text "MAZE", 0
        .endif
s_cls   .byte $93, $8E, $05, 0
s_head  .byte $05
        #pgoto 1, 3
        .text "1UP"
        #pgoto 1, 15+WS
        .text "HIGH SCORE", 0
s_sc    .byte $05
        #pgoto 2, 3
        .byte 0
s_pad   .text "   ", 0
s_lv    .byte $9E
        #pgoto 25, 3
        .byte 0
s_life  .byte $12, $E9, $DF, $92, $20, 0       ; a life: a small up arrow of two triangles
s_nolife .text "   ", 0
s_pac   .byte $9E, 0
; the sprites: the strings of the two rows, two characters wide each. $12 / $92: reverse on / off.
; $DF is the triangle with its upper right half filled, $E9 upper left: reversed they are the lower halves.
s_dot   .byte $9B, $2E, $20, 0, $20, $20, 0
s_pel   .byte $9E, $D5, $C9, 0, $CA, $CB, 0
s_blank .byte $20, $20, 0, $20, $20, 0
s_door  .byte $96, $C0, $C0, 0, $20, $20, 0
s_gh    .byte $D5, $C9, 0, $A1, $12, $A1, $92, 0                ; a dome on two legs
s_ey    .byte $05, $12, $4F, $4F, $92, 0, $20, $20, 0           ; two eyes, reversed O
pacl    .byte <pu, <pr, <pd, <pl, <pc
pach    .byte >pu, >pr, >pd, >pl, >pc
pc      .byte $9E, $12, $E9, $DF, $92, 0, $DF, $E9, 0           ; shut: a diamond
pu      .byte $9E, $12, $E9, $DF, $92, 0, $20, $20, 0           ; the top half, the way he faces
pr      .byte $9E, $20, $12, $DF, $92, 0, $20, $E9, 0
pd      .byte $9E, $20, $20, 0, $DF, $E9, 0
pl      .byte $9E, $12, $E9, $92, $20, 0, $DF, $20, 0
dsl     .byte <pc, <d2, <d3, <d4, <d5, <d6, <d7, <d8, <s_blank
dsh     .byte >pc, >d2, >d3, >d4, >d5, >d6, >d7, >d8, >s_blank
d2      .byte $05, $12, $E9, $DF, $92, 0, $DF, $E9, 0
d3      .byte $05, $12, $E9, $DF, $92, 0, $20, $20, 0
d4      .byte $96, $12, $E9, $DF, $92, 0, $20, $20, 0
d5      .byte $1C, $D5, $C9, 0, $CA, $CB, 0
d6      .byte $1C, $2A, $2A, 0, $2A, $2A, 0
d7      .byte $1C, $2B, $20, 0, $20, $2B, 0
d8      .byte $1C, $2E, $20, 0, $20, $2E, 0
s_green .byte $1E, 0
s_lvl   .byte $05
        #pgoto 25, 26+2*WS
        .text "LEVEL ", 0
s_paused .byte $9E
        #pgoto 2, 17+WS
        .text "PAUSED", 0
s_ready .byte $9E
        #pgoto 2, 17+WS
        .text "READY!", 0
s_noready
        #pgoto 2, 16+WS
        .text "          ", 0
s_win   .byte $9E
        #pgoto 2, 16+WS
        .text "CLEARED!", 0
s_over  .byte $1C
        #pgoto 2, 16+WS
        .text "GAME OVER", 0
        .else
gc0     .text 27, "[1;31m", 0       ; red
gc1     .text 27, "[1;35m", 0       ; pink
gc2     .text 27, "[1;36m", 0       ; cyan
gc3     .text 27, "[0;33m", 0       ; orange
s_fblue .text 27, "[1;34m", 0       ; frightened
s_fwhite .text 27, "[1;37m", 0
s_eyes  .text 27, "[0;37m", 0

s_need  .text "Pac-Man needs an ANSI terminal.", 13, 10, 0
s_busy  .text "Pac-Man is being played on another node.", 13, 10, 0
s_maze  .text "MAZE", 0
s_cls   .text 27, "[0m", 27, "[2J", 0
s_head  .text 27, "[1;37m", 27, "[1;14H1UP", 27, "[1;32HHIGH SCORE", 0
s_sc    .text 27, "[1;37m", 27, "[2;15H", 0
s_pad   .text "   ", 0
s_lv    .text 27, "[1;33m", 27, "[24;16H", 0
s_pac   .text 27, "[1;33m", 0
s_dot   .text 27, "[1;33m", $FA, " ", 0
s_pel   .text 27, "[1;37m", $FE, " ", 0
s_blank .text "  ", 0
s_green .text 27, "[1;32m", 0
s_lvl   .text 27, "[1;37m", 27, "[24;56HLEVEL ", 0
        .if !DBGK
s_paused .text 27, "[1;33m", 27, "[2;33HPAUSED", 0
        .endif
s_door  .text 27, "[1;35m", $C4, 0
s_ready .text 27, "[1;33m", 27, "[2;34HREADY!", 0
s_noready .text 27, "[2;33H          ", 0
s_win   .text 27, "[1;33m", 27, "[2;33HCLEARED!", 0
s_over  .text 27, "[1;31m", 27, "[2;33HGAME OVER", 0
s_bye   .text 27, "[0m", 27, "[25;1HBye!", 13, 10, 0
s_mixed .byte $0E, 0
        .endif

pts_lo  .byte <200, <400, <800, <1600
pts_hi  .byte >200, >400, >800, >1600
sqlo    .for i = 0, i < 26, i += 1
        .byte <(i*i)
        .next
sqhi    .for i = 0, i < 26, i += 1
        .byte >(i*i)
        .next

        .if PET
        .if WIDE
        .include "build/mazew.inc"      ; the wide maze for 80 columns (scripts/petmaze2.py)
        .else
        .include "build/mazep.inc"      ; the PETSCII maze: constants and tables (scripts/petmaze2.py)
        .endif
        .else
        .include "build/maze.inc"       ; the constants and the tables (made by scripts/mazedata.py)
        .endif
