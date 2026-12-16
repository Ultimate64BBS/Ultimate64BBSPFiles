; WOF5.ASM - part 5 of Wheel of Fortune: the Bonus Round of the original (ANSI callers). Called by the main part with api_part (A = 5):
;   0 the caller solved a puzzle: offer the bonus round (the screen is cleared, ST_BON = 1)
;   1 a key (Y = the key) while ST_BON <> 0: the round goes on; out A = 1 when it is over (the main part shows the menu), else 0
; ST_BON: 1 the offer, 2 smart letters?, 3 more letters now?, 4 three consonants, 5 one vowel, 6 ready?, 7 the guess (30 seconds), 8 the end
; The bonus puzzle is in ST_CACHE (the game's puzzle is loaded again by the main part), the letters are ST_BA (4), ST_BN the count entered,
; ST_BFL: bit 0 smart letters, 1 only RSTNLE used (the smart bonus prize), ST_BPR the prize, ST_BT the start of the guess (seconds in the hour).
        .include "WOFDEF.INC"
        * = $E000
        #pf_header pf_enter, pf_input

TIMER   = 30
SMARTB  = 1500

pr      .macro
        lda #<\1
        ldy #>\1
        jsr o_s
        .endm

pf_enter
        cmp #0
        bne _k
        jmp f_offer
_k      cmp #1
        bne _k2
        jmp f_key
_k2     cmp #2                  ; 2 the PETSCII status page, 3 the PETSCII main menu, 4 its prompt
        bne _k3
        jsr pet_page
        jmp pdone
_k3     cmp #3
        bne _k4
        jsr pet_menu
        jmp pdone
_k4     cmp #4
        bne _k5
        jsr pet_prompt
        jmp pdone
_k5     cmp #5                  ; 5 the PETSCII high scores
        bne stay
        jsr pet_hof
pdone   clc
        lda #0
        rts

stay    clc
        lda #0
        rts
fin     clc
        lda #1
        rts

pf_input
        clc
        lda #PF_LEAVE
        rts

; pclr: a clean screen (the PETSCII board: clear, mixed case set)
pclr    lda ST_BRD
        cmp #2
        bne _pc1
        lda #<ph_cls
        ldy #>ph_cls
        jmp api_print
_pc1    lda #0
        jmp psec

; psec: A = a section of BONUS.TXT (texts ended by 0): printed through the output buffer
psec    pha
        ldx #9
_sc1    lda s_bonus,x
        sta PF_SCRATCH,x
        dex
        bpl _sc1
        lda ST_BRD              ; the PETSCII board reads BONUP.TXT (40 columns, made by mkbonp.py)
        cmp #2
        bne _sc0
        lda #'P'
        sta PF_SCRATCH+4
_sc0    jsr api_read_own
        sta PTR
        sty PTR+1
        pla
        tax
_sc2    beq _sc5
_sc3    ldy #0
        lda (PTR),y
        inc PTR
        bne _sc4
        inc PTR+1
_sc4    cmp #0
        bne _sc3
        dex
        jmp _sc2
_sc5    lda PTR
        ldy PTR+1
        jmp o_s
s_bonus .text "BONUS.TXT", 0

        .include "WOFOUT.INC"

; ---------------------------------------------------------------- the PETSCII screens (status page, main menu)

; o_l: A = a character, a letter in lower case (the upper case set of the PETSCII board shows it as a capital); o_ls: AY = a text ended by 0
o_l     cmp #'A'
        bcc _ol
        cmp #'Z'+1
        bcs _ol
        ora #$20
_ol     jmp o_a

o_ls    sta ST_PL
        sty ST_PH
        lda #0
        sta ST_IY
_ls1    lda ST_PL
        sta PTR
        lda ST_PH
        sta PTR+1
        ldy ST_IY
        lda (PTR),y
        beq _ls2
        jsr o_l
        inc ST_IY
        jmp _ls1
_ls2    rts

pet_page
        lda #<pg_pcls
        ldy #>pg_pcls
        jsr api_print
        lda #<pg_name           ; the frame, the title and the labels (STATUS.P40 / STATUS.P80 from mkstat.py)
        ldy #>pg_name
        jsr api_show
        lda #0
        sta ST_OX
        lda #2                  ; the last winner and what he won
        jsr get_rec
        lda #7
        ldx #16
        jsr pg_at
        lda #<pg_cw
        ldy #>pg_cw
        jsr o_s
        lda #<(SC_STORE+10)
        ldy #>(SC_STORE+10)
        jsr o_ls
        lda #8
        ldx #16
        jsr pg_at
        lda #<pg_cy
        ldy #>pg_cy
        jsr o_s
        lda #0
        sta ST_W
        lda SC_STORE+6
        ldy SC_STORE+7
        jsr o_money
        lda #3                  ; the last player
        jsr get_rec
        lda #10
        ldx #16
        jsr pg_at
        lda #<pg_cw
        ldy #>pg_cw
        jsr o_s
        lda SC_STORE
        beq _pp0
        lda #<(SC_STORE+1)
        ldy #>(SC_STORE+1)
        jmp _pp1
_pp0    lda #<pg_none
        ldy #>pg_none
_pp1    jsr o_ls
        lda #12                 ; the category
        ldx #16
        jsr pg_at
        lda #<pg_cc
        ldy #>pg_cc
        jsr o_s
        ldy #0
_pp2    lda ST_CACHE,y
        beq _pp3
        cmp #'|'
        beq _pp3
        sty ST_LEN
        jsr o_l
        ldy ST_LEN
        iny
        bne _pp2
_pp3    ldx #0                  ; the puzzle: its length (X), so that it can stand in the middle
        ldy #0
_pq1    lda ST_CACHE,y
        beq _pq3
        iny
        cmp #'|'
        bne _pq1
_pq2    lda ST_CACHE,y
        beq _pq3
        inx
        iny
        bne _pq2
_pq3    stx ST_T1
        lda #40
        sec
        sbc ST_T1
        bcs _pq4
        lda #0
_pq4    lsr
        tax
        lda #17                 ; a letter not called yet is a -
        jsr pg_at
        lda #<pg_cb
        ldy #>pg_cb
        jsr o_s
        ldy #0
_pp4    lda ST_CACHE,y
        beq _pp9
        iny
        cmp #'|'
        bne _pp4
_pp5    lda ST_CACHE,y
        beq _pp9
        sty ST_LEN
        sta ST_T1
        cmp #'A'
        bcc _pp6
        cmp #'Z'+1
        bcs _pp6
        jsr letter_called
        bcs _pp6
        lda #'-'
        sta ST_T1
_pp6    lda ST_T1
        jsr o_l
        ldy ST_LEN
        iny
        bne _pp5
_pp9    lda #21
        ldx #0
        jsr pg_at
        lda #<pg_pa
        ldy #>pg_pa
        jsr o_s
        jsr o_flush
        clc
        lda #0
        rts

; pg_at: A = row, X = column of the 40 column screen (the 80 column one stands 20 columns in): the cursor there
pg_at   sta ST_T2
        txa
        ldx ST_WIDE
        beq _at0
        clc
        adc #20
_at0    sta ST_T3
        jsr o_flush             ; (what is queued goes first; the moves are sent as they are, not through the MCI)
        ldx #0
        lda #$13
        sta SC_BUF,x
        inx
_at1    lda ST_T2
        beq _at2
        lda #$11
        sta SC_BUF,x
        inx
        dec ST_T2
        jmp _at1
_at2    lda ST_T3
        beq _at3
        lda #$1D
        sta SC_BUF,x
        inx
        dec ST_T3
        jmp _at2
_at3    lda #0
        sta SC_BUF,x
        lda #<SC_BUF
        ldy #>SC_BUF
        jmp api_print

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

; pet_menu: the main menu (MENU.P40 / MENU.P80 from mkmenu.py, then the last player and the prompt); pet_prompt: the prompt alone
pet_menu
        lda #<pg_pcls           ; clear, upper case set
        ldy #>pg_pcls
        jsr api_print
        lda #<pm_name
        ldy #>pm_name
        jsr api_show
        lda #0
        sta ST_OX
        jsr pm_pad
        lda #3                  ; who played last, in the middle of row 19
        jsr get_rec
        lda SC_STORE
        beq _pm0
        lda #<(SC_STORE+1)
        ldy #>(SC_STORE+1)
        jmp _pm1
_pm0    lda #<pg_none
        ldy #>pg_none
_pm1    sta PTR
        sty PTR+1
        ldy #0
_pm2    lda (PTR),y
        beq _pm3
        iny
        bne _pm2
_pm3    sty ST_T1
        lda #27                 ; 40 - "last player: " (13) - the name, then half of it
        sec
        sbc ST_T1
        bcs _pm4
        lda #0
_pm4    lsr
        tax
        lda PTR
        pha
        lda PTR+1
        pha
        lda #19
        jsr pg_at
        lda #<pm_lp
        ldy #>pm_lp
        jsr o_s
        pla
        tay
        pla
        jsr o_ls
pet_prompt
        lda #<pm_nl
        ldy #>pm_nl
        jsr o_s
        jsr pm_pad
        lda #<pm_pr
        ldy #>pm_pr
        jsr o_s
        jsr o_flush
        clc
        lda #0
        rts

; pm_pad: the 80 column PETSCII board draws 20 columns in
pm_pad  lda ST_WIDE
        beq _pd
        lda #20
        jmp o_pad
_pd     rts

pg_pcls .byte $93, $8E, 0
pg_cw   .text CY,"cf",0
pg_cy   .text CY,"ce","$",0
pg_cc   .text CY,"ce",0
pg_cb   .text CY,"cb",0
pg_pa   .text CY,"c6","play wheel of fortune now? (y/n) ",0
pg_name .text "STATUS", 0
pg_none .text "No One", 0
pm_name .text "MENU", 0
pm_nl   .text CY,"n1",CY,"n1",0
pm_lp   .text CY,"cb","last player: ",CY,"cf",0
pm_pr   .text CY,"ce","[",CY,"ca","menu",CY,"ce","] ",CY,"cf","2,p,q,h,y,a,l,b,s,i,?-> ",0

; pet_hof: the high scores on the PETSCII board (part 7 hands them here): the records 5..10 of the store, a key goes back to the menu
ST_LC   = ST+246
pet_hof lda #<ph_cls
        ldy #>ph_cls
        jsr api_print
        lda #<ph_t
        ldy #>ph_t
        jsr o_s
        lda #0
        sta ST_LC
_hf1    ldx ST_LC
        lda hrr,x
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        bcs _hf0
        lda SC_STORE
        bne _hf2
_hf0    ldx #6                  ; nobody yet
_hf0a   lda pg_none,x
        sta SC_STORE+5,x
        dex
        bpl _hf0a
        lda #0
        sta SC_STORE+1
        sta SC_STORE+2
        sta SC_STORE+3
_hf2    lda #<ph_pre
        ldy #>ph_pre
        jsr o_s
        lda ST_LC
        asl
        tax
        lda hl,x
        ldy hl+1,x
        jsr o_s
        lda #<ph_suf
        ldy #>ph_suf
        jsr o_s
        lda #15
        sta ST_W
        lda #<(SC_STORE+5)
        ldy #>(SC_STORE+5)
        jsr o_fs
        lda #0
        sta ST_W
        lda ST_LC
        and #1
        bne _hf3
        lda SC_STORE+1          ; the even ones count games
        ldy SC_STORE+2
        jsr o_numw
        jmp _hf4
_hf3    lda #'$'                ; the odd ones are money
        jsr o_a
        lda SC_STORE+1
        sta ST_HV
        lda SC_STORE+2
        sta ST_HV+1
        lda SC_STORE+3
        sta ST_HV+2
        jsr o_m24
_hf4    inc ST_LC
        lda ST_LC
        cmp #6
        bcc _hf1
        lda #12                 ; a key leaves
        sta ST_KEYS
        lda #<ph_fin
        ldy #>ph_fin
        jsr o_s
        jmp o_flush

hrr     .byte 5, 7, 6, 8, 9, 10
hl      .word hl0, hl1, hl2, hl3, hl4, hl5
hl0     .text "Games played", 0
hl1     .text "Money ever", 0
hl2     .text "Games won", 0
hl3     .text "Biggest game", 0
hl4     .text "Bonus games", 0
hl5     .text "Bonus cash", 0
ph_cls  .byte $93, $0E, 0
ph_t    .text CY,"n1", CY,"cf", " High scores", 0
ph_pre  .text CY,"n1", CY,"n1", CY,"ce", " ", 0
ph_suf  .text CY,"n1", CY,"cb", " ", 0
ph_fin  .text CY,"n1", CY,"n1", CY,"c6", " Press a key", 0

; ---------------------------------------------------------------- the offer

f_offer jsr get_handle
        lda #0
        sta ST_BFL
        sta ST_OX
        jsr pclr
        lda #1
        jsr psec
        #pr HB
        lda #2
        jsr psec
        lda #1
        sta ST_BON
        jsr o_flush
        jmp stay

f_key   tya
        cmp #'a'
        bcc _u
        cmp #'z'+1
        bcs _u
        and #$DF
_u      sta ST_T1
        lda ST_BON
        asl
        tax
        lda ktab,x
        sta PTR
        lda ktab+1,x
        sta PTR+1
        lda ST_T1
        jmp (PTR)

ktab    .word stay, h_offer, h_smart, h_skip, h_cons, h_vow, h_ready, h_type, h_end

; yes? A = the key: C=1 yes (Y or Enter), Z..: C=0 no (N); other keys: ignored (back to the caller's caller)
h_offer cmp #13
        beq _yes
        cmp #'Y'
        beq _yes
        cmp #'N'
        beq _no
        jmp stay
_no     lda #4
        jsr psec
        jsr get_handle
        #pr HB
        lda #5
        jsr psec
        jsr o_flush
        jmp fin
_yes    lda #3
        jsr psec
        lda #6
        jsr psec
        jsr o_flush             ; (pick_bonus reads into SC_BUF: the text still in it would be lost)
        jsr pick_bonus
        bcc _p1
        lda #7
        jsr psec
        jsr o_flush
        jmp fin
_p1     jsr api_rand            ; the prize: 100 to 482 hundreds
        sta ST_T2
        lsr
        clc
        adc ST_T2
        sta ST_T2
        lda #0
        rol
        sta ST_T3
        lda ST_T2
        clc
        adc #100
        sta ST_T2
        bcc _p2
        inc ST_T3
_p2
        jsr mul100
        lda #8
        jsr psec
        lda #9
        jsr psec
        lda #10
        jsr psec
        lda ST_BPR
        ldy ST_BPR+1
        jsr money
        lda #11
        jsr psec
        lda #2
        sta ST_BON
        lda #12
        jsr psec
        jsr o_flush
        jmp stay




; mul100: ST_BPR = (ST_T3:ST_T2) * 100
mul100  lda #0
        sta ST_BPR
        sta ST_BPR+1
        ldx #100
_m1     lda ST_BPR
        clc
        adc ST_T2
        sta ST_BPR
        lda ST_BPR+1
        adc ST_T3
        sta ST_BPR+1
        dex
        bne _m1
        rts

; money: AY = an amount with commas, no field
money   ldx #0
        stx ST_W
        jmp o_money

; ---------------------------------------------------------------- the questions

h_smart cmp #'Y'
        beq _sy
        cmp #'N'
        beq _sn
        cmp #13
        beq _sn
        jmp stay
_sy     lda #1
        sta ST_BFL
        lda #3
        jsr psec
        jmp ask_letters
_sn     lda #4
        jsr psec
        lda #0
        sta ST_BFL
        lda #<SMARTB
        ora #>SMARTB
        beq ask_letters
        lda #13
        jsr psec             ; the extra letters now, or none for the smart bonus prize
        lda #3
        sta ST_BON
        jsr o_flush
        jmp stay

h_skip  cmp #'N'
        beq _kn
        cmp #13
        beq _ky
        cmp #'Y'
        beq _ky
        jmp stay
_ky     lda #3
        jsr psec
        jmp ask_letters
_kn     lda #4
        jsr psec
        lda #'R'                ; RSTE are used as the letters
        sta ST_BA
        lda #'S'
        sta ST_BA+1
        lda #'T'
        sta ST_BA+2
        lda #'E'
        sta ST_BA+3
        jmp to_ready

ask_letters
        lda #0
        sta ST_BN
        lda #14
        jsr psec
        lda #4
        sta ST_BON
        jsr o_flush
        jmp stay

; a letter that was given: C=1 for R S T N L E
given   ldx #5
_g1     cmp rstnle,x
        beq _gy
        dex
        bpl _g1
        clc
        rts
_gy     sec
        rts
rstnle  .text "RSTNLE"

h_cons  cmp #'A'
        bcc _cx
        cmp #'Z'+1
        bcs _cx
        jsr is_vowel
        bcs _cx
        ldx ST_BFL              ; smart letters: not one that was given
        pha
        txa
        and #1
        beq _c1
        pla
        pha
        jsr given
        bcs _cz
_c1     pla
        ldx ST_BN
        sta ST_BA,x
        jsr o_a
        jsr o_flush
        inc ST_BN
        lda ST_BN
        cmp #3
        bcc _cx
        lda #15
        jsr psec
        lda #5
        sta ST_BON
        jsr o_flush
_cx     jmp stay
_cz     pla
        jmp stay

h_vow   cmp #'A'
        bcc _vx
        cmp #'Z'+1
        bcs _vx
        jsr is_vowel
        bcc _vx
        ldx ST_BFL
        cmp #'E'
        bne _v1
        pha
        txa
        and #1
        beq _v0
        pla
        jmp stay
_v0     pla
_v1     sta ST_BA+3
        jsr o_a
        jsr o_flush
        jmp to_ready
_vx     jmp stay

is_vowel
        cmp #'A'
        beq _y
        cmp #'E'
        beq _y
        cmp #'I'
        beq _y
        cmp #'O'
        beq _y
        cmp #'U'
        beq _y
        clc
        rts
_y      sec
        rts

; to_ready: the smart bonus prize needs all four letters among R S T N L E; then Vanna's nudge and a key
to_ready
        lda ST_BFL
        and #1
        ora #2
        sta ST_BFL
        lda #3
        sta ST_T3
_r1     ldx ST_T3
        lda ST_BA,x
        jsr given
        bcs _r2
        lda ST_BFL
        and #1
        sta ST_BFL
_r2     dec ST_T3
        bpl _r1
        lda #16
        jsr psec
        lda #6
        sta ST_BON
        jsr o_flush
        jmp stay

; ---------------------------------------------------------------- the guess

h_ready
        jsr pclr
        jsr get_handle
        lda #17
        jsr psec
        lda #18
        jsr psec
        lda ST_BPR
        ldy ST_BPR+1
        jsr money
        lda #19
        jsr psec
        lda #20
        jsr psec
        lda #21
        jsr psec
        lda #0
        sta ST_T3
_g2     ldx ST_T3
        lda ST_BA,x
        sta ST_T2
        lda #'-'
        jsr o_a
        lda #CY
        jsr o_a
        lda #'c'
        jsr o_a
        lda #'d'
        jsr o_a
        lda ST_T2
        jsr o_a
        inc ST_T3
        lda ST_T3
        cmp #4
        bcc _g2
        lda #22
        jsr psec
        ldx #0                  ; the clue: ST_CACHE up to the bar
_g3     lda ST_CACHE,x
        beq _g4
        cmp #'|'
        beq _g4
        stx ST_T3
        jsr o_a
        ldx ST_T3
        inx
        bne _g3
_g4     lda #23
        jsr psec
        ldy ST_T3
        ldx ST_T3
_g5     lda ST_CACHE,x
        beq _g9
        cmp #'|'
        beq _g6
        inx
        bne _g5
_g6     inx
_g7     lda ST_CACHE,x
        beq _g9
        stx ST_T3
        cmp #'A'
        bcc _g8
        cmp #'Z'+1
        bcs _g8
        pha
        jsr shown
        pla
        bcs _g8
        lda #'@'
_g8     jsr o_a
        ldx ST_T3
        inx
        bne _g7
_g9     lda #24
        jsr psec
        jsr o_flush
        jsr clock_secs
        lda ST_T2
        sta ST_BT
        lda ST_T3
        sta ST_BT+1
        lda #0
        sta ST_KLEN
        sta ST_LINE+1
        lda #7
        sta ST_BON
        jmp stay

; shown: A = a letter: C=1 when the board has it (R S T N L E or one of the four)
shown   sta ST_T2
        jsr given
        bcs _s9
        ldx #3
_s1     lda ST_T2
        cmp ST_BA,x
        beq _s8
        dex
        bpl _s1
        clc
        rts
_s8     sec
_s9     rts

; clock_secs: ST_T3:ST_T2 = minutes * 60 + seconds of the clock (0..3599); C=1 no clock
clock_secs
        jsr api_clock
        bcs _cs9
        sta PTR
        sty PTR+1
        ldy #14
        jsr dig2
        sta ST_T4
        ldy #17
        jsr dig2
        sta ST_T1
        lda #0
        sta ST_T2
        sta ST_T3
        ldx ST_T4
_cs1    beq _cs2
        lda ST_T2
        clc
        adc #60
        sta ST_T2
        bcc _cs1a
        inc ST_T3
_cs1a   dex
        jmp _cs1
_cs2    lda ST_T2
        clc
        adc ST_T1
        sta ST_T2
        bcc _cs3
        inc ST_T3
_cs3    clc
_cs9    rts

dig2    lda (PTR),y
        sec
        sbc #'0'
        asl
        sta ST_T1
        asl
        asl
        clc
        adc ST_T1
        sta ST_T1
        iny
        lda (PTR),y
        sec
        sbc #'0'
        clc
        adc ST_T1
        rts

; late: C=1 when TIMER seconds have passed since the start of the guess
late    jsr clock_secs
        bcs _l9
        lda ST_T2
        sec
        sbc ST_BT
        sta ST_T2
        lda ST_T3
        sbc ST_BT+1
        sta ST_T3
        bcs _l1
        lda ST_T2               ; the hour turned: + 3600
        clc
        adc #<3600
        sta ST_T2
        lda ST_T3
        adc #>3600
        sta ST_T3
_l1     lda ST_T3
        bne _l2
        lda ST_T2
        cmp #TIMER
        bcs _l2
        clc
        rts
_l2     sec
_l9     rts

h_type  pha
        jsr late
        pla
        bcs _out
        cmp #13
        beq _enter
        cmp #8
        beq _bs
        cmp #$7F
        beq _bs
        cmp #$14
        beq _bs
        cmp #$20
        bcc _tx
        cmp #$60
        bcs _tx
        ldx ST_KLEN
        cpx #53
        bcs _tx
        sta ST_LINE+1,x
        inx
        stx ST_KLEN
        lda #0
        sta ST_LINE+1,x
        lda ST_LINE,x
        jsr o_a
        jsr o_flush
_tx     jmp stay
_bs     ldx ST_KLEN
        beq _tx
        dex
        stx ST_KLEN
        lda #0
        sta ST_LINE+1,x
        lda ST_BRD              ; PETSCII: one delete; the others: back, blank, back
        cmp #2
        bne _bs1
        lda #$14
        jsr api_putc
        jmp stay
_bs1    lda #8
        jsr api_putc
        lda #' '
        jsr api_putc
        lda #8
        jsr api_putc
        jmp stay
_out    jmp out_of_time
_enter  ldx #0                  ; the answer after the bar of the puzzle
_e1     lda ST_CACHE,x
        beq _bad
        inx
        cmp #'|'
        bne _e1
        ldy #0
_e2     lda ST_CACHE,x
        cmp ST_LINE+1,y
        bne _bad
        cmp #0
        beq _good
        inx
        iny
        bne _e2
_bad    jsr get_handle
        lda #28
        jsr psec
        #pr HB
        lda #29
        jsr psec
        jmp to_end
_good   jmp win

out_of_time
        jsr get_handle
        lda #25
        jsr psec
        #pr HB
        lda #26
        jsr psec
        lda #27
        jsr psec            ; (showB = 2: shown when time ran out)
        jsr put_answer
to_end  lda #40
        jsr psec
        lda #8
        sta ST_BON
        jsr o_flush
        jmp stay

put_answer
        ldx #0
_pa1    lda ST_CACHE,x
        beq _pa9
        inx
        cmp #'|'
        bne _pa1
_pa2    lda ST_CACHE,x
        beq _pa9
        stx ST_T3
        jsr o_a
        ldx ST_T3
        inx
        bne _pa2
_pa9    lda #CY
        jsr o_a
        lda #'n'
        jsr o_a
        lda #'1'
        jmp o_a

h_end   jmp fin

; ---------------------------------------------------------------- a win

win     lda #0
        sta ST_MSG
        lda #3                  ; part 3, function 6: the records
        ldx #6
        ldy #0
        jsr api_part
        jsr get_handle
        lda #30
        jsr psec
        #pr HB
        lda #31
        jsr psec
        lda ST_BPR
        ldy ST_BPR+1
        jsr money
        lda #32
        jsr psec
        jsr o_flush
        lda ST_BFL
        and #2
        beq _w1
        lda #<SMARTB
        ora #>SMARTB
        beq _w1
        lda #33
        jsr psec
        lda #<SMARTB
        ldy #>SMARTB
        jsr money
        lda #34
        jsr psec
_w1     lda ST_MSG
        and #2
        beq _w2
        lda #35
        jsr psec
        #pr HB
        lda #36
        jsr psec
_w2     lda ST_MSG
        and #4
        beq _w3
        lda #37
        jsr psec
        #pr HB
        lda #38
        jsr psec
_w3     lda ST_MSG
        and #1
        beq _w4
        lda #39
        jsr psec
_w4     jsr o_flush
        lda ST_BRD              ; (no prize pictures for the PETSCII board)
        cmp #2
        beq _w9
        jsr api_rand            ; a prize picture, PRIZE01..PRIZE20
        ldx #20
        jsr modx
        clc
        adc #1
        ldx #0
_w5     cmp #10
        bcc _w6
        sbc #10
        inx
        jmp _w5
_w6     ora #'0'
        sta SC_STORE+6
        txa
        ora #'0'
        sta SC_STORE+5
        ldx #4
_w7     lda t_prz,x
        sta SC_STORE,x
        dex
        bpl _w7
        lda #0
        sta SC_STORE+7
        lda #<SC_STORE
        ldy #>SC_STORE
        jsr api_show
_w9     jmp to_end

modx    stx ST_T3
_m1     cmp ST_T3
        bcc _m2
        sbc ST_T3
        jmp _m1
_m2     rts
t_prz   .text "PRIZE"

; ---------------------------------------------------------------- the bonus puzzle

; pick_bonus: the next puzzle of at least 15 characters, counting down from the number in record 1 (bytes 3, 4). ST_CACHE, ST_BSH. C=1 none
pick_bonus
        lda #1
        ldx #<SC_BUF
        ldy #>SC_BUF
        jsr api_store_get
        bcs _pb0
        lda SC_BUF
        bne _pb1
_pb0    ldx #31
        lda #0
_pb0a   sta SC_BUF,x
        dex
        bpl _pb0a
        lda #1
        sta SC_BUF
_pb1    lda #40
        sta ST_T4
_pb2    lda SC_BUF+3
        ora SC_BUF+4
        bne _pb3
        lda #<16127
        sta SC_BUF+3
        lda #>16127
        sta SC_BUF+4
_pb3    lda SC_BUF+3
        bne _pb4
        dec SC_BUF+4
_pb4    dec SC_BUF+3
        lda SC_BUF+3            ; shard = n div 200, line = n mod 200
        sta ST_HV
        lda SC_BUF+4
        sta ST_HV+1
        ldx #0
_pb5    lda ST_HV+1
        bne _pb6
        lda ST_HV
        cmp #200
        bcc _pb7
_pb6    lda ST_HV
        sec
        sbc #200
        sta ST_HV
        lda ST_HV+1
        sbc #0
        sta ST_HV+1
        inx
        jmp _pb5
_pb7    stx ST_BSH
        lda ST_HV
        sta ST_BSH+1
        ldx #7                  ; the file name P0nn.TXT
_pba    lda t_pfile,x
        sta PF_SCRATCH,x
        dex
        bpl _pba
        lda ST_BSH
        ldx #0
_pb8    cmp #10
        bcc _pb9
        sbc #10
        inx
        jmp _pb8
_pb9    ora #'0'
        sta PF_SCRATCH+3
        txa
        ora #'0'
        sta PF_SCRATCH+2
        lda #0
        sta PF_SCRATCH+8
        jsr api_read_own
        bcs _pbn
        sta PTR
        sty PTR+1
        ldx ST_BSH+1
_pbs    beq _pbc
_pbb    ldy #0
        lda (PTR),y
        beq _pbn
        inc PTR
        bne _pbe
        inc PTR+1
_pbe    cmp #13
        bne _pbb
        dex
        jmp _pbs
_pbc    ldy #0                  ; the line into ST_CACHE
_pbf    lda (PTR),y
        beq _pbg
        cmp #13
        beq _pbg
        sta ST_CACHE,y
        iny
        cpy #79
        bne _pbf
_pbg    lda #0
        sta ST_CACHE,y
        ldx #0                  ; the puzzle: at least 15 characters after the bar
_pbh    lda ST_CACHE,x
        beq _pbn
        inx
        cmp #'|'
        bne _pbh
        lda #0
        sta ST_T3
_pbi    lda ST_CACHE,x
        beq _pbj
        inc ST_T3
        inx
        bne _pbi
_pbj    lda ST_T3
        cmp #15
        bcs _pbok
_pbn    dec ST_T4
        bne _pb2
        sec
        rts
_pbok   lda #1
        ldx #<SC_BUF
        ldy #>SC_BUF
        jsr api_store_put
        clc
        rts
t_pfile .text "P0", "00.TXT"

