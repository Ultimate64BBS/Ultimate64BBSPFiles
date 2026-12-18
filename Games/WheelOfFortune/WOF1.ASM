; WOF1.ASM - part 1 of Wheel of Fortune: the ANSI board (80 columns). The main part calls it with api_part:
;   function 0 draws what changes on the board (GAME.ANS is the frame), function 1 shows the message of a new board.
        .include "WOFDEF.INC"
        * = $E000
        #pf_header pf_enter, pf_input

pf_enter
        cmp #0                  ; (A = the function)
        beq _f0
        cmp #1
        beq box_banner
        cmp #2
        beq _f2
        cmp #3
        beq animate
        cmp #4
        bne _f5
        jmp bouncer
_f5     cmp #5
        bne _f9
        jmp th_timer
_f9     clc
        lda #0
        rts
_f0     jmp show_board_ansi
_f2     lda ST_BRD              ; (the PETSCII board's menu is part 7's)
        cmp #2
        beq _f2x
        lda #<m_menu            ; function 2: the main menu box (WOFMENU.INC), a line at a time
        sta ST_T2
        lda #>m_menu
        sta ST_T3
_m1     lda ST_T2
        ldy ST_T3
        sta PTR
        sty PTR+1
        ldy #0
        lda (PTR),y
        beq _m9
_m2     iny
        lda (PTR),y
        bne _m2
        iny                     ; the next line starts after the zero
        tya
        clc
        adc ST_T2
        pha
        lda ST_T3
        adc #0
        pha
        lda ST_T2
        ldy ST_T3
        jsr api_mci
        pla
        sta ST_T3
        pla
        sta ST_T2
        jmp _m1
_m9     jsr th_start            ; the menu theme (ANSI music callers only)
_f2x    clc
        lda #0
        rts

pf_input
        clc
        lda #PF_LEAVE
        rts

; ---------------------------------------------------------------- the ANSI board (GAME.ANS is the frame)
; Everything that changes is drawn over the frame at the places of the original board: the tiles (4 rows of 20),
; the clue and author, free spins, winnings, the guessed letters and the prompt. Messages go in the box (row 19).

; out_a: A = a byte into the output buffer (SC_BUF). Keeps Y.
out_a   ldx ST_OX
        cpx #118                ; never past SC_BUF (it ends at $B600, where the board keeps its command table)
        bcc _oa
        pha
        tya
        pha
        lda PTR                 ; the service call clobbers $FB-$FE
        pha
        lda PTR+1
        pha
        jsr out_flush
        pla
        sta PTR+1
        pla
        sta PTR
        pla
        tay
        pla
        ldx #0
_oa     sta SC_BUF,x
        inc ST_OX
        rts

; out_s: AY = a zero ended string into the buffer
out_s   sta PTR
        sty PTR+1
        ldy #0
_o1     lda (PTR),y
        beq _o2
        jsr out_a
        iny
        bne _o1
_o2     rts

; out_flush: the buffer to the caller
out_flush
        ldx ST_OX
        beq _of
        lda #0
        sta SC_BUF,x
        sta ST_OX
        lda #<SC_BUF
        ldy #>SC_BUF
        jsr api_print
_of     rts

; out_col: A = 0 white, 1 yellow, 2 black (on the green of the tiles); nothing is sent when it is the colour already
out_col cmp ST_SC
        beq _oc
        sta ST_SC
        tax
        lda cl_lo,x
        ldy cl_hi,x
        jmp out_s
_oc     rts

