; MINES1.asm - part 1 of Minesweeper: the PETSCII screens (a caller with api_term = 2; 40 columns, or 80 with the board 20 columns in).
; The main part calls it with api_part (A = 1, X = the function). The game itself is minesweeper.asm; the static screen (frame, title, hint) is
; MINES.P40 / MINES.P80 (mkmines.py). Everything here is in the upper case character set ($8E): letters are the codes $41-$5A.
;   1 paint: the screen, every row, the counters      2 flush: the rows marked dirty (dirl/dirh) are drawn again, the cursor parks
;   3 the counters (moves, mines)                      4 BOOM   5 won   6 quit?   7 play again?   8 nothing (yes, no)   10 leave
;   11 help                                            13 the leaderboard (phase PH_DONE: leaving, no "press a key" line)
        .enc "none"
        .include "u64bbs.inc"
        .include "MSDEF.INC"
        * = $E000
        #pf_header pf_enter, pf_input

OFF     = 20                    ; the 80 column board draws the 40 column screen 20 columns in
bix     = reck                  ; the end of the string being built at PF_SCRATCH
rtmp    = ddx
ctmp    = ddy
LB1     = PF_SCRATCH+160        ; the last winner's record and a counter record (32 bytes each)
LB2     = PF_SCRATCH+192

pf_enter:
        cmp #15
        bcs pf_input._x
        tax
        lda ft_lo,x
        sta $FD
        lda ft_hi,x
        sta $FE
        jmp ($00FD)

pf_input:
        clc
        lda #PF_LEAVE
        rts
_x      clc
        rts

ft_lo   .byte <pf_input._x, <f_paint, <f_flush, <f_count, <f_boom, <f_win, <f_quit, <f_again
        .byte <pf_input._x, <pf_input._x, <f_leave, <f_help, <pf_input._x, <f_lb, <f_rec
ft_hi   .byte >pf_input._x, >f_paint, >f_flush, >f_count, >f_boom, >f_win, >f_quit, >f_again
        .byte >pf_input._x, >pf_input._x, >f_leave, >f_help, >pf_input._x, >f_lb, >f_rec

; --- building and sending a string
; bat: A = row, X = column of the 40 column screen: the cursor-move bytes (home, down, right) are appended to PF_SCRATCH at bix
bat     sta rtmp
        txa
        ldx term
        cpx #2
        bcc _a0
        clc
        adc #OFF
_a0     sta ctmp
        ldx bix
        lda #$13
        sta PF_SCRATCH,x
        inx
_dn     lda rtmp
        beq _rt
        lda #$11
        sta PF_SCRATCH,x
        inx
        dec rtmp
        bne _dn
_rt     lda ctmp
        beq _end
        lda #$1D
        sta PF_SCRATCH,x
        inx
        dec ctmp
        bne _rt
_end    stx bix
        rts

; pout: the string at PF_SCRATCH (bix long) goes out
pout    ldx bix
        lda #0
        sta PF_SCRATCH,x
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jmp api_print

; pmsg: A/Y = lines: a row, the text (zero ended); the list ends with a row 0. Each line is put at its row, from column 0
pmsg    sta pml                 ; (the pointer is kept here: $FB-$FE may be changed by every service call, api_print too)
        sty pmh
_ln     lda pml
        sta $FB
        lda pmh
        sta $FC
        ldy #0
        lda ($FB),y
        beq _done
        sta ay
        lda #0
        sta bix
        tax
        lda ay
        jsr bat
        ldy #1
_c      lda ($FB),y
        beq _e
        ldx bix
        sta PF_SCRATCH,x
        inc bix
        iny
        bne _c
_e      tya
        sec
        adc $FB
        sta pml
        lda #0
        adc $FC
        sta pmh
        jsr pout
        jmp _ln
_done   clc
        rts

; --- 1 paint
f_paint lda #<c_cls
        ldy #>c_cls
        jsr api_print
        lda #<s_name
        ldy #>s_name
        jsr api_show
        lda #$FF
        sta dirl
        sta dirh
        lda #$0F
        sta dirm
        jsr f_flush
        ; (the counters follow)
