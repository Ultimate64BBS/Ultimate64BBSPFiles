; WOFP40.INC - the 40 column PETSCII board (included by WOF3.ASM, functions 8 and 9).
; The static screen is GAME.P40 (shown by the main part with api_show, made by mkgame.py). This draws what changes:
;   8  the puzzle tiles, the category, the letters, the last spot of the wheel, the status lines and the prompt
;   9  the message box (rows 21-23): Y = 0 clear it and put the cursor on row 21, 1 on row 22, 2 on row 23 (column 1)
; The cursor is moved with home ($13), down ($11), carriage return ($0D) and right ($1D); the code tracks where it is
; (PCR, PCC), so a row below costs a carriage return instead of a home and the downs. The board is all capitals in the mixed
; case character set ($0E: CCGMS ignores the switch to the upper case set $8E): the code keeps the plain codes $41..$5A and p_a sends them as $C1..$DA.
PCR     = ST_T1                 ; the row the cursor is on (0..24)
PCC     = ST_T2                 ; its column
GR      = ST_T3                 ; the row asked for
GC      = ST_T4                 ; the column asked for
CNT     = ST_COL                ; a counter

; ---------------------------------------------------------------- output
; p_a: A = a byte into SC_BUF, sent with api_print when the buffer is nearly full. Keeps A, loses X and Y
p_a     ldx ST_OX
        cpx #118
        bcc _pa
        pha
        jsr p_flush
        pla
        ldx #0
_pa     pha                     ; (the mixed case set: a capital is $C1-$DA; the plain $41-$5A would show small)
        cmp #$41
        bcc _pac
        cmp #$5B
        bcs _pac
        ora #$80
_pac    sta SC_BUF,x
        pla
        inx
        stx ST_OX
        rts

p_flush ldx ST_OX
        beq _pf
        lda #0
        sta SC_BUF,x
        sta ST_OX
        lda #<SC_BUF
        ldy #>SC_BUF
        jsr api_print
_pf     rts

; p_v: A = a character that shows (the cursor moves on)
p_v     cmp #'a'                ; (the player's name comes in mixed case: capitals in this set)
        bcc _pv
        cmp #'z'+1
        bcs _pv
        and #$DF
_pv     jsr p_a
        inc PCC
        rts

p_r     lda #$1D
        jsr p_a
        inc PCC
        rts

; p_sp: A blanks
p_sp    sta ST_I
        beq _px
_ps     lda #' '
        jsr p_v
        dec ST_I
        bne _ps
_px     rts

; p_str: AY = a zero ended text; bytes below $20 and $80..$9F are colour and control codes, the rest shows
p_str   sta ST_PL
        sty ST_PH
        lda #0
        sta ST_IY
_s1     lda ST_PL
        sta PTR
        lda ST_PH
        sta PTR+1
        ldy ST_IY
        lda (PTR),y
        beq _sx
        inc ST_IY
        cmp #$20
        bcc _sc
        cmp #$80
        bcc _sv
        cmp #$A0
        bcs _sv
_sc     jsr p_a
        jmp _s1
_sv     jsr p_v
        jmp _s1
_sx     rts

; p_goto: A = row, X = column
p_goto  sta GR
        stx GC
        lda ST_WIDE             ; 80 columns: the board stands 20 columns to the right. The tracked column PCC is the
        beq _g0                 ; column of the board (physical - 20); inside this routine both are physical. (A column of
        lda GC                  ; 236 is physical column 0: the 20 added wraps round.)
        clc
        adc #20
        sta GC
        lda PCC
        clc
        adc #20
        sta PCC
_g0     lda GR
        cmp PCR
        bcc _home
        bne _down
        lda GC                  ; the same row: to the right
        cmp PCC
        bcc _home
        sec
        sbc PCC
        jmp _right
_down   sec                     ; rows below: carriage returns, then the column from 0
        sbc PCR
        sta CNT
_d1     lda #$0D
        jsr p_a
        dec CNT
        bne _d1
        lda GR
        sta PCR
        lda #0
        sta PCC
        lda GC
        jmp _right
_home   lda #$13
        jsr p_a
        lda GR
        sta CNT
        beq _h2
_h1     lda #$11
        jsr p_a
        dec CNT
        bne _h1
