; WOF3.ASM - part 3 of Wheel of Fortune: the records (the player, the winners, the hall of fame, the counters of the game).
; The main part calls it with api_part (A = 3), X = the function:
;   1 a puzzle was solved by the caller: records, millionaires (ST_MSG says what to tell)      2 load the player (ST_TOTAL, ST_WINS, ...)
;   3 the caller starts a game (the last player)                      4 a new puzzle was picked: the counters, the jackpot game
;   5 save the player (after the previous funds)
; Record layout: see WOFDEF.INC.
        .include "WOFDEF.INC"
        * = $E000
        #pf_header pf_enter, pf_input

pf_enter
        cmp #1
        bne _f2
        jmp f_win
_f2     cmp #2
        bne _f3
        jmp f_load
_f3     cmp #3
        bne _f4
        jmp f_last
_f4     cmp #4
        bne _f5
        jmp f_new
_f5     cmp #5
        bne _f6
        jsr get_handle
        jsr save_player
        jmp done
_f6     cmp #7
        bne _f6a
        lda ST_BRD              ; (the teaser tiles are for the ANSI board: the PETSCII welcome has no art to draw on)
        cmp #2
        beq done
        jmp teaser_draw
_f6a    cmp #6
        bne _f8
        jmp f_bwin
_f8     cmp #8
        bne _f9
        jmp p40_board           ; the 40 column PETSCII board (WOFP40.INC)
_f9     cmp #9
        bne _f10
        sty ST_TT
        jmp p40_box
_f10    cmp #10
        bne done
        jmp p40_rev
done    clc
        lda #0
        rts

pf_input
        clc
        lda #PF_LEAVE
        rts

        .include "WOFHB.INC"

; player_slot: A = the record of the caller (16..47)
player_slot
        lda #0
        ldy #0
_p1     ldx HB,y
        beq _p3
        clc
        adc HB,y
        iny
        bne _p1
_p3     and #31
        clc
        adc #16
        rts

; clear_rec: SC_STORE = 32 zeros
clear_rec
        ldx #31
        lda #0
_cr     sta SC_STORE,x
        dex
        bpl _cr
        rts

; get_player: the caller's record into SC_STORE. C=1: there is none (or it is another player's)
get_player
        jsr player_slot
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        bcs _gp0
        lda SC_STORE
        beq _gp0
        ldy #0
_gp1    lda SC_STORE+P_HANDLE,y
        cmp HB,y
        bne _gp0
        cmp #0
        beq _gp2
        iny
        bne _gp1
_gp2    clc
        rts
_gp0    sec
        rts

; f_load: ST_WINS, ST_TOTAL (24 bit), ST_MILLS, ST_BANKS, ST_PLAYED from the player's record (0 when there is none)
f_load  jsr get_handle
        jsr get_player
        bcc _l1
        jsr clear_rec
_l1     lda SC_STORE+P_WINS
        sta ST_WINS
        lda SC_STORE+P_WINS+1
        sta ST_WINS+1
        lda SC_STORE+P_MONEY
        sta ST_TOTAL
        lda SC_STORE+P_MONEY+1
        sta ST_TOTAL+1
        lda SC_STORE+P_MONEY+2
        sta ST_TOTAL3
        lda SC_STORE+P_MILLS
        sta ST_MILLS
        lda SC_STORE+P_BANKS    ; the bankers (low half) and the free spins held (high half)
        pha
        and #15
        sta ST_BANKS
        pla
        lsr a
        lsr a
        lsr a
        lsr a
        sta ST_FREE
        lda #0                  ; the round cash kept from the last turn: P_BWINS+1 in units of $50
        sta ST_CASH
        sta ST_CASH+1
        ldx SC_STORE+P_BWINS+1
        beq _l2
_l3     lda ST_CASH
        clc
        adc #50
        sta ST_CASH
        bcc _l4
        inc ST_CASH+1
_l4     dex
        bne _l3
