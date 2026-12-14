; pacman.asm - Pac-Man for the Ultimate64 BBS (ANSI, 80 columns).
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

DELAY     = 12              ; jiffies per tick
LEFT      = 3
READY     = 15              ; ticks of READY! after a start or a death
SCATTER1  = 35              ; ticks of the first scatter phase

pf_enter:
        jsr api_term
        cmp #1
        beq _ansi
        lda #<s_need
        ldy #>s_need
        jsr api_print
        lda #PF_LEAVE
        clc
        rts
_ansi   ldx #0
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
        lda #PF_STAY
        clc
        rts

; a key was pressed on the start screen: the game begins (or he leaves)
begin:  lda #2                  ; one player at a time
        jsr api_door
        bcc _mine
        lda #<s_busy
        ldy #>s_busy
        jsr api_print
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
        jsr api_print
        lda #<s_maze
        ldy #>s_maze
        jsr api_show
        lda #<s_head
        ldy #>s_head
        jsr api_print
        jsr draw_score
        jsr draw_lives
        jsr draw_level
        jsr draw_actors
        jsr ready
        jsr arm
        lda #PF_STAY
        clc
        rts

pf_input:
        cpy #$FF
        bne key
        cmp #0
        bne key
        jmp tick

; ---- keys -------------------------------------------------------------------------------------------------
key:    ldx ps_ti
        beq _k0
        jmp title_key
_k0     ldx ps_esc
        bne _inesc
        cmp #27
        bne _plain
        lda #1
        sta ps_esc
        jmp _stay
_inesc  cpx #1
        bne _final
        ldx #0
        stx ps_esc
        cmp #'['
        bne _stay
        lda #2
        sta ps_esc
        jmp _stay
_final  ldx #0
        stx ps_esc
        sec
        sbc #'A'                ; A B C D = up down right left
        cmp #4
        bcs _stay
        tax
        lda arrowdir,x
        sta ps_want
        jsr api_flush           ; like Minesweeper: a held key repeats faster than the board runs, so the rest of the queue is dropped
        jmp _stay
_plain  cmp #'!'                ; debug: one dot left, to see a level end
        beq _dbg
        cmp #'@'                ; debug: back to three lives
        beq _lives
        and #$DF
        cmp #'Q'
        beq _quit
        cmp #'P'
        beq _pause
        ldx #7
_find   cmp keytab,x
        beq _got
        dex
        bpl _find
        jmp _stay
_got    txa
        and #3
        sta ps_want
        jsr api_flush
_stay   lda #PF_STAY
        clc
        rts
_dbg    ldx #4*MZ_H-1
        lda #0
_z      sta ps_map,x
        dex
        bpl _z
        lda #$10                ; the dot of cell 11,14, two cells from where he starts
        sta ps_map+4*14+1
        lda #1
        sta ps_dots
        lda #0
        sta ps_ft
        lda #<s_mazed
        ldy #>s_mazed
        jsr api_show
        lda #14
        ldx #11
        jsr redraw_cell
        jsr draw_actors
        jsr draw_level
        jmp _stay
_lives  lda #3
        sta ps_lives
        jsr draw_lives
        jmp _stay
_quit   jsr record
        jsr leave
        lda #PF_LEAVE
        clc
        rts
_pause  lda ps_pz
        eor #1
        sta ps_pz
        beq _unp
        lda #<s_paused
        ldy #>s_paused
        jsr api_print
        jmp _stay
_unp    lda #<s_noready
        ldy #>s_noready
        jsr api_print
        jmp _stay

leave:  lda #0
        jsr api_door
        lda #<s_bye
        ldy #>s_bye
        jmp api_print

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
        jmp begin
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
        lda #1
        ldx #1
        jsr api_part
        bcs _nopart             ; no PACMAN1.PF on the board: straight to the game
        inc ps_dc
        lda ps_dc
        cmp #4
        bcs _tw
        lda #2
        jsr api_after
        jmp _tw
_tw      lda #PF_STAY
        clc
        rts
_nopart lda #4
        sta ps_dc
        lda ps_ti
        cmp #1
        bne _tw
        jmp begin

