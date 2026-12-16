; WOF6.ASM - part 6 of Wheel of Fortune: the status page of the original Loader (last winner, current puzzle, last bonus winner).
; The main part calls it with api_part (A = 6), X = 0.
        .include "WOFDEF.INC"
        * = $E000
        #pf_header pf_enter, pf_input

pf_enter
        cmp #1                  ; function 1: the tiles of the welcome teaser (see teaser)
        beq teaser
        cmp #8                  ; function 8: "You really wish to QUIT?" of the PETSCII menu (A = 1: not this board)
        beq f_quit
        jmp status

pf_input
        clc
        lda #PF_LEAVE
        rts

; f_quit: the question of Q at the menu on the PETSCII board: a blank line, then the question centred (31 of 40 columns; the 80
; column board draws 20 columns in). The other boards: A = 1, the main part says it.
f_quit  lda ST_BRD
        cmp #2
        beq _fq
        lda #1
        rts
_fq     lda #0
        sta ST_OX
        lda #<p_quitn
        ldy #>p_quitn
        jsr o_s
        lda #4
        ldx ST_WIDE
        beq _fq1
        lda #24
_fq1    jsr o_pad
        lda #<p_quit40
        ldy #>p_quit40
        jsr o_s
        jsr o_flush
done    clc
        lda #0
        rts

p_quitn  .text CY,"n1", CY,"n1", 0
p_quit40 .text CY,"c6", "you really wish to ", CY,"cb", "quit", CY,"c6", "? (y/n): ", 0


        .include "WOFOUT.INC"

status
        lda #0
        sta ST_OX
        sta ST_K
        lda #<p_title
        ldy #>p_title
        jsr o_s
        lda #<p_title2
        ldy #>p_title2
        jsr o_s
        jsr sep
        ; --- the last puzzle
        lda #2
        jsr get_rec
        jsr winner_cached
        lda #<p_l1a
        ldy #>p_l1a
        jsr o_s
        lda #57
        sta ST_W
        lda #<WP
        ldy #>WP
        jsr o_fs
        lda #<p_l1b
        ldy #>p_l1b
        jsr o_s
        lda #<p_l2a
        ldy #>p_l2a
        jsr o_s
        lda #24
        sta ST_W
        lda #<(SC_STORE+10)
        ldy #>(SC_STORE+10)
        jsr o_fs
        lda #<p_l2b
        ldy #>p_l2b
        jsr o_s
        lda #22
        sta ST_W
        lda SC_STORE+6
        ldy SC_STORE+7
        jsr o_money
        lda #<p_l2c
        ldy #>p_l2c
        jsr o_s
        lda #<p_l3a
        ldy #>p_l3a
        jsr o_s
        lda #23
        sta ST_W
        jsr o_date
        lda #<p_l3b
        ldy #>p_l3b
        jsr o_s
        lda #22
        sta ST_W
        lda SC_STORE+8
        ldy SC_STORE+9
        jsr o_numw
        lda #<p_l3c
        ldy #>p_l3c
        jsr o_s
        jsr sep
        ; --- the current puzzle: its number out of the total, the last player
        lda #0                  ; number = shard * 200 + line + 1
        sta ST_MV
        sta ST_MV+1
        ldx ST_REC+1
_c1     beq _c2
        lda ST_MV
        clc
        adc #200
        sta ST_MV
        bcc _c1a
        inc ST_MV+1
_c1a    dex
        jmp _c1
_c2     lda ST_MV
        clc
        adc ST_REC+2
        sta ST_MV
        bcc _c2a
        inc ST_MV+1
_c2a    inc ST_MV
        bne _c2b
        inc ST_MV+1
_c2b    lda #<p_c1a
        ldy #>p_c1a
        jsr o_s
        lda #0
        sta ST_W
        lda ST_MV
        ldy ST_MV+1
        jsr o_money             ; with a comma from 1,000 on
        lda ST_LEN
        sta ST_K
        lda #<p_c1b
        ldy #>p_c1b
        jsr o_s
        lda #<16127
        ldy #>16127
        jsr o_money
        lda ST_LEN
        clc
        adc ST_K
        adc #8                  ; " out of "
        sta ST_K
        lda #22                 ; the last player's field
        sta ST_FW
        lda ST_K
        cmp #18                 ; the field of the original is 24 wide with 6 of colour codes
        bcs _c2c
        lda #18
        sec
        sbc ST_K
        jmp o_padc