; --- 3 the counters
f_count lda #20
        ldy #3
        jsr cf
        lda moves+1
        bne _m1
        lda moves
        cmp #10
        bcs _m1
        lda #<c_zero            ; (two digits at least: 00)
        ldy #>c_zero
        jsr api_print
_m1     lda moves
        ldy moves+1
        jsr api_num
        lda #30
        ldy #3
        jsr cf
        lda mines
        cmp #10
        bcs _m2
        lda #<c_zero
        ldy #>c_zero
        jsr api_print
_m2     lda mines
        ldy #0
        jsr api_num
        clc
        rts

; cf: a field of row 0 at column A, Y wide: blanked, the cursor back at its first column
cf      pha
        sty ay
        lda #0
        sta bix
        pla
        tax
        lda #0
        jsr bat
        ldx bix
        lda #$9F                ; cyan
        sta PF_SCRATCH,x
        inx
        ldy ay
_s      lda #' '
        sta PF_SCRATCH,x
        inx
        dey
        bne _s
        ldy ay
_l      lda #$9D
        sta PF_SCRATCH,x
        inx
        dey
        bne _l
        stx bix
        jmp pout

; --- 2 the rows marked dirty are drawn again
f_flush lda #0
        sta ay
_row    ldx ay
        cpx #8
        bcs _hi
        lda bits,x
        and dirl
        jmp _t
_hi     cpx #16
        bcs _hm
        lda bits-8,x
        and dirh
        jmp _t
_hm     lda bits-16,x
        and dirm
_t      beq _nx
        lda #0
        sta bix
        lda ay
        clc
        adc #2
        ldx #1
        jsr bat
        lda #0
        sta ax
_col    jsr glyph_p
        inc ax
        lda ax
        cmp #WIDTH
        bne _col
        ldx bix                 ; reverse off at the end of the row (the cursor may have been the last square)
        lda #$92
        sta PF_SCRATCH,x
        inc bix
        jsr pout
_nx     inc ay
        lda ay
        cmp hgt
        bne _row
        lda #0
        sta dirl
        sta dirh
        sta dirm
        sta bix
        lda #24                 ; the cursor waits on the empty row under the help
        ldx #0
        jsr bat
        jsr pout
        clc
        rts

; glyph_p: the square ax,ay as colour, reverse, character appended at bix
glyph_p lda ax
        ldy ay
        jsr is_flg
        beq _nf
        lda #$96                ; a flag: a light red F
        ldx #'F'
        ldy #0
        beq _set
_nf     lda ax
        ldy ay
        jsr is_rev
        beq _hid
        jsr count_adj
        beq _blank
        tax
        lda ctab,x
        pha
        txa
        ora #'0'
        tax
        pla
        ldy #0
        beq _set
_blank  lda #$05
        ldx #' '
        ldy #0
        beq _set
_hid    lda #$9F                ; hidden: a cyan quarter block (upper left)
        ldx #$BE
        ldy #0
_set    sta dcol
        stx dsym
        sty akey
        lda showm               ; the end of a game: the mines show
        beq _nm
        lda ax
        ldy ay
        jsr is_mine
        beq _nm
        lda showm
        sta dcol
        lda #'*'
        sta dsym
        lda #0
        sta akey
_nm     lda ax                  ; the cursor: a white block (the reverse of a square that is there)
        cmp cx
        bne _out
        lda ay
        cmp cy
        bne _out
        lda #$05
        sta dcol
        lda #1
        sta akey
        lda dsym
        cmp #$BE
        bne _out
        lda #' '
        sta dsym
_out    ldx bix
        lda dcol
        sta PF_SCRATCH,x
        inx
        lda #$92
        ldy akey
        beq _rv
        lda #$12
_rv     sta PF_SCRATCH,x
        inx
        lda dsym
        sta PF_SCRATCH,x
        inx
        stx bix
        rts