_h2     lda GR
        sta PCR
        lda #0
        sta PCC
        lda GC
_right  sta CNT
        beq _gx
_r1     jsr p_r
        dec CNT
        bne _r1
_gx     lda ST_WIDE
        beq _gy
        lda PCC
        sec
        sbc #20
        sta PCC
_gy     rts

; p_pz: the cursor is at column 0 of the screen (after a home or a carriage return): PCC = 0, or -20 on the 80 column board
p_pz    lda #0
        ldx ST_WIDE
        beq _pz
        lda #236
_pz     sta PCC
        rts

; p_num: AY = a number, in decimal without leading zeros
p_num   sta ST_MV
        sty ST_MV+1
        lda #0
        sta ST_TT
        sta ST_I
_n1     ldx ST_I
        ldy #0
_n2     lda ST_MV+1
        cmp pw_hi,x
        bcc _n4
        bne _n3
        lda ST_MV
        cmp pw_lo,x
        bcc _n4
_n3     lda ST_MV
        sec
        sbc pw_lo,x
        sta ST_MV
        lda ST_MV+1
        sbc pw_hi,x
        sta ST_MV+1
        iny
        bne _n2
_n4     tya
        bne _n5
        lda ST_TT
        beq _n6
        tya
_n5     ora #'0'
        ldx #1
        stx ST_TT
        jsr p_v
_n6     inc ST_I
        lda ST_I
        cmp #4
        bcc _n1
        lda ST_MV
        ora #'0'
        jmp p_v

pw_lo   .byte <10000, <1000, <100, <10
pw_hi   .byte >10000, >1000, >100, >10
th_lo   .byte <10, <100, <1000, <10000
th_hi   .byte >10, >100, >1000, >10000

; p_digits: AY = a number, A = how many digits it has
p_digits
        sta ST_MV
        sty ST_MV+1
        ldx #1
        ldy #0
_d1     lda ST_MV+1
        cmp th_hi,y
        bcc _dx
        bne _d2
        lda ST_MV
        cmp th_lo,y
        bcc _dx
_d2     inx
        iny
        cpy #4
        bcc _d1
_dx     txa
        rts

; p_called: A = a letter. C=1 when it was called
p_called
        sec
        sbc #'A'
        pha
        lsr a
        lsr a
        lsr a
        tax
        lda ST_REC+3,x
        sta ST_TMPM
        pla
        and #7
        tay
        lda ST_TMPM
_c1     cpy #0
        beq _c2
        lsr a
        dey
        jmp _c1
_c2     and #1
        beq _cn
        sec
        rts
_cn     clc
        rts

; p_vowel: A = a letter. C=1 for A E I O U
p_vowel ldx #4
_v1     cmp vows,x
        beq _vy
        dex
        bpl _v1
        clc
        rts
_vy     sec
        rts
vows    .text "AEIOU"

; ---------------------------------------------------------------- the puzzle
; p_wrap: the puzzle (after the | in ST_CACHE) into at most 4 lines for the tile rows of 12, 14, 14 and 12: the words are
; taken one by one and a word goes on the line when it fits (the same rule as puzconv.py, which leaves out the puzzles
; that do not fit). RT start (4 bytes), RT+4 length (4 bytes), ST_N lines, ST_W the first tile row: 1 for one or two
; lines, else 0 (a line of 12 on row 1 or 2 is still no wider than 14).
p_wrap  ldx #7
        lda #0
_w0     sta RT,x
        dex
        bpl _w0
        sta ST_N
        sta ST_W
        ldy #0
_w1     lda ST_CACHE,y
        beq _wd
        iny
        cmp #'|'
        bne _w1
        sty ST_POS
_w2     lda ST_CACHE,y
        beq _w3
        iny
        bne _w2
_w3     sty ST_LEN
        ldy ST_POS
_wl     cpy ST_LEN
        bcs _wd
        lda ST_CACHE,y
        cmp #' '
        bne _ws
        iny
        bne _wl
_ws     sty ST_NEXT             ; the start of the word
_we     iny
        cpy ST_LEN
        bcs _wf
        lda ST_CACHE,y
        cmp #' '
        bne _we
_wf     sty ST_END              ; one past its end
        lda ST_N
        beq _new
        tax
        dex                     ; the last line
        lda ST_END
        sec
        sbc RT,x                ; its length with the word
        cmp caps,x
        bcc _ext
        beq _ext