; the score of this game into the table (nothing for a score of 0)
record: lda ps_score
        ora ps_score+1
        beq _n
        lda #1
        ldx #0
        ldy #0
        jsr api_part
_n      rts

; ---- one tick ---------------------------------------------------------------------------------------------
tick:   lda ps_ti
        beq _t0
        jmp title_tick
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
        lda #2
        sta ps_ti
        lda #0
        sta ps_dc
        lda #2
        jsr api_after
        lda #PF_STAY
        clc
        rts
_clr    lda #<s_noready
        ldy #>s_noready
        jsr api_print
        jmp _rearm
_go     inc ps_ticks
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
        bcs _cur
        lda ps_want
        sta ps_dir
        jmp _moved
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
        jsr api_print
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
        lda #PF_STAY
        clc
        rts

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
        jsr api_show
        lda #<s_noready
        ldy #>s_noready
        jsr api_print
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
        rts

; one frame of the death animation per tick: he flashes, spins smaller, bursts and fades out; then the next life
dying:  ldx ps_dy
        dex
        cpx #9
        beq _end
        stx ps_k
        lda dattr,x
        jsr sgr
        ldx ps_x
        lda ps_y
        jsr cell_goto
        ldx ps_k
        lda dglyph,x
        jsr api_putc
        ldx ps_k
        lda dglyph2,x
        jsr api_putc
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