; the colours of the numbers 1-8: light blue, green, light red, purple, orange, cyan, white, light grey
ctab    .byte 0, $9A, $1E, $96, $9C, $81, $9F, $05, $9B

; --- the messages
f_boom  lda #<m_boom
        ldy #>m_boom
        jmp pmsg
f_win   lda #<m_win
        ldy #>m_win
        jmp pmsg
f_quit  lda #<m_quit
        ldy #>m_quit
        jmp pmsg
f_again lda #<m_again
        ldy #>m_again
        jmp pmsg
f_leave lda #<c_leave
        ldy #>c_leave
        jmp api_print
f_help  lda #<s_help            ; (ANSI callers only: the text is here to keep the main part small)
        ldy #>s_help
        jmp api_mci

; --- 14 this win goes into the table: records 8..17, the best first (the level, then the fewer moves). The record of the newest win has byte 31 set
; (the table shows it bright); every other record is put back with 0 there
TB      = 8
NEW     = PF_SCRATCH+160
OLD     = PF_SCRATCH+192
REC     = PF_SCRATCH+224
f_rec   ldx #31
        lda #0
_c      sta NEW,x
        dex
        bpl _c
        lda #1
        sta NEW
        sta NEW+31
        lda mines
        sta NEW+1
        lda moves
        sta NEW+2
        lda moves+1
        sta NEW+3
        jsr api_user
        sta $FB
        sty $FC
        ldy #0
_h      lda ($FB),y
        beq _hd
        sta NEW+4,y
        iny
        cpy #16
        bne _h
_hd     jsr api_clock           ; AY = YYYY/MM/DD HH:MM:SS, C=1 no clock
        bcs _nc
        sta $FB
        sty $FC
        ldy #9
_d      lda ($FB),y
        sta NEW+20,y
        dey
        bpl _d
_nc     lda #0
        sta ri
        sta rc
_lp     lda ri
        clc
        adc #TB
        ldx #<OLD
        ldy #>OLD
        jsr api_store_get
        bcs _put                ; an empty slot: what we carry goes in and we are done
        lda rc
        bne _ins                ; (a record that is carried down goes in at once, a tie or not)
        lda NEW+1               ; better than what is in the slot? (a tie goes below)
        cmp OLD+1
        bcc _nx
        bne _ins
        lda NEW+3
        cmp OLD+3
        bcc _ins
        bne _nx
        lda NEW+2
        cmp OLD+2
        bcc _ins
_nx     lda OLD+31
        beq _nn
        lda #0
        sta OLD+31
        lda ri
        clc
        adc #TB
        ldx #<OLD
        ldy #>OLD
        jsr api_store_put
_nn     inc ri
        lda ri
        cmp #10
        bcc _lp
        rts                     ; (the last one fell off the table)
_ins    lda ri
        clc
        adc #TB
        ldx #<NEW
        ldy #>NEW
        jsr api_store_put
        lda #1
        sta rc
        lda #0
        sta OLD+31
        ldx #31                 ; the record that was there is carried one slot down
_cp     lda OLD,x
        sta NEW,x
        dex
        bpl _cp
        bmi _nn
_put    lda ri
        clc
        adc #TB
        ldx #<NEW
        ldy #>NEW
        jmp api_store_put
ri      .byte 0
rc      .byte 0

; --- 13 a piece of the leaderboard (the phase says which: 6-10 when leaving, 11-15 when the L key asked for it). 0: the head, 1-3: places 1-3, 4-6, 7-9,
; 4: place 10 and the foot. One event may print 400 bytes, so the main part draws one piece for each timer event.
f_lb    lda phase
        sec
        sbc #6
        cmp #5
        bcc _c
        sbc #5
_c      sta lc
        lda #0
        sta bix
        lda lc
        bne _pl
        lda term
        bne _ph
        lda #<s_head
        ldy #>s_head
        jmp api_print
