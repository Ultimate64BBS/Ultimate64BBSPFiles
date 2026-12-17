; SKETCH.ASM - CNet-A-Sketch for the Ultimate64 BBS: an Etch-A-Sketch on an ANSI or a PETSCII terminal.
; Port of Dotoran's CNet-A-Sketch v0.50 for C-Net Amiga (the frame is his art). Arrow keys draw, E erases, Q leaves.
; Left out: the save slots (no per-caller files for a PFile yet), the "Play" key (it only said Not Yet).
;
; The picture is the 73 x 18 canvas inside ART/FRAME.ANS. A PFile cannot keep 1314 cells, so it keeps the path:
; 2 bits a move from where the drawing started (PF_STATE, 992 moves). A cell's lines are found by replaying the path.
; After the last move the pen goes on drawing, but crossings of the new moves are no longer merged.
; PETSCII callers (40 or 80 columns) get a smaller canvas (35 x 17, ART/FRAME.P40), the cursor keys arrive as single bytes,
; and the cursor is moved with home / up / down / left / right codes (the code tracks where it is: cr, cc), as WOF does.
; The terminal is asked again at every event (api_term, term_mode) and kept in v_pet for the length of the event: 0 ANSI, 1 PETSCII 40 columns, 2 PETSCII 80.
        .enc "none"
        .include "u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input

