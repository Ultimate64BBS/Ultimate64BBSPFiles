; WOFSPN.INC - the wheel of the 40 column PETSCII board (part 4, functions 4 and 5).
; The wedge row (screen row 17) is a ribbon of the 24 places, 9 columns each (8 of text and a black gap); it scrolls to the left past the pointer
; (columns 18-21 of the bands above and below) and slows down, and the place ST_T2 stops under the pointer (text in columns 16-23).
; State (PF_STATE): ST_SX the ribbon position at column 0 (0..215), ST_SN the columns still to go, ST_SW 1 first picture,
; 2 turning, 3 blinking, 255 stopped; ST_SB the half blinks left.
RIBL    = PF_SCRATCH+16         ; the six wedges that show, 8 characters each
RIBC    = PF_SCRATCH+64         ; their colours

; w_init (function 4): ST_T2 = the place it stops at, ST_SN = the places it turns
w_init  lda ST_SN
        sta ST_T3
        asl a
        asl a
        asl a
        clc
        adc ST_T3               ; the columns to go: 9 a place (24 places: 216)
        sta ST_SN
        jsr w_calc
        lda #1
        sta ST_SW
        lda #0
        sta ST_SB
        lda #3
        jmp w_after

; w_calc: ST_T2 = the place, ST_SN = the columns still to go -> ST_SX = the ribbon position at column 0
w_calc
        lda ST_T2
        sta ST_T3
        asl a
        asl a
        asl a
        clc
        adc ST_T3               ; 9 a place
        cmp #16                 ; the ribbon position that puts the place at column 16
        bcc _lo
        sec
        sbc #16
        jmp _o1
_lo     clc
        adc #200
_o1     sta ST_T3
        lda #216                ; and the start: the columns to go before that
        sec
        sbc ST_SN
        clc
        adc ST_T3
        bcs _o3
        cmp #216
        bcc _o2
_o3     sbc #216
_o2     sta ST_SX
        rts

; w_rest (function 7): the wheel at rest, as the last spin left it (R_LAST is the place 1..24, 0 before the first spin)
w_rest  lda R_LAST
        beq _r0
        sec
        sbc #1
_r0     sta ST_T2
        lda #0
        sta ST_SN
        sta ST_SW
        sta ST_SB
        jsr w_calc
        jmp w_draw

w_after jsr api_after
        clc
        lda #0
        rts

; w_tick (function 5): one step. A = 1 when the wheel has stopped and blinked
w_tick  lda ST_SW
        cmp #1
        bne _t2
        jsr w_draw
        lda #2
        sta ST_SW
        lda #3
        jmp w_after
_t2     cmp #2
        bne _t3
        lda ST_SN               ; 4 columns a step while far, then 2, then 1
        ldx #1
        cmp #25
        bcc _s1
        ldx #2
        cmp #65
        bcc _s1
        ldx #4
_s1     stx ST_T3
        lda ST_SX
        clc
        adc ST_T3
        cmp #216
        bcc _o
        sbc #216
_o      sta ST_SX
        lda ST_SN
        sec
        sbc ST_T3
        sta ST_SN
        jsr w_draw
        lda ST_SN
        bne _d
        lda #3                  ; stopped: it stays for a moment, then the result
        sta ST_SW
        lda #0
        sta ST_SB
        lda #30
        jmp w_after
_d      ldx #1                  ; the delay grows as it slows down
        cmp #65
        bcs _dd
        ldx #2
        cmp #25
        bcs _dd
        ldx #3
        cmp #13
        bcs _dd
        ldx #5
        cmp #7
        bcs _dd
        ldx #8
_dd     txa
        jmp w_after
_t3     lda ST_SB
        beq _t4
        dec ST_SB
        jsr w_draw
        lda #8
        jmp w_after
_t4     lda #255                ; the result comes with the next call of the spin
        sta ST_SW
        jsr w_box               ; its message goes in the message box
        clc
        lda #1
        rts

; w_box: the cursor to row 21, column 1, in white
w_box   lda #0
        sta ST_OX
        lda #$13
        jsr w_a
        lda #21
        sta ST_J
_bh     lda #$11
        jsr w_a
        dec ST_J
        bne _bh
        lda #$1D
        jsr w_a
        jsr w_off
        lda #$05
        jsr w_a
        jmp w_fl

; w_off: on the 80 column board the cursor moves 20 columns to the right (the board stands in the middle)
w_off   lda ST_WIDE
        beq _wo
        lda #20
        sta ST_J
_wr     lda #$1D
        jsr w_a
        dec ST_J
        bne _wr
_wo     rts

