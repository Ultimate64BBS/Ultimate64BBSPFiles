; WOF2.ASM - part 2 of Wheel of Fortune: the rules (spin, consonant, vowel, solve, free spin question).
; The main part calls it with api_part (A = 2): X = the function, Y = a byte.
;   0 spin the wheel                      1 a consonant (the letter is ST_LINE)
;   2 buy a vowel (ST_LINE = "B x")      3 solve (ST_LINE = "*" and the answer)
;   4 the answer to the free spin question (Y = 1 yes, 0 no)
;   5 may the caller solve? C=1: no, the message was shown
;   6 use the previous funds    7 a timer event of the wedges (A = 1 when they have stopped)
; The state is PF_STATE (shared with the main part and part 1), the game is ST_REC (R_ names). A solved puzzle sets
; ST_WON: the main part picks the next puzzle.
        .include "WOFDEF.INC"
        * = $E000
        #pf_header pf_enter, pf_input

pf_enter
        sty ST_T1
        cmp #0
        bne _f1
        jmp f_spin
_f1     cmp #1
        bne _f2
        jmp f_cons
_f2     cmp #2
        bne _f3
        jmp f_vowel
_f3     cmp #3
        bne _f4
        jmp f_solve
_f4     cmp #4
        bne _f5
        jmp f_ask
_f5     cmp #5
        bne _f6
        jmp f_pre
_f6     cmp #6
        bne _f7
        jmp f_use
_f7     cmp #7
        bne _f8
        jmp f_tick              ; a timer event of the wedges
_f8     cmp #8                  ; the sound test (part 4, key 1..9 with DEBUG.TXT): Y = the digit
        bne done
        lda ST_T1
        jsr snd
done    clc
        lda #0
        rts

pf_input
        clc
        lda #PF_LEAVE
        rts

; ---------------------------------------------------------------- the wheel

; the 24 spots of the wheel (Game.ANS): 1..11 = $100 $150 $200 $250 $300 $400 $450 $500 $600 $750 $1000,
; 12 FREESPIN, 13 SURPRISE, 14 LOSETURN, 15 BANKRUPT
spots   .byte 15, 10, 4, 5, 3, 1, 8, 6, 5, 12, 3, 1
        .byte 13, 2, 7, 14, 6, 4, 3, 2, 6, 9, 4, 5
vlo     .byte <100, <150, <200, <250, <300, <400, <450, <500, <600, <750, <1000
vhi     .byte >100, >150, >200, >250, >300, >400, >450, >500, >600, >750, >1000
surmap  .byte 1, 2, 3, 3, 2, 1  ; Surprise: 1 a free spin, 2 a free vowel, 3 money for the next consonant

f_spin
        lda ST_SW
        cmp #255                ; the wedges stopped: now the result of the spin (picked when it started)
        bne _s00
        lda #0
        sta ST_SW
        lda ST_SPOT
        jmp _s5a
_s00    lda ST_PHASE
        beq _s0
        lda #<s_gfirst
        ldy #>s_gfirst
        jsr say
        jmp done
_s0     lda ST_BRD              ; only vowels left: no spin (the board counted the hidden consonants)
        beq _s0b
        lda ST_CONS
        bne _s0b
        lda #<s_onlyv2
        ldy #>s_onlyv2
        jsr say
        jmp done
_s0b    lda #0
        sta ST_T4
        jsr hidden_stats        ; C=1: half of the letters or more are shown: spot 19 becomes $1000
        bcc _s1
        lda R_FL
        and #2
        bne _s1
        lda R_FL
        ora #2
        sta R_FL
        inc ST_T4               ; "We will now add $1000 to the Wheel!" after the spin
_s1     lda R_LAST
        bne _s2
        jsr api_rand            ; the first spin of a puzzle: any spot (the wedges turn 24 times)
        ldx #24
        stx ST_SN
        jmp _s3
_s2     jsr api_rand            ; sticky wheel (v6.80): 12 to 24 spots on from the last one
        ldx #13
        jsr modx
        clc
        adc #12
        sta ST_SN               ; (the steps the wedges turn)
        clc
        adc R_LAST
        sec
        sbc #1