_new    ldx ST_N
        cpx #4
        bcs _wd
        lda ST_NEXT
        sta RT,x
        lda ST_END
        sec
        sbc ST_NEXT
        sta RT+4,x
        inc ST_N
        jmp _wn
_ext    sta RT+4,x
_wn     ldy ST_END
        jmp _wl
_wd     lda ST_N
        cmp #3
        bcs _wx
        lda #1
        sta ST_W
_wx     rts

caps    .byte 12, 14, 14, 12
x0t     .byte 8, 6, 6, 8
s_punct40 .text ".,!?'-():/~;<>&", 34, 0

; p_tile: the kind of the tile ST_J of the row ST_ROW: ST_TT 0 none, 1 hidden, 2 shows ST_CH. Counts the hidden letters.
p_tile  lda #0
        sta ST_TT
        lda ST_END
        cmp #255
        beq _tx
        lda ST_J
        sec
        sbc ST_PAD
        bcc _tx
        cmp ST_LEN
        bcs _tx
        ldx ST_END
        clc
        adc RT,x
        tay
        lda ST_CACHE,y
        sta ST_CH
        cmp #' '
        beq _tx
        cmp #'A'
        bcc _tp
        cmp #'Z'+1
        bcs _tp
        lda ST_CH               ; the letter being revealed: hidden, or in the reveal the tile that is turning
        cmp ST_REV
        bne _t1
        lda ST_FW
        beq _t2
        ldx ST_POS              ; the reveal: tile number ST_POS of this letter against the turning one (ST_SN)
        inc ST_POS
        cpx ST_SN
        bcc _tshow
        bne _t2
        lda #3
        sta ST_TT
        rts
_t1     jsr p_called
        bcs _tshow
_t2     lda ST_CH
        jsr p_vowel
        bcc _tc
        inc ST_VOW
        jmp _thid
_tc     inc ST_CONS
_thid   lda #1
        sta ST_TT
_tx     rts
_tshow  lda #2
        sta ST_TT
        rts
_tp     ldx #0                  ; punctuation shows from the start, digits stay hidden
_tq     lda s_punct40,x
        beq _thid
        cmp ST_CH
        beq _tshow
        inx
        bne _tq

; ---------------------------------------------------------------- function 8: the board
p40_board
        lda #0
        sta ST_OX
        sta ST_FW               ; (not in a reveal)
        sta PCR
        jsr p_pz
        lda ST_REV              ; a letter was found: its tiles start the reveal hidden
        beq _b0
        lda #0
        sta ST_SN
        sta ST_SB
_b0     lda #$13                ; the cursor is somewhere: home
        jsr p_a
        jsr p_tiles
        jsr p_category
        jsr p_letters
        jsr p_flush             ; the wheel at rest is drawn by part 4 (function 7), which leaves the cursor anywhere
        lda #4
        ldx #7
        ldy #0
        jsr api_part
        lda #0
        sta ST_OX
        sta PCR
        jsr p_pz
        lda #$13
        jsr p_a
        jsr p_status
        jsr p_prompt
        jsr p_flush
        clc
        lda #0
        rts

; p_tiles: wrap the puzzle and draw the four tile rows
p_tiles lda #0
        sta ST_CONS
        sta ST_VOW
        jsr p_wrap
        lda #0
        sta ST_POS              ; (the tiles of the revealed letter seen so far)
        sta ST_ROW
_tr     ldx ST_ROW
        lda caps,x
        sta ST_K
        lda x0t,x
        sta ST_PI
        lda ST_ROW              ; the line on this tile row
        sec
        sbc ST_W
        bcc _tn
        cmp ST_N
        bcs _tn
        tax
        stx ST_END
        lda RT+4,x
        sta ST_LEN
        lda RT,x
        sta ST_NEXT
        lda ST_K
        sec
        sbc ST_LEN
        lsr a
        sta ST_PAD
        jmp _tg
_tn     lda #255
        sta ST_END
_tg     lda ST_ROW
        asl a
        clc
        adc #4
        ldx ST_PI
        jsr p_goto
        lda #$12                ; reverse on: a tile is a coloured block
        jsr p_a
        lda #255
        sta ST_SC
        lda #0
        sta ST_J
