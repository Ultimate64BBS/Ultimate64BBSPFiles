; WOF4.ASM - part 4 of Wheel of Fortune: the main menu's keys and the lists of the original (hall of fame, your stats, all scores,
; last winners, millionaires, bonus puzzles, instructions). The main part calls it with api_part (A = 4), X = the function:
;   0 the "last player" lines and the prompt of the menu   1 the prompt only
;   2 a key of the menu (Y = the key): out A = 0 done (the prompt is shown), 1 the instructions wait for a key (function 3),
;     2 draw the menu again, 3 not a menu key
;   3 the next page of the instructions (DOCS.TXT in the PFile's folder)
; The main part calls part 3 (function 2) before, so ST_WINS, ST_TOTAL, ST_PLAYED are the caller's.
        .include "WOFDEF.INC"
        * = $E000
        #pf_header pf_enter, pf_input

ST_LC   = ST+246                ; a loop counter
ST_LP   = ST+247                ; the ring of the last winners: where the next one goes
ST_DOC  = ST+253                ; the instructions: the next line to show

pf_enter
        cmp #0
        bne _f1
        jmp f_menu
_f1     cmp #1
        bne _f2
        jmp f_prompt
_f2     cmp #2
        bne _f3
        tya
        jmp f_key
_f3     cmp #3
        bne _f4
        jmp f_docs
_f4     cmp #4
        bne _f5
        jmp w_init              ; the PETSCII wheel (WOFSPN.INC)
_f6     lda #0                  ; function 6: the door is in use by another caller, then the prompt
        sta ST_OX
        lda #<p_busy
        ldy #>p_busy
        ldx ST_BRD
        cpx #2
        bne _b1
        lda #<p_busy40
        ldy #>p_busy40
_b1     jsr o_s
        jsr o_flush
        jmp f_prompt
_f5     cmp #5
        bne _f7
        jmp w_tick
_f7     cmp #7
        bne _f6x
        jmp w_rest
_f6x    cmp #6
        beq _f6
_fx     clc
        lda #0
        rts

pf_input
        clc
        lda #PF_LEAVE
        rts

        .include "WOFOUT.INC"
        .include "WOFSPN.INC"

; ---------------------------------------------------------------- the menu

; f_menu: who played last, then the prompt
f_menu  lda ST_BRD
        cmp #2
        bne _fm0
        lda #5                  ; the PETSCII board: the whole menu screen is part 5's (function 3)
        ldx #3
        bne pk_call                 ; (X <> 0)
_fm0    lda #0
        sta ST_OX
        lda #<p_lp
        ldy #>p_lp
        jsr o_s
        lda #3
        jsr get_rec
        lda SC_STORE
        beq _fm1
        lda #<(SC_STORE+1)
        ldy #>(SC_STORE+1)
        jmp _fm2
_fm1    lda #<s_noone
        ldy #>s_noone
_fm2    jsr o_s
        lda #<p_nl
        ldy #>p_nl
        jsr o_s
        jsr o_flush
        jmp f_prompt

f_prompt
        lda ST_BRD
        cmp #2
        bne fp0_
        lda ST_DOC              ; the instructions were left with Q: the whole menu again
        beq _fpp
        lda #0
        sta ST_DOC
        lda #5
        ldx #3
        bne pk_call
_fpp    lda #5                  ; the PETSCII prompt (part 5, function 4)
        ldx #4
pk_call     ldy #0
        jsr api_part
        clc
        lda #0
        rts
fp0_    lda #0
        sta ST_OX
        lda #<p_prompt
        ldy #>p_prompt
        jsr o_s
        jsr o_flush
        clc
        lda #0
        rts

; back: the list is done: the prompt
p7      tax                     ; a list of part 7 (X = the function)
        lda #7
        ldy #0
        jsr api_part
        jmp back

back    jsr o_flush
        jmp f_prompt

; f_key: A = the key
f_key
_fk0    cmp #'a'
        bcc _k0
        cmp #'z'+1
        bcs _k0
        and #$DF
_k0     cmp #'!'
        beq dbgb
        cmp #'1'                ; 1..9: the sound test (debug, with DEBUG.TXT): plays S<n>.M
        bcc _k00
        cmp #'9'+1
        bcc dbgb
_k00
        ldx #0
_k1     cmp keys,x
        beq _k2
        inx
        cpx #keys_n
        bcc _k1
        clc
        lda #3                  ; not a menu key
        rts
_k2     lda ST_BRD              ; the PETSCII board: the lists have their own pages (part 7, function 4)
        cmp #2
        bne _k2a
        cpx #7
        bcs _kr                 ; ? and the rest: the menu again
        cpx #6
        beq _k8                 ; I: the instructions
        txa
        tay
        lda #7
        ldx #4
        jsr api_part
        clc
        lda #0
        rts
_k2a    pha
        lda #0
        sta ST_OX
        pla
        cpx #0
        bne _k3
        jmp hofame
_k3     cpx #1
        bne _k4
        lda #0
        jmp p7
_k4     cpx #2
        bne _k5
        lda #1
        jmp p7
_k5     cpx #3
        bne _k6
        jmp lastwin
_k6     cpx #4
        bne _k7
        lda #2
        jmp p7
_k7     cpx #5
        bne _k8
        lda #3
        jmp p7
_k8     cpx #6
        bne _kr
        lda #0
        sta ST_DOC
        jmp f_docs              ; (f_docs clears the screen for each page)
_kr     clc                     ; ? and / draw the menu again
        lda #2
        rts
keys    .text "HYALBSI?/"
keys_n  = 9

; dbgb: the debug way into the bonus round (ANSI and PETSCII): the key ! at the menu, only while the file DEBUG.TXT is in the PFile's folder
dbgb    pha
        ldx #9
dbg1    lda s_dbg,x
        sta PF_SCRATCH,x
        dex
        bpl dbg1
        jsr api_read_own
        bcs dbgx
        pla
        cmp #'!'
        beq _dbb
        tay                     ; a digit: the sound test (part 2, function 8)
        lda #2
        ldx #8
        jsr api_part
        clc
        lda #0
        rts
_dbb    lda #9
        sta ST_KEYS
        lda #5
        ldx #0
        ldy #0
        jsr api_part            ; the offer of the bonus round, as after a win
        clc
        lda #0
        rts
dbgx    pla
        clc
        lda #3                  ; not a menu key
        rts
s_dbg   .text "DEBUG.TXT", 0

; ---------------------------------------------------------------- common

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

; hget: A = a hall of fame record into SC_STORE (value at +1, handle at +5); "No One" and 0 when empty
hget    ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        bcs _hg0
        lda SC_STORE
        bne _hg9
_hg0    ldx #31
        lda #0
_hg1    sta SC_STORE,x
        dex
        bpl _hg1
        ldy #0
_hg2    lda s_noone,y
        sta SC_STORE+5,y
        beq _hg9
        iny
        bne _hg2
_hg9    rts

; ---------------------------------------------------------------- the hall of fame

hofame  lda #<p_hofs
        ldy #>p_hofs
        jsr says
        lda #<p_hofh
        ldy #>p_hofh
        jsr o_s
        lda #0
        sta ST_LC
_h1     ldx ST_LC
        lda hr_rec,x
        jsr hget
        lda #<p_row
        ldy #>p_row
        jsr o_s
        lda #25
        sta ST_W
        lda #<(SC_STORE+5)
        ldy #>(SC_STORE+5)
        jsr o_fs
        lda ST_LC
        asl
        tax
        lda hr_lab,x
        ldy hr_lab+1,x
        jsr o_s
        lda #10
        sta ST_W
        lda SC_STORE+1
        ldy SC_STORE+2
        ldx ST_LC
        pha
        txa
        and #1
        beq _h2
        pla
        sta ST_HV
        sty ST_HV+1
        lda SC_STORE+3
        sta ST_HV+2
        jsr o_m24
        jmp _h3
_h2     pla
        jsr o_numw
_h3     lda #<p_nl
        ldy #>p_nl
        jsr o_s
        inc ST_LC
        lda ST_LC
        cmp #6
        bcc _h1
        lda #<p_rule2
        ldy #>p_rule2
        jsr o_s
        jmp back

hr_rec  .byte 5, 7, 6, 8, 9, 10
hr_lab  .word l_h0, l_h1, l_h2, l_h3, l_h4, l_h5

; ---------------------------------------------------------------- the last winners

lastwin lda #<p_lw
        ldy #>p_lw
        jsr says
        lda #<p_lwh
        ldy #>p_lwh
        jsr o_s
        lda #1                  ; where the next winner goes (record 1)
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        lda #0
        bcs _l0
        lda SC_STORE
        beq _l0
        lda SC_STORE+1
_l0     sta ST_LP
        lda #1
        sta ST_LC
_l1     lda ST_LP               ; the newest first: slot = next - k
        sec
        sbc ST_LC
        and #7
        clc
        adc #56
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        bcs _l9
        lda SC_STORE
        beq _l9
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
_l9     inc ST_LC
        lda ST_LC
        cmp #9
        bcc _l1
        lda #<p_rule2
        ldy #>p_rule2
        jsr o_s
        jmp back

; ---------------------------------------------------------------- the instructions

; dl_len: A = the characters of the line at ST_PL/ST_PH (up to CR, LF or 0)
dl_len  lda ST_PL
        sta PTR
        lda ST_PH
        sta PTR+1
        ldy #0
_dl1    lda (PTR),y
        beq _dl2
        cmp #13
        beq _dl2
        cmp #10
        beq _dl2
        iny
        bne _dl1
_dl2    tya
        rts

; dl_adv: past the line and its end of line. C=1: the end of the text
dl_adv  jsr dl_len
        clc
        adc ST_PL
        sta ST_PL
        bcc _da1
        inc ST_PH
_da1    lda ST_PL
        sta PTR
        lda ST_PH
        sta PTR+1
        ldy #0
        lda (PTR),y
        beq _da9
        cmp #13
        beq _da2
        cmp #10
        bne _da8
_da2    inc ST_PL               ; the end of line (CR LF or LF CR as one)
        bne _da3
        inc ST_PH
_da3    iny
        cmp #10
        bne _da4
        lda (PTR),y             ; (A was 10: a CR may follow)
        cmp #13
        beq _da5
        clc
        rts
_da4    lda (PTR),y
        cmp #10
        bne _da8
_da5    inc ST_PL
        bne _da8
        inc ST_PH
_da8    clc
        rts
_da9    sec
        rts

f_docs  lda ST_BRD
        cmp #2
        bne _d00
        lda ST_DOC              ; PETSCII: $FF = the text was shown to the end: the menu again
        cmp #$FF
        bne _dpc
        lda #0
        sta ST_DOC
        lda #5
        ldx #3
        bne pk_call
_dpc    jsr o_flush
        lda #<pcl
        ldy #>pcl
        jsr api_print           ; a clean page in the mixed case set
        jmp _d0c
_d00    lda #<p_cls             ; ANSI: a clean screen for each page
        ldy #>p_cls
        jsr o_s
        jsr o_flush
_d0c    ldx #0
_d0     lda s_docs,x
        sta PF_SCRATCH,x
        beq _d1
        inx
        bne _d0
        lda ST_BRD              ; the PETSCII board has its own paging: DOCP.TXT
        cmp #2
        bne _d1
        lda #'P'
        sta PF_SCRATCH+3
_d1     jsr api_read_own
        bcs _dend
        sta ST_PL
        sty ST_PH
        lda ST_DOC
        sta ST_LC
_dsk    lda ST_LC
        beq _dsh
        jsr dl_adv
        bcs _dend
        dec ST_LC
        jmp _dsk
_dsh    lda #250                ; (a page ends at a form feed line of the text)
        sta ST_LC
_dln    lda ST_LC
        beq _dmore
        jsr dl_len
        sta ST_T2
        ldy #0
        lda (PTR),y
        cmp #12                 ; a form feed: the page is full (the paragraph after it would not fit)
        bne _dlf
        jsr dl_adv
        inc ST_DOC
        bcs _dend
        jmp _dmore
_dlf    ldy ST_T2
        lda (PTR),y             ; the end of the line: a zero for the moment
        sta ST_T1
        bne _dl3
        tya                     ; (an empty last line is the end)
        beq _dend
_dl3    lda #0
        sta (PTR),y
        lda ST_PL
        ldy ST_PH
        jsr api_mci
        lda ST_PL               ; (the service calls do not keep PTR)
        sta PTR
        lda ST_PH
        sta PTR+1
        ldy ST_T2
        lda ST_T1
        sta (PTR),y
        lda #<p_nl
        ldy #>p_nl
        jsr api_mci
        jsr dl_adv
        bcs _dend
        inc ST_DOC
        dec ST_LC
        jmp _dln
_dmore  lda #<p_more
        ldy #>p_more
        jsr api_mci
        clc
        lda #1
        rts
_dend   lda ST_BRD
        cmp #2
        bne _de0
        lda #$FF                ; PETSCII: the end; the next key shows the menu
        sta ST_DOC
        lda #<p_more
        ldy #>p_more
        jsr api_mci
        clc
        lda #1
        rts
_de0    lda #0
        sta ST_OX
        jmp f_prompt

s_docs  .text "DOCS.TXT", 0
pcl     .byte $93, $0E, 0
s_noone .text "No One", 0

; ---------------------------------------------------------------- text

p_nl    .text CY,"n1", 0
p_cls   .text 27, "[0m", CY,"f1", CY,"n1", 0
p_says  .text CY,"c6", "Ryan says, ", CY,"cb", 34, CY,"ca", 0
p_says2 .text " ", CY,"cd", 0
p_prompt .text CY,"n1", CY,"cb", "Menu", CY,"c9", ": ", CY,"cf", ">>>--", CY,"ca", "2", CY,"cf", ",", CY,"ca", "H", CY,"cf", ",", CY,"ce", "Y", CY,"cf", ",", CY,"ca", "A", CY,"cf", ",", CY,"ce", "P", CY,"cf", ",", CY,"ca", "L", CY,"cf", ","
         .text CY,"ce", "B", CY,"cf", ",", CY,"ce", "S", CY,"cf", ",", CY,"ca", "I", CY,"cf", ",", CY,"cd", "Q", CY,"cf", ",", CY,"cb", "?", CY,"cf", "=", CY,"cb", "Menu", CY,"cf", "--> ", 0
p_lp    .text "      ", CY,"c6", "The Last Player Was", CY,"c9", ": ", CY,"ca", 0
p_more  .text CY,"n1", CY,"c6", "More: ", CY,"ca", "any key", CY,"c6", ", ", CY,"cd", "Q", CY,"c6", " quits ", 0
p_hofs  .text "Here are the ", CY,"cf", "High Scores", 0
p_lw    .text "Here are the ", CY,"ce", "Last 8 Winners", 0
p_hofh  .text CY,"n1", CY,"cf", "   High Scorer's Handle", CY,"c9", "           ", CY,"ce", "Record", CY,"n1"
        .text "  ", CY,"c9"
        .fill 25, $CD
        .text " "
        .fill 38, $CD
        .text CY,"n1", 0
p_row   .text "  ", CY,"cf", 0
p_rule2 .text "  ", CY,"c9"
        .fill 70, $CD
        .text CY,"n1", 0
l_h0    .text " ", CY,"ce", "  Most Games Played EVER      ", CY,"cb", 0
l_h1    .text " ", CY,"c6", "  Most Money EVER            ", CY,"c2", "$", CY,"ca", 0
l_h2    .text " ", CY,"ce", "  Most Games Won EVER         ", CY,"cb", 0
l_h3    .text " ", CY,"c6", "  Most Money In 1 Game       ", CY,"c2", "$", CY,"ca", 0
l_h4    .text " ", CY,"ce", "  Most BONUS Games EVER      ", CY,"cb", 0
l_h5    .text " ", CY,"c6", "  Most BONUS Cash EVER       ", CY,"c2", "$", CY,"ca", 0
p_lwh   .text CY,"n1", "  ", CY,"cf", "Who Solved It!", "                ", CY,"cb", "The Date Solved", CY,"n1", "  ", CY,"cd", "The Puzzle Text", CY,"n1", 0
p_lwp   .text "  ", CY,"cd", 0
p_c1    .text CY,"ca", 0
p_c2    .text CY,"cb", 0

p_busy   .text 27, "[1A", 27, "[1G", 27, "[2K", 25, "c1", "Sorry, another caller is playing. Try again soon.", 0   ; replaces the prompt line; the prompt comes back under it
p_busy40 .text CY, "n1", CY, "c1", "someone else is playing.", CY, "n1", 0