_s3     ldx #24
        jsr modx
        sta ST_T2
        clc
        adc #1
        sta R_LAST
        ldx ST_T2
        jsr spot_of
_s4     sta ST_SPOT
        ldx ST_FIRST            ; turn1: the first spin of a turn that is Lose Turn or Bankrupt is spun again
        beq _s5
        ldx #0
        stx ST_FIRST
        cmp #14
        beq _s1
        cmp #15
        beq _s1
_s5     ldx ST_BRD
        beq _s5a
        cpx #2
        bne _s5b
        lda #4                  ; the PETSCII board: the ribbon of the wedges (part 4, function 4)
        ldx #4
        ldy #0
        jsr api_part
        jmp done
_s5b    jmp spin_start          ; the ANSI board: the wedges turn first, the result comes when they stop
_s5a    cmp #16
        beq _jack
        cmp #12
        bcc _money
        beq _free
        cmp #13
        beq _sur
        cmp #14
        beq _lose
        jmp _bank
_money  tax
        lda vlo-1,x
        sta ST_VAL
        lda vhi-1,x
        sta ST_VAL+1
        lda #1
        sta ST_PHASE
        lda #<s_spun
        ldy #>s_spun
        jsr say
        lda ST_VAL
        ldy ST_VAL+1
        jsr api_num
        jsr eol
        jmp _fin
_free   lda #<s_free
        ldy #>s_free
        jsr say
        jsr add_free
        jmp _fin
_sur    jsr api_rand
        ldx #6
        jsr modx
        tax
        lda surmap,x
        cmp #1
        bne _sv
        lda #<s_sur1
        ldy #>s_sur1
        jsr say
        jsr add_free
        jmp _fin
_sv     cmp #2
        bne _sm
        lda #1
        sta ST_FVS
        lda #<s_sur2
        ldy #>s_sur2
        jsr say
        jmp _fin
_sm     jsr api_rand            ; $1000 to $1500 for the next consonant
        ldx #11
        jsr modx
        tax
        lda #<1000
        sta ST_VAL
        lda #>1000
        sta ST_VAL+1
_sm1    cpx #0
        beq _sm2
        lda ST_VAL
        clc
        adc #50
        sta ST_VAL
        bcc _sm3
        inc ST_VAL+1
_sm3    dex
        jmp _sm1
_sm2    lda #1
        sta ST_PHASE
        lda #<s_sur3
        ldy #>s_sur3
        jsr say
        lda ST_VAL
        ldy ST_VAL+1
        jsr api_num
        jsr eol
        jmp _fin
_jack   lda #1                  ; JACKPOT: the caller must guess the puzzle (the main part asks for the answer)
        sta ST_JPTRY
        lda #<s_jack
        ldy #>s_jack
        jsr say
        lda R_JP
        ldy R_JP+1
        jsr api_num
        jsr eol
        clc
        lda #2
        rts
_lose   lda #2
        sta ST_PEND
        lda #<s_lose
        ldy #>s_lose
        jmp _ask
_bank   lda #'2'                ; Bankrupt (S2.M)
        jsr snd
        lda #1
        sta ST_PEND
        lda #<s_bank
        ldy #>s_bank
_ask    ldx ST_FREE
        beq _noask
        jsr say
        jsr ask_use             ; a free spin saves the turn: ask
        jmp _fin
_noask  lda #0                  ; no free spin: it counts at once
        sta ST_T1
        jsr apply_pend
_fin    lda ST_T4
        beq _fx
        lda #<s_addw
        ldy #>s_addw
        jsr say2
_fx     jmp done

; ---------------------------------------------------------------- the wedges of the ANSI board (Game.IBM 429-490)
; spot_of: X = the place on the wheel (0..23) -> A = the spot (1..16); the place of spot 19 depends on the game
spot_of lda spots,x
        cpx #18
        bne _so9
        lda R_FL                ; spot 19: JACKPOT in a jackpot game (until a try fails), else $1000 later
        and #12
        cmp #4
        bne _so1
        lda #16
        rts
_so1    lda R_FL
        and #2
        beq _so2
        lda #11
        rts
_so2    lda spots,x
_so9    rts