_tj     jsr p_tile
        jsr p_tcol
        cmp ST_SC
        beq _ts
        sta ST_SC
        jsr p_a
_ts     lda #' '
        ldx ST_TT
        cpx #2
        beq _tlet
        bcc _tput
        ldx ST_SB               ; turning: the letter shows on the last frame
        cpx #3
        bcc _tput
_tlet   lda ST_CH
_tput   jsr p_v
        inc ST_J
        lda ST_J
        cmp ST_K
        bcs _te
        jsr p_r                 ; the gap between two tiles
        jmp _tj
_te     lda #$92
        jsr p_a
        inc ST_ROW
        lda ST_ROW
        cmp #4
        bcc _tr
        rts

; p_tcol: the colour of the tile ST_TT: green slot, white tile, or a frame colour of the turning one
p_tcol  lda ST_TT
        beq _g
        cmp #3
        beq _f
        lda #$05
        rts
_g      lda #$1E
        rts
_f      ldx ST_SB
        lda fcol,x
        rts
fcol    .byte $9E, $9F, $05, $9E

; function 10: one frame of the reveal of the letter ST_REV. The tiles of that letter turn one after the other (ST_SN is the
; tile, ST_SB the frame 0..3: yellow, cyan, white, yellow with the letter); then the board is drawn again.
p40_rev lda #0
        sta ST_OX
        sta PCR
        jsr p_pz
        lda #1
        sta ST_FW
        lda #$13
        jsr p_a
        jsr p_tiles
        lda ST_SN
        cmp ST_POS
        bcs _rd                 ; every tile turned
        lda #$90                ; the cursor waits on row 23, black
        jsr p_a
        lda #23
        ldx #0
        jsr p_goto
        jsr p_flush
        inc ST_SB
        lda ST_SB
        cmp #4
        bcc _rw
        lda #0
        sta ST_SB
        inc ST_SN
_rw     lda #2
        jsr api_after
        clc
        lda #0
        rts
_rd     lda #0
        sta ST_REV
        jmp p40_board

; the category, centred on row 12 after "CATEGORY: "
p_category
        ldy #0
_k1     lda ST_CACHE,y
        beq _k2
        cmp #'|'
        beq _k2
        cpy #20
        bcs _k2
        iny
        bne _k1
_k2     sty ST_LEN
        lda #12
        ldx #1
        jsr p_goto
        lda #38
        jsr p_sp
        lda #30
        sec
        sbc ST_LEN
        lsr a
        tax
        lda #12
        jsr p_goto
        lda #<s_cat40
        ldy #>s_cat40
        jsr p_str
        lda #0
        sta ST_J
_k3     ldx ST_J
        cpx ST_LEN
        bcs _kx
        lda ST_CACHE,x
        jsr p_v
        inc ST_J
        jmp _k3
_kx     rts

; the letters: two rows of 13; called letters grey, vowels cyan, the others white
p_letters
        lda #14
        ldx #7
        jsr p_goto
        lda #'A'
        sta ST_CH
_l1     lda ST_CH
        cmp #'N'
        bne _l2
        lda #15
        ldx #7
        jsr p_goto
_l2     lda ST_CH
        jsr p_called
        bcs _ld
        lda ST_CH
        jsr p_vowel
        bcs _lv
        lda #$05
        bne _lo
_lv     lda #$9F
        bne _lo
_ld     lda #$97                ; called: dark grey (the C128 80 column chip shows $97 as teal: medium grey there)
        ldx ST_WIDE
        beq _lo
        lda #$98
_lo     jsr p_a
        lda ST_CH
        jsr p_v
        lda ST_CH
        cmp #'M'
        beq _ln
        cmp #'Z'
        beq _lx
        jsr p_r
_ln     inc ST_CH
        jmp _l1
_lx     rts

s_cat40 .byte $9F
        .text "CATEGORY: ", $05, 0
s_qqq   .text "???", 0