_c2c    lda #39                 ; too long: one blank, and the next field gets shorter
        sec
        sbc ST_K
        sta ST_FW
        lda #1
o_padc  jsr o_pad
        lda #<p_c1c
        ldy #>p_c1c
        jsr o_s
        lda #3
        jsr get_rec
        lda ST_FW
        sta ST_W
        lda #<(SC_STORE+1)
        ldy #>(SC_STORE+1)
        ldx SC_STORE
        bne _c3
        lda #<(SC_STORE+10)     ; (the default record has "No One" at 10)
        ldy #>(SC_STORE+10)
_c3     jsr o_fs
        lda #<p_c1d
        ldy #>p_c1d
        jsr o_s
        ; the puzzle with its hidden letters as @
        lda #<p_c2a
        ldy #>p_c2a
        jsr o_s
        lda #<p_hide
        ldy #>p_hide
        jsr o_s
        lda #0
        sta ST_K                ; the colour in use (0 hidden, 1 shown)
        lda #0
        sta ST_N2               ; the length shown
        ldy #0
_c4     lda ST_CACHE,y
        beq _c9
        iny
        cmp #'|'
        bne _c4
_c5     lda ST_CACHE,y
        beq _c9
        sty ST_LEN
        sta ST_T1
        cmp #'A'
        bcc _c6
        cmp #'Z'+1
        bcs _c6
        jsr letter_called
        bcc _c7                 ; hidden
_c6     lda ST_K
        cmp #1
        beq _c8
        lda #1
        sta ST_K
        lda #<p_shown
        ldy #>p_shown
        jsr o_s
        jmp _c8
_c7     lda ST_K
        beq _c8
        lda #0
        sta ST_K
        lda #<p_hide
        ldy #>p_hide
        jsr o_s
        lda ST_T1
        pha
        lda #'@'
        sta ST_T1
        pla
_c8     lda ST_T1
        ldx ST_K
        bne _c8a
        lda #'@'
_c8a    jsr o_a
        inc ST_N2
        ldy ST_LEN
        iny
        bne _c5
_c9     lda #52
        sec
        sbc ST_N2
        jsr o_pad
        lda #<p_c2b
        ldy #>p_c2b
        jsr o_s
        ; the clue and the letters called
        lda #<p_c3a
        ldy #>p_c3a
        jsr o_s
        lda #22
        sta ST_W
        ldy #0
_k1     lda ST_CACHE,y
        beq _k2
        cmp #'|'
        beq _k2
        sta WP,y
        iny
        cpy #22
        bcc _k1
_k2     lda #0
        sta WP,y
_k4     lda #<WP
        ldy #>WP
        jsr o_fs
        lda #<p_c3b
        ldy #>p_c3b
        jsr o_s
        ldx #0                  ; the letters called, GB
        lda #'A'
        sta ST_CUR
_g1     lda ST_CUR
        jsr letter_called
        bcc _g2
        lda ST_CUR
        sta GB,x
        inx
_g2     inc ST_CUR
        lda ST_CUR
        cmp #'Z'+1
        bne _g1
        stx ST_N                ; how many
        lda #0
        sta ST_N2               ; the characters shown
        ldy #0
        cpx #0
        bne _g2a
        lda #<p_none            ; "None Yet."
        ldy #>p_none
        jsr o_s
        lda #9
        sta ST_N2
        jmp _g5
_g2a    cpx #10
        bcc _g3
        lda #<p_arrow           ; more than 17 characters: "<-" and the last 18 (a - and 9 letters)
        ldy #>p_arrow
        jsr o_s
        lda #2
        sta ST_N2
        lda ST_N
        sec
        sbc #9
        tay
        bne _g3b
_g3     ldy #0
_g3b    sty ST_K
_g4     ldy ST_K
        cpy ST_N
        bcs _g5
        cpy #0
        beq _g4a
        lda #CY                 ; a - (colour e) between the letters
        jsr o_a
        lda #'c'
        jsr o_a
        lda #'e'
        jsr o_a
        lda #'-'
        jsr o_a
        inc ST_N2
        bne _g4a
_g4a    lda ST_N
        cmp #10
        bcc _g4b
        ldy ST_K                ; (with "<-" the - comes before every letter)
_g4b    lda #CY
        jsr o_a
        lda #'c'
        jsr o_a
        lda #'d'
        jsr o_a
        ldy ST_K
        lda GB,y
        jsr o_a
        inc ST_N2
        inc ST_K
        jmp _g4