_l2     lda SC_STORE+P_PLAYED
        sta ST_PLAYED
        lda SC_STORE+P_PLAYED+1
        sta ST_PLAYED+1
        jmp done

; save_player: the caller's record from the state (the bonus fields stay as they are)
save_player
        jsr get_player
        bcc _sp1
        jsr clear_rec
        lda #1
        sta SC_STORE
        ldy #0
_sp0    lda HB,y
        sta SC_STORE+P_HANDLE,y
        beq _sp1
        iny
        bne _sp0
_sp1    lda ST_WINS
        sta SC_STORE+P_WINS
        lda ST_WINS+1
        sta SC_STORE+P_WINS+1
        lda ST_TOTAL
        sta SC_STORE+P_MONEY
        lda ST_TOTAL+1
        sta SC_STORE+P_MONEY+1
        lda ST_TOTAL3
        sta SC_STORE+P_MONEY+2
        lda ST_MILLS
        sta SC_STORE+P_MILLS
        lda ST_FREE             ; free spins (at most 15) with the bankers
        cmp #16
        bcc _sp4
        lda #15
_sp4    asl a
        asl a
        asl a
        asl a
        sta ST_IDX
        lda ST_BANKS
        and #15
        ora ST_IDX
        sta SC_STORE+P_BANKS
        ldx #0                  ; the round cash in $50 (at most $12,750); a puzzle just won leaves none
        lda ST_WON
        bne _sp6
        lda ST_CASH
        sta ST_HV
        lda ST_CASH+1
        sta ST_HV+1
_sp5    lda ST_HV
        sec
        sbc #50
        tay
        lda ST_HV+1
        sbc #0
        bcc _sp6
        sta ST_HV+1
        sty ST_HV
        inx
        cpx #255
        bne _sp5
_sp6    stx SC_STORE+P_BWINS+1
        lda ST_PLAYED
        sta SC_STORE+P_PLAYED
        lda ST_PLAYED+1
        sta SC_STORE+P_PLAYED+1
        lda ST_MSG
        and #1
        beq _sp2
        ldx #2                  ; a million just won: the date
_sp3    lda ST_DT,x
        sta SC_STORE+P_DATE,x
        dex
        bpl _sp3
_sp2    jsr player_slot
        ldx #<SC_STORE
        ldy #>SC_STORE
        jmp api_store_put

; getc: the counters (record 1) into SC_BUF
getc    lda #1
        ldx #<SC_BUF
        ldy #>SC_BUF
        jsr api_store_get
        bcs _gc0
        lda SC_BUF
        bne _gc9
_gc0    ldx #31
        lda #0
_gc1    sta SC_BUF,x
        dex
        bpl _gc1
        lda #1
        sta SC_BUF
_gc9    rts

putc    lda #1
        ldx #<SC_BUF
        ldy #>SC_BUF
        jmp api_store_put

; f_win: the puzzle was solved by the caller (ST_CASH is what was won and is in ST_TOTAL already)
f_win   jsr get_handle
        lda #0
        sta ST_MSG
        inc ST_WINS
        bne _w0
        inc ST_WINS+1
_w0     jsr api_clock           ; "2026/12/02 00:30:12": the date as year, month, day
        bcs _w0a
        sta PTR
        sty PTR+1
        ldy #2
        jsr dig2
        sta ST_DT
        ldy #5
        jsr dig2
        sta ST_DT+1
        ldy #8
        jsr dig2
        sta ST_DT+2
_w0a    lda ST_TOTAL            ; a million or more: a millionaire
        cmp #<1000000
        lda ST_TOTAL+1
        sbc #>1000000
        lda ST_TOTAL3
        sbc #1000000>>16
        bcc _w1
        lda ST_TOTAL
        sec
        sbc #<1000000
        sta ST_TOTAL
        lda ST_TOTAL+1
        sbc #>1000000
        sta ST_TOTAL+1
        lda ST_TOTAL3
        sbc #1000000>>16
        sta ST_TOTAL3
        lda #1
        sta ST_MSG
        inc ST_MILLS
        lda ST_MILLS
        cmp #10                 ; ten of them: a banker
        bcc _w1
        lda #0
        sta ST_MILLS
        inc ST_BANKS