; w_spot: X = a place (0..23) -> A = the spot (1..16): spot 19 depends on the game (as spot_of in WOF2)
w_spot  lda spots,x
        cpx #18
        bne _sx
        lda R_FL
        and #12
        cmp #4
        bne _s1
        lda #16
        rts
_s1     lda R_FL
        and #2
        beq _s2
        lda #11
        rts
_s2     lda spots,x
_sx     rts

; w_a: A = a byte into SC_BUF (capitals as shifted codes), sent when the buffer is nearly full
w_a     ldx ST_OX
        cpx #118
        bcc _wb
        pha
        jsr w_fl
        pla
        ldx #0
_wb     pha                     ; (the mixed case set: a capital is $C1-$DA; the plain $41-$5A would show small)
        cmp #$41
        bcc _wbc
        cmp #$5B
        bcs _wbc
        ora #$80
_wbc    sta SC_BUF,x
        pla
        inx
        stx ST_OX
        rts

w_fl    ldx ST_OX
        beq _wf
        lda #0
        sta SC_BUF,x
        sta ST_OX
        lda #<SC_BUF
        ldy #>SC_BUF
        jsr api_print
_wf     rts

; w_draw: the six wedges that show are made (8 characters and a colour each), then row 17 is drawn in one go
w_draw  lda ST_SX
        ldx #0
_dv     cmp #9
        bcc _dvd
        sbc #9
        inx
        bne _dv
_dvd    sta ST_T1               ; where in its wedge the column 0 is (0..8)
        stx ST_N                ; the first place (ST_T4 holds the Surprise flag of f_spin)
        lda #0
        sta ST_K
_bw     lda ST_N
        clc
        adc ST_K
        cmp #24
        bcc _bp
        sbc #24
_bp     tax
        jsr w_spot
        sta ST_J
        tax
        lda scol2-1,x
        ldy ST_K
        sta RIBC,y
        lda ST_J
        sec
        sbc #1
        asl a
        asl a
        asl a
        tax
        lda ST_K
        asl a
        asl a
        asl a
        tay
        lda #8
        sta ST_I
_bc     lda wlbl,x
        sta RIBL,y
        inx
        iny
        dec ST_I
        bne _bc
        inc ST_K
        lda ST_K
        cmp #6
        bcc _bw
        lda #0
        sta ST_OX
        lda #$13
        jsr w_a
        lda #17
        sta ST_I
_h      lda #$11
        jsr w_a
        dec ST_I
        bne _h
        jsr w_off               ; (it uses ST_J, which is set again below)
        lda #$12
        jsr w_a
        lda #$FF
        sta ST_T3               ; the colour on the screen
        lda #0
        sta ST_K                ; the column
        sta ST_J                ; the wedge that shows there
_cl     lda ST_T1
        cmp #8
        bne _tx
        lda #' '                ; the gap between two wedges: a black block
        sta ST_I
        lda #$90
        jmp _nb
_tx     lda ST_J
        asl a
        asl a
        asl a
        clc
        adc ST_T1
        tax
        lda RIBL,x
        sta ST_I                ; the character
        ldx ST_J
        lda RIBC,x              ; and its colour
        ldx ST_SW               ; blinking: the wedge under the pointer is dark on every other half blink
        cpx #3
        bne _nb
        ldx ST_SB
        bne _bk
        beq _nb
_bk     txa
        and #1
        beq _nb
        ldx ST_K
        cpx #16
        bcc _nb
        cpx #24
        bcs _nb
        lda #' '
        sta ST_I
        lda #$90
_nb     cmp ST_T3
        beq _same
        sta ST_T3
        jsr w_a
_same   lda ST_I
        jsr w_a
        inc ST_T1
        lda ST_T1
        cmp #9
        bcc _nw
        lda #0
        sta ST_T1
        inc ST_J
_nw     inc ST_K
        lda ST_K
        cmp #40
        bcc _cl
        lda #$92
        jsr w_a
        lda #$90                ; the cursor in black
        jsr w_a
        jmp w_fl

spots   .byte 15, 10, 4, 5, 3, 1, 8, 6, 5, 12, 3, 1
        .byte 13, 2, 7, 14, 6, 4, 3, 2, 6, 9, 4, 5
scol2   .byte $9A, $99, $9F, $9E, $1E, $9C, $81, $9F, $96, $99, $9E, $1E, $9C, $81, $1C, $9E
wlbl    .text "  $100  ", "  $150  ", "  $200  ", "  $250  ", "  $300  ", "  $400  "
        .text "  $450  ", "  $500  ", "  $600  ", "  $750  ", " $1000  ", "FREESPIN"
        .text "SURPRISE", "LOSETURN", "BANKRUPT", " JACKPOT"

