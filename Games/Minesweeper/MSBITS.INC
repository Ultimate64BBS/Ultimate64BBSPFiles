; MSBITS.INC - the bit maps, the neighbours and count_adj: shared by minesweeper.asm and MINES1.asm (the parts are separate code)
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
        sta $FA
        txa
        ldy term
        clc
        adc rvo,y               ; (PETSCII: the revealed map starts 23 bytes further on)
        tax
        lda $FA
        and M_REV,x
        rts
is_flg  jsr bitadr
        ldy term
        bne _z                  ; (PETSCII has no flags)
        and M_FLG,x
        rts
_z      lda #0
        rts
set_mine jsr bitadr
        sta $FA
        lda M_MINE,x
        ora $FA
        sta M_MINE,x
        rts
set_rev jsr bitadr
        sta $FA
        txa
        ldy term
        clc
        adc rvo,y
        tax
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
        ldy term
        bne _z
        eor #$FF
        sta $FA
        lda M_FLG,x
        and $FA
        sta M_FLG,x
_z      rts
tog_flg jsr bitadr
        ldy term
        bne _z
        sta $FA
        lda M_FLG,x
        eor $FA
        sta M_FLG,x
_z      rts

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
        cmp hgt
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

bits    .byte 1, 2, 4, 8, 16, 32, 64, 128
rvo     .byte 0, 23, 23
rb_lo   .for i = 0, i < 20, i += 1
        .byte <(i*38)
        .next
rb_hi   .for i = 0, i < 20, i += 1
        .byte >(i*38)
        .next

