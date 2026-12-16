; minesweeper.asm - Minesweeper for the Ultimate64 BBS: a 6502 port of the C-Net door Minesweeper.
;   python3 sdk/pfbuild.py MINES/minesweeper.asm MINES --title Minesweeper   (sdk/ of the Ultimate64BBS repo; see MINES/README.md)
; ANSI callers only. The screens are the door's own C-Net codes. The store keeps the last winner (record 0: level, moves,
; handle), the number of wins (record 1) and of mines hit (record 2).
        .enc "none"
        .include "u64bbs.inc"          ; from the Ultimate64 BBS repo: sdk/u64bbs.inc (pfbuild.py finds it)
        * = $E000
        #pf_header pf_enter, pf_input

WIDTH   = 38
HEIGHT  = 15
SQS     = $FE

PH_PLAY  = 1
PH_ANY   = 2                    ; help or leaderboard: any key returns
PH_QUIT  = 3
PH_AGAIN = 4
PH_DONE  = 5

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
tcol    = PF_STATE+20
akey    = PF_STATE+21           ; the arrow being handled (cnt is used by the drawing)
first   = PF_STATE+22           ; 1 until the first reveal of a board: that square is never a mine
M_MINE  = PF_STATE+24           ; three bit maps of 570 squares (72 bytes each)
M_REV   = M_MINE+72
M_FLG   = M_REV+72
DRAW    = PF_STATE+$F0          ; 16 bytes: one square's string

pf_enter:
        jsr pf_en2
        clc                     ; (carry set would mean an error)
        rts

pf_en2: jsr api_term
        cmp #1
        beq _ansi
        lda #<s_noansi
        ldy #>s_noansi
        jsr api_mci
        lda #PF_LEAVE
        rts
_ansi   lda #1
        jsr api_mode
        lda #10
        sta mines
        lda #0
        sta esc
        jsr new_game
        lda #PF_STAY
        rts

pf_input:
        jsr pf_in2
        clc
        rts

pf_in2: ldx esc
        beq _ne
        cpx #1
        bne _arrow
        inc esc                 ; the "[" after ESC
        lda #PF_STAY
        rts
_arrow  ldx #0
        stx esc
        and #7                  ; an arrow: A-D as 1-4 (the shifted PETSCII letters are $C1-$DA, so no key may use those)
        bne _go
_ne     cmp #27
        bne _up
        lda #1
        sta esc
        lda #PF_STAY
        rts
_up     cmp #'a'
        bcc _go
        cmp #'z'+1
        bcs _go
        and #$DF
_go     ldx phase
        cpx #PH_PLAY
        beq play_key
        cpx #PH_ANY
        beq any_key
        cpx #PH_QUIT
        beq quit_key
        cpx #PH_AGAIN
        beq again_key
_stay   lda #PF_STAY
        rts

play_key:
        cmp #'F'
        beq do_flag
        cmp #'H'
        beq do_help
        cmp #'L'
        beq do_lb
        cmp #'Q'
        beq do_q
        cmp #' '
        beq do_reveal
        cmp #1
        bcc pf_in2._stay
        cmp #5
        bcc do_arrow
        bcs pf_in2._stay

do_flag:
        lda cx
        ldy cy
        jsr is_rev
        bne _t
        lda cx
        ldy cy
        jsr tog_flg
_t      jmp top

do_help:
        lda #PH_ANY
        sta phase
        lda #<s_help
        ldy #>s_help
        jsr api_mci
        lda #PF_STAY
        rts

do_lb:
        lda #PH_ANY
        sta phase
        jsr show_lb
        lda #<s_anykey
        ldy #>s_anykey
        jsr api_mci
        lda #PF_STAY
        rts

any_key:
        lda #PH_PLAY
        sta phase
        jsr paint_board
        jmp top

do_q:
        lda #PH_QUIT
        sta phase
        lda #<s_quit
        ldy #>s_quit
        jsr api_mci
        lda #PF_STAY
        rts

quit_key:
        cmp #'Y'
        beq exit_game
        lda #PH_PLAY
        sta phase
        jsr paint_board
        jmp top