ROWS    = 18                    ; the ANSI canvas (the PETSCII one is in rows_t and cols_t)
COLS    = 73
; PETSCII: 40 columns (mode 1): a 35 x 17 canvas; 80 columns (mode 2, a C128 or an 80 column PETSCII terminal): 75 x 18.
; In both the canvas starts on screen row 2, column 2, and the knobs are on row 21 (see the tables roff_t ... knr_t).
S_ROW   = PF_STATE              ; the pen, 0 based
S_COL   = PF_STATE+1
S_ESC   = PF_STATE+2            ; 0, 1 after ESC, 2 after ESC [
S_CNT   = PF_STATE+3            ; moves recorded (word)
S_KNOB  = PF_STATE+5            ; the angles of the wheels: bits 0-1 the left knob, bits 2-3 the right knob (0 to 3 quarter turns)
S_SR    = PF_STATE+6            ; where the path starts
S_SC    = PF_STATE+7
S_HIST  = PF_STATE+8            ; 248 bytes, 4 moves each
MAXMV   = 992

bo      = $FB                   ; output index into PF_SCRATCH
sp      = $FC                   ; string pointer
v_pet   = PF_SCRATCH+237        ; 0 ANSI, 1 PETSCII 40 columns, 2 PETSCII 80 columns (set at the start of every event)
cr      = PF_SCRATCH+238        ; PETSCII: the screen row and column the cursor is on while the output is built
cc      = PF_SCRATCH+239
v_dir   = PF_SCRATCH+240
t_r     = PF_SCRATCH+241
t_c     = PF_SCRATCH+242
w_r     = PF_SCRATCH+243
w_c     = PF_SCRATCH+244
w_m     = PF_SCRATCH+245
n_r     = PF_SCRATCH+246
n_c     = PF_SCRATCH+247
a_m     = PF_SCRATCH+248        ; the mask of the cell the pen leaves
i_lo    = PF_SCRATCH+249
i_hi    = PF_SCRATCH+250
v_tmp   = PF_SCRATCH+251
n_m     = PF_SCRATCH+252        ; the mask of the cell the pen goes to
mv      = PF_SCRATCH+253        ; the move being made
p_r     = PF_SCRATCH+254        ; where the pen goes (mask_at uses n_r, n_c)
p_c     = PF_SCRATCH+255

pf_enter:
        jsr term_mode
        bcc _ok
        lda #<s_need
        ldy #>s_need
        jsr api_print
        lda #PF_LEAVE
        clc
        rts
_ok     lda start_r,x
        sta S_ROW
        sta S_SR
        lda start_c,x
        sta S_COL
        sta S_SC
        lda #0
        sta S_ESC
        sta S_KNOB
        sta S_CNT
        sta S_CNT+1
        jsr clr_hist
        lda #1
        jsr api_mode
        jsr show_frame
        jsr pen
        lda #PF_STAY
        clc
        rts

pf_input:
        pha
        jsr term_mode
        pla
        ldx v_pet
        bne _petkey
        ldx S_ESC
        bne _inesc
        cmp #27
        beq _esc
        and #$DF                ; upper case
        cmp #'Q'
        beq _quit
        cmp #'E'
        beq _erase
        lda #PF_STAY
        clc
        rts
_esc    lda #1
        sta S_ESC
        lda #PF_STAY
        clc
        rts
_inesc  cpx #1
        bne _in2
        ldx #0                  ; ESC [ or ESC O: the next byte is the key
        cmp #'['
        beq _s2
        cmp #'O'
        beq _s2
        stx S_ESC
        lda #PF_STAY
        clc
        rts
_s2     lda #2
        sta S_ESC
        lda #PF_STAY
        clc
        rts
_in2    ldx #0
        stx S_ESC
        sec
        sbc #'A'                ; A up, B down, C right, D left -> 0 N, 2 S, 1 E, 3 W
        cmp #4
        bcs _ign
        tax
        lda d_of,x
        jsr do_move
_ign    lda #PF_STAY
        clc
        rts
_erase  jsr unlight
        lda S_ROW
        sta S_SR
        lda S_COL
        sta S_SC
        lda #0
        sta S_CNT
        sta S_CNT+1
        jsr clr_hist
        jsr show_frame
        jsr pen
        lda #PF_STAY
        clc
        rts
_quit   lda #<s_bye
        ldy #>s_bye
        ldx v_pet
        beq _qp
        lda #<s_byep
        ldy #>s_byep
        cpx #2
        bcc _qp
        lda #<s_byeq
        ldy #>s_byeq
_qp     jsr api_print
        lda #PF_LEAVE
        clc
        rts

; PETSCII: the keys (cursor up, right, down, left = N E S W), Q and E (the letters come as $41, $C1 or $61)
_petkey ldx #3
_pk     cmp pet_keys,x
        beq _pm
        dex
        bpl _pk
        and #$7F
        and #$DF
        cmp #'Q'
        beq _quit
        cmp #'E'
        beq _erase
        lda #PF_STAY
        clc
        rts
_pm     txa
        jsr do_move
        lda #PF_STAY
        clc
        rts

; term_mode: v_pet and X = 0 ANSI, 1 PETSCII 40 columns, 2 PETSCII 80; C=1 when the terminal is neither
term_mode:
        jsr api_term
        cmp #1
        beq _ansi
        cmp #2
        bne _no
        lda #1
        cpx #60                 ; (the board treats 60 columns or more as 80: api_show picks .P80 by the same test)
        bcc _s
        lda #2
        bne _s
_ansi   lda #0
_s      sta v_pet
        tax
        clc
        rts
_no     sec
        rts
d_of    .byte 0, 2, 1, 3        ; for A B C D
pet_keys .byte $91, $1D, $11, $9D
rows_t  .byte ROWS, 17, 18      ; the canvas: ANSI, PETSCII 40, PETSCII 80
cols_t  .byte COLS, 35, 75
start_r .byte 8, 8, 9           ; where the pen starts
start_c .byte 35, 17, 37
roff_t  .byte 0, 2, 2           ; PETSCII: the screen row and column of the canvas's first cell
coff_t  .byte 0, 2, 2
krow_t  .byte 0, 21, 21         ; PETSCII: the wheels' row and columns
knl_t   .byte 0, 3, 3
knr_t   .byte 0, 34, 74

clr_hist:                       ; all 248 history bytes (bpl would stop at 246: it only sees X < 128)
        ldx #247
        lda #0
_c      sta S_HIST,x
        dex
        cpx #$FF
        bne _c
        rts

show_frame:
        ldx #0
_c      lda n_frame,x
        sta PF_SCRATCH,x
        inx
        cmp #0
        bne _c
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_show
        lda #<s_hint            ; the instructions, below the frame
        ldy #>s_hint
        ldx v_pet
        beq _h
        lda #<s_hintp
        ldy #>s_hintp
        cpx #2
        bcc _h
        lda #<s_hintq
        ldy #>s_hintq
_h      jsr api_print
        jmp knobs_all           ; (both wheels, at the angles they are at)

; the pen: draw the cell it is on (black) and park the cursor there
pen:
        lda #0
        sta bo
        jsr home_p              ; (PETSCII: the cursor is somewhere after the frame)
        lda S_ROW
        sta t_r
        lda S_COL
        sta t_c
        jsr mask_at
        lda #0
        sta v_dir
        jsr put_cell            ; (cursor style)
        jsr put_goto
        lda #0
        jsr b_byte
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jmp api_print

; do_move: A = direction (0 N, 1 E, 2 S, 3 W)
do_move:
        sta mv
        lda #0
        sta bo
        jsr home_p              ; (PETSCII: every move starts from the home position: nothing printed in between can throw it off)
        lda S_ROW
        sta t_r
        lda S_COL
        sta t_c
        jsr mask_at             ; the cell the pen leaves, with the new line
        ldx mv
        lda bitv,x
        ora w_m
        sta a_m
        lda S_ROW
        sta n_r
        lda S_COL
        sta n_c
        lda mv
        sta v_dir
        jsr step_n              ; (n_r, n_c) = where the pen goes
        lda n_r
        sta p_r
        sta t_r
        lda n_c
        sta p_c
        sta t_c
        jsr mask_at
        lda mv
        eor #2
        tax
        lda bitv,x
        ora w_m
        sta n_m                 ; the new cell with the line that comes in
        ; record the move
        lda S_CNT+1
        cmp #>MAXMV
        bcc _rec
        lda S_CNT
        cmp #<MAXMV
        bcs _norec
_rec    lda S_CNT
        lsr a
        lsr a
        sta v_tmp               ; byte = count / 4 (count 0..991: lo >> 2 | hi << 6)
        lda S_CNT+1
        and #3
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        ora v_tmp
        tax
        lda S_CNT
        and #3
        asl a
        tay                     ; shift
        lda mv
_sh     cpy #0
        beq _sd
        asl a
        dey
        bne _sh
_sd     ora S_HIST,x
        sta S_HIST,x
        inc S_CNT
        bne _norec
        inc S_CNT+1
_norec  jsr spin                ; the wheel of this move turns a quarter and is drawn
        lda mv
        and #1
        eor #1                  ; E W: the left knob (0), N S: the right knob (1)
        jsr knob_draw
        lda S_ROW               ; the cell left (trail)
        sta t_r
        lda S_COL
        sta t_c
        lda a_m
        sta w_m
        lda #1
        sta v_dir
        jsr put_cell
        lda p_r                 ; the cell the pen is on now
        sta S_ROW
        sta t_r
        lda p_c
        sta S_COL
        sta t_c
        lda n_m
        sta w_m
        lda #0
        sta v_dir
        jsr put_cell
        jsr put_goto
        lda #0
        jsr b_byte
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_print
        jmp api_flush

; step_n: (n_r, n_c) one step in direction v_dir, wrapping
step_n:
        ldx v_pet
        lda v_dir
        bne _e
        dec n_r
        bpl _x
        lda rows_t,x
        sec
        sbc #1
        sta n_r
        rts
_e      cmp #1
        bne _s
        inc n_c
        lda n_c
        cmp cols_t,x
        bcc _x
        lda #0
        sta n_c
_x      rts
_s      cmp #2
        bne _w
        inc n_r
        lda n_r
        cmp rows_t,x
        bcc _x
        lda #0
        sta n_r
        rts
_w      dec n_c
        bpl _x
        lda cols_t,x
        sec
        sbc #1
        sta n_c
        rts

; mask_at: w_m = the lines of the cell (t_r, t_c): replay the path
mask_at:
        lda S_SR
        sta w_r
        lda S_SC
        sta w_c
        lda #0
        sta w_m
        sta i_lo
        sta i_hi
_lp     lda i_hi
        cmp S_CNT+1
        bcc _go
        bne _end
        lda i_lo
        cmp S_CNT
        bcs _end
_go     lda i_lo                ; move i: byte i/4, shift (i and 3) * 2
        lsr a
        lsr a
        sta v_tmp
        lda i_hi
        and #3
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        ora v_tmp
        tax
        lda i_lo
        and #3
        tay
        lda S_HIST,x
_sh     cpy #0
        beq _sd
        lsr a
        lsr a
        dey
        bne _sh
_sd     and #3
        sta v_dir
        lda w_r                 ; on the cell the move leaves?
        cmp t_r
        bne _arr
        lda w_c
        cmp t_c
        bne _arr
        ldx v_dir
        lda bitv,x
        ora w_m
        sta w_m
_arr    lda w_r                 ; step
        sta n_r
        lda w_c
        sta n_c
        jsr step_n
        lda n_r
        sta w_r
        lda n_c
        sta w_c
        cmp t_c
        bne _nx
        lda w_r
        cmp t_r
        bne _nx
        lda v_dir
        eor #2
        tax
        lda bitv,x
        ora w_m
        sta w_m
_nx     inc i_lo
        bne _lp
        inc i_hi
        jmp _lp
_end    rts

bitv    .byte 1, 2, 4, 8

; --- building the output (PF_SCRATCH, index bo)
b_byte:
        ldx bo
        sta PF_SCRATCH,x
        inc bo
        rts
b_z:                            ; AY = a zero ended string
        sta sp
        sty sp+1
        ldy #0
_l      lda (sp),y
        beq _d
        sty v_tmp
        jsr b_byte
        ldy v_tmp
        iny
        bne _l
_d      rts
b_num:                          ; A = 0..99
        ldx #'0'
_t      cmp #10
        bcc _u
        sbc #10
        inx
        bne _t
_u      pha
        cpx #'0'
        beq _o
        txa
        jsr b_byte
_o      pla
        clc
        adc #'0'
        jmp b_byte
put_goto:                       ; ESC [ line ; col H for the cell (t_r, t_c)
        lda v_pet
        beq _a
        ldx v_pet               ; PETSCII: the cursor codes that lead there
        lda t_r
        clc
        adc roff_t,x
        pha
        lda t_c
        clc
        adc coff_t,x
        tax
        pla
        jmp goto_rc
_a
        lda #27
        jsr b_byte
        lda #'['
        jsr b_byte
        lda t_r
        clc
        adc #2
        jsr b_num
        lda #';'
        jsr b_byte
        lda t_c
        clc
        adc #4
        jsr b_num
        lda #'H'
        jmp b_byte
; put_cell: the cell (t_r, t_c) with the lines w_m: v_dir 0 pen (black), 1 trail (dark grey)
put_cell:
        lda v_pet
        beq _a
        jmp put_cell_p
_a
        jsr put_goto
        lda v_dir
        bne _tr
        lda #<s_pen
        ldy #>s_pen
        bne _c
_tr     lda #<s_trail
        ldy #>s_trail
_c      jsr b_z
        ldx w_m
        bne _g
        lda v_dir
        bne _sp
        lda #'.'
        bne _o
_sp     lda #' '
        bne _o
_g      lda glyph,x
_o      jmp b_byte

; the wheels (the knobs): row 21, left at column 4, right at column 75. Each is two cells, a half block turning a quarter at every
; move of its knob: left knob E clockwise, W back; right knob S clockwise, N back. The cells show halves H(k) and H(k+2):
; ANSI  left, top, right, bottom half blocks ($DD $DF $DE $DC); PETSCII the same with $A1 / $A2 and reverse.
spin:                           ; the wheel of the move mv turns: S_KNOB (2 bits for each knob)
        ldx mv
        lda S_KNOB
        clc
        adc stp,x
        and msk,x
        sta v_tmp
        lda msk,x
        eor #$0F
        and S_KNOB
        ora v_tmp
        sta S_KNOB
        rts
knob_draw:                      ; A = 0 the left knob, 1 the right: its two cells at its angle, into the buffer
        tax
        lda S_KNOB
        cpx #0
        beq _a
        lsr a
        lsr a
_a      and #3
        pha
        lda v_pet
        bne _p
        cpx #0
        bne _ra
        lda #<s_lk
        ldy #>s_lk
        bne _go
_ra     lda #<s_rk
        ldy #>s_rk
_go     jsr b_z
        pla
        pha
        tax
        lda hb,x
        jsr b_byte
        pla
        clc
        adc #2
        and #3
        tax
        lda hb,x
        jmp b_byte
_p      ldy v_pet
        cpx #0
        bne _pr
        ldx knl_t,y
        bne _pg
_pr     ldx knr_t,y
_pg     lda krow_t,y
        jsr goto_rc
        lda #$05
        jsr b_byte
        pla
        pha
        tax
        jsr half_p
        pla
        clc
        adc #2
        and #3
        tax
        jsr half_p
        lda #$92                ; (reverse off again: the next cell is not a knob)
        jsr b_byte
        inc cc
        inc cc
        rts
half_p:                         ; X = 0..3: reverse on or off, then the half block
        lda hbc,x
        pha
        lda hbr,x
        jsr b_byte
        pla
        jmp b_byte
knobs_all:                      ; after the frame: both wheels
        lda #0
        sta bo
        jsr home_p
        lda #0
        jsr knob_draw
        lda #1
        jsr knob_draw
        lda #0
        jsr b_byte
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jmp api_print
stp     .byte $FC, 1, 4, $FF    ; N E S W: a step of the left knob's field (E, W) or the right one's (N, S)
msk     .byte $0C, 3, $0C, 3
hb      .byte $DD, $DF, $DE, $DC
hbr     .byte $92, $12, $12, $92        ; PETSCII: reverse off or on for the 4 angles
hbc     .byte $A1, $A2, $A1, $A2        ; (left half, lower half; reversed: right half, upper half)
unlight:                        ; (for erase: nothing is left lit)
        lda #0
        sta S_KNOB
        rts

;
; --- PETSCII output: the cursor is moved with $13 home, $11 down, $91 up, $1D right, $9D left; (cr, cc) is where it is
home_p:
        lda v_pet
        beq _r
        lda #0
        sta cr
        sta cc
        lda #$13
        jmp b_byte
_r      rts
goto_rc:                        ; A = the screen row, X = the column: the codes that move the cursor there from (cr, cc)
        stx v_tmp
        tax
        sec
        sbc cr
        stx cr
        beq _h
        bcs _dn
        eor #$FF
        adc #1                  ; (the carry is clear: the borrow)
        tay
        lda #$91
        bne _vl
_dn     tay
        lda #$11
_vl     jsr b_byte
        dey
        bne _vl
_h      ldx v_tmp
        txa
        sec
        sbc cc
        stx cc
        beq _x
        bcs _rt
        eor #$FF
        adc #1
        tay
        lda #$9D
        bne _hl
_rt     tay
        lda #$1D
_hl     jsr b_byte
        dey
        bne _hl
_x      rts
put_cell_p:                     ; the cell (t_r, t_c) with the lines w_m: the pen yellow, the trail white
        jsr put_goto
        lda v_dir
        bne _tr
        lda #$9E
        bne _c
_tr     lda #$05
_c      jsr b_byte
        ldx w_m
        bne _g
        lda v_dir
        bne _sp
        lda #$12                ; the pen on an empty cell: a block
        jsr b_byte
        lda #' '
        jsr b_byte
        lda #$92
        bne _o
_sp     lda #' '
        bne _o
_g      lda glyph_p,x
_o      jsr b_byte
        inc cc
        rts
; PETSCII line graphics by the sides of a cell (1 N, 2 E, 4 S, 8 W): space, | - corners, tees, cross
glyph_p .byte ' ', $DD, $C0, $AD, $DD, $DD, $B0, $AB, $C0, $BD, $C0, $B1, $AE, $B3, $B2, $7B

glyph   .byte ' ', $B3, $C4, $C0, $B3, $B3, $DA, $C3, $C4, $D9, $C4, $C1, $BF, $B4, $C2, $C5
s_pen   .null 27, "[0;47;30m"
s_trail .null 27, "[0;47;1;30m"
s_lk    .null 27, "[21;4H", 27, "[0;47;30m"
s_rk    .null 27, "[21;75H", 27, "[0;47;30m"
n_frame .null "ART/FRAME"
s_need  .null 13, 10, "CNet-A-Sketch needs an ANSI or PETSCII terminal.", 13, 10
s_bye   .null 27, "[0m", 27, "[23;22H", "CNet-A-Sketch by Dotoran (PFile port)", 13, 10
s_hint  .null 27, "[23;19H", 27, "[0;37mArrow keys draw   -   E erases   -   Q quits"
; PETSCII: light grey (or white), home, down to the last row (no carriage return: it would scroll), right to the middle
s_hintp .byte $9B, $13
        .fill 24, $11
        .fill 4, $1D
        .null "ARROWS DRAW   E ERASE   Q QUIT"
s_hintq .byte $9B, $13
        .fill 24, $11
        .fill 24, $1D
        .null "ARROWS DRAW   E ERASE   Q QUIT"
s_byep  .byte $05, $13          ; the sign-off: white, home, down to the last row, to the middle (capitals: the letters are the same codes)
        .fill 24, $11
        .fill 1, $1D
        .null "CNET-A-SKETCH BY DOTORAN (PFILE PORT)", 13
s_byeq  .byte $05, $13
        .fill 24, $11
        .fill 21, $1D
        .null "CNET-A-SKETCH BY DOTORAN (PFILE PORT)", 13