; out_at: X = row, Y = column into the buffer as ESC [ row ; col H
out_at  stx ST_I
        sty ST_CH
        lda #27
        jsr out_a
        lda #'['
        jsr out_a
        lda ST_I
        jsr out_dec2
        lda #';'
        jsr out_a
        lda ST_CH
        jsr out_dec2
        lda #'H'
        jmp out_a

; out_dec2: A (0..99) as two digits
out_dec2
        ldy #'0'
_d1     cmp #10
        bcc _d2
        sbc #10
        iny
        bne _d1
_d2     pha
        tya
        jsr out_a
        pla
        ora #'0'
        jmp out_a

; out_sp: A blanks
out_sp  tay
_sp1    cpy #0
        beq _sp2
        lda #' '
        jsr out_a
        dey
        jmp _sp1
_sp2    rts

show_board_ansi                 ; (function 0)
        jsr wrap_rows
        lda #0
        sta ST_OX
        sta ST_CONS
        sta ST_VOW
        lda #255
        sta ST_SC
        lda #0
        sta ST_ROW
_bt     jsr tile_row
        inc ST_ROW
        lda ST_ROW
        cmp #4
        bcc _bt
        ; the clue: the category, 20 characters, black on green
        ldx #16
        ldy #12
        jsr out_at
        lda #<s_sgrk
        ldy #>s_sgrk
        jsr out_s
        lda #0
        sta ST_J
_cl1    ldx ST_J
        lda ST_CACHE,x
        beq _cl2
        cmp #'|'
        beq _cl2
        cpx #20
        bcs _cl2
        jsr out_a
        inc ST_J
        bne _cl1
_cl2    lda #20
        sec
        sbc ST_J
        jsr out_sp
        ldx #16                 ; the author: the board's own name for now
        ldy #41
        jsr out_at
        lda #<s_author
        ldy #>s_author
        jsr out_s
        lda #7
        jsr out_sp
        lda #<s_sgr0
        ldy #>s_sgr0
        jsr out_s
        ; free spins (none yet)
        ldx #11
        ldy #78
        jsr out_at
        lda #<s_sgra
        ldy #>s_sgra
        jsr out_s
        lda ST_FREE
        cmp #10
        bcs _fr2
        ora #'0'
        jsr out_a
        lda #' '
        jsr out_a
        jmp _fr3
_fr2    jsr out_dec2
_fr3    ; winnings: this round, and the total of the caller
        ldx #14
        ldy #68
        jsr out_at
        lda ST_CASH
        ldy ST_CASH+1
        jsr put_money
        ldx #17
        ldy #68
        jsr out_at
        lda ST_TOTAL
        ldy ST_TOTAL+1
        jsr put_money
        ; cash letter: not known yet
        ldx #19
        ldy #73
        jsr out_at
        lda #<s_sgre
        ldy #>s_sgre
        jsr out_s
        lda R_FL                ; the letter once it is found
        and #1
        beq _cq
        lda R_CL
        jsr out_a
        lda #' '
        jsr out_a
        jsr out_a
        jmp _cqx
_cq     lda #'?'
        jsr out_a
        jsr out_a
        jsr out_a
_cqx        ; the guessed letters
        ldx #20
        ldy #20
        jsr out_at
        lda #<s_sgrf
        ldy #>s_sgrf
        jsr out_s
        lda #'A'
        sta ST_CUR
_gl     lda ST_CUR
        jsr letter_called
        bcc _gl2
        lda ST_CUR
        jsr out_a
        lda #' '
        jsr out_a
        jmp _gl3
_gl2    lda #' '
        jsr out_a
        jsr out_a
_gl3    inc ST_CUR
        lda ST_CUR
        cmp #'Z'+1
        bne _gl
        ; the wheel: what the last spin gave
        ldx #21
        ldy #67
        jsr out_at
        lda #<s_sgrf
        ldy #>s_sgrf
        jsr out_s
        lda #10
        jsr out_sp
        ldx #21
        ldy #67
        jsr out_at
        lda ST_SPOT
        beq _wx
        cmp #12
        bcs _wn
        lda #'$'
        jsr out_a
        jsr out_flush
        lda ST_VAL
        ldy ST_VAL+1
        jsr api_num
        jmp _wx
_wn     sec
        sbc #12
        asl
        tax
        lda wn_t,x
        ldy wn_t+1,x
        jsr out_s
_wx     ; the prompt
        ldx #21
        ldy #3
        jsr out_at
        lda #<s_sgr0
        ldy #>s_sgr0
        jsr out_s
        jsr out_flush
        lda ST_PHASE
        bne _bp1
        jsr can_u
        bcs _bpu
        lda #<s_prompt0
        ldy #>s_prompt0
        jsr api_mci
        jmp _bp2
_bpu    lda #<s_prompt0u
        ldy #>s_prompt0u
        jsr api_mci
        jmp _bp2
_bp1    lda #<s_prompt1
        ldy #>s_prompt1
        jsr api_mci
_bp2    lda #<s_clr30           ; ESC [ s, 30 blanks, ESC [ u: what the caller typed before is gone, the cursor stays
        ldy #>s_clr30
        jsr api_print
        clc
        lda #0
        rts

; put_money: AY = a number, shown as $n in a field of 10 characters (centred), in green
        .include "WOFU.INC"

put_money
        sta ST_MV
        sty ST_MV+1
        ldx #0                  ; X+1 = the digits
_pm1    cpx #4
        bcs _pm3
        lda ST_MV+1
        cmp thr_hi,x
        bcc _pm3
        bne _pm2
        lda ST_MV
        cmp thr_lo,x
        bcc _pm3
_pm2    inx
        bne _pm1
_pm3    inx                     ; X = the digits
        stx ST_PI
        lda #9                  ; the characters: $ and the digits; (10 - that) / 2 blanks before
        sec
        sbc ST_PI
        lsr a
        sta ST_PAD
        jsr out_sp
        lda #<s_sgr2
        ldy #>s_sgr2
        jsr out_s
        lda #'$'
        jsr out_a
        lda #<s_sgra
        ldy #>s_sgra
        jsr out_s
        jsr out_flush
        lda ST_MV
        ldy ST_MV+1
        jsr api_num
        lda #9
        sec
        sbc ST_PI
        sec
        sbc ST_PAD              ; the blanks after: 10 - (1 + digits) - before
        jsr out_sp
        lda #<s_sgr0
        ldy #>s_sgr0
        jmp out_s

wn_t     .word s_w12, s_w13, s_w14, s_w15
s_w12    .text "FREESPIN", 0
s_w13    .text "SURPRISE", 0
s_w14    .text "LOSETURN", 0
s_w15    .text "BANKRUPT", 0
thr_lo  .byte <10, <100, <1000, <10000
thr_hi  .byte >10, >100, >1000, >10000

; wrap_rows: the puzzle (after the | in ST_CACHE) into at most 4 lines of 20 characters, the way the original board does it:
; i = words / 2 words per line to start with, a line takes the first i words when they are shorter than 20 characters,
; else i is one less. A single word is on row 3; a puzzle of one line is on row 2. RT = start of each row, RT+4 = its length.
wrap_rows
        ldx #7
        lda #0
_wz     sta RT,x
        dex
        bpl _wz
        ldy #0
_wf     lda ST_CACHE,y
        beq _wnone
        iny
        cmp #'|'
        bne _wf
        sty ST_POS
_wl     lda ST_CACHE,y
        beq _wle
        iny
        bne _wl
_wle    sty ST_LEN
        lda #0                  ; the words
        sta ST_W
        lda #1                  ; ST_TT 1 while between words
        sta ST_TT
        ldy ST_POS
_wc     cpy ST_LEN
        bcs _wcd
        lda ST_CACHE,y
        cmp #' '
        beq _wsp
        lda ST_TT
        beq _wnx
        inc ST_W
        lda #0
        sta ST_TT
        beq _wnx
_wsp    lda #1
        sta ST_TT
_wnx    iny
        bne _wc
_wcd    lda ST_W
        beq _wnone
        lsr a
        sta ST_PI
        bne _wmain
        lda ST_POS              ; one word: row 3 (clipped to 20)
        sta RT+2
        lda ST_LEN
        sec
        sbc ST_POS
        cmp #21
        bcc _w1
        lda #20
_w1     sta RT+6
_wnone  rts
_wmain  lda #0
        sta ST_N
        lda ST_POS
        sta ST_NEXT
_wlp    lda ST_PI
        beq _wfin
        lda ST_NEXT
        cmp ST_LEN
        bcs _wfin
        lda ST_N
        cmp #4
        bcs _wfin
        ldy ST_NEXT             ; the end of the first i words
        ldx ST_PI
_wsw    cpy ST_LEN
        bcs _wse
        lda ST_CACHE,y
        cmp #' '
        bne _wsn
        dex
        beq _wse
_wsn    iny
        bne _wsw
_wse    sty ST_END
        tya
        sec
        sbc ST_NEXT
        cmp #20
        bcs _wless
        ldx ST_N
        sta RT+4,x
        lda ST_NEXT
        sta RT,x
        inc ST_N
        ldy ST_END
        iny
        sty ST_NEXT
        jmp _wlp
_wless  dec ST_PI
        jmp _wlp
_wfin   lda ST_N
        cmp #1
        bne _wdone
        lda RT                  ; one line only: row 2
        sta RT+1
        lda RT+4
        sta RT+5
        lda #0
        sta RT
        sta RT+4
_wdone  rts

; animate: function 3, one step of the reveal. The tiles of the letter ST_REV turn over one at a time (three frames,
; 0.3 s each, as the original's SPIN with delay 15): left to right, top to bottom. The board was drawn with them
; hidden. Each step draws a frame and asks the board for a timer event (api_after), so no other node is held.
; ST_N 0: look for the next tile, 1..3 the frames, 4 the tile itself. ST_ROW/ST_J: where it is.
animate
        lda ST_N
        beq _find
        cmp #4
        bne _afr
        jsr final               ; the whole tile with its letter, then on to the next one
        inc ST_J
_find   jsr wrap_rows
        jsr find_next
        bcs _end
        lda #1
        sta ST_N
_afr    jsr flip
        lda #9                  ; 0.15 s
        jsr api_after
        inc ST_N
_ax     clc
        lda #0
        rts
_end    lda #<s_rest            ; the cursor back at the prompt
        ldy #>s_rest
        jsr api_print
        lda #0
        sta ST_REV
        sta ST_N
        beq _ax
s_rest  .text 27, "[u", 0

; find_next: from the tile ST_ROW / ST_J on, the next tile of the letter ST_REV. C=1 none
find_next
_fr     jsr row_pad
_fj     lda ST_J
        cmp #20
        bcs _fnr
        lda #1                  ; (not 0: the hidden letters are not counted again)
        sta ST_K
        jsr cell_char
        lda ST_TT
        cmp #1
        bne _fn
        lda ST_CH
        cmp ST_REV
        bne _fn
        clc
        rts
_fn     inc ST_J
        bne _fj
_fnr    inc ST_ROW
        lda ST_ROW
        cmp #4
        bcs _fno
        lda #0
        sta ST_J
        beq _fr
_fno    sec
        rts

; tile_at: the cursor to the line ST_K of the tile ST_J of the row ST_ROW
tile_at lda ST_ROW
        asl a
        adc ST_ROW
        adc #3
        adc ST_K
        tax
        lda ST_J
        asl a
        adc ST_J
        adc #3
        tay
        jmp out_at

; flip: frame ST_N (1..3) of the turning tile, the three frames of the original (GR_spin1..3): the narrow tile on the
; right, the tile edge on, the narrow tile on the left; three characters a line, in white
flip    lda ST_N
        asl a
        asl a
        asl a
        adc ST_N                ; 9 * N (the table starts one frame early)
        sta ST_T1
        lda #0
        sta ST_K
_fk     jsr tile_at
        lda #0
        jsr out_col
        lda #3
        sta ST_T2
        ldy ST_T1
_fc     lda ftab-9,y
        jsr out_a               ; (keeps Y)
        iny
        dec ST_T2
        bne _fc
        sty ST_T1
        inc ST_K
        lda ST_K
        cmp #3
        bcc _fk
        jmp out_flush
ftab    .byte ' ', $DA, $BF, ' ', $B3, $B3, ' ', $C0, $D9
        .byte ' ', $C2, ' ', ' ', $B3, ' ', ' ', $C1, ' '
        .byte $DA, $BF, ' ', $B3, $B3, ' ', $C0, $D9, ' '

; final: the whole tile with the letter
final   lda #0
        sta ST_K
_ff     jsr tile_at
        lda #2
        sta ST_TT
        lda ST_REV
        sta ST_CH
        jsr cell_out
        inc ST_K
        lda ST_K
        cmp #3
        bcc _ff
        jmp out_flush
; row_pad: ST_PAD = the blanks before the line of the row ST_ROW
row_pad ldx ST_ROW
        lda #0
        ldy RT+4,x
        beq _trp                ; no line in this row
        lda #20
        sec
        sbc RT+4,x
        lsr a
_trp    sta ST_PAD
        rts

; tile_row: the three screen lines of the tile row ST_ROW
tile_row
        jsr row_pad
        lda #0
        sta ST_K
_tk     lda ST_ROW              ; the screen row: 3 + 3 * row + k
        asl a
        adc ST_ROW
        adc #3
        adc ST_K
        tax
        ldy #3
        jsr out_at
        lda #0
        sta ST_J
_tc     lda ST_OX
        cmp #80
        bcc _tc1
        jsr out_flush
_tc1    jsr cell_char
        jsr cell_out
        inc ST_J
        lda ST_J
        cmp #20
        bcc _tc
        inc ST_K
        lda ST_K
        cmp #3
        bcc _tk
        jmp out_flush

; cell_char: ST_TT and ST_CH for the tile ST_J of the row ST_ROW. Counts the letters that are hidden (on the first line of a tile).
cell_char
        lda #0
        sta ST_TT
        ldx ST_ROW
        lda RT+4,x
        beq _ccx
        sta ST_I                ; the length
        lda ST_J
        sec
        sbc ST_PAD
        bcc _ccx
        cmp ST_I
        bcs _ccx
        clc
        adc RT,x
        tay
        lda ST_CACHE,y
        sta ST_CH
        cmp #' '
        beq _ccx
        cmp #'A'
        bcc _ccp
        cmp #'Z'+1
        bcs _ccp
        jsr letter_called
        bcs _ccshow
        lda ST_K
        bne _cchid
        lda ST_CH
        jsr is_vowel
        bcc _cccn
        inc ST_VOW
        jmp _cchid
_cccn   inc ST_CONS
_cchid  lda #1
        sta ST_TT
_ccx    rts
_ccshow lda #2
        sta ST_TT
        rts
_ccp    ldx #0                  ; punctuation shows from the start, digits stay hidden
_ccq    lda s_punct,x
        beq _cchid
        cmp ST_CH
        beq _ccshow
        inx
        bne _ccq

; cell_out: the line ST_K of the tile (ST_TT, ST_CH) into the buffer
cell_out
        ldx #0                  ; X = the colour of the border
        lda ST_TT
        cmp #2
        bne _co1
        ldx #1
_co1    stx ST_I
        lda ST_K
        cmp #1
        beq _comid
        txa
        jsr out_col
        lda ST_K
        bne _cobot
        lda #$DA
        jsr out_a
        lda #$C4
        jsr out_a
        lda #$BF
        jmp out_a
_cobot  lda #$C0
        jsr out_a
        lda #$C4
        jsr out_a
        lda #$D9
        jmp out_a
_comid  lda ST_I
        jsr out_col
        lda #$B3
        jsr out_a
        lda ST_TT
        beq _cosp
        cmp #1
        beq _cohid
        lda #2
        jsr out_col
        lda ST_CH
        jmp _coin
_cohid  lda #1
        jsr out_col
        lda #$DB
        jmp _coin
_cosp   lda #' '
_coin   jsr out_a
        lda ST_I
        jsr out_col
        lda #$B3
        jmp out_a

; box_banner (function 1): the message of the box when the board is new: good luck, or what the letters that are left allow
box_banner
        lda ST_BRD
        beq _bbx
        lda ST_CONS
        bne _bb1
        lda #<s_onlyv
        ldy #>s_onlyv
        jsr api_print
        jmp _bbx
_bb1    lda ST_VOW
        bne _bb2
        lda #<s_novow
        ldy #>s_novow
        jsr api_print
        jmp _bbx
_bb2    lda #<s_luck
        ldy #>s_luck
        jsr api_print
_bbx    clc
        lda #0
        rts

cl_lo   .byte <s_cw, <s_cy, <s_ck
cl_hi   .byte >s_cw, >s_cy, >s_ck

s_cw      .text 27, "[1;37;42m", 0
s_cy      .text 27, "[1;33;42m", 0
s_ck      .text 27, "[0;30;42m", 0
s_sgr0    .text 27, "[0m", 0
s_sgrk    .text 27, "[0;30;42m", 0
s_sgra    .text 27, "[1;32m", 0
s_sgr2    .text 27, "[22;32m", 0
s_sgre    .text 27, "[1;36m", 0
s_sgrf    .text 27, "[1;37m", 0
s_author  .text 27, "[0;30;42m", "Golden Temple", 0
s_punct   .text ".,!?'-():/~;<>&", 34, 0
s_clr30   .text 27, "[s"
          .fill 20, 32
          .text 27, "[u", 0
s_luck    .text 27, "[19;30H", 27, "[1;33m", 27, "[7m Good Luck! ", 27, "[0m", 27, "[u", 0
s_onlyv   .text 27, "[19;14H", 27, "[1;36m", 27, "[7m There are ONLY Vowels left in this Puzzle! ", 27, "[0m", 27, "[u", 0
s_novow   .text 27, "[19;12H", 27, "[1;31m", 27, "[7m There are NO MORE Vowels left in this Puzzle! ", 27, "[0m", 27, "[u", 0

s_prompt0 .text 25, "C", "E", "[", 25, "C", "A", "Play", 25, "C", "E", "] ", 25, "C", "F", ">>>--", 25, "C", "B", "S", 25, "C", "F", ",", 25, "C", "E", "B", 25, "C", "F", ",", 25, "C", "B", "G", 25, "C", "F", ",", 25, "C", "D", "Q", 25, "C", "F", "--> ", 0
s_prompt0u .text 25, "C", "E", "[", 25, "C", "A", "Play", 25, "C", "E", "] ", 25, "C", "F", ">>>--", 25, "C", "B", "S", 25, "C", "F", ",", 25, "C", "E", "B", 25, "C", "F", ",", 25, "C", "B", "G", 25, "C", "F", ",", 25, "C", "D", "Q", 25, "C", "F", ",", 25, "C", "9", "U", 25, "C", "F", "--> ", 0
s_prompt1 .text 25, "C", "E", "[", 25, "C", "A", "Spin", 25, "C", "E", "] ", 25, "C", "F", ">>>--", 25, "C", "B", "Pick a consonant", 25, "C", "F", "--> ", 0

is_vowel
        cmp #'A'
        beq _yes
        cmp #'E'
        beq _yes
        cmp #'I'
        beq _yes
        cmp #'O'
        beq _yes
        cmp #'U'
        beq _yes
        clc
        rts
_yes    sec
        rts

letter_called
        cmp ST_REV              ; the letter being revealed still shows hidden
        bne _lcn
        clc
        rts
_lcn    sta ST_IDX
        txa
        pha
        tya
        pha
        lda ST_IDX
        sec
        sbc #'A'
        sta ST_IDX
        lsr
        lsr
        lsr
        tax
        lda ST_REC+3,x
        sta ST_TMPM
        lda ST_IDX
        and #7
        tay
        lda ST_TMPM
_lc1b   cpy #0
        beq _lc2b
        lsr
        dey
        bne _lc1b
_lc2b   and #1
        cmp #1
        pla
        tay
        pla
        tax
        rts

; ---------------------------------------------------------------- the bouncer (function 4), from Game.ANS (PLAYGAME, READLASTPLAYER)
; Called when a caller starts a game. The last player (record 3) must wait BWAIT hours since the last game was started (the time is
; kept in record 1: bytes 24, 25 = a day number (month * 31 + day, mod 256) and the hour, 26 = 1), unless he slips past the bouncer
; (1 in 8). Out: C=0 the game starts; C=1 a message was shown (BOUNCE1.TXT thrown out, BOUNCE2.TXT slipped past, BOUNCE3.TXT waited long
; enough: the caller is no longer the last player, so P plays) and a key leads back to the menu (the main part's state 12).
BWAIT   = 2

bouncer jsr api_user             ; the sysop (level 3) always gets past the bouncer
        cpx #3
        bcc _bs
        clc
        lda #0
        rts
_bs     lda #'0'                ; a file BOUNCE0.TXT in the folder switches the bouncer off (the sysop testing alone)
        jsr bo_fnm
        jsr api_read_own
        bcs _bz
        clc
        lda #0
        rts
_bz     jsr api_clock
        bcc _b0
        clc                     ; no clock: no bouncer
        lda #0
        rts
_b0     sta PTR
        sty PTR+1
        ldy #5
        jsr bo_dg
        sta ST_T2               ; the day number now: month * 31 + day
        asl
        asl
        asl
        asl
        asl
        sec
        sbc ST_T2
        sta ST_T1
        ldy #8
        jsr bo_dg
        clc
        adc ST_T1
        sta ST_T1
        ldy #11
        jsr bo_dg
        sta ST_T4               ; the hour
        lda #3
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get       ; the last player
        bcs bo_ok
        lda SC_STORE
        beq bo_ok
        jsr api_user
        sta PTR
        sty PTR+1
        ldy #0
_b1     lda (PTR),y
        cmp SC_STORE+1,y
        bne bo_ok
        cmp #0
        beq _b2
        iny
        cpy #12
        bcc _b1
_b2     lda #1                  ; the caller is the last player: how long ago was the turn?
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        bcs bo_w
        lda SC_STORE+26
        beq bo_w
        lda ST_T1
        sec
        sbc SC_STORE+24         ; the days (mod 256: a clock set back counts as long ago)
        cmp #2
        bcs bo_w
        tax
        lda ST_T4
        sec
        sbc SC_STORE+25
        cpx #0
        beq _b3
        clc
        adc #24
_b3     bmi bo_w
        cmp #BWAIT
        bcs bo_w
        jsr api_rand
        and #7
        beq bo_s
        lda #'1'                ; thrown out
        bne bo_m
bo_s    lda #'2'                ; slipped past the bouncer
        bne bo_m
bo_w    lda #'3'                ; waited long enough
bo_m    pha
        cmp #'1'
        beq bo_n                ; (thrown out: he stays the last player; the others are not any more)
        ldx #31
        lda #0
_m0     sta SC_STORE,x
        dex
        bpl _m0
        lda #3
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_put
bo_n    pla
        pha                     ; (the digit stays on the stack until the end)
        jsr bo_fnm
        lda ST_BRD              ; the PETSCII board: clear, the mixed case set (its menu is in the upper case set)
        cmp #2
        bne _s1
        lda #<bo_cl
        ldy #>bo_cl
        jsr api_print
_s1     jsr api_read_own
        bcs _s9
        jsr api_mci
_s9     lda #0                  ; the door is open again; a key leaves (thrown out) or starts the game (state 13)
        jsr api_door
        pla
        ldx #10                 ; thrown out: state 10, a key leaves the game completely
        cmp #'1'
        beq _s8
        ldx #13
_s8     stx ST_KEYS
        lda #1
        jsr api_mode
        sec
        lda #0
        rts
bo_ok   lda #1                  ; the game may start: this is the time of the last turn now
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        bcc _o1
        ldx #31
        lda #0
_o0     sta SC_STORE,x
        dex
        bpl _o0
        lda #1
        sta SC_STORE
_o1     lda ST_T1
        sta SC_STORE+24
        lda ST_T4
        sta SC_STORE+25
        lda #1
        sta SC_STORE+26
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_put
        clc
        lda #0
        rts

; bo_dg: two digits at (PTR),y -> A
bo_dg   lda (PTR),y
        sec
        sbc #'0'
        asl
        sta ST_N2
        asl
        asl
        clc
        adc ST_N2
        sta ST_N2
        iny
        lda (PTR),y
        sec
        sbc #'0'
        clc
        adc ST_N2
        rts
; bo_fnm: PF_SCRATCH = BOUNCEn.TXT, n = A
bo_fnm  pha
        ldx #11
_s0     lda bo_fn,x
        sta PF_SCRATCH,x
        dex
        bpl _s0
        pla
        sta PF_SCRATCH+6
        rts
bo_fn   .text "BOUNCE0.TXT", 0
bo_cl   .byte $93, $0E, 0

        .include "WOFMENU.INC"

; ---- the menu theme. SyncTERM cannot stop a song once it is sent, so the theme is T1.M .. Tn.M (mkmusic.py, from the owner's MIDI), chunks of about two
; seconds: <jiffies until the next chunk is sent> ESC [ | MB ... ^N. th_start sends the first and asks for one timer (api_after); the main part passes the timer event
; here (function 5) and the next chunk follows, sent a little before the last one ends (the terminal queues it), until the menu is left (ST_KEYS <> 5) or a command
; clears ST_TH (the main part). The file after the last is missing: the song starts again (it loops). The menu reads keys in api_mode 2, so the timer does not hold them.
; ST_TH = the chunk to send next (1..).
th_start
        lda ST_TH
        bne th_rts              ; already running (the menu was drawn again): let it go on
        inc ST_TH               ; (0 -> 1: the first chunk)
        bne th_step
th_timer                        ; (the main part calls it only while ST_TH <> 0)
        lda ST_KEYS
        cmp #5
        bne th_off              ; the caller left the menu (the quit question, a page): no more
th_step jsr api_caps
        beq th_off
        ldx #4
_tp1    lda s_theme,x
        sta PF_SCRATCH,x
        dex
        bpl _tp1
        lda ST_TH
        ora #'0'
        sta PF_SCRATCH+1        ; T<n>.M
        jsr api_read_own
        bcs th_wrap             ; no such file: the song is over, and it starts again (the loop)
        sta PTR
        sty PTR+1
        inc ST_TH
        ldy #0
        lda (PTR),y             ; the jiffies until the next chunk
        pha
        lda PTR
        clc
        adc #1
        ldy PTR+1
        bcc _tg2
        iny
_tg2    jsr api_print
        pla
        jmp api_after
th_wrap lda #1                  ; the next chunk is the first again, at the next timer (at once)
        sta ST_TH
        jmp api_after
th_off  lda #0
        sta ST_TH
th_rts  rts
s_theme .null "T0.M"