again_key:
        cmp #'Y'
        bne _no
        lda #<s_yes
        ldy #>s_yes
        jsr api_mci
        jsr new_game
        lda #PF_STAY
        rts
_no     lda #<s_no
        ldy #>s_no
        jsr api_mci

exit_game:
        lda #PH_DONE
        sta phase
        jsr show_lb
        lda #<s_leave
        ldy #>s_leave
        jsr api_mci
        lda #PF_LEAVE
        rts

do_arrow:
        sta akey
        lda cx                  ; the square the cursor leaves
        sta ax
        lda cy
        sta ay
        jsr glyph
        jsr draw_sq
        lda akey
        cmp #1
        bne _d
        dec cy
        bpl _m
        lda #HEIGHT-1
        sta cy
        bne _m
_d      cmp #2
        bne _r
        inc cy
        lda cy
        cmp #HEIGHT
        bcc _m
        lda #0
        sta cy
        beq _m
_r      cmp #3
        bne _l
        inc cx
        lda cx
        cmp #WIDTH
        bcc _m
        lda #0
        sta cx
        beq _m
_l      dec cx
        bpl _m
        lda #WIDTH-1
        sta cx
_m      lda cx
        sta ax
        lda cy
        sta ay
        lda #'f'
        sta dcol
        lda #SQS
        sta dsym
        jsr draw_sq
        lda #<s_cur
        ldy #>s_cur
        jsr api_mci
        jsr api_flush           ; a held arrow key repeats faster than the board draws: drop the queue, so it stops when he lets go
        jmp top

do_reveal:
        lda cx
        ldy cy
        jsr is_flg
        beq _go
        jmp top                 ; a flag: nothing happens
_go     inc moves
        bne _u
        inc moves+1
_u      jsr upd_moves
        lda first               ; the first reveal of a board is never a mine: it moves to the first free square
        beq _chk
        lda #0
        sta first
        lda cx
        ldy cy
        jsr is_mine
        beq _chk
        jsr move_mine
_chk    lda cx
        ldy cy
        jsr is_mine
        beq _safe
        lda #'9'
        jsr show_mines
        lda #<s_boom
        ldy #>s_boom
        jsr api_mci
        lda #2
        jsr bump
        lda mines
        cmp #21
        bcc _ask
        sec
        sbc #10
        sta mines
        bne _ask
_safe   lda cx
        sta ax
        lda cy
        sta ay
        jsr clear_square
        jmp top
_ask    jmp ask_again

; --- the top of the door's play loop: win check, then the cursor
top:    jsr popcnt
        lda #<570
        sec
        sbc $F7
        sta $F7
        lda #>570
        sbc $F8
        bne _go
        lda mines
        cmp $F7
        bcs _win
_go     lda cx
        ldy cy
        jsr is_rev
        bne _s
        lda cx
        ldy cy
        jsr is_flg
        beq _h
        lda #'9'
        sta dcol
        lda #'?'
        bne _d
_h      lda #'f'
        sta dcol
        lda #SQS
_d      sta dsym
        lda cx
        sta ax
        lda cy
        sta ay
        jsr draw_sq
_s      lda #PF_STAY
        rts
_win    lda #'2'
        jsr show_mines
        lda #<s_win
        ldy #>s_win
        jsr api_mci
        jsr save_winner
        lda #1
        jsr bump
        lda mines
        cmp #101
        bcs ask_again
        clc
        adc #10
        sta mines
ask_again:
        lda #PH_AGAIN
        sta phase
        lda #<s_again
        ldy #>s_again
        jsr api_mci
        lda #PF_STAY
        rts

; the number of revealed squares -> $F7/$F8 (a flag is a marker: it does not count)
popcnt: lda #0
        sta $F7
        sta $F8
        ldy #71
_b      lda M_REV,y
        beq _n
_c      lsr a
        bcc _d
        inc $F7
        bne _d
        inc $F8
_d      cmp #0
        bne _c
_n      dey
        cpy #$FF
        bne _b
        rts

new_game:
        ldx #0
        txa
_z      sta M_MINE,x
        inx
        cpx #216
        bne _z
        sta cx
        sta cy
        sta moves
        sta moves+1
        lda #1
        sta first
        lda mines
        sta cnt
