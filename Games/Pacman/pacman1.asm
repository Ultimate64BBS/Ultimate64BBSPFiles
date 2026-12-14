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
        cmp #1
        beq show
        jsr record
        clc
        lda #PF_STAY
        rts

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