_ph     lda #<c_cls
        ldy #>c_cls
        jsr api_print
        lda #<m_lbh
        ldy #>m_lbh
        jmp pmsg
_pl     sec
        sbc #1
        sta pi
        asl a
        clc
        adc pi
        sta pi                  ; the first place of this piece
        lda #3
        sta pn
        lda lc
        cmp #4
        bne _each
        lda #1
        sta pn
_each   jsr line
        inc pi
        dec pn
        bne _each
        lda lc
        cmp #4
        bne _out
        lda phase
        cmp #11
        bcs _any
        jsr clr_new             ; (shown once: it is not new any more)
        lda term
        bne _out
        lda #<s_low
        ldy #>s_low
        jsr ob_str
        jmp _out
_any    lda term
        bne _out
        lda #<s_foot
        ldy #>s_foot
        jsr ob_str
_out    jmp pout
lc      .byte 0
pi      .byte 0
pn      .byte 0
lx      .byte 0

; clr_new: the record of the newest win is not new any more
clr_new lda #0
        sta pi
_k      lda pi
        clc
        adc #TB
        ldx #<REC
        ldy #>REC
        jsr api_store_get
        bcs _n
        lda REC+31
        beq _n
        lda #0
        sta REC+31
        lda pi
        clc
        adc #TB
        ldx #<REC
        ldy #>REC
        jsr api_store_put
_n      inc pi
        lda pi
        cmp #10
        bcc _k
        rts

; line: place pi (0-9) is appended to the output
line    lda pi
        clc
        adc #TB
        ldx #<REC
        ldy #>REC
        jsr api_store_get
        lda #1
        bcc _e
        lda #0
_e      sta lx
        beq _lo                 ; the newest win is bright
        lda REC+31
        bne _hi
_lo     lda term
        bne _lp
        lda #<s_lo
        ldy #>s_lo
        bne _cc
_lp     lda #$9F
        jsr ob_put
        jmp _at
_hi     lda term
        bne _hp
        lda #<s_hi
        ldy #>s_hi
_cc     jsr ob_str
        jmp _at
_hp     lda #$9E
        jsr ob_put
_at     lda term
        bne _pa
        lda pi
        clc
        adc #7
        ldx #15
        jsr ob_goto
        jmp _rk
_pa     lda pi
        clc
        adc #4
        ldx #1
        jsr bat
_rk     lda pi
        clc
        adc #1
        ldy #0
        ldx #2
        jsr ob_dec
        lda #'.'
        jsr ob_put
        lda #' '
        jsr ob_put
        lda lx
        bne _ex
        lda #'-'
        jsr ob_put
        jsr ob_put
        jmp ob_put
_ex     lda #0
        sta nx
_nm     ldx nx
        lda REC+4,x
        bne _ch
        lda #' '
        bne _o
_ch     ldy term                ; (PETSCII, lower case set: a-z are $41-$5A, A-Z $C1-$DA)
        beq _o
        cmp #'A'
        bcc _o
        cmp #'Z'+1
        bcs _lc
        ora #$80
        bne _o
_lc     cmp #'a'
        bcc _o
        cmp #'z'+1
        bcs _o
        and #$DF
_o      jsr ob_put
        inc nx
        lda nx
        cmp #16
        bne _nm
        lda #' '
        jsr ob_put
        lda term
        bne _g1
        lda #' '
        jsr ob_put
_g1     lda REC+1
        ldy #0
        ldx #5
        jsr ob_dec
        lda #' '
        jsr ob_put
        lda term
        bne _g2
        lda #' '
        jsr ob_put
_g2     lda REC+2
        ldy REC+3
        ldx #5
        jsr ob_dec
        lda term
        bne _no
        lda #' '
        jsr ob_put
        jsr ob_put
        ldx #20
_dt     stx nx
        lda REC,x
        jsr ob_put
        ldx nx
        inx
        cpx #30
        bne _dt
_no     rts
nx      .byte 0