_pl     jsr api_rand
_x1     cmp #WIDTH
        bcc _xd
        sbc #WIDTH
        bcs _x1
_xd     sta ax
        jsr api_rand
_y1     cmp #HEIGHT
        bcc _yd
        sbc #HEIGHT
        bcs _y1
_yd     sta ay
        lda ax
        ldy ay
        jsr is_mine
        bne _pl
        lda ax
        ldy ay
        jsr set_mine
        dec cnt
        bne _pl
        lda #PH_PLAY
        sta phase
        jsr paint_board
        jmp top

paint_board:
        lda #<s_title
        ldy #>s_title
        jsr api_mci
        lda #<s_frame
        ldy #>s_frame
        jsr api_mci
        lda #0
        sta ay
_row    ldx #0                  ; ESC [ row ; 3 H
        lda ay
        clc
        adc #3
        ldy #3
        jsr mk_goto
        lda #0
        sta DRAW,x
        lda #<DRAW
        ldy #>DRAW
        jsr api_mci
        lda #0
        sta ax
        sta bi
_col    jsr glyph
        ldx bi
        lda #25
        sta PF_SCRATCH,x
        inx
        lda #'c'
        sta PF_SCRATCH,x
        inx
        lda dcol
        sta PF_SCRATCH,x
        inx
        lda dsym
        sta PF_SCRATCH,x
        inx
        lda #' '
        sta PF_SCRATCH,x
        inx
        stx bi
        inc ax
        lda ax
        cmp #WIDTH
        bne _col
        lda #0
        sta PF_SCRATCH,x
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_mci
        inc ay
        lda ay
        cmp #HEIGHT
        bne _row
        jsr upd_moves
        jmp upd_mines

upd_moves:
        lda #<s_mv
        ldy #>s_mv
        jsr api_mci
        lda moves
        ldy moves+1
        jmp api_num

upd_mines:
        lda #<s_mn
        ldy #>s_mn
        jsr api_mci
        lda mines
        ldy #0
        jmp api_num

