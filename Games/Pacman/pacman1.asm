; pacman1.asm - part 1 of Pac-Man: the high score table (the "leaderboard").
;
;   64tass -b -C -B -I <sdk> -o PACMAN1.PF pacman1.asm        (it goes next to PACMAN.PF)
;
; PACMAN.PF calls it with api_part (A = 1):
;   function 0: put the score of this game (ps_score, ps_lvl) into the table; ps_rk = its place, 1..10, or 0
;   function 1: draw one chunk of the table screen: Y = 0..3 (an event may print 400 bytes, so the screen is drawn
;               in four pieces, one per timer event). ps_ti says which prompt goes at the bottom.
;
; The table is records 0..9 of the PFile's store (the board keeps it in <folder>/PACMAN.BIN), best score first:
;   +0 1 (used)   +1,+2 score (16 bit)   +3 level   +4..+20 the handle (16 characters, zero ended)
;   +21..+30 the date YYYY/MM/DD   +31 0
        .enc "none"
        .include "u64bbs.inc"
WIDE = 0
        .include "pacstate.inc"
        * = $E000
        #pf_header pf_enter, pf_input

NEW       = PF_SCRATCH          ; the record being put in
OLD       = PF_SCRATCH+32       ; the record that is in a slot (it is carried down when the new one goes in)
REC       = PF_SCRATCH+64       ; a record being shown
ROW0      = 7                   ; the screen row of the first place
COL_NAME  = 20
COL_SCORE = 42
COL_LEVEL = 50
COL_DATE  = 57

pf_input:
        clc
        lda #PF_LEAVE
        rts

pf_enter:
        pha
        lda ps_pet              ; PETSCII (part 2 or 3) has its own table: records 16..25 (ANSI: 0..9)
        beq _b
        lda #16
_b      sta pr_b
        pla
        cmp #1
        beq show
        cmp #3
        beq show40
        cmp #2
        beq intro
        cmp #4
        beq death
        cmp #5
        beq waka
        jsr record
        clc
        lda #PF_STAY
        rts

; ---- function 2: the intro tune, after the screen is painted (ANSI music for a caller who may have it: api_caps) --------------------
; A tick is 12 jiffies on level 1, so the wait of INTRO_TICKS (22 = 4.4 s) keeps Pac-Man standing for the 4.2 seconds of the tune at T220.
INTRO_TICKS = 22
intro:  jsr api_caps
        beq _no                 ; no music for this caller: READY! as before
        lda #<s_intro
        ldy #>s_intro
        jsr api_print
        lda #INTRO_TICKS
        sta ps_wait
_no     clc
        lda #PF_STAY
        rts