; A = the colour or attribute number: ESC [ n m
sgr:    pha
        lda #27
        jsr api_putc
        lda #'['
        jsr api_putc
        pla
        ldy #0
        jsr api_num
        lda #'m'
        jmp api_putc

dglyph  .byte '(', '(', $5C, $5C, 39, '*', '+', 'x', $FA
dglyph2 .byte ')', ')', '/', '/', 39, '*', '+', 'x', ' '
dattr   .byte 97, 93, 93, 33, 33, 91, 91, 31, 90

; the end of a game: AY = the message; the caller leaves when the wait is over
finish: jsr api_print
        lda #1
        sta ps_over
        lda #20
        sta ps_wait
        rts

ready:  lda #<s_ready
        ldy #>s_ready
        jsr api_print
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

; ---- drawing ----------------------------------------------------------------------------------------------
; A = screen row, X = screen column
goto:   sta ps_gr
        stx ps_gc
        lda #27
        jsr api_putc
        lda #'['
        jsr api_putc
        lda ps_gr
        ldy #0
        jsr api_num
        lda #';'
        jsr api_putc
        lda ps_gc
        ldy #0
        jsr api_num
        lda #'H'
        jmp api_putc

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
        jmp api_print

; A = the cell column, X = the cell row of where Pac-Man was
erase_old:
        stx ps_ry
        tax
        lda ps_ry
        jmp redraw_cell

draw_pac:
        lda #<s_pac
        ldy #>s_pac
        jsr api_print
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
_two    jsr api_putc
        pla
        jmp api_putc

; his two characters (a cell is two wide): up "\/", down "/\", right "(<", left ">)", shut "()"
pac1    .byte $5C, '(', '/', '>'
pac2    .byte '/', '<', $5C, ')'

draw_ghost:
        ldx ps_i
        lda #'A'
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
_eyes   lda #'o'
        sta ps_n
        lda #<s_eyes
        ldy #>s_eyes
_pr     jsr api_print
        ldx ps_i
        lda gy,x
        pha
        lda gx,x
        tax
        pla
        jsr cell_goto
        lda ps_n
        jmp api_putc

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
_d      jmp draw_ghost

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
        jsr check_life
        lda #<s_sc
        ldy #>s_sc
        jsr api_print
        lda ps_score
        ldy ps_score+1
        jsr api_num
        lda #<s_pad
        ldy #>s_pad
        jmp api_print

draw_lives:
        lda #<s_lv
        ldy #>s_lv
        jsr api_print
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
_p      jsr api_putc
        lda ps_n
        jsr api_putc
        lda #' '
        jsr api_putc
        inc ps_k
        lda ps_k
        cmp #5
        bne _l
        rts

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
        cmp #50
        beq _go
        cmp #120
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
        jsr api_print
        lda ps_n
        jmp api_putc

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
        lda #<s_lvl
        ldy #>s_lvl
        jsr api_print
        lda ps_lvl
        ldy #0
        jsr api_num
        lda #<s_pad
        ldy #>s_pad
        jsr api_print
        lda #24
        ldx #66
        jsr goto
        jmp fruit_here

; ---- data -------------------------------------------------------------------------------------------------
delays  .byte 12, 11, 10, 10, 9, 9, 8, 8      ; jiffies a tick, by level
frt     .byte 30, 24, 18, 12, 8, 6, 4, 3      ; ticks of fright, by level
bits    .byte 1, 2, 4, 8
fgl     .byte $EB, $ED, $E9, $EA, $E3, $F0, $F8, $E5      ; the fruit of levels 1..8 (CP437)
fcol    .byte 0, 1, 2, 0, 3, 2, 3, 1                      ; their colours: index into colslo
colslo  .byte <gc0, <gc1, <s_pac, <s_green
colshi  .byte >gc0, >gc1, >s_pac, >s_green
fpts_lo .byte <100, <300, <500, <700, <1000, <2000, <3000, <5000
fpts_hi .byte >100, >300, >500, >700, >1000, >2000, >3000, >5000
dx      .byte 0, 1, 0, $FF          ; up right down left
dy      .byte $FF, 0, 1, 0
order   .byte 0, 3, 2, 1            ; the ghosts' preference when two ways are as good: up left down right
arrowdir .byte 0, 2, 1, 3           ; ESC [ A B C D
keytab  .text "WDSAILKJ"            ; index and 3 is the direction
masks   .byte $80, $40, $20, $10, $08, $04, $02, $01
sched   .byte SCATTER1, 100, 35, 100, 25, 100, 25, 0
thr     .byte 0, 0, 10, 25          ; dots to eat before Blinky, Pinky, Inky, Clyde leave the house
scx     .byte MZ_W-1, 0, MZ_W-1, 0  ; their corners
scy     .byte 0, 0, MZ_H-1, MZ_H-1
gsx     .byte MZ_DOOR_X0, MZ_DOOR_X0, MZ_DOOR_X0-1, MZ_DOOR_X1+1   ; where they start
gsy     .byte MZ_DOOR_Y-1, MZ_DOOR_Y+1, MZ_DOOR_Y+1, MZ_DOOR_Y+1
gsd     .byte LEFT, 0, 0, 0
gss     .byte 2, 0, 0, 0
gcolo   .byte <gc0, <gc1, <gc2, <gc3
gcohi   .byte >gc0, >gc1, >gc2, >gc3
gc0     .text 27, "[1;31m", 0       ; red
gc1     .text 27, "[1;35m", 0       ; pink
gc2     .text 27, "[1;36m", 0       ; cyan
gc3     .text 27, "[0;33m", 0       ; orange
s_fblue .text 27, "[1;34m", 0       ; frightened
s_fwhite .text 27, "[1;37m", 0
s_eyes  .text 27, "[0;37m", 0
pts_lo  .byte <200, <400, <800, <1600
pts_hi  .byte >200, >400, >800, >1600
sqlo    .for i = 0, i < 26, i += 1
        .byte <(i*i)
        .next
sqhi    .for i = 0, i < 26, i += 1
        .byte >(i*i)
        .next

s_need  .text "Pac-Man needs an ANSI terminal.", 13, 10, 0
s_busy  .text "Pac-Man is being played on another node.", 13, 10, 0
s_maze  .text "MAZE", 0
s_mazed .text "MAZED", 0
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
s_paused .text 27, "[1;33m", 27, "[2;33HPAUSED", 0
s_door  .text 27, "[1;35m", $C4, 0
s_ready .text 27, "[1;33m", 27, "[2;34HREADY!", 0
s_noready .text 27, "[2;33H          ", 0
s_win   .text 27, "[1;33m", 27, "[2;33HCLEARED!", 0
s_over  .text 27, "[1;31m", 27, "[2;33HGAME OVER", 0
s_bye   .text 27, "[0m", 27, "[25;1HBye!", 13, 10, 0

        .include "build/maze.inc"       ; the constants and the tables (made by scripts/mazedata.py)