; status lines: player and round cash on row 19, total, free spins and the cash letter on row 20
p_status
        lda #19
        ldx #8
        jsr p_goto
        lda #$05
        jsr p_a
        jsr api_user
        jsr p_str
        lda #21
        sec
        sbc PCC
        jsr p_sp
        lda #19
        ldx #28
        jsr p_goto
        lda #$9E
        jsr p_a
        lda #'$'
        jsr p_v
        lda ST_CASH
        ldy ST_CASH+1
        jsr p_num
        lda #38
        sec
        sbc PCC
        jsr p_sp
        lda #20
        ldx #7
        jsr p_goto
        lda #$9E
        jsr p_a
        lda #'$'
        jsr p_v
        lda ST_TOTAL
        ldy ST_TOTAL+1
        jsr p_num
        lda #16
        sec
        sbc PCC
        jsr p_sp
        lda #20
        ldx #28
        jsr p_goto
        lda #$05
        jsr p_a
        lda ST_FREE
        ldy #0
        jsr p_num
        lda #30
        sec
        sbc PCC
        jsr p_sp
        lda #20
        ldx #35
        jsr p_goto
        lda R_FL
        and #1
        beq _q
        lda R_CL
        jsr p_v
        lda #2
        jmp p_sp
_q      lda #<s_qqq
        ldy #>s_qqq
        jmp p_str

; the prompt on row 24: what the caller can type; the cursor ends behind it
p_prompt
        lda #24
        ldx #1
        jsr p_goto
        lda ST_PHASE
        bne _p1
        jsr can_u
        bcs _pu
        lda #<s_pr0
        ldy #>s_pr0
        jmp _pp
_pu     lda #<s_pru
        ldy #>s_pru
        jmp _pp
_p1     cmp #3                  ; 3: the turn is over
        bne _p1b
        lda #<s_prt
        ldy #>s_prt
        jmp _pp
_p1b    lda #<s_pr1
        ldy #>s_pr1
_pp     jsr p_str
        lda #38                 ; blank what was behind the prompt, then back to its end
        sec
        sbc PCC
        sta ST_J
        jsr p_sp
_pb     lda ST_J
        beq _pbx
        lda #$9D
        jsr p_a
        dec PCC
        dec ST_J
        jmp _pb
_pbx    rts

; the prompts: the key of each command in cyan (S)PIN B)UY G)UESS Q)UIT, U)SE the previous funds)
s_pr0   .byte $9E
        .text "[PLAY] ", $9F, "S", $05, ")PIN ", $9F, "B", $05, ")UY VOWEL ", $9F, "G", $05, ")UESS ", $9F, "Q", $05, ")UIT ", 0
s_pru   .byte $9E
        .text "[PLAY] ", $9F, "S", $05, ")PIN ", $9F, "B", $05, ")UY ", $9F, "G", $05, ")UESS ", $9F, "U", $05, ")SE ", $9F, "Q", $05, ")UIT ", 0
s_prt   .byte $9E
        .text "[TURN OVER] ", $9F, "PRESS A KEY", $05, " ", 0
s_pr1   .byte $9E
        .text "[SPIN] ", $05, "PICK A ", $9F, "CONSONANT", $05, " (LETTER KEY) ", 0

; ---------------------------------------------------------------- function 9: the message box
; Y = 0 clear rows 21-23 and put the cursor on row 21, column 1; 1 only put it on row 22, column 1; 2 clear the box, write
; "ANSWER (ESC CANCELS):" on row 21 and put the cursor on row 22 (the answer then has two full rows, 39 and 40 characters)
p40_box lda #0
        sta ST_OX
        sta PCR
        jsr p_pz
        lda #$13
        jsr p_a
        lda #$05                ; white
        jsr p_a
        lda ST_TT               ; (Y of the call)
        cmp #1
        beq _b1
        ldx #0                  ; the three rows in one go: 120 blanks wrap from row 21 to the start of row 24
        lda #120                ; (80 columns: 240 blanks from screen column 0, which a message that wrapped may have reached)
        ldy ST_WIDE
        beq _bw
        ldx #236
        lda #240
_bw     pha
        lda #21
        jsr p_goto
        pla
        jsr p_sp
        lda #24
        sta PCR
        jsr p_pz
        lda #21
        ldx #1
        jsr p_goto
        lda ST_TT
        cmp #2
        bne _bx
        lda #<s_ans
        ldy #>s_ans
        jsr p_str
_b1     lda #22
        ldx #1
        jsr p_goto
_bx     jsr p_flush
        clc
        lda #0
        rts
s_ans   .text "ANSWER (ESC CANCELS):", 0

        .include "WOFU.INC"
