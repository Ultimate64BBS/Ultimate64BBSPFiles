; SKETCH.ASM - CNet-A-Sketch for the Ultimate64 BBS: an Etch-A-Sketch on an ANSI terminal.
; Port of Dotoran's CNet-A-Sketch v0.50 for C-Net Amiga (the frame is his art). Arrow keys draw, E erases, Q leaves.
; Left out: the save slots (no per-caller files for a PFile yet), the "Play" key (it only said Not Yet).
;
; The picture is the 73 x 18 canvas inside ART/FRAME.ANS. A PFile cannot keep 1314 cells, so it keeps the path:
; 2 bits a move from where the drawing started (PF_STATE, 992 moves). A cell's lines are found by replaying the path.
; After the last move the pen goes on drawing, but crossings of the new moves are no longer merged.
        .enc "none"
        .include "u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input

ROWS    = 18
COLS    = 73
S_ROW   = PF_STATE              ; the pen, 0 based
S_COL   = PF_STATE+1
S_ESC   = PF_STATE+2            ; 0, 1 after ESC, 2 after ESC [
S_CNT   = PF_STATE+3            ; moves recorded (word)
S_KNOB  = PF_STATE+5            ; 0, or the knob that is lit (1 left, 2 right)
S_SR    = PF_STATE+6            ; where the path starts
S_SC    = PF_STATE+7
S_HIST  = PF_STATE+8            ; 248 bytes, 4 moves each
MAXMV   = 992

bo      = $FB                   ; output index into PF_SCRATCH
sp      = $FC                   ; string pointer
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
        jsr api_term
        cmp #1
        beq _ansi
        cmp #2
        beq _pet
        lda #<s_need
        ldy #>s_need
        bne _pr
_pet    lda #<s_needp           ; PETSCII callers: the same words in their letters (the case is the other way round)
        ldy #>s_needp
_pr     jsr api_print
        lda #PF_LEAVE
        clc
        rts
_ansi   lda #8
        sta S_ROW
        sta S_SR
        lda #35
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
        jsr api_print
        lda #PF_LEAVE
        clc
        rts

d_of    .byte 0, 2, 1, 3        ; for A B C D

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
        jmp api_show

; the pen: draw the cell it is on (black) and park the cursor there
pen:
        lda #0
        sta bo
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
_norec  jsr unlight_buf         ; the knob that was lit goes back, this move's knob lights
        jsr light_buf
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
        lda v_dir
        bne _e
        dec n_r
        bpl _x
        lda #ROWS-1
        sta n_r
        rts
_e      cmp #1
        bne _s
        inc n_c
        lda n_c
        cmp #COLS
        bcc _x
        lda #0
        sta n_c
_x      rts
_s      cmp #2
        bne _w
        inc n_r
        lda n_r
        cmp #ROWS
        bcc _x
        lda #0
        sta n_r
        rts
_w      dec n_c
        bpl _x
        lda #COLS-1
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

; the knobs: row 21, left at column 4, right at column 75
light_buf:                      ; the knob of the move v_dir is lit
        lda mv
        and #1
        beq _r                  ; N, S: the right knob
        lda #<s_lk
        ldy #>s_lk
        jsr b_z
        ldx mv                  ; E: >>  W: <<
        cpx #1
        bne _w
        lda #<s_gt
        ldy #>s_gt
        bne _p
_w      lda #<s_lt
        ldy #>s_lt
_p      jsr b_z
        lda #1
        sta S_KNOB
        rts
_r      lda #<s_rk
        ldy #>s_rk
        jsr b_z
        lda mv                  ; N: /\  S: \/
        bne _dn
        lda #<s_up
        ldy #>s_up
        bne _q
_dn     lda #<s_dn
        ldy #>s_dn
_q      jsr b_z
        lda #2
        sta S_KNOB
        rts
unlight_buf:                    ; the knob that was lit goes back
        lda S_KNOB
        beq _x
        cmp #1
        bne _r
        lda #<s_lk
        ldy #>s_lk
        bne _p
_r      lda #<s_rk
        ldy #>s_rk
_p      jsr b_z
        lda #<s_knob
        ldy #>s_knob
        jsr b_z
        lda #0
        sta S_KNOB
_x      rts
unlight:                        ; (for erase: nothing is left lit)
        lda #0
        sta S_KNOB
        rts

glyph   .byte ' ', $B3, $C4, $C0, $B3, $B3, $DA, $C3, $C4, $D9, $C4, $C1, $BF, $B4, $C2, $C5
s_pen   .null 27, "[0;47;30m"
s_trail .null 27, "[0;47;1;30m"
s_lk    .null 27, "[21;4H", 27, "[0;47;30m"
s_rk    .null 27, "[21;75H", 27, "[0;47;30m"
s_gt    .null ">>"
s_lt    .null "<<"
s_up    .null "/\"
s_dn    .null "\/"
s_knob  .null 27, "[0;37;41m", $DB, $DB, 27, "[0m"
n_frame .null "ART/FRAME"
s_need  .null 13, 10, "CNet-A-Sketch needs an ANSI terminal.", 13, 10
s_needp .byte 13, $C3, $CE, $45, $54, $2D, $C1, $2D, $D3, $4B, $45, $54, $43, $48, $20, $4E, $45, $45, $44, $53, $20, $41, $4E, $20, $C1, $CE, $D3, $C9, $20, $54, $45, $52, $4D, $49, $4E, $41, $4C, $2E, 13, 0
s_bye   .null 27, "[0m", 27, "[23;1H", 13, 10, "CNet-A-Sketch by Dotoran (PFile port)", 13, 10
