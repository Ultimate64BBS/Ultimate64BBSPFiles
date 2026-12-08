; shared output helpers of the parts (included by WOF3.ASM and WOF4.ASM): the handle, the output buffer, texts, dates, records
        .include "WOFHB.INC"

; ---------------------------------------------------------------- writing the page

; o_a: A = a byte into SC_BUF (a code is never split between two sends)
o_a     pha
        ldx ST_OX
        cmp #CY
        beq _o0
        cmp #27                 ; (an ESC sequence too: api_mci would see the halves as text)
        bne _o1
_o0     cpx #118
        bcc _o2
        bcs _of
_o1     cpx #124
        bcc _o2
_of     jsr o_flush
_o2     ldx ST_OX
        pla
        sta SC_BUF,x
        inc ST_OX
        rts

o_flush
        ldx ST_OX
        beq _ofx
        lda #0
        sta SC_BUF,x
        sta ST_OX
        lda #<SC_BUF
        ldy #>SC_BUF
        jsr api_mci
_ofx    rts

; o_s: AY = a text ended by 0 or a carriage return
o_s     sta ST_PL
        sty ST_PH
        lda #0
        sta ST_IY
_os1    lda ST_PL
        sta PTR
        lda ST_PH
        sta PTR+1
        ldy ST_IY
        lda (PTR),y
        beq _os2
        cmp #13
        beq _os2
        inc ST_IY
        bne _os3
        inc ST_PH               ; (a text longer than 255 bytes)
_os3    jsr o_a
        jmp _os1
_os2    rts

; o_pad: A blanks
o_pad   cmp #128               ; (a negative count is none)
        bcc _op0
        lda #0
_op0    sta ST_N
_op1    lda ST_N
        beq _op2
        lda #' '
        jsr o_a
        dec ST_N
        jmp _op1
_op2    rts

; o_fs: AY = a text, ST_W = the width of its field: the text, then blanks (cut at the width)
o_fs    sta ST_PL
        sty ST_PH
        lda #0
        sta ST_LEN
_fs1    lda ST_LEN
        cmp ST_W
        bcs _fs3
        lda ST_PL
        sta PTR
        lda ST_PH
        sta PTR+1
        ldy ST_LEN
        lda (PTR),y
        beq _fs3
        cmp #13
        beq _fs3
        inc ST_LEN
        jsr o_a
        jmp _fs1
_fs3    lda ST_W
        sec
        sbc ST_LEN
        jmp o_pad

; o_num: AY = a number in decimal (the buffer is sent first so the order stays right)
o_num   pha
        tya
        pha
        jsr o_flush
        pla
        tay
        pla
        jmp api_num

; digits: AY = a number: A = how many digits (1..5)
digits  sta ST_T2
        sty ST_T3
        ldx #1
        ldy #0
_dg     lda ST_T2
        cmp dg_lo,y
        lda ST_T3
        sbc dg_hi,y
        bcc _dgx
        inx
        iny
        cpy #4
        bne _dg
_dgx    txa
        rts
dg_lo   .byte <10, <100, <1000, <10000
dg_hi   .byte >10, >100, >1000, >10000

; o_money: AY = an amount (16 bit) with commas (1,500); o_m24: ST_HV = a 24 bit amount. The field is ST_W wide (a blank fill).
o_money sta ST_HV
        sty ST_HV+1
        lda #0
        sta ST_HV+2
o_m24   ldx #7                  ; the 8 digits (16,777,215 at most) into DB, by subtracting the powers of ten
_mn0    ldy #0
_mn1    lda ST_HV
        sec
        sbc pw0,x
        pha
        lda ST_HV+1
        sbc pw1,x
        pha
        lda ST_HV+2
        sbc pw2,x
        bcc _mn2
        sta ST_HV+2
        pla
        sta ST_HV+1
        pla
        sta ST_HV
        iny
        jmp _mn1
_mn2    pla
        pla
        tya
        ora #'0'
        pha
        txa
        eor #7
        tay
        pla
        sta DB,y
        dex
        bpl _mn0
        ldy #0                  ; skip the leading zeros (the last digit stays)
_mn3    cpy #7
        beq _mn4
        lda DB,y
        cmp #'0'
        bne _mn4
        iny
        bne _mn3
_mn4    sty ST_N2
        lda #8
        sec
        sbc ST_N2               ; the digits
        tax
        lda lenadd-1,x
        stx ST_LEN
        clc
        adc ST_LEN
        sta ST_LEN              ; digits + commas
_mn5    ldy ST_N2
        cpy #8
        bcs _mn7
        lda DB,y
        jsr o_a
        inc ST_N2
        lda #8
        sec
        sbc ST_N2               ; the digits still to come
        cmp #3
        beq _mn6
        cmp #6
        bne _mn5
_mn6    lda #','
        jsr o_a
        jmp _mn5
_mn7    lda ST_W
        sec
        sbc ST_LEN
        jmp o_pad

lenadd  .byte 0, 0, 0, 1, 1, 1, 2, 2
pw0     .byte <1, <10, <100, <1000, <10000, <100000, <1000000, <10000000
pw1     .byte >1, >10, >100, >1000, >10000, >100000, >1000000, >10000000
pw2     .byte 0, 0, 0, 0, 0, 1, 15, 152