_w1     jsr save_player
        lda R_FL                ; the game record is dead until the next puzzle is picked
        ora #$80
        sta R_FL
        jsr clear_rec           ; the last winner
        lda #1
        sta SC_STORE
        lda ST_REC+1
        sta SC_STORE+1
        lda ST_REC+2
        sta SC_STORE+2
        lda ST_DT
        sta SC_STORE+3
        lda ST_DT+1
        sta SC_STORE+4
        lda ST_DT+2
        sta SC_STORE+5
        lda ST_CASH
        sta SC_STORE+6
        lda ST_CASH+1
        sta SC_STORE+7
        lda ST_WINS
        sta SC_STORE+8
        lda ST_WINS+1
        sta SC_STORE+9
        ldy #0
_w4     lda HB,y
        sta SC_STORE+10,y
        beq _w5
        iny
        bne _w4
_w5     lda #2
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_put
        jsr getc                ; the ring of the last 8 winners: counter in record 1, the winners in 56..63
        lda SC_BUF+1
        and #7
        pha
        clc
        adc #1
        and #7
        sta SC_BUF+1
        jsr putc
        pla
        clc
        adc #56
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_put
        lda ST_PLAYED           ; the hall of fame: most games played, most puzzles won, most money, most in one game
        ldy ST_PLAYED+1
        jsr hv16
        lda #5
        ldx #2
        jsr hof
        lda ST_WINS
        ldy ST_WINS+1
        jsr hv16
        lda #6
        ldx #4
        jsr hof
        lda ST_TOTAL
        sta ST_HV
        lda ST_TOTAL+1
        sta ST_HV+1
        lda ST_TOTAL3
        sta ST_HV+2
        lda #7
        ldx #8
        jsr hof
        lda ST_CASH
        ldy ST_CASH+1
        jsr hv16
        lda #8
        ldx #16
        jsr hof
        jmp done

hv16    sta ST_HV
        sty ST_HV+1
        lda #0
        sta ST_HV+2
        rts

; hof: A = the record, X = a bit of ST_MSG, ST_HV = the value (24 bit): it goes in when it beats the one there
hof     sta ST_T1
        stx ST_T2
        lda ST_T1
        ldx #<SC_BUF
        ldy #>SC_BUF
        jsr api_store_get
        bcs _hn
        lda SC_BUF
        beq _hn
        lda SC_BUF+1
        cmp ST_HV
        lda SC_BUF+2
        sbc ST_HV+1
        lda SC_BUF+3
        sbc ST_HV+2
        bcs _hx                 ; the old value is as good
_hn     lda ST_MSG
        ora ST_T2
        sta ST_MSG
        ldx #31
        lda #0
_hn1    sta SC_BUF,x
        dex
        bpl _hn1
        lda #1
        sta SC_BUF
        ldx #2
_hn4    lda ST_HV,x
        sta SC_BUF+1,x
        dex
        bpl _hn4
        ldy #0
_hn2    lda HB,y
        sta SC_BUF+5,y
        beq _hn3
        iny
        bne _hn2
_hn3    lda ST_T1
        ldx #<SC_BUF
        ldy #>SC_BUF
        jsr api_store_put
_hx     rts

; dig2: (PTR),y and (PTR),y+1 are two digits: A = their value
dig2    lda (PTR),y
        sec
        sbc #'0'
        asl
        sta ST_T1
        asl
        asl
        clc
        adc ST_T1               ; tens * 10
        sta ST_T1
        iny
        lda (PTR),y
        sec
        sbc #'0'
        clc
        adc ST_T1
        rts