; --- the output buffer is PF_SCRATCH (bix long); the pieces go out in one api_print
ob_put  ldx bix
        sta PF_SCRATCH,x
        inc bix
        rts
ob_str  sta $FB
        sty $FC
        ldy #0
_l      lda ($FB),y
        beq _r
        sty ot
        jsr ob_put
        ldy ot
        iny
        bne _l
_r      rts
ot      .byte 0
; ob_goto: ESC [ A ; X H
ob_goto sta gr
        stx gc
        lda #27
        jsr ob_put
        lda #'['
        jsr ob_put
        lda gr
        ldy #0
        ldx #1
        jsr ob_dec
        lda #';'
        jsr ob_put
        lda gc
        ldy #0
        ldx #1
        jsr ob_dec
        lda #'H'
        jmp ob_put
gr      .byte 0
gc      .byte 0
; ob_dec: AY = a number, X = its width at least (blanks in front)
ob_dec  sta dl
        sty dh
        stx dw
        lda #0
        sta dn
_d      lda #0
        ldy #16
_dv     asl dl
        rol dh
        rol a
        cmp #10
        bcc _n
        sbc #10
        inc dl
_n      dey
        bne _dv
        ora #'0'
        ldx dn
        sta dt,x
        inc dn
        lda dl
        ora dh
        bne _d
_pd     lda dn
        cmp dw
        bcs _go
        lda #' '
        jsr ob_put
        dec dw
        jmp _pd
_go     ldx dn
_o      stx dx
        lda dt-1,x
        jsr ob_put
        ldx dx
        dex
        bne _o
        rts
dl      .byte 0
dh      .byte 0
dw      .byte 0
dn      .byte 0
dx      .byte 0
dt      .fill 6

pml     .byte 0                 ; the line pointer of pmsg (not $FB-$FE: a service call may change them)
pmh     .byte 0

        .include "MSBITS.INC"

c_cls    .byte $93, $0E, 0
c_leave  .byte $05, $0E, $0D, 0
c_zero   .text "0", 0
s_name   .text "MINES", 0

; the messages: a row, the text with its colour codes ($96 light red, $9A light blue, $9E yellow, $99 light green, $9F cyan, $1E green,
; $05 white, $9B light grey), a zero; the list ends with a zero row. At most 40 characters a line. The lower case set ($0E) is on: the text is
; mixed case (the encoding "petl": a to z are the codes $41-$5A, A to Z $C1-$DA). Row 23 is the help line: a message there is padded to 40
; characters, so none of the help is left standing.
        .enc "petl"
        .cdef $20, $40, $20
        .cdef $5B, $60, $5B
        .cdef "az", $41
        .cdef "AZ", $C1
m_boom   .byte 23, $96
         .text "BOOM! ", $9A, "Your body parts are everywhere.   ", 0, 0
m_win    .byte 23, $9A
         .text "Congratulations! ", $99, "Minefield cleared!     ", 0, 0
m_quit   .byte 23, $9A
         .text "Are you sure you wish to quit you       ", 0
         .byte 24
         .text "yellow bellied coward? ", $9E, "(Y/N)", 0, 0
m_again  .byte 24, $9E
         .text " Play again? (Y/N)?", 0, 0
m_lbh    .byte 1, $9E
         .text "     Minesweeper Leaderboard", 0
         .byte 3, $1E
         .text "     Name                Mines Moves", 0, 0
        .enc "none"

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

s_head  .text 27, "[2J", 27, "[1;33m", 27, "[2;29HM I N E S W E E P E R"
        .text 27, "[1;37m", 27, "[4;34HLEADERBOARD"
        .text 27, "[0;32m", 27, "[6;19HNAME", 27, "[6;37HMINES", 27, "[6;44HMOVES", 27, "[6;51HDATE", 0
s_hi    .text 27, "[1;33m", 0
s_lo    .text 27, "[0;36m", 0
s_foot  .text 27, "[1;37m", 27, "[21;19HPress any key to return to the game.", 0
s_low   .text 27, "[22;1H", 0
