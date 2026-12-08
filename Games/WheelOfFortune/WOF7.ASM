; WOF7.ASM - part 7 of Wheel of Fortune: lists. Called from part 4 with api_part (A = 7), X = the function:
;   0 your stats   1 all scores   2 bonus puzzle winners   3 millionaires
        .include "WOFDEF.INC"
        * = $E000
        #pf_header pf_enter, pf_input

ST_LC   = ST+246                ; a loop counter
ST_LP   = ST+247                ; the ring: where the next one goes
ST_LD   = ST+248                ; how many were shown

pf_enter
        cmp #0
        bne _f1
        jsr ystats
        jmp done
_f1     cmp #1
        bne _f2
        jsr allscores
        jmp done
_f2     cmp #2
        bne _f3
        jsr bonuslist
        jmp done
_f3     jsr millist
done    jsr o_flush
        clc
        lda #0
        rts

pf_input
        clc
        lda #PF_LEAVE
        rts

        .include "WOFOUT.INC"


; says: the host's line over a list: AY = the text after "Ryan says, "
says    pha
        tya
        pha
        lda #<p_cls
        ldy #>p_cls
        jsr o_s
        lda #<p_says
        ldy #>p_says
        jsr o_s
        pla
        tay
        pla
        jsr o_s
        lda #<p_says2
        ldy #>p_says2
        jmp o_s

; pct: the percentage of the games won: wins in ST_MV, games in ST_CONS/ST_VOW: A = 0..100
pct     lda ST_CONS
        ora ST_VOW
        beq _pc0
        lda ST_MV+1             ; (655 wins is as many as 16 bits can multiply by 100)
        cmp #3
        bcc _pc1
        lda #<655
        sta ST_MV
        lda #>655
        sta ST_MV+1
_pc1    lda #0
        sta ST_T2
        sta ST_T3
        lda ST_MV
        sta ST_T4
        lda ST_MV+1
        sta ST_T1
_pc2    lda ST_T4               ; N = wins * 100 (T2/T3), counted down by wins
        ora ST_T1
        beq _pc3
        lda ST_T2
        clc
        adc #100
        sta ST_T2
        bcc _pc2a
        inc ST_T3
_pc2a   lda ST_T4
        bne _pc2b
        dec ST_T1
_pc2b   dec ST_T4
        jmp _pc2
_pc3    ldx #0                  ; X = N div games
_pc4    lda ST_T2
        sec
        sbc ST_CONS
        tay
        lda ST_T3
        sbc ST_VOW
        bcc _pc5
        sta ST_T3
        sty ST_T2
        inx
        cpx #100
        bcc _pc4
_pc5    txa
        rts
_pc0    lda #0
        rts


; ---------------------------------------------------------------- your stats

ystats  ldx #0
        stx ST_W
        lda #<p_ys
        ldy #>p_ys
        jsr says
        lda #<p_y1
        ldy #>p_y1
        jsr o_s
        lda ST_WINS
        ldy ST_WINS+1
        jsr o_numw
        lda #<p_y2
        ldy #>p_y2
        jsr o_s
        lda ST_WINS
        sta ST_MV
        lda ST_WINS+1
        sta ST_MV+1
        lda ST_PLAYED
        sta ST_CONS
        lda ST_PLAYED+1
        sta ST_VOW
        jsr pct
        ldy #0
        jsr o_numw
        lda #<p_pc
        ldy #>p_pc
        jsr o_s
        lda #<p_y3
        ldy #>p_y3
        jsr o_s
        lda ST_TOTAL
        sta ST_HV
        lda ST_TOTAL+1
        sta ST_HV+1
        lda ST_TOTAL3
        sta ST_HV+2
        jsr o_m24
        lda #<p_y4
        ldy #>p_y4
        jsr o_s
        lda ST_BANKS
        jsr yesno
        lda #<p_y4b
        ldy #>p_y4b
        jsr o_s
        lda #0                  ; the number of the puzzle being played: shard * 200 + line + 1
        sta ST_MV
        sta ST_MV+1
        ldx ST_REC+1
_y1     beq _y2
        lda ST_MV
        clc
        adc #200
        sta ST_MV
        bcc _y1a
        inc ST_MV+1
_y1a    dex
        jmp _y1
_y2     lda ST_MV
        clc
        adc ST_REC+2
        sta ST_MV
        bcc _y2a
        inc ST_MV+1
_y2a    inc ST_MV
        bne _y2b
        inc ST_MV+1
_y2b    lda ST_MV
        ldy ST_MV+1
        jsr o_numw
        lda #<p_y5
        ldy #>p_y5
        jsr o_s
        lda ST_PLAYED
        ldy ST_PLAYED+1
        jsr o_numw
        lda #<p_y6
        ldy #>p_y6
        jsr o_s
        lda ST_FREE
        ldy #0
        jsr o_numw
        lda #<p_y7
        ldy #>p_y7
        jsr o_s
        lda ST_MILLS
        jsr yesno
        lda #<p_nl
        ldy #>p_nl
        jmp o_s