; f_bwin: the caller solved the bonus puzzle (ST_BPR = the prize, ST_BFL bit 1 = the smart bonus prize of $1500 too, ST_BSH = shard and line).
; The player's bonus wins and money, the last bonus winner (record 4), the ring of bonus winners (48..55, counter in record 1[2]), the hall of fame
; (9 and 10). ST_MSG: bit 0 a bonus million (and 3 a banker), bit 1 most bonus wins, bit 2 most bonus cash.
f_bwin  jsr get_handle
        lda #0
        sta ST_MSG
        jsr get_player
        bcc _b1
        jsr clear_rec
        lda #1
        sta SC_STORE
        ldy #0
_b0     lda HB,y
        sta SC_STORE+P_HANDLE,y
        beq _b1
        iny
        bne _b0
_b1     lda ST_BPR              ; the money: the prize and the smart bonus
        sta ST_HV
        lda ST_BPR+1
        sta ST_HV+1
        lda #0
        sta ST_HV+2
        lda ST_BFL
        and #2
        beq _b2
        lda ST_HV
        clc
        adc #<1500
        sta ST_HV
        lda ST_HV+1
        adc #>1500
        sta ST_HV+1
_b2     lda ST_HV               ; this win (kept for the records below)
        sta ST_PRZ
        lda ST_HV+1
        sta ST_PRZ+1
        lda SC_STORE+P_BCASH
        clc
        adc ST_HV
        sta SC_STORE+P_BCASH
        lda SC_STORE+P_BCASH+1
        adc ST_HV+1
        sta SC_STORE+P_BCASH+1
        lda SC_STORE+P_BCASH+2
        adc #0
        sta SC_STORE+P_BCASH+2
        inc SC_STORE+P_BWINS    ; (one byte: the high byte keeps the round cash)
        bne _b3
        dec SC_STORE+P_BWINS
_b3     lda SC_STORE+P_BCASH    ; a million of bonus money
        cmp #<1000000
        lda SC_STORE+P_BCASH+1
        sbc #>1000000
        lda SC_STORE+P_BCASH+2
        sbc #1000000>>16
        bcc _b4
        lda SC_STORE+P_BCASH
        sec
        sbc #<1000000
        sta SC_STORE+P_BCASH
        lda SC_STORE+P_BCASH+1
        sbc #>1000000
        sta SC_STORE+P_BCASH+1
        lda SC_STORE+P_BCASH+2
        sbc #1000000>>16
        sta SC_STORE+P_BCASH+2
        lda #1
        sta ST_MSG
        inc SC_STORE+P_BMILLS
        lda SC_STORE+P_BMILLS
        cmp #10
        bcc _b4
        lda #0
        sta SC_STORE+P_BMILLS
        inc SC_STORE+P_BANKS
_b4     ldx #2
_b5     lda ST_DT,x
        sta SC_STORE+P_DATE,x
        dex
        bpl _b5
        lda SC_STORE+P_BWINS    ; the hall of fame wants these after the player is saved: keep them
        sta ST_HV
        lda #0
        sta ST_HV+1
        sta ST_HV+2
        jsr player_slot
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_put
        lda ST_HV               ; (the hall of fame call below changes SC_BUF only)
        pha
        lda ST_HV+1
        pha
        jsr clear_rec           ; the bonus winner
        lda #1
        sta SC_STORE
        lda ST_BSH
        sta SC_STORE+1
        lda ST_BSH+1
        sta SC_STORE+2
        lda ST_DT
        sta SC_STORE+3
        lda ST_DT+1
        sta SC_STORE+4
        lda ST_DT+2
        sta SC_STORE+5
        lda ST_PRZ
        sta SC_STORE+6
        lda ST_PRZ+1
        sta SC_STORE+7
        pla
        sta SC_STORE+9
        pla
        sta SC_STORE+8
        ldy #0
_b6     lda HB,y
        sta SC_STORE+10,y
        beq _b7
        iny
        bne _b6