; o_numw: AY = a number, left justified in a field ST_W wide
o_numw  sta ST_N2
        sty ST_T4
        jsr digits
        sta ST_LEN
        lda ST_N2
        ldy ST_T4
        jsr o_num
        lda ST_W
        sec
        sbc ST_LEN
        jmp o_pad

; o_date: SC_STORE+3.. (year, month, day) as "Month D, YYYY" in a field of ST_W characters
o_date  ldx #0
        lda SC_STORE+4
        beq _dt0
        cmp #13
        bcc _dt1
_dt0    lda #1
_dt1    sec
        sbc #1
        asl
        tay
        lda mon_t,y
        sta PTR
        lda mon_t+1,y
        sta PTR+1
        ldy #0
_dt2    lda (PTR),y
        beq _dt3
        sta DB,x
        inx
        iny
        bne _dt2
_dt3    lda #' '
        sta DB,x
        inx
        lda SC_STORE+5          ; the day
        ldy #'0'
_dt4    cmp #10
        bcc _dt5
        sbc #10
        iny
        bne _dt4
_dt5    pha
        cpy #'0'
        beq _dt6
        tya
        sta DB,x
        inx
_dt6    pla
        ora #'0'
        sta DB,x
        inx
        lda #','
        sta DB,x
        inx
        lda #' '
        sta DB,x
        inx
        lda SC_STORE+3          ; the year: 19yy from 90, else 20yy
        ldy #'2'
        cmp #90
        bcc _dt7
        ldy #'1'
_dt7    tya
        sta DB,x
        inx
        lda #'0'
        ldy SC_STORE+3
        cpy #90
        bcc _dt8
        lda #'9'
_dt8    sta DB,x
        inx
        lda SC_STORE+3
        ldy #'0'
_dt9    cmp #10
        bcc _dta
        sbc #10
        iny
        bne _dt9
_dta    pha
        tya
        sta DB,x
        inx
        pla
        ora #'0'
        sta DB,x
        inx
        lda #0
        sta DB,x
        lda #<DB
        ldy #>DB
        jmp o_fs

mon_t   .word m1, m2, m3, m4, m5, m6, m7, m8, m9, m10, m11, m12
m1      .text "January", 0
m2      .text "February", 0
m3      .text "March", 0
m4      .text "April", 0
m5      .text "May", 0
m6      .text "June", 0
m7      .text "July", 0
m8      .text "August", 0
m9      .text "September", 0
m10     .text "October", 0
m11     .text "November", 0
m12     .text "December", 0

; get_rec: A = the record into SC_STORE; when there is none (or it is not used) the default winner "No One" is there
get_rec ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        bcs _gr0
        lda SC_STORE
        bne _gr9
_gr0    ldx #31
_gr1    lda def_rec,x
        sta SC_STORE,x
        dex
        bpl _gr1
_gr9    rts

def_rec .byte 0, 255, 0, 93, 11, 14, 0, 0, 0, 0
        .text "No One"
        .fill 16, 0

; winner_puzzle: the puzzle of the record in SC_STORE into WP (the default text when there is none)
winner_puzzle
        lda SC_STORE
        bne _wp1
        lda #<s_nopuz
        ldy #>s_nopuz
        ldx ST_K
        beq _wp0
        lda #<s_nobon
        ldy #>s_nobon
_wp0    sta PTR
        sty PTR+1
        ldy #0
_wp0a   lda (PTR),y
        sta WP,y
        beq _wp9
        iny
        bne _wp0a
_wp1    lda SC_STORE+1          ; the shard P0tt.TXT
        ldx #0
_wp2    cmp #10
        bcc _wp3
        sbc #10
        inx
        jmp _wp2
_wp3    ora #'0'
        sta PF_SCRATCH+3
        txa
        ora #'0'
        sta PF_SCRATCH+2
        lda #'P'
        sta PF_SCRATCH
        lda #'0'
        sta PF_SCRATCH+1
        ldx #0
_wp4    lda s_ext,x
        sta PF_SCRATCH+4,x
        beq _wp5
        inx
        bne _wp4
_wp5    lda SC_STORE+2
        pha
        jsr api_read_own
        bcs _wperr
        sta PTR
        sty PTR+1
        pla
        tax
_wp6    cpx #0
        beq _wp7
_wp6a   ldy #0
        lda (PTR),y
        beq _wp7
        inc PTR
        bne _wp6b
        inc PTR+1
_wp6b   cmp #13
        bne _wp6a
        dex
        jmp _wp6
_wp7    ldy #0                  ; past the category
_wp7a   lda (PTR),y
        beq _wp8
        cmp #13
        beq _wp8
        iny
        cmp #'|'
        bne _wp7a
        ldx #0
_wp7b   lda (PTR),y
        beq _wp7c
        cmp #13
        beq _wp7c
        sta WP,x
        inx
        iny
        cpx #52
        bcc _wp7b
_wp7c   lda #0
        sta WP,x
        rts
_wp8    lda #0
        sta WP
        rts
_wperr  pla
        lda #0
        sta WP
_wp9    rts

s_ext   .text ".TXT", 0
s_nopuz .text "NO PUZZLE YET", 0
s_nobon .text "NO BONUS PUZZLE YET", 0