; --- drawing
; mk_goto: A = row, Y = column, X = index in DRAW -> ESC [ row ; col H, X after it
mk_goto:
        sty tcol
        pha
        lda #27
        sta DRAW,x
        inx
        lda #'['
        sta DRAW,x
        inx
        pla
        jsr app_num
        lda #';'
        sta DRAW,x
        inx
        lda tcol
        jsr app_num
        lda #'H'
        sta DRAW,x
        inx
        rts

app_num:                        ; A < 100 as decimal at DRAW,x
        ldy #'0'
_t      cmp #10
        bcc _u
        sbc #10
        iny
        bne _t
_u      pha
        cpy #'0'
        beq _o
        tya
        sta DRAW,x
        inx
_o      pla
        ora #'0'
        sta DRAW,x
        inx
        rts

draw_sq:                        ; the square ax,ay in dcol / dsym
        ldx #0
        lda ax
        asl a
        clc
        adc #3
        tay
        lda ay
        clc
        adc #3
        jsr mk_goto
        lda #25
        sta DRAW,x
        inx
        lda #'c'
        sta DRAW,x
        inx
        lda dcol
        sta DRAW,x
        inx
        lda dsym
        sta DRAW,x
        inx
        lda #0
        sta DRAW,x
        lda #<DRAW
        ldy #>DRAW
        jmp api_mci

glyph:                          ; ax,ay -> dcol, dsym
        lda ax
        ldy ay
        jsr is_flg
        beq _nf
        lda #'1'
        ldx #'F'
        bne _s
_nf     lda ax
        ldy ay
        jsr is_rev
        beq _hid
        jsr count_adj
        beq _blank
        ora #'0'
        tax
        lda #'f'
        bne _s
_blank  ldx #' '
        lda #'f'
        bne _s
_hid    lda #'6'
        ldx #SQS
_s      sta dcol
        stx dsym
        rts

show_mines:                     ; A = colour: every mine as a *
        sta dcol
        lda #'*'
        sta dsym
        lda #0
        sta ay
_y      lda #0
        sta ax
_x      lda ax
        ldy ay
        jsr is_mine
        beq _n
        jsr draw_sq
_n      inc ax
        lda ax
        cmp #WIDTH
        bne _x
        inc ay
        lda ay
        cmp #HEIGHT
        bne _y
        rts

; move_mine: the mine under the cursor goes to the first square that is neither a mine nor the cursor
move_mine:
        lda #0
        sta ay
_my     lda #0
        sta ax
_mx     lda ax
        cmp cx
        bne _mt
        lda ay
        cmp cy
        beq _mn
_mt     lda ax
        ldy ay
        jsr is_mine
        bne _mn
        lda ax
        ldy ay
        jsr set_mine
        lda cx
        ldy cy
        jmp clr_mine
_mn     inc ax
        lda ax
        cmp #WIDTH
        bne _mx
        inc ay
        lda ay
        cmp #HEIGHT
        bne _my
        rts

; --- the bit maps: A = x, Y = y
bitadr: sta $F7
        lda rb_lo,y
        clc
        adc $F7
        sta $F8
        lda rb_hi,y
        adc #0
        asl a
        asl a
        asl a
        asl a
        asl a
        sta $F9
        lda $F8
        lsr a
        lsr a
        lsr a
        ora $F9
        tax
        lda $F8
        and #7
        tay
        lda bits,y
        rts

is_mine jsr bitadr
        and M_MINE,x
        rts
is_rev  jsr bitadr
        and M_REV,x
        rts
is_flg  jsr bitadr
        and M_FLG,x
        rts
set_mine jsr bitadr
        sta $FA
        lda M_MINE,x
        ora $FA
        sta M_MINE,x
        rts
set_rev jsr bitadr
        sta $FA
        lda M_REV,x
        ora $FA
        sta M_REV,x
        rts
clr_mine jsr bitadr
        eor #$FF
        sta $FA
        lda M_MINE,x
        and $FA
        sta M_MINE,x
        rts
clr_flg jsr bitadr
        eor #$FF
        sta $FA
        lda M_FLG,x
        and $FA
        sta M_FLG,x
        rts
tog_flg jsr bitadr
        sta $FA
        lda M_FLG,x
        eor $FA
        sta M_FLG,x
        rts

; --- neighbours of ix,iy: nb_start, then nb_next until carry set (A = x, Y = y)
nb_start:
        lda #$FF
        sta ddy
        lda #$FE
        sta ddx
        rts
nb_next:
_n      inc ddx
        lda ddx
        cmp #2
        bne _ok
        lda #$FF
        sta ddx
        inc ddy
        lda ddy
        cmp #2
        bne _ok
        sec
        rts
_ok     lda iy
        clc
        adc ddy
        cmp #HEIGHT
        bcs _n
        tay
        lda ix
        clc
        adc ddx
        cmp #WIDTH
        bcs _n
        clc
        rts

count_adj:                      ; mines around ax,ay
        lda ax
        sta ix
        lda ay
        sta iy
        jsr nb_start
        lda #0
        sta cnt
_l      jsr nb_next
        bcs _d
        jsr is_mine
        beq _l
        inc cnt
        bne _l
_d      lda cnt
        rts

has_unrev:                      ; carry set: a neighbour of ax,ay is not revealed
        lda ax
        sta ix
        lda ay
        sta iy
        jsr nb_start
_l      jsr nb_next
        bcs _no
        jsr is_rev
        bne _l
        sec
        rts
_no     clc
        rts

; --- ClearSquare: reveal ax,ay and, where nothing is around, its neighbours (an explicit stack, no recursion)
rv:     lda ax
        ldy ay
        jsr is_rev
        bne _r
        lda ax
        ldy ay
        jsr set_rev
        lda ax
        ldy ay
        jsr clr_flg
        jsr glyph
        jsr draw_sq
        jsr count_adj
        bne _r
        jsr push
_r      rts

push:   lda sp
        cmp #254
        bcs _full
        tay
        lda ax
        sta PF_SCRATCH,y
        lda ay
        sta PF_SCRATCH+1,y
        iny
        iny
        sty sp
        rts
_full   lda #1
        sta ovf
        rts

clear_square:
        lda #0
        sta sp
        sta ovf
        jsr rv
_run    lda sp
        beq _chk
        sec
        sbc #2
        sta sp
        tay
        lda PF_SCRATCH,y
        sta ix
        lda PF_SCRATCH+1,y
        sta iy
        jsr nb_start
_nx     jsr nb_next
        bcs _run
        sta ax
        sty ay
        lda ix
        pha
        lda iy
        pha
        lda ddx
        pha
        lda ddy
        pha
        jsr rv
        pla
        sta ddy
        pla
        sta ddx
        pla
        sta iy
        pla
        sta ix
        jmp _nx
_chk    lda ovf
        beq _done
        lda #0
        sta ovf
        jsr rescan
        jmp _run
_done   rts

rescan:                         ; the stack was full: queue the revealed empty squares that still border hidden ones
        lda #0
        sta ay
_ry     lda #0
        sta ax
_rx     lda ax
        ldy ay
        jsr is_rev
        beq _n
        jsr count_adj
        bne _n
        jsr has_unrev
        bcc _n
        jsr push
_n      inc ax
        lda ax
        cmp #WIDTH
        bne _rx
        inc ay
        lda ay
        cmp #HEIGHT
        bne _ry
        rts

; --- the store: record 0 the last winner (level, moves, handle), 1 the wins, 2 the mines hit
save_winner:
        ldx #31
        lda #0
_z      sta PF_SCRATCH,x
        dex
        bpl _z
        lda #1
        sta PF_SCRATCH
        lda mines
        sta PF_SCRATCH+1
        lda moves
        sta PF_SCRATCH+2
        lda moves+1
        sta PF_SCRATCH+3
        jsr api_user
        sta $FB
        sty $FC
        ldy #0
_c      lda ($FB),y
        beq _d
        sta PF_SCRATCH+4,y
        iny
        cpy #27
        bcc _c
_d      lda #0
        ldx #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jmp api_store_put

bump:   sta reck
        ldx #<(PF_SCRATCH+64)
        ldy #>(PF_SCRATCH+64)
        jsr api_store_get
        bcc _h
        lda #0
        ldx #31
_z      sta PF_SCRATCH+64,x
        dex
        bpl _z
        lda #1
        sta PF_SCRATCH+64
_h      inc PF_SCRATCH+65
        bne _p
        inc PF_SCRATCH+66
_p      lda reck
        ldx #<(PF_SCRATCH+64)
        ldy #>(PF_SCRATCH+64)
        jmp api_store_put

show_lb:
        lda #<s_lbhead
        ldy #>s_lbhead
        jsr api_mci
        lda #0
        ldx #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_store_get
        bcc _have
        lda #<s_none
        ldy #>s_none
        jsr api_mci
        jmp _cnts
_have   lda #<s_lw1
        ldy #>s_lw1
        jsr api_mci
        lda #<(PF_SCRATCH+4)
        ldy #>(PF_SCRATCH+4)
        jsr api_print
        lda #<s_lw2
        ldy #>s_lw2
        jsr api_mci
        lda PF_SCRATCH+1
        ldy #0
        jsr api_num
        lda #<s_lw3
        ldy #>s_lw3
        jsr api_mci
        lda PF_SCRATCH+2
        ldy PF_SCRATCH+3
        jsr api_num
        lda #<s_lw4
        ldy #>s_lw4
        jsr api_mci
_cnts   lda #1
        ldx #<s_wins
        ldy #>s_wins
        jsr one_cnt
        lda #2
        ldx #<s_booms
        ldy #>s_booms
one_cnt:
        stx $FD
        sty $FE
        pha
        pla
        ldx #<(PF_SCRATCH+64)
        ldy #>(PF_SCRATCH+64)
        jsr api_store_get
        bcs _r
        lda $FD
        ldy $FE
        jsr api_mci
        lda PF_SCRATCH+65
        ldy PF_SCRATCH+66
        jsr api_num
        lda #<s_nl
        ldy #>s_nl
        jmp api_mci
_r      rts

bits    .byte 1, 2, 4, 8, 16, 32, 64, 128
rb_lo   .for i = 0, i < 15, i += 1
        .byte <(i*38)
        .next
rb_hi   .for i = 0, i < 15, i += 1
        .byte >(i*38)
        .next

s_noansi .text 25, "n1Minesweeper needs an ANSI terminal.", 25, "n1", 0
s_title  .text 25, "f1", 25, "cf Minesweeper! v0.2(beta)        ", 25, "c9by ", 25, "cb", "Enlightener!     ", 25, "c2", "Moves:       Mines:", 25, "n1", 0
s_frame  .text 25, "f0", 25, "n1", 25, "ca"
        .byte $C9
        .fill 77, $CD
        .text 25, "P3"
        .byte $BB
        .fill HEIGHT, $BA
        .text 25, "P4"
        .byte $BC
        .fill 77, $CD
        .text 25, "P2"
        .byte $C8
        .fill HEIGHT, $BA
        .text 25, "q1", 27, "[?25l", 27, "[19;1H"
        .text 25, "cfARROW KEYS", 25, "c6=", 25, "ceMove Cursor ", 25, "cfSPACE", 25, "c6=", 25, "ceReveal", 25, "c6 "
        .text 25, "cfF", 25, "c6=", 25, "ceFlag/Unflag ", 25, "cfL", 25, "c6=", 25, "ceLeaderBoard "
        .text 25, "cfH", 25, "c6=", 25, "ceHelp ", 25, "cfQ", 25, "c6=", 25, "ceQuit. ", 0
s_mv     .text 27, "[1;60H", 25, "ce", 0
s_mn     .text 27, "[1;73H", 25, "ce", 0
s_cur    .text 27, "[19;62H", 0
s_quit   .text 27, "[21;1H", 25, "cbAre you sure you wish to quit you yellow bellied coward? (y/N)", 0
s_boom   .text 27, "[21;1H", 25, "c9BOOM! ", 25, "cbYour body parts are everywhere.", 0
s_win    .text 27, "[21;1H", 25, "cbCongratulations! ", 25, "caYou cleared the minefield!", 0
s_again  .text 25, "ce Play again? (y/N)? ", 0
s_yes    .text 25, "cfYes", 0
s_no     .text 25, "cfNo", 0
s_leave  .text 27, "[?25h", 25, "n1", 0
s_anykey .text 25, "cePress any key to return to the game.", 0
s_nl     .text 25, "n1", 0
s_lbhead .text 25, "f1", 25, "cbMinesweeper Leaderboard", 25, "n2", 0
s_none   .text 25, "caNobody has cleared the minefield yet.", 25, "n2", 0
s_lw1    .text 25, "caLast winner: ", 25, "cf", 0
s_lw2    .text " ", 25, "cacleared mine level ", 25, "cf", 0
s_lw3    .text 25, "ca in ", 25, "cf", 0
s_lw4    .text 25, "ca moves.", 25, "n2", 0
s_wins   .text 25, "caWins: ", 25, "cf", 0
s_booms  .text 25, "caMines hit: ", 25, "cf", 0
s_help   .text 25, "f1", 25, "cf                               Minesweeper Help", 25, "n2"
        .text 25, "cbObjective: ", 25, "caClear the minefield without detonating any mines.", 25, "n2"
        .text 25, "cbControls:", 25, "n2"
        .text 25, "cfARROW KEYS", 25, "c6=", 25, "ceMove Cursor ", 25, "cfSPACE", 25, "c6=", 25, "ceReveal", 25, "c6 "
        .text 25, "cfF", 25, "c6=", 25, "ceFlag/Unflag ", 25, "cfL", 25, "c6=", 25, "ceLeaderBoard ", 25, "cfH", 25, "c6=", 25, "ceHelp "
        .text 25, "cfQ", 25, "c6=", 25, "ceQuit", 25, "n2"
        .text 25, "cbGameplay:", 25, "n2"
        .text 25, "c7When you reveal a square, it will either be empty (no adjacent mines),", 25, "n1"
        .text "contain a number (indicating how many adjacent mines there are), or", 25, "n1"
        .text "be a mine (which ends the game).", 25, "n2"
        .text 25, "c27If you reveal an empty square, all adjacent empty squares will also be", 25, "n1"
        .text "revealed automatically, along with any numbered squares bordering them.", 25, "n2"
        .text 25, "cePress any key to return to the game.", 0