; spin_start: the spot is picked (ST_T2 the place, ST_SN the steps). The strip rows 19-22 are cleared now, the first
; picture follows on the next timer event (ST_SW 1); every event is one step of the strip, this node only
spin_start
        lda #1
        sta ST_SW
        lda ST_T2               ; the strip starts ST_SN places before the place it stops at
        clc
        adc #24
        sec
        sbc ST_SN
        cmp #24
        bcc _ss1
        sbc #24
_ss1    sta ST_SX
        jsr clr_strip
        lda #3
        jsr api_after
        jmp done

; clr_strip: rows 19-22 of the box are blank (the strip, then the message)
clr_strip
        lda #0
        sta ST_T1
_cs     ldx ST_T1
        lda sclp,x
        ldy sclp+4,x
        jsr api_print
        lda #<s_sp77
        ldy #>s_sp77
        jsr api_print
        inc ST_T1
        lda ST_T1
        cmp #4
        bne _cs
        lda #<s_home            ; the message box starts at row 19, column 3
        ldy #>s_home
        jmp api_print

; f_tick: a timer event of the strip. A = 1 when the strip has stopped and blinked (the main part shows the result)
f_tick  lda ST_SW
        cmp #1
        bne _t2
        lda #<s_arc1            ; the arc under the wedges
        ldy #>s_arc1
        jsr api_mci
        lda #<s_arc2
        ldy #>s_arc2
        jsr api_mci
        lda #<s_arc3
        ldy #>s_arc3
        jsr api_mci
        jsr draw_frame
        lda #'3'                ; the wheel's clicks (S3.M) start with the wedges
        jsr snd
        lda #2
        sta ST_SW
        jmp _tw
_t2     cmp #2
        bne _t3
        inc ST_SX               ; one place on
        lda ST_SX
        cmp #24
        bcc _t2a
        lda #0
        sta ST_SX
_t2a    jsr draw_frame
        dec ST_SN
        bne _tw
        lda #3                  ; stopped: the spot blinks five times
        sta ST_SW
        lda #10
        sta ST_SB
_tw     lda #12                 ; 0.2 s a place (the original's slow = 10 in 1/50 s)
        jsr api_after
        jmp done
_t3     cmp #4
        beq _t5
        lda ST_SB
        beq _t4
        dec ST_SB
        lda #0
        sta ST_T1
        lda ST_SB
        and #1
        beq _t3a
        lda #<s_wpos            ; (an odd count: blank)
        ldy #>s_wpos
        jsr api_print
        lda #<s_sp11
        ldy #>s_sp11
        jsr api_print
        jmp _t3b
_t3a    jsr draw_one
_t3b    lda #8
        jsr api_after
        jmp done
_t4     lda #4                  ; blinked: the strip goes, then the result
        sta ST_SW
        jsr clr_strip
        lda #2
        jsr api_after
        jmp done
_t5     lda #255                ; the next call of f_spin gives the result
        sta ST_SW
        lda #$FF
        sta ST_SC               ; (the colours changed: the next tile starts afresh)
        clc
        lda #1
        rts

; draw_frame: the seven wedges, the one at the top is place ST_SX (the places to the left are further on)
draw_frame
        lda #0
        sta ST_T1
_df     jsr draw_one
        inc ST_T1
        lda ST_T1
        cmp #7
        bne _df
        rts

; draw_one: wedge ST_T1 (0 top, then left and right pairs) at its place on the screen
draw_one
        ldx ST_T1
        lda wpl,x
        ldy wph,x
        jsr api_print
        ldx ST_T1
        lda ST_SX
        clc
        adc wdl,x
        ldx #24
        jsr modx
        tax
        jsr spot_of
        tax
        lda wlo-1,x
        ldy whi-1,x
        jmp api_mci

wdl     .byte 0, 1, 23, 2, 22, 3, 21   ; places on from the top: 0, +1 (left), -1 (right), ...
wpl     .byte <s_wpos, <s_wp3, <s_wp5, <s_wp2, <s_wp6, <s_wp1, <s_wp7
wph     .byte >s_wpos, >s_wp3, >s_wp5, >s_wp2, >s_wp6, >s_wp1, >s_wp7
sclp    .byte <s_cl19, <s_cl20, <s_cl21, <s_cl22
        .byte >s_cl19, >s_cl20, >s_cl21, >s_cl22