; yesno: A <> 0 prints Yes. else No.
yesno   beq _yn
        lda #<p_yes
        ldy #>p_yes
        jmp o_s
_yn     lda #<p_no
        ldy #>p_no
        jmp o_s
p_yes   .text "Yes.", 0
p_no    .text "No.", 0

; ---------------------------------------------------------------- all scores

allscores
        jsr get_handle
        lda #<p_as
        ldy #>p_as
        jsr says
        lda #<p_ash
        ldy #>p_ash
        jsr o_s
        lda #16
        sta ST_LC
_a1     lda ST_LC
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        bcs _a9
        lda SC_STORE
        beq _a9
        lda ST_LC               ; alternate colours
        and #1
        beq _a2
        lda #<p_c1
        ldy #>p_c1
        jmp _a3
_a2     lda #<p_c2
        ldy #>p_c2
_a3     jsr o_s
        ldy #0                  ; * marks the caller
_a4     lda SC_STORE+P_HANDLE,y
        cmp HB,y
        bne _a5
        cmp #0
        beq _a6
        iny
        bne _a4
_a5     lda #' '
        jmp _a7
_a6     lda #'*'
_a7     jsr o_a
        lda #20
        sta ST_W
        lda #<(SC_STORE+P_HANDLE)
        ldy #>(SC_STORE+P_HANDLE)
        jsr o_fs
        lda #6
        sta ST_W
        lda SC_STORE+1
        ldy SC_STORE+2
        jsr o_numw
        lda #'$'
        jsr o_a
        lda #9
        sta ST_W
        lda SC_STORE+P_MONEY
        sta ST_HV
        lda SC_STORE+P_MONEY+1
        sta ST_HV+1
        lda SC_STORE+P_MONEY+2
        sta ST_HV+2
        jsr o_m24
        lda #6
        sta ST_W
        lda SC_STORE+P_PLAYED
        ldy SC_STORE+P_PLAYED+1
        jsr o_numw
        lda SC_STORE+1
        sta ST_MV
        lda SC_STORE+2
        sta ST_MV+1
        lda SC_STORE+P_PLAYED
        sta ST_CONS
        lda SC_STORE+P_PLAYED+1
        sta ST_VOW
        jsr pct
        ldy #0
        ldx #3
        stx ST_W
        jsr o_numw
        lda #'%'
        jsr o_a
        lda #<p_nl
        ldy #>p_nl
        jsr o_s
_a9     inc ST_LC
        lda ST_LC
        cmp #48
        bcc _a1
        lda #<p_rule2
        ldy #>p_rule2
        jsr o_s
        rts

; ---------------- text
p_ys    .text "Here are your stats", 0
p_y1    .text CY,"n1", CY,"ce", "  Total Number of Games You Have Won", CY,"c9", ": ", CY,"cb", 0
p_y2    .text CY,"n1", CY,"c6", "  Percentage of Times You've Won the Game", CY,"c9", ": ", CY,"cd", 0
p_pc    .text CY,"cf", "%", 0
p_y3    .text CY,"n1", CY,"ce", "  Total Amount of Money You Have Won", CY,"c9", ": ", CY,"c2", "$", CY,"ca", 0
p_y4    .text CY,"n1", CY,"c6", "  Are you an All Time Best WOF Player", CY,"c9", ": ", CY,"cd", 0
p_y4b   .text CY,"n1", CY,"n1"
        .text CY,"ce", "  Currently Playing Puzzle Number", CY,"c9", ": ", CY,"cb", 0
p_y5    .text CY,"n1", CY,"c6", "  Total Number of Games You Have Played", CY,"c9", ": ", CY,"ce", 0
p_y6    .text CY,"n1", CY,"ce", "  Number of Free Spins You Presently Have", CY,"c9", ": ", CY,"ca", 0
p_y7    .text CY,"n1", CY,"c6", "  Are you a Regular Round Millionaire", CY,"c9", ": ", CY,"cd", 0
p_as    .text "Here are ", CY,"c9", "ALL", CY,"ca", " of the ", CY,"cf", "Scores", 0
p_ash   .text CY,"n1", CY,"z7", CY,"c4", " Wheel of Fortune     Wins     Money  Games Win%   ", CY,"z0", CY,"n1", 0
p_nl    .text CY,"n1", 0
p_cls   .text 27, "[0m", CY,"f1", CY,"n1", 0
p_says  .text CY,"c6", "Ryan says, ", CY,"cb", 34, CY,"ca", 0
p_says2 .text " ", CY,"cd", 0
p_rule2 .text "  ", CY,"c9"
        .fill 70, $CD
        .text CY,"n1", 0
p_c1    .text CY,"ca", 0
p_c2    .text CY,"cb", 0