_b7     lda #4
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_put
        jsr getc
        lda SC_BUF+2
        and #7
        pha
        clc
        adc #1
        and #7
        sta SC_BUF+2
        jsr putc
        pla
        clc
        adc #48
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_put
        jsr get_player          ; the hall of fame: bonus wins, bonus cash
        lda SC_STORE+P_BWINS
        ldy #0
        jsr hv16
        lda #9
        ldx #2
        jsr hof
        lda SC_STORE+P_BCASH
        sta ST_HV
        lda SC_STORE+P_BCASH+1
        sta ST_HV+1
        lda SC_STORE+P_BCASH+2
        sta ST_HV+2
        lda #10
        ldx #4
        jsr hof
        jmp done

; f_last: the caller is the last player (and has started a game)
f_last  jsr get_handle
        lda #3                  ; turn1: is the caller the last player? If not, the first spin of the turn does not count
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        lda #1
        sta ST_FIRST
        bcs _fl9
        lda SC_STORE
        beq _fl9
        ldy #0
_fl8    lda SC_STORE+1,y
        cmp HB,y
        bne _fl9
        cmp #0
        beq _fl7
        iny
        bne _fl8
_fl7    lda #0
        sta ST_FIRST
_fl9        inc ST_PLAYED
        bne _fl0
        inc ST_PLAYED+1
_fl0    jsr save_player
        jsr clear_rec
        lda #1
        sta SC_STORE
        ldy #0
_fl1    lda HB,y
        sta SC_STORE+1,y
        beq _fl2
        iny
        bne _fl1
_fl2    lda #3
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_put
        jmp done

; f_new: a new puzzle was picked (ST_REC): every 3rd one is a jackpot game that starts at $2500
f_new   jsr getc
        inc SC_BUF+5
        bne _n1
        inc SC_BUF+6
_n1     jsr putc
        lda SC_BUF+5            ; (hi + lo) mod 3 is the 16 bit number mod 3
        clc
        adc SC_BUF+6
        bcc _n2
        adc #0                  ; (256 = 1 mod 3: the carry counts one)
_n2     cmp #3
        bcc _n3
        sbc #3
        jmp _n2
_n3     cmp #0
        bne _n4
        lda R_FL
        ora #4
        sta R_FL
        lda #<2500
        sta R_JP
        lda #>2500
        sta R_JP+1
_n4     jmp done

; ---------------------------------------------------------------------------------------------------------------
; teaser_draw: the 13x4 tiles of the last bonus puzzle, drawn over TEASER.ANS (the PlayWOF teaser of the original).
; The puzzle is wrapped to 13 columns (words only), centred, and each letter is a hidden tile (a yellow bar); a
; punctuation mark shows as it is. A game not started, or a word of 13 or more, shows the fixed texts of the original.
TL      = SC_BUF                ; 4 lines of 16 bytes: the length, then the characters
TN      = SC_BUF+64             ; the lines
TP      = SC_BUF+65             ; the read position in WP
TI      = SC_BUF+66             ; the line being drawn
TJ      = SC_BUF+67             ; the character in the line
TO      = SC_BUF+68             ; the first row of the board used (0 or 1)
TR      = SC_BUF+69             ; the screen row
TC      = SC_BUF+70             ; the screen column
TPAD    = SC_BUF+71
TL1     = SC_BUF+72             ; the length of the line being cut

teaser_draw
        ldx #0
        lda WP
        bne _t1
_tn     lda t_none,x            ; no game yet
        sta WP,x
        beq _t3
        inx
        bne _tn
_t1     ldx #0                  ; '-' is a space; a word of 13 or more: the fixed text
        ldy #0                  ; y = the length of the word
_t2     lda WP,x
        beq _t3
        cmp #'-'
        bne _t2a
        lda #' '
        sta WP,x
_t2a    cmp #' '
        bne _t2b
        ldy #0
        beq _t2c
_t2b    iny
        cpy #13
        bcc _t2c
        ldx #0
_t2d    lda t_last,x
        sta WP,x
        beq _t3
        inx
        bne _t2d
_t2c    inx
        bne _t2
_t3     lda #0                  ; wrap into TL
        sta TN
        sta TP
_w1     ldx TP                  ; the rest from TP
        ldy #0
_w2     lda WP,x
        beq _w3
        inx
        iny
        bne _w2