_g5     lda #22
        sec
        sbc ST_N2
        bcs _g5a
        lda #0
_g5a    jsr o_pad
        lda #<p_c3c
        ldy #>p_c3c
        jsr o_s
        jsr sep
        ; --- the last bonus puzzle
        lda #1
        sta ST_K
        lda #4
        jsr get_rec
        jsr winner_cached
        lda #<p_b1a
        ldy #>p_b1a
        jsr o_s
        lda #50
        sta ST_W
        lda #<WP
        ldy #>WP
        jsr o_fs
        lda #<p_b1b
        ldy #>p_b1b
        jsr o_s
        lda #<p_b2a
        ldy #>p_b2a
        jsr o_s
        lda #20
        sta ST_W
        lda #<(SC_STORE+10)
        ldy #>(SC_STORE+10)
        jsr o_fs
        lda #<p_b2b
        ldy #>p_b2b
        jsr o_s
        lda #14
        sta ST_W
        lda SC_STORE+6
        ldy SC_STORE+7
        jsr o_money
        lda #<p_b2c
        ldy #>p_b2c
        jsr o_s
        lda #<p_b3a
        ldy #>p_b3a
        jsr o_s
        lda #19
        sta ST_W
        jsr o_date
        lda #<p_b3b
        ldy #>p_b3b
        jsr o_s
        lda #14
        sta ST_W
        lda SC_STORE+8
        ldy SC_STORE+9
        jsr o_numw
        lda #<p_b3c
        ldy #>p_b3c
        jsr o_s
        jsr sep
        ; --- the last line: the hosts and the board's name from WOF.CFG (lines 4 and 5)
        lda #<s_cfg
        ldy #>s_cfg
        jsr cfg_read            ; PTR/ST_PL: line 4 in ST_PL/ST_PH, line 5 in ST_N2/ST_T4
        lda SYP                 ; the band is 77 wide: the dashes each side are what is left
        sta ST_PL
        lda SYP+1
        sta ST_PH
        jsr line_len
        sta ST_K
        lda ST_N2
        sta ST_PL
        lda ST_T4
        sta ST_PH
        jsr line_len
        clc
        adc ST_K
        sta ST_K
        lda #40
        sec
        sbc ST_K
        bcs _ft1
        lda #0
_ft1    lsr
        sta ST_T1               ; the dashes on each side
        lda #0
        rol
        sta ST_T2               ; 1: a blank is left over
        lda #<p_f0
        ldy #>p_f0
        jsr o_s
        lda ST_T1
        jsr o_dash
        lda #<p_f1
        ldy #>p_f1
        jsr o_s
        lda SYP
        ldy SYP+1
        jsr o_s
        lda #<p_f2
        ldy #>p_f2
        jsr o_s
        lda ST_N2
        ldy ST_T4
        jsr o_s
        lda #<p_f3
        ldy #>p_f3
        jsr o_s
        lda ST_T1
        jsr o_dash
        lda ST_T2
        beq _ft2
        lda #' '
        jsr o_a
_ft2    lda #<p_f4
        ldy #>p_f4
        jsr o_s
        jsr is_last
        lda ST_ANY
        bne _ft3
        lda #<p_f4a
        ldy #>p_f4a
        bne _ft4
_ft3    lda #<p_f4b
        ldy #>p_f4b
_ft4    jsr o_s
        jsr o_flush
        jmp done

; is_last: ST_ANY = 1 when the caller is the last player (record 3)
is_last lda #0
        sta ST_ANY
        lda #3
        jsr get_rec
        lda SC_STORE
        beq _il9
        jsr api_user
        sta PTR
        sty PTR+1
        ldy #0
_il1    lda (PTR),y
        cmp SC_STORE+1,y
        bne _il9
        cmp #0
        beq _il2
        iny
        cpy #12
        bcc _il1
_il2    lda #1
        sta ST_ANY
_il9    rts

; o_dash: A dashes
o_dash  sta ST_N
_od1    lda ST_N
        beq _od2
        lda #'-'
        jsr o_a
        dec ST_N
        jmp _od1
_od2    rts