s_wpos  .text 27, "[19;34H", 0
s_wp3   .text 27, "[20;24H", 0
s_wp5   .text 27, "[20;44H", 0
s_wp2   .text 27, "[21;14H", 0
s_wp6   .text 27, "[21;54H", 0
s_wp1   .text 27, "[22;4H", 0
s_wp7   .text 27, "[22;64H", 0
s_cl19  .text 27, "[0m", 27, "[19;2H", 0
s_cl20  .text 27, "[20;2H", 0
s_cl21  .text 27, "[21;2H", 0
s_cl22  .text 27, "[22;2H", 0
s_home  .text 27, "[19;3H", 0
s_sp11  .fill 11, 32
        .byte 0
s_sp77  .fill 77, 32
        .byte 0
s_arc1  .text 27, "[20;38H", 25, "CF", $DA, $C1, $BF, 0
s_arc2  .text 27, "[21;37H", 25, "CF", $DA, $D9, 25, "C9", $DB, 25, "CF", $C0, $BF, 0
s_arc3  .text 27, "[22;36H", 25, "CF", $DA, $D9, 25, "C9", $DB, $DB, $DB, 25, "CF", $C0, $BF, 0

; the wedge texts (the colours of Game.IBM's whe), 11 characters wide, centred
wd      .macro
        .byte 25, 'C', \1
        .fill (11-len(\2))/2, 32
        .text \2
        .fill 11-len(\2)-(11-len(\2))/2, 32
        .byte 0
        .endm
wl1     #wd 'E', "100"
wl2     #wd 'C', "150"
wl3     #wd 'D', "200"
wl4     #wd 'B', "250"
wl5     #wd 'C', "300"
wl6     #wd '9', "400"
wl7     #wd 'D', "450"
wl8     #wd 'F', "500"
wl9     #wd 'F', "600"
wl10    #wd 'A', "750"
wl11    #wd 'D', "1000"
wl12    #wd 'A', "FREESPIN"
wl13    #wd 'B', "SURPRISE"
wl14    #wd 'E', "LOSETURN"
wl15    #wd '9', "BANKRUPT"
wl16    #wd 'B', "JACKPOT"
wlo     .byte <wl1, <wl2, <wl3, <wl4, <wl5, <wl6, <wl7, <wl8, <wl9, <wl10, <wl11, <wl12, <wl13, <wl14, <wl15, <wl16
whi     .byte >wl1, >wl2, >wl3, >wl4, >wl5, >wl6, >wl7, >wl8, >wl9, >wl10, >wl11, >wl12, >wl13, >wl14, >wl15, >wl16

; f_use: U, use $300 of the previous funds (once per game)
f_use   jsr can_u
        bcs _u1
        lda #<s_nouse
        ldy #>s_nouse
        jsr say
        jmp done
_u1     lda ST_CASH
        clc
        adc #<300
        sta ST_CASH
        lda ST_CASH+1
        adc #>300
        sta ST_CASH+1
        lda ST_TOTAL
        sec
        sbc #<300
        sta ST_TOTAL
        lda ST_TOTAL+1
        sbc #>300
        sta ST_TOTAL+1
        lda ST_TOTAL3
        sbc #0
        sta ST_TOTAL3
        lda #1
        sta ST_USED
        lda #<s_use
        ldy #>s_use
        jsr say
        jmp done

        .include "WOFU.INC"

; the answer to the question: Y was 1 for yes
f_ask
        lda ST_T1
        beq _an
        dec ST_FREE
        lda ST_PEND
        pha
        lda #0
        sta ST_PEND
        pla
        lda #<s_used
        ldy #>s_used
        jsr say
        jmp done
_an     jsr apply_pend
        jmp done

; ask_use: "Use a FREE SPIN?" (the answer comes as ST_KEYS 3)
ask_use lda ST_BRD
        cmp #2
        bne _au
        lda #3                  ; the PETSCII board: the question on its own row (22) of the message box
        ldx #9
        ldy #1
        jsr api_part
_au     lda #<s_useq
        ldy #>s_useq
        jsr say
        lda #3
        sta ST_KEYS
        lda #1
        jmp api_mode

; miss: a wrong letter, vowel or answer ends the turn, unless a free spin saves it
miss    lda #3
        sta ST_PEND
        lda ST_FREE
        beq apply_pend
        jmp ask_use

; apply_pend: the bad spot counts: Bankrupt takes the round cash; the turn is over (ST_PHASE 2: the main part ends it)
apply_pend
        lda ST_PEND
        cmp #3
        beq _ap3
        cmp #1
        bne _ap2
        lda #0
        sta ST_CASH
        sta ST_CASH+1
        lda #<s_bank2
        ldy #>s_bank2
        jmp _ap9
_ap2    lda #<s_lose2
        ldy #>s_lose2
_ap9    pha
        lda #0
        sta ST_PEND
        lda #2
        sta ST_PHASE
        pla
        jmp say
_ap3    lda #0
        sta ST_PEND
        lda #2
        sta ST_PHASE
        rts

add_free
        lda ST_FREE
        cmp #99
        bcs _af
        inc ST_FREE
_af     lda ST_FREE
        ldy #0
        jsr api_num
        jmp eol

; ---------------------------------------------------------------- consonant, vowel

f_cons
        lda ST_LINE
        jsr is_vowel
        bcc _c1
        lda #<s_consonly
        ldy #>s_consonly
        jsr say
        jmp done
_c1     lda ST_LINE
        jsr guess
        bcc _c2
        lda #<s_dup
        ldy #>s_dup
        jsr say
        jmp done
_c2     lda #0
        sta ST_PHASE            ; a guess always ends the spin
        lda ST_COUNT
        bne _c3
        jsr say_no
        jsr miss
        jmp _c9
_c3     lda #'4'                ; the ding (S4.M)
        jsr snd
        jsr times               ; ST_MV = value * count
        jsr add_mv
        lda #<s_yes1
        ldy #>s_yes1
        jsr say
        lda ST_COUNT
        ldy #0
        jsr api_num
        lda #<s_yes2
        ldy #>s_yes2
        jsr say
        lda ST_MV
        ldy ST_MV+1
        jsr api_num
        jsr eol
        lda R_FL                ; a jackpot game: $200 for every letter found goes into the JackPot
        and #12
        cmp #4
        bne _c9
        ldx ST_COUNT
_cj     lda R_JP
        clc
        adc #200
        sta R_JP
        bcc _cj2
        inc R_JP+1
_cj2    dex
        bne _cj
        lda #<s_jadd
        ldy #>s_jadd
        jsr say2
_c9     jmp after_guess

f_vowel
        lda ST_PHASE
        beq _v0
        lda #<s_vfirst
        ldy #>s_vfirst
        jsr say
        jmp done
_v0     ldx #1
_v1     lda ST_LINE,x
        cmp #' '
        bne _v2
        inx
        jmp _v1
_v2     lda ST_LINE,x
        sta ST_LTR
        jsr is_vowel
        bcs _v3
        lda #<s_vowel
        ldy #>s_vowel
        jsr say
        jmp done
_v3     lda ST_FVS
        bne _v4                 ; a free vowel needs no money
        lda ST_CASH             ; $300 to buy a vowel (it costs $250)
        cmp #<(PRICE_VOWEL+50)
        lda ST_CASH+1
        sbc #>(PRICE_VOWEL+50)
        bcs _v4
        lda #<s_poor
        ldy #>s_poor
        jsr say
        jmp done
_v4     lda ST_LTR
        jsr guess
        bcc _v5
        lda #<s_dup
        ldy #>s_dup
        jsr say
        jmp done
_v5     lda ST_FVS
        bne _v6
        lda ST_CASH             ; a vowel is paid, right or wrong
        sec
        sbc #PRICE_VOWEL
        sta ST_CASH
        lda ST_CASH+1
        sbc #0
        sta ST_CASH+1
_v6     lda ST_FVS              ; (a wrong free vowel does not end the turn)
        sta ST_T1
        lda #0
        sta ST_FVS
        lda ST_COUNT
        bne _v7
        jsr say_no
        lda ST_T1
        bne _v6a
        jsr miss
_v6a    jmp after_guess
_v7     lda #'4'
        jsr snd
        lda #<s_vyes1
        ldy #>s_vyes1
        jsr say
        lda ST_COUNT
        ldy #0
        jsr api_num
        lda #<s_vyes2
        ldy #>s_vyes2
        jsr say
        jmp after_guess

; after_guess: the cash letter, then solved when no letter is left hidden
after_guess
        lda R_FL
        and #1
        bne _ag1
        lda ST_LTR
        cmp R_CL
        bne _ag1
        lda R_FL
        ora #1
        sta R_FL
        lda #0                  ; ST_MV = amount * count
        sta ST_MV
        sta ST_MV+1
        ldx ST_COUNT
_ag0    beq _agm
        lda ST_MV
        clc
        adc R_CA
        sta ST_MV
        lda ST_MV+1
        adc R_CA+1
        sta ST_MV+1
        dex
        jmp _ag0
_agm    jsr add_mv
        lda #<s_cash
        ldy #>s_cash
        jsr say2
        lda ST_MV
        ldy ST_MV+1
        jsr api_num
        jsr eol
_ag1    jsr hidden_stats
        lda ST_T3
        bne _agx
        lda #1                  ; every letter is shown: the puzzle is solved
        sta ST_WL
        jsr win
_agx    jmp done

; ---------------------------------------------------------------- solve

f_pre
        lda ST_CASH+1
        bne _ok
        lda ST_CASH
        cmp #100
        bcs _ok
        lda ST_SPOT             ; below $100: one spin first (zero = 2 in the original)
        bne _ok
        lda ST_CONS             ; no consonant is left: nothing to spin for, the caller could never get to $100
        beq _ok                 ; (the original left him stuck), so he may solve
        lda #<s_need
        ldy #>s_need
        jsr say
        sec
        lda #1
        rts
_ok     clc
        lda #0
        rts

f_solve
        ldx #1
_s1     lda ST_LINE,x
        cmp #' '
        bne _s2
        inx
        jmp _s1
_s2     ldy #0
_s3     lda ST_CACHE,y
        beq _snm
        iny
        cmp #'|'
        bne _s3
_s4     lda ST_LINE,x
        cmp ST_CACHE,y
        bne _snm
        cmp #0
        beq _smatch
        inx
        iny
        jmp _s4
_snm    lda #0
        sta ST_PHASE
        lda #<s_wrong
        ldy #>s_wrong
        jsr say
        lda ST_JPTRY
        beq _snm2
        lda #0
        sta ST_JPTRY
        lda R_FL                ; the JackPot spot is taken off the wheel
        ora #8
        sta R_FL
        lda #<s_jgone
        ldy #>s_jgone
        jsr say2
_snm2   jsr miss
        jmp done
_smatch lda #0
        sta ST_WL
        jsr win
        jmp done

; win: the cash of the round goes to the total, ST_WON tells the main part to pick the next puzzle
win     lda ST_JPTRY
        beq _wj
        lda #0
        sta ST_JPTRY
        lda ST_CASH             ; the JackPot comes on top of the round cash
        clc
        adc R_JP
        sta ST_CASH
        lda ST_CASH+1
        adc R_JP+1
        sta ST_CASH+1
_wj     lda ST_TOTAL
        clc
        adc ST_CASH
        sta ST_TOTAL
        lda ST_TOTAL+1
        adc ST_CASH+1
        sta ST_TOTAL+1
        bcc _w1
        inc ST_TOTAL3           ; 24 bit
_w1     lda ST_WL
        bne _w2
        lda #<s_win
        ldy #>s_win
        jsr say
        jmp _w3
_w2     lda #<s_win
        ldy #>s_win
        jsr say2
_w3     lda ST_CASH
        ldy ST_CASH+1
        jsr api_num
        jsr eol
        lda #'1'                ; the solved sound (S1.M)
        jsr snd
        lda #1
        sta ST_WON
        rts

; ---------------------------------------------------------------- helpers

; modx: A mod X
modx    stx ST_T3
_m1     cmp ST_T3
        bcc _m2
        sbc ST_T3
        jmp _m1
_m2     rts

; times: ST_MV = ST_VAL * ST_COUNT
times   lda #0
        sta ST_MV
        sta ST_MV+1
        ldx ST_COUNT
_t1     beq _t2
        lda ST_MV
        clc
        adc ST_VAL
        sta ST_MV
        lda ST_MV+1
        adc ST_VAL+1
        sta ST_MV+1
        dex
        jmp _t1
_t2     rts

; add_mv: the round cash grows by ST_MV
add_mv  lda ST_CASH
        clc
        adc ST_MV
        sta ST_CASH
        lda ST_CASH+1
        adc ST_MV+1
        sta ST_CASH+1
        rts

; hidden_stats: ST_T2 = the letters and punctuation of the puzzle (no blanks), ST_T3 = the letters still hidden.
; C=1 when more than half of them are shown.
hidden_stats
        lda #0
        sta ST_T2
        sta ST_T3
        ldy #0
_h1     lda ST_CACHE,y
        beq _hx
        iny
        cmp #'|'
        bne _h1
_h2     lda ST_CACHE,y
        beq _hx
        cmp #' '
        beq _h4
        inc ST_T2
        cmp #'A'
        bcc _h4
        cmp #'Z'+1
        bcs _h4
        jsr letter_called
        bcs _h4
        inc ST_T3
_h4     iny
        bne _h2
_hx     lda ST_T2
        sec
        sbc ST_T3
        asl
        cmp ST_T2
        beq _hn
        bcc _hn
        sec
        rts
_hn     clc
        rts

; eol: a new line after a message that ended in a number (the ANSI board has none: the box is one line)
eol     lda ST_BRD
        bne _eo
        lda #<s_nl
        ldy #>s_nl
        jmp api_mci
_eo     rts

say_no                          ; "Sorry, no X in the puzzle."
        lda #'5'                ; the low buzz (S5.M)
        jsr snd
        lda #<s_no1
        ldy #>s_no1
        jsr say
        lda ST_LTR
        jsr api_putc
        lda #<s_no2
        ldy #>s_no2
        jmp say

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
        sta ST_IDX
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
_lc1    cpy #0
        beq _lc2
        lsr
        dey
        bne _lc1
_lc2    and #1
        cmp #1
        pla
        tay
        pla
        tax
        rts

mark_letter
        sec
        sbc #'A'
        sta ST_IDX
        lsr
        lsr
        lsr
        tax
        lda ST_IDX
        and #7
        tay
        lda #1
_ml1    cpy #0
        beq _ml2
        asl
        dey
        bne _ml1
_ml2    ora ST_REC+3,x
        sta ST_REC+3,x
        rts

; guess: A = a letter. C=1 when it was called already. Else it is marked, ST_COUNT = how often it is in the puzzle, ST_LTR = it.
guess
        sta ST_LTR
        jsr letter_called
        bcs _gu_dup
        lda ST_LTR
        jsr mark_letter
        lda #0
        sta ST_COUNT
        ldy #0
_gu1    lda ST_CACHE,y
        beq _gu_ok
        iny
        cmp #'|'
        bne _gu1
_gu2    lda ST_CACHE,y
        beq _gu_ok
        cmp ST_LTR
        bne _gu3
        inc ST_COUNT
_gu3    iny
        bne _gu2
_gu_ok  lda ST_COUNT           ; found: the ANSI board turns its tiles over one by one
        beq _gu_nr
        lda ST_BRD
        beq _gu_nr
        lda ST_LTR
        sta ST_REV
_gu_nr  clc
        rts
_gu_dup sec
        rts

; say: a message. The ANSI board puts it in the box (row 19), without the new line at its end. say2: the second line.
say     ldx ST_BRD
        bne say_box
        jmp api_mci

say2    ldx ST_BRD
        beq say
        pha
        tya
        pha
        lda ST_BRD
        cmp #2
        bne _s2a
        lda #3                  ; the PETSCII board: the second line is on row 22
        ldx #9
        ldy #1
        jsr api_part
        jmp _s2b
_s2a    lda #<s_r22
        ldy #>s_r22
        jsr api_print
_s2b    pla
        tay
        pla
        jmp say_box

say_box
        sta PTR
        sty PTR+1
        ldy #0
_sb1    lda (PTR),y
        sta PF_SCRATCH,y
        beq _sb2
        iny
        cpy #100
        bcc _sb1
        lda #0
        sta PF_SCRATCH,y
_sb2    tya                     ; (the PETSCII board plays in the mixed case set: the message goes out as it is written)
        cpy #3
        bcc _sb3
        lda PF_SCRATCH-3,y
        cmp #25
        bne _sb3
        lda PF_SCRATCH-2,y
        cmp #'n'
        bne _sb3
        lda PF_SCRATCH-1,y
        cmp #'1'
        bne _sb3
        lda #0
        sta PF_SCRATCH-3,y
_sb3    lda PF_SCRATCH
        beq _sb4
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jmp api_mci
_sb4    rts

; ---------------------------------------------------------------- text

s_nl      .text 25, "n1", 0
s_r22     .text 27, "[22;3H"
          .fill 73, 32
          .text 27, "[22;3H", 0
s_gfirst  .text "Pick a consonant first", 25, "n1", 0
s_spun    .text 25, "C", "B", "You spin for $", 0
s_free    .text 25, "C", "A", "FREE SPIN! You hold ", 0
s_sur1    .text 25, "C", "B", "SURPRISE! A FREE SPIN. You hold ", 0
s_sur2    .text 25, "C", "B", "SURPRISE! A FREE vowel: press B", 25, "n1", 0
s_sur3    .text 25, "C", "B", "SURPRISE! You spin for $", 0
s_lose    .text 25, "C", "E", "LOSE A TURN! ", 0
s_bank    .text 25, "C", "9", "BANKRUPT! ", 0
s_useq    .text 25, "C", "F", "Use a FREE SPIN? [Yes] ", 0
s_used    .text 25, "C", "A", "You use a FREE SPIN", 25, "n1", 0
s_bank2   .text 25, "C", "9", "BANKRUPT! Your round cash is gone", 25, "n1", 0
s_lose2   .text 25, "C", "E", "Your turn is over", 25, "n1", 0
s_addw    .text 25, "C", "B", "We will now add $1000 to the Wheel!", 25, "n1", 0
s_onlyv2  .text 25, "c6", "Remember, there are ", 25, "cf", "ONLY VOWELS ", 25, "c6", "left in this puzzle.", 0
s_consonly .text "Consonants only here (A E I O U are vowels)", 25, "n1", 0
s_dup     .text "That letter is already called", 25, "n1", 0
s_no1     .text 25, "C", "C", "Sorry, no ", 0
s_no2     .text " in the puzzle ", 25, "n1", 0
s_yes1    .text 25, "C", "A", "Yes! There are ", 0
s_yes2    .text " of them: $", 0
s_vyes1   .text 25, "C", "A", "Yes, there are ", 0
s_vyes2   .text " of them", 25, "n1", 0
s_vfirst  .text "Pick a consonant first", 25, "n1", 0
s_vowel   .text "Pick a vowel: B A (A E I O U)", 25, "n1", 0
s_poor    .text "You need $300 of round cash for a vowel", 25, "n1", 0
s_cash    .text 25, "C", "B", "*BEEP* CASH LETTER! You earn $", 0
s_need    .text "You need $100 to solve: spin first", 25, "n1", 0
s_jack    .text 25, "C", "B", "JACKPOT! Solve the puzzle and win it, $", 0
s_jadd    .text 25, "C", "B", "$200 a letter was added to the JackPot", 25, "n1", 0
s_jgone   .text 25, "C", "9", "The JackPot spot has been REMOVED from the wheel!", 25, "n1", 0
s_use     .text 25, "C", "A", "You use $300 of your previous funds", 25, "n1", 0
s_nouse   .text "No previous funds to use now", 25, "n1", 0
s_wrong   .text "Not it. Your turn is over.", 25, "n1", 0
s_win     .text 25, "C", "A", "SOLVED! You win $", 0

; snd: A = the digit of a sound file S<n>.M in the PFile's folder (mksound.py): played in the background for a caller api_caps lets hear it (ANSI music callers only)
snd     pha
        jsr api_caps
        beq _sn
        ldx #4
_sn1    lda s_snd,x
        sta PF_SCRATCH,x
        dex
        bpl _sn1
        pla
        sta PF_SCRATCH+1
        jsr api_read_own
        bcs _sn9
        jmp api_print           ; (the text is the whole music string)
_sn     pla
_sn9    rts
s_snd   .null "S0.M"