; ESC [ | = CTerm's music, MB = in the background (the maze and READY! are there at once), T220 = a sixteenth is 0.068 s (from the owner's MIDI file, Pacman Theme.mid, the 8-Bit Sine track: 220 bpm, 62 sixteenths = 4.2 s; C4 is O3: the true pitch).
; The arcade intro from the MIDI file: C, then a semitone up (C#), C again, and the rising run (4 measures of 16 sixteenths).
s_intro .text 27, "[|MBT220L16O3CPO4CPO3GPEPO4CO3GP8EEP8C#PO4C#PO3G#PFPO4C#O3G#P8FFP8CPO4CPO3GPEPO4CO3GP8EEP8EFF#PF#GG#PG#AA#PO4CC", 14, 0

; ---- function 4: the death tune, when Pac-Man is caught (the same rule: only for a caller api_caps lets hear it) --------------------
death:  jsr api_caps
        beq _nd
        lda #<s_death
        ldy #>s_death
        jsr api_print
_nd     clc
        lda #PF_STAY
        rts
; from the owner's MIDI file (Pac Man Death.mid): a chromatic glide down from D (64th notes at 100 bpm, 2.1 s), then the arpeggio E G B D twice; C4 is O3
s_death .text 27, "[|MBT100L64O4DC#DC#CC#CO3BO4CO3BA#BA#AG#AG#GG#GF#GF#FF#FED#ED#DD#DC#DC#CC#CO2BA#BA#AA#AG#AEGBO3DPO2EGBO3D", 14, 0

; ---- function 5: the sounds of the game, called from draw_score; the change of the score says what was eaten (from the owner's MIDI, Pacman - waka waka.mid,
; four of the six notes of each sweep, 64th notes at T255, 15 ms each; up E C D# A#, then down B E C# F; C4 is O3):
;   +10 a dot: waka, wa and ka in turn    +50 a power pellet: a low warble    +100 or more a ghost (or fruit): a rising squeal ---------------------
waka:   sec
        lda ps_score
        sbc ps_ls
        tax                     ; the change, low byte
        lda ps_score+1
        sbc ps_ls+1
        tay                     ; high byte (C=0: the score went down: a new game)
        lda ps_score
        sta ps_ls
        lda ps_score+1
        sta ps_ls+1
        bcc _nw
        sty ps_t1
        txa
        ora ps_t1
        bne _sc
        jmp siren               ; no change: the siren
_sc
        stx ps_t2
        jsr api_caps
        beq _nw
        lda ps_t1
        bne _gh
        lda ps_t2
        cmp #100
        bcs _gh
        cmp #50
        bcs _pe
        lda ps_wk
        eor #1
        sta ps_wk
        beq _ka
        lda #<s_wa
        ldy #>s_wa
        bne _pr
_ka     lda #<s_ka
        ldy #>s_ka
        bne _pr
_pe     lda #<s_pe
        ldy #>s_pe
        bne _pr
_gh     lda #<s_gh
        ldy #>s_gh
_pr     jsr api_print
_nw     clc
        lda #PF_STAY
        rts
s_wa    .text 27, "[|MBT255L64O1EO2CD#A#", 14, 0
s_ka    .text 27, "[|MBT255L64O2BEC#O1F", 14, 0
s_pe    .text 27, "[|MBT255L64O2ACACACAC", 14, 0
s_gh    .text 27, "[|MBT255L64O2CEGO3CEGO4C", 14, 0

; the sound of the blue ghosts (the arcade's fast warble), every second tick (0.4 s): a low warble, then a higher one; not while they chase
siren:  lda ps_wait
        ora ps_ti
        bne _sx                 ; (not while the intro plays, or he stands still)
        lda ps_fr
        beq _sx
        lda ps_ticks
        and #1
        bne _sx
        jsr api_caps
        beq _sx
        lda ps_ticks
        and #2
        beq _su
        lda #<s_sd
        ldy #>s_sd
        bne _sp
_su     lda #<s_su
        ldy #>s_su
_sp     jsr api_print
_sx     clc
        lda #PF_STAY
        rts
s_su    .text 27, "[|MBT255L64O4GAGAGAGA", 14, 0
s_sd    .text 27, "[|MBT255L64O5CDCDCDCD", 14, 0

; ---- function 0: the score goes into the table -----------------------------------------------------------------
record: ldx #31
        lda #0
_c      sta NEW,x
        dex
        bpl _c
        lda #1
        sta NEW
        lda ps_score
        sta NEW+1
        lda ps_score+1
        sta NEW+2
        lda ps_lvl
        sta NEW+3
        jsr api_user            ; AY = the handle
        sta $FB
        sty $FC
        ldy #0
_h      lda ($FB),y
        beq _hd
        sta NEW+4,y
        iny
        cpy #16
        bne _h
_hd     jsr api_clock           ; AY = YYYY/MM/DD HH:MM:SS, C=1 no clock
        bcs _nc
        sta $FB
        sty $FC
        ldy #9
_d      lda ($FB),y
        sta NEW+21,y
        dey
        bpl _d
_nc     lda #0
        sta pr_i
        sta ps_rk
_lp     lda pr_i
        clc
        adc pr_b
        ldx #<OLD
        ldy #>OLD
        jsr api_store_get
        bcs _put                ; an empty slot: what we carry goes in and we are done
        lda NEW+2               ; better than what is in the slot? (a tie goes below)
        cmp OLD+2
        bcc _nx
        bne _ins
        lda NEW+1
        cmp OLD+1
        bcc _nx
        beq _nx
_ins    lda pr_i
        clc
        adc pr_b
        ldx #<NEW
        ldy #>NEW
        jsr api_store_put
        jsr rank
        ldx #31                 ; the record that was there is carried one slot down
_cp     lda OLD,x
        sta NEW,x
        dex
        bpl _cp
_nx     inc pr_i
        lda pr_i
        cmp #10
        bcc _lp
        rts                     ; (the last one fell off the table)
_put    lda pr_i
        clc
        adc pr_b
        ldx #<NEW
        ldy #>NEW
        jsr api_store_put
rank:   lda ps_rk               ; the first time something goes in is the new score's place
        bne _r
        lda pr_i
        clc
        adc #1
        sta ps_rk
_r      rts

; ---- function 1: a piece of the screen ------------------------------------------------------------------
show:   sty pl_c
        cpy #0
        bne _lines
        lda #<s_head
        ldy #>s_head
        jsr api_print
_lines  lda pl_c                ; chunk c shows places 3c .. 3c+2 (the last chunk: place 10)
        asl
        clc
        adc pl_c
        sta pl_i
        lda #3
        sta pl_n
_each   lda pl_i
        cmp #10
        bcs _foot
        jsr line
        inc pl_i
        dec pl_n
        bne _each
_foot   lda pl_c
        cmp #3
        bne _done
        lda #<s_foot
        ldy #>s_foot
        jsr api_print
        lda ps_ti
        cmp #2
        beq _end
        lda #<s_play
        ldy #>s_play
        bne _pp
_end    lda #<s_any
        ldy #>s_any
_pp     jsr api_print
_done   clc
        lda #PF_STAY
        rts

; one place of the table: pl_i = 0..9
line:   lda pl_i
        clc
        adc pr_b
        ldx #<REC
        ldy #>REC
        jsr api_store_get
        php
        lda pl_i                ; the colour: the new score is bright, the others cyan
        clc
        adc #1
        cmp ps_rk
        bne _n
        lda #<s_hi
        ldy #>s_hi
        bne _c
_n      lda #<s_lo
        ldy #>s_lo
_c      jsr api_print
        lda #ROW0
        clc
        adc pl_i
        ldx #COL_NAME-5
        jsr goto
        lda pl_i
        cmp #9
        beq _two
        lda #' '
        jsr api_putc
_two    lda pl_i
        clc
        adc #1
        ldy #0
        jsr api_num
        lda #'.'
        jsr api_putc
        lda #' '
        jsr api_putc
        plp
        bcs _empty
        lda #<(REC+4)
        ldy #>(REC+4)
        jsr api_print
        lda #ROW0
        clc
        adc pl_i
        ldx #COL_SCORE
        jsr goto
        lda REC+1
        ldy REC+2
        jsr api_num
        lda #ROW0
        clc
        adc pl_i
        ldx #COL_LEVEL
        jsr goto
        lda #'L'
        jsr api_putc
        lda REC+3
        ldy #0
        jsr api_num
        lda #ROW0
        clc
        adc pl_i
        ldx #COL_DATE
        jsr goto
        lda #<(REC+21)
        ldy #>(REC+21)
        jmp api_print
_empty  lda #<s_none
        ldy #>s_none
        jmp api_print

; A = row, X = column: ESC [ row ; col H
goto:   sta pg_r
        stx pg_c
        lda #27
        jsr api_putc
        lda #'['
        jsr api_putc
        lda pg_r
        ldy #0
        jsr api_num
        lda #';'
        jsr api_putc
        lda pg_c
        ldy #0
        jsr api_num
        lda #'H'
        jmp api_putc

pr_i    .byte 0
pr_b    .byte 0
pl_c    .byte 0
pl_i    .byte 0
pl_n    .byte 0
pg_r    .byte 0
pg_c    .byte 0

s_head  .text 27, "[2J", 27, "[1;33m", 27, "[2;32HP A C - M A N"
        .text 27, "[1;37m", 27, "[4;32HHIGH SCORES"
        .text 27, "[0;32m", 27, "[6;20HNAME", 27, "[6;42HSCORE", 27, "[6;50HLEVEL", 27, "[6;57HDATE", 0
s_hi    .text 27, "[1;33m", 0
s_lo    .text 27, "[0;36m", 0
s_none  .text "---", 0
s_foot  .text 27, "[0;35m", 27, "[19;20HMaze art by Philippe Majerus (www.phm.lu)", 27, "[1;37m", 0
s_play  .text 27, "[21;20HPress any key to play, Q to leave", 0
s_any   .text 27, "[21;20HPress any key", 0

; ---- function 3: a piece of the PETSCII screen (40 columns, 20 more to the right on 80) ----------------------------
; The text of a line is built in OUTB and goes out in one api_print (a service call is a frame on the link: a burst of
; them is lost). Y = the piece 0..3, as for function 1.
OUTB      = PF_SCRATCH+128      ; 128 bytes

show40: sty pl_c
        lda #0
        sta ob_n
        sta OUTB
        lda pl_c
        bne _lines
        lda #<p_head
        ldy #>p_head
        jsr aps
        jsr flush
_lines  lda pl_c
        asl
        clc
        adc pl_c
        sta pl_i
        lda #3
        sta pl_n
_each   lda pl_i
        cmp #10
        bcs _foot
        jsr line40
        inc pl_i
        dec pl_n
        bne _each
_foot   lda pl_c
        cmp #3
        bne _done
        lda ps_ti
        cmp #2
        beq _end
        lda #<p_play
        ldy #>p_play
        bne _pp
_end    lda #<p_any
        ldy #>p_any
_pp     jsr aps
        jsr flush
_done   clc
        lda #PF_STAY
        rts

; one place: pl_i = 0..9
line40: lda pl_i
        clc
        adc pr_b
        ldx #<REC
        ldy #>REC
        jsr api_store_get
        php
        lda #$13                ; home, down to the row, right to the column
        jsr ap0
        lda pl_i
        clc
        adc #6
        tay
        lda #$11
_dn     jsr ap0
        dey
        bne _dn
        lda ps_co
        clc
        adc #3
        tay
        lda #$1D
_rt     jsr ap0
        dey
        bne _rt
        lda pl_i                ; the new score is yellow, the others cyan
        clc
        adc #1
        cmp ps_rk
        bne _lo
        lda #$9E
        bne _cl
_lo     lda #$9F
_cl     jsr ap0
        lda pl_i
        clc
        adc #1
        sta pd_v
        lda #0
        sta pd_v+1
        ldy #3
        jsr dec                 ; the place, two wide
        lda #' '
        jsr ap0
        plp
        bcs _empty
        ldy #0                  ; the handle, 16 wide
_n      lda REC+4,y
        bne _c
        lda #' '
_c      cmp #$61                ; the handle is as typed: lower case would show as graphics
        bcc _u
        cmp #$7B
        bcs _u
        sbc #$1F
_u      jsr ap0
        iny
        cpy #16
        bne _n
        lda #' '
        jsr ap0
        lda REC+1
        sta pd_v
        lda REC+2
        sta pd_v+1
        ldy #0
        jsr dec                 ; the score, five wide
        lda #' '
        jsr ap0
        lda #'L'
        jsr ap0
        lda REC+3
        sta pd_v
        lda #0
        sta pd_v+1
        ldy #3
        jsr dec                 ; the level, two wide
        jmp flush
_empty  lda #<p_none
        ldy #>p_none
        jsr aps
        jmp flush

; pd_v as decimal, right aligned, from the power Y of ten (0: five wide, 3: two wide)
dec:    lda #0
        sta pd_f
_d      ldx #'0'
_s      lda pd_v
        sec
        sbc pw_lo,y
        pha
        lda pd_v+1
        sbc pw_hi,y
        bcc _dn
        sta pd_v+1
        pla
        sta pd_v
        inx
        bne _s
_dn     pla
        txa
        cmp #'0'
        bne _pr
        cpy #4
        beq _pr
        ldx pd_f
        bne _pr
        lda #' '
        bne _a
_pr     ldx #1
        stx pd_f
_a      jsr ap0
        iny
        cpy #5
        bne _d
        rts

pw_lo   .byte <10000, <1000, <100, <10, <1
pw_hi   .byte >10000, >1000, >100, >10, >1

; A = a byte for OUTB (X is used, Y is kept)
ap0:    ldx ob_n
        sta OUTB,x
        inx
        stx ob_n
        pha
        lda #0
        sta OUTB,x
        pla
        rts

; AY = a text for OUTB; a home inside it moves right by ps_co (the 80 column screen)
aps:    sta ob_p
        sty ob_p+1
        lda ob_n
        cmp #60
        bcc _go
        jsr flush
_go     lda ob_p
        sta $FB
        lda ob_p+1
        sta $FC
        ldy #0
_l      lda ($FB),y
        beq _d
        cmp #$13                ; a home starts a new piece: OUTB is only 128 bytes, so out with what is there
        bne _p
        ldx ob_n
        cpx #60
        bcc _p
        sty ob_k
        jsr flush
        lda ob_p                ; (the service call used the zero page)
        sta $FB
        lda ob_p+1
        sta $FC
        ldy ob_k
        lda #$13
_p      sty ob_k
        jsr ap0
        cmp #$13
        bne _nx
        ldx ps_co
        beq _nx
        stx ob_c
_h      lda #$1D
        jsr ap0
        dec ob_c
        bne _h
_nx     ldy ob_k
        iny
        bne _l
_d      rts

flush:  lda ob_n
        beq _r
        lda #0
        sta ob_n
        lda #<OUTB
        ldy #>OUTB
        jmp api_print
_r      rts

ob_n    .byte 0
ob_k    .byte 0
ob_c    .byte 0
ob_p    .word 0
pd_v    .word 0
pd_f    .byte 0

p_head  .byte $93, $8E, $9E
        #pgoto 2, 17
        .text "PAC-MAN"
        .byte $05
        #pgoto 4, 15
        .text "HIGH SCORES"
        .byte $1E
        #pgoto 6, 7
        .text "NAME"
        #pgoto 6, 24
        .text "SCORE"
        #pgoto 6, 30
        .text "LV", 0
p_none  .text "---", 0
p_play  .byte $05
        #pgoto 21, 7
        .text "ANY KEY TO PLAY, Q TO LEAVE", 0
p_any   .byte $05
        #pgoto 21, 14
        .text "PRESS ANY KEY", 0