; ---------------------------------------------------------------- the bonus puzzle winners (the ring of 8 in records 48..55, counter in record 1[2])

bonuslist
        lda #<p_bp
        ldy #>p_bp
        jsr says
        lda #<p_bwh
        ldy #>p_bwh
        jsr o_s
        lda #1
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        lda #0
        bcs _b0
        lda SC_STORE
        beq _b0
        lda SC_STORE+2
_b0     sta ST_LP
        lda #1
        sta ST_LC
        lda #0
        sta ST_LD               ; how many were shown
_b1     lda ST_LP
        sec
        sbc ST_LC
        and #7
        clc
        adc #48
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        bcs _b9
        lda SC_STORE
        beq _b9
        inc ST_LD
        lda #<p_c1
        ldy #>p_c1
        jsr o_s
        lda #25
        sta ST_W
        lda #<(SC_STORE+10)
        ldy #>(SC_STORE+10)
        jsr o_fs
        lda #<p_c2
        ldy #>p_c2
        jsr o_s
        lda #23
        sta ST_W
        jsr o_date
        lda #<p_c1
        ldy #>p_c1
        jsr o_s
        lda #'$'
        jsr o_a
        lda SC_STORE+6
        ldy SC_STORE+7
        pha
        tya
        pha
        lda #0
        sta ST_W
        pla
        tay
        pla
        jsr o_money
        lda #<p_nl
        ldy #>p_nl
        jsr o_s
        lda #0
        sta ST_K
        jsr winner_puzzle
        lda #<p_lwp
        ldy #>p_lwp
        jsr o_s
        lda #<WP
        ldy #>WP
        jsr o_s
        lda #<p_nl
        ldy #>p_nl
        jsr o_s
_b9     inc ST_LC
        lda ST_LC
        cmp #9
        bcc _b1
        lda ST_LD
        bne _b10
        lda #<p_nobp
        ldy #>p_nobp
        jsr o_s
_b10    lda #<p_rule2
        ldy #>p_rule2
        jmp o_s

; ---------------------------------------------------------------- the millionaires (the players with a million won, regular or bonus)

millist lda #<p_ml
        ldy #>p_ml
        jsr says
        lda #<p_mlh
        ldy #>p_mlh
        jsr o_s
        lda #0
        sta ST_LD
        lda #16
        sta ST_LC
_m1     lda ST_LC
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        bcs _m9
        lda SC_STORE
        beq _m9
        lda SC_STORE+P_MILLS
        ora SC_STORE+P_BMILLS
        beq _m9
        inc ST_LD
        lda #<p_c1
        ldy #>p_c1
        jsr o_s
        lda #25
        sta ST_W
        lda #<(SC_STORE+P_HANDLE)
        ldy #>(SC_STORE+P_HANDLE)
        jsr o_fs
        lda #<p_c2
        ldy #>p_c2
        jsr o_s
        lda SC_STORE+P_MILLS
        ldy #0
        ldx #4
        stx ST_W
        jsr o_numw
        lda #<p_c1
        ldy #>p_c1
        jsr o_s
        lda SC_STORE+P_BMILLS
        ldy #0
        ldx #7
        stx ST_W
        jsr o_numw
        lda #<p_c2
        ldy #>p_c2
        jsr o_s
        ldx #2                  ; the date of the last million
_m2     lda SC_STORE+P_DATE,x
        sta SC_STORE+3,x
        dex
        bpl _m2
        lda #' '
        jsr o_a
        lda #23
        sta ST_W
        jsr o_date
        lda #<p_nl
        ldy #>p_nl
        jsr o_s
_m9     inc ST_LC
        lda ST_LC
        cmp #48
        bcc _m1
        lda ST_LD
        bne _m10
        lda #<p_noml
        ldy #>p_noml
        jsr o_s
_m10    lda #<p_rule2
        ldy #>p_rule2
        jmp o_s

p_bp    .text "Here are the ", CY,"ce", "Bonus Puzzle Winners", 0
p_ml    .text "These players won a million dollars", 0
p_nobp  .text CY,"n1", CY,"c6", "  No one has won a bonus puzzle yet.", CY,"n1", 0
p_noml  .text CY,"n1", CY,"c6", "  No one has won a million dollars yet.", CY,"n1", 0
p_bwh   .text CY,"n1", "  ", CY,"cf", "Who Won It!", "                   ", CY,"cb", "The Date Won", "           ", CY,"c2", "Prize", CY,"n1", "  ", CY,"cd", "The Puzzle Text", CY,"n1", 0
p_mlh   .text CY,"n1", "  ", CY,"cf", "Millionaire", "                  ", CY,"ce", "Reg", "  ", CY,"cb", "Bonus", "  ", CY,"cd", "The Last Million", CY,"n1", 0
p_lwp   .text "  ", CY,"cd", 0