_w3     tya                     ; y = the characters left
        beq _wend
        cpy #14
        bcc _w5                 ; 13 or fewer: all of it
        ldy #12                 ; the last space in the first 13
        lda TP
        sta TL1
_w4     ldx TP
        txa
        sty TL1+1
        clc
        adc TL1+1
        tax
        lda WP,x
        cmp #' '
        beq _w6
        dey
        bpl _w4
        ldy #13                 ; none: cut at 13
        bne _w6
_w5     sty TL1
        jmp _w7
_w6     sty TL1
_w7     lda TN                  ; the line TN: its length and the characters
        asl a
        asl a
        asl a
        asl a
        tax
        lda TL1
        sta TL,x
        ldy #0
_w8     cpy TL1
        beq _w9
        sty TL1+1
        lda TP
        clc
        adc TL1+1
        tax
        lda WP,x
        sta TL1+2
        lda TN
        asl a
        asl a
        asl a
        asl a
        clc
        adc TL1+1
        tax
        lda TL1+2
        sta TL+1,x
        iny
        bne _w8
_w9     lda TP                  ; past the line and the space after it
        clc
        adc TL1
        sta TP
_w9a    ldx TP
        lda WP,x
        cmp #' '
        bne _w9b
        inc TP
        bne _w9a
_w9b    inc TN
        lda TN
        cmp #4
        bcc _w1
_wend   lda #0                  ; the first row: a board with one or two lines starts on the second
        sta TO
        lda TN
        cmp #3
        bcs _d0
        inc TO
_d0     lda #0
        sta TI
_d1     lda TI
        cmp TN
        bcs _dend
        asl a
        asl a
        asl a
        asl a
        tax
        lda TL,x
        sta TL1                 ; the length
        eor #$FF
        clc
        adc #14                 ; 13 - length
        lsr a
        sta TPAD
        lda TI                  ; the row of the tile middle: 3 * (row index) + 3
        clc
        adc TO
        clc
        adc #1
        sta TR
        asl a
        clc
        adc TR
        clc
        adc #3
        sta TR
        lda #0
        sta TJ
_d2     lda TJ
        cmp TL1
        bcs _d9
        lda TI
        asl a
        asl a
        asl a
        asl a
        sec
        adc TJ                  ; + 1: past the length byte
        tax
        lda TL,x
        cmp #' '
        beq _d8
        pha
        lda TPAD                ; the column of the middle: 3 * (position) + 1
        clc
        adc TJ
        clc
        adc #1
        sta TC
        asl a
        clc
        adc TC
        clc
        adc #1
        sta TC
        lda #27                 ; ESC [ row ; col H
        jsr api_putc
        lda #'['
        jsr api_putc
        lda TR
        ldy #0
        jsr api_num
        lda #';'
        jsr api_putc
        lda TC
        ldy #0
        jsr api_num
        lda #'H'
        jsr api_putc
        pla
        ldx #0
_dp     ldy t_punct,x           ; a punctuation mark shows as it is
        beq _dh
        cpy #0
        cmp t_punct,x
        beq _dl
        inx
        bne _dp
_dh     pha                     ; a hidden tile
        lda #<t_hid
        ldy #>t_hid
        jsr api_print
        pla
        jmp _d8
_dl     pha
        lda #<t_let
        ldy #>t_let
        jsr api_print
        pla
        jsr api_putc
_d8     inc TJ
        jmp _d2
_d9     inc TI
        jmp _d1
_dend   lda #<t_end
        ldy #>t_end
        jsr api_print
        clc
        lda #0
        rts

t_punct .text ".,!?'-():/~;<>&", 34, 0
t_hid   .text 27, "[1;33;42m", $DB, 27, "[0m", 0
t_let   .text 27, "[0;30;42m", 0
t_end   .text 27, "[0m", 27, "[23;1H", 0
t_none  .text "GAME NOT STARTED YET", 0
t_last  .text "THE LAST BONUS PUZZLE", 0
        .include "WOFP40.INC"