; sep: the line of )( ... )( between the blocks
sep     lda #<p_sep
        ldy #>p_sep
        jmp o_s

s_cfg   .text "WOF.CFG", 0

; cfg_read: AY = a file name in the PFile's folder; leaves the lines 4 and 5 (Q pointers) for the footer
cfg_read
        pha
        tya
        pha
        jsr cfg_stamp           ; ST_T1 = this hour's stamp (0: no clock)
        lda ST_T1
        beq _cfrd
        lda #15
        ldx #<CA
        ldy #>CA
        jsr api_store_get
        bcs _cfrd
        lda CA
        cmp ST_T1
        bne _cfrd
        jsr cfg_point           ; hit
        bcs _cfrd
        pla
        pla
        rts
_cfrd   pla
        tay
        pla
        jsr cfg_file
        bcs _cfx
        jsr cfg_save            ; (the names then come from the copy: a store write may use the buffer the file text is in)
        bcs _cfx
        jmp cfg_point
_cfx    rts

; cfg_point: SYP and ST_N2/ST_T4 point at the two names in CA. C=1 when CA does not hold them
cfg_point
        ldx #1
_cfh    lda CA,x
        beq _cfh2
        inx
        cpx #31
        bcc _cfh
        sec
        rts
_cfh2   lda #<(CA+1)
        sta SYP
        lda #>(CA+1)
        sta SYP+1
        txa
        clc
        adc #<(CA+1)
        sta ST_N2
        lda #>(CA+1)
        sta ST_T4
        clc
        rts

; cfg_file: AY = the file name; reads it and leaves the names (C=0), or the default names (C=1)
cfg_file
        sta PTR
        sty PTR+1
        ldy #0
_cf1    lda (PTR),y
        sta PF_SCRATCH,y
        beq _cf2
        iny
        bne _cf1
_cf2    jsr api_read_own
        bcs _cfno
        sta PTR
        sty PTR+1
        ldx #3                  ; skip 3 lines
_cf3    ldy #0
        lda (PTR),y
        beq _cfno
        inc PTR
        bne _cf4
        inc PTR+1
_cf4    cmp #13
        bne _cf3
        dex
        bne _cf3
        lda PTR                 ; line 4 (the sysop's name): its length
        sta ST_PL
        sta SYP
        lda PTR+1
        sta ST_PH
        sta SYP+1
        jsr line_len
        sta ST_LEN
        lda ST_PL               ; line 5 (the board): after line 4's CR
        clc
        adc ST_LEN
        sta PTR
        lda ST_PH
        adc #0
        sta PTR+1
        ldy #1
        lda (PTR),y             ; (skip the CR and an LF if there is one)
        cmp #10
        bne _cf5
        iny
_cf5    tya
        clc
        adc PTR
        sta ST_N2
        lda PTR+1
        adc #0
        sta ST_T4
        clc
        rts
_cfno   lda #<s_dflt
        ldy #>s_dflt
        sta SYP
        sty SYP+1
        lda #<s_dflt2
        sta ST_N2
        lda #>s_dflt2
        sta ST_T4
        sec
        rts

; cfg_stamp: ST_T1 = a number 1..128 that changes every hour (day digit, hour), 0 when there is no clock
cfg_stamp
        lda #0
        sta ST_T1
        jsr api_clock           ; "YYYY/MM/DD HH:MM:SS"
        bcs _cs9
        sta PTR
        sty PTR+1
        ldy #11                 ; hour * 10 + units
        lda (PTR),y
        and #15
        asl a
        sta ST_T2
        asl a
        asl a
        clc
        adc ST_T2
        sta ST_T2
        iny
        lda (PTR),y
        and #15
        clc
        adc ST_T2
        sta ST_T2
        ldy #9                  ; + 7 * the units of the day
        lda (PTR),y
        and #15
        sta ST_T3
        asl a
        asl a
        asl a
        sec
        sbc ST_T3
        clc
        adc ST_T2
        and #$7F
        clc
        adc #1
        sta ST_T1
_cs9    rts

; cfg_save: the names (SYP, ST_N2/ST_T4) and the stamp go into record 15; a name that is too long is not cached
cfg_save
        lda ST_T1
        beq _sv9
        sta CA
        lda SYP
        sta PTR
        lda SYP+1
        sta PTR+1
        ldx #1
        jsr _svcp
        bcs _sv9
        lda ST_N2
        sta PTR
        lda ST_T4
        sta PTR+1
        jsr _svcp
        bcs _sv9
        lda #15
        ldx #<CA
        ldy #>CA
        jsr api_store_put
        clc
        rts
_sv9    sec
        rts
; _svcp: the text at PTR (up to a CR or zero) into CA at X, then a zero. C=1 when it does not fit
_svcp   ldy #0
_sv1    lda (PTR),y
        beq _sv2
        cmp #13
        beq _sv2
        cpx #31
        bcs _sv3
        sta CA,x
        inx
        iny
        bne _sv1
_sv2    cpx #32
        bcs _sv3
        lda #0
        sta CA,x
        inx
        clc
        rts
_sv3    sec
        rts

; winner_cached: as winner_puzzle, but the text is kept in the store (records 11/12 last puzzle, 13/14 last bonus puzzle,
; chosen by ST_K) so the shard file is read only when the puzzle changed
winner_cached
        lda SC_STORE
        bne _wc1
        jmp winner_puzzle
_wc1    lda ST_K
        asl a
        clc
        adc #11
        sta ST_T1
        ldx #<CA
        ldy #>CA
        jsr api_store_get
        bcs _wcm
        lda CA
        beq _wcm
        lda CA+1
        cmp SC_STORE+1
        bne _wcm
        lda CA+2
        cmp SC_STORE+2
        bne _wcm
        ldx #0                  ; the first 29 characters
_wch    lda CA+3,x
        sta WP,x
        beq _wcd
        inx
        cpx #29
        bcc _wch
        lda ST_T1               ; the rest: the next record
        clc
        adc #1
        ldx #<CA
        ldy #>CA
        jsr api_store_get
        ldy #0
_wcr    lda CA+1,y
        sta WP+29,y
        beq _wcd
        iny
        cpy #23
        bcc _wcr
        lda #0
        sta WP+52
_wcd    rts
_wcm    jsr winner_puzzle       ; not cached (or another puzzle): the shard file
        lda WP
        beq _wcd
        lda #1
        sta CA
        lda SC_STORE+1
        sta CA+1
        lda SC_STORE+2
        sta CA+2
        ldx #0
_wcm1   lda WP,x
        sta CA+3,x
        beq _wcm2
        inx
        cpx #29
        bcc _wcm1
_wcm2   lda ST_T1
        ldx #<CA
        ldy #>CA
        jsr api_store_put
        lda WP+28               ; 29 characters or more: the rest into the next record
        beq _wcd                ; (zero: the text ended)
        ldx #0
_wcm3   lda WP+29,x
        sta CA+1,x
        beq _wcm4
        inx
        cpx #23
        bcc _wcm3
_wcm4   lda #1
        sta CA
        lda ST_T1
        clc
        adc #1
        ldx #<CA
        ldy #>CA
        jmp api_store_put

; line_len: A = the characters of the text at ST_PL/ST_PH up to a CR or 0
line_len
        lda ST_PL
        sta PTR
        lda ST_PH
        sta PTR+1
        ldy #0
_ll1    lda (PTR),y
        beq _ll2
        cmp #13
        beq _ll2
        iny
        bne _ll1
_ll2    tya
        rts

s_dflt  .text "Enlightener", 0
s_dflt2 .text "The Golden Temple", 0

; the last line is built apart: it needs the lengths of the two names
; (called from `status` through the p_f1 piece: here the real work)

; ---------------------------------------------------------------- letters (a copy of the main part's)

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

; ---------------------------------------------------------------- text

p_title  .text CY,"n1", "  ", CY,"z4", CY,"ce", ">>-->  ", CY,"cf", "The Wheel Of Fortune v6.80 ", 0
p_title2 .text "Written for CNet Amiga by Dotoran!  ", CY,"ce", "<--<<", CY,"z0", CY,"n1", 0
p_sep    .text "  ", CY,"z4", CY,"ce", ")(", CY,"z0"
         .fill 71, 32
         .text CY,"z4", CY,"ce", ")(", CY,"z0", CY,"n1", 0
p_l1a    .text "  ", CY,"z4", CY,"ce", "/\", CY,"z0", CY,"c6", " Last Puzzle", CY,"c9", ": ", CY,"cd", 0
p_l1b    .text CY,"z4", CY,"ce", "/\", CY,"z0", CY,"n1", 0
p_l2a    .text "  ", CY,"z4", CY,"ce", "><", CY,"z0", CY,"c6", " Last Winner", CY,"c9", ": ", CY,"cb", 0
p_l2b    .text CY,"c6", "Money Won", CY,"c9", ":", CY,"c2", "$", CY,"cb", 0
p_l2c    .text CY,"z4", CY,"ce", "><", CY,"z0", CY,"n1", 0
p_l3a    .text "  ", CY,"z4", CY,"ce", "\/", CY,"z0", CY,"c6", "  Was Won On", CY,"c9", ": ", CY,"ce", 0
p_l3b    .text CY,"c6", "Total Wins", CY,"c9", ": ", CY,"cf", 0
p_l3c    .text CY,"z4", CY,"ce", "\/", CY,"z0", CY,"n1", 0
p_c1a    .text "  ", CY,"z4", CY,"ce", "/\", CY,"z0", CY,"c6", " Current Puzzle#", CY,"c9", ": ", CY,"cf", 0
p_c1b    .text CY,"c6", " out of ", CY,"ca", 0
p_c1c    .text CY,"c6", "Last Player", CY,"c9", ": ", CY,"cb", 0
p_c1d    .text CY,"z4", CY,"ce", "/\", CY,"z0", CY,"n1", 0
p_c2a    .text "  ", CY,"z4", CY,"ce", "><", CY,"z0", CY,"c6", "  Current Puzzle", CY,"c9", ": ", 0
p_hide   .text CY,"ce", 0
p_shown  .text CY,"cb", 0
p_c2b    .text " ", CY,"z4", CY,"ce", "><", CY,"z0", CY,"n1", 0
p_c3a    .text "  ", CY,"z4", CY,"ce", "\/", CY,"z0", CY,"c6", "    Current Clue", CY,"c9", ": ", CY,"ca", 0
p_c3b    .text CY,"c6", "Guessed", CY,"c9", ": ", CY,"ce", 0
p_arrow  .text "<-", 0
p_c3c    .text CY,"z4", CY,"ce", "\/", CY,"z0", CY,"n1", 0
p_b1a    .text "  ", CY,"z4", CY,"ce", "/\", CY,"z0", CY,"c6", " Last Bonus Puzzle", CY,"c9", ": ", CY,"cd", 0
p_b1b    .text " ", CY,"z4", CY,"ce", "/\", CY,"z0", CY,"n1", 0
p_b2a    .text "  ", CY,"z4", CY,"ce", "><", CY,"z0", CY,"c6", " Last Bonus Winner", CY,"c9", ": ", CY,"cb", 0
p_b2b    .text CY,"c6", "Bonus Money Won", CY,"c9", ":", CY,"c2", "$", CY,"cb", 0
p_b2c    .text CY,"z4", CY,"ce", "><", CY,"z0", CY,"n1", 0
p_b3a    .text "  ", CY,"z4", CY,"ce", "\/", CY,"z0", CY,"c6", "   Date Was Won On", CY,"c9", ": ", CY,"ce", 0
p_b3b    .text CY,"c6", "Total Bonus Wins", CY,"c9", ": ", CY,"cf", 0
p_b3c    .text CY,"z4", CY,"ce", "\/", CY,"z0", CY,"n1", 0
p_f0     .text "  ", CY,"z4", CY,"ce", ">>", 0
p_f1     .text ">  ", CY,"c6", "From ", CY,"cf", 0
p_f2     .text CY,"c6", " Broadcasting & ", CY,"cf", 0
p_f3     .text CY,"c6", " TV!", CY,"ce", "  <", 0
p_f4     .text "<<", CY,"z0", CY,"n1", CY,"n1", "  ", 0
p_f4a    .text CY,"c6", "Play ", CY,"ce", "Wheel of Fortune ", CY,"c6", "Now? (", CY,"cb", "y", CY,"c6", "/", CY,"ca", "N", CY,"c6", ")", CY,"c9", ": ", 0
p_f4b    .text CY,"cb", "You were the last player.", CY,"n1", "  ", CY,"c6", "Load ", CY,"ce", "Wheel of Fortune ", CY,"c6", "Anyways? (", CY,"ca", "y", CY,"c6", "/", CY,"cb", "N", CY,"c6", ")", CY,"c9", ": ", 0
p_none   .text CY,"cd", "None Yet.", 0


; teaser: function 1 fetches the last bonus puzzle into WP; part 3 (function 7) draws its tiles over TEASER.ANS
teaser
        lda #1
        sta ST_K
        lda #4
        jsr get_rec
        jsr winner_cached
        clc
        lda #0
        rts
