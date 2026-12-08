; wofspk.asm - spike: how good can Wheel of Fortune look and move on a 40 column PETSCII caller?
; Raw PETSCII codes through api_putc / api_print (home $13, cursor down $11, cursor right $1D, colours, reverse $12/$92)
; and api_after for the frames. Keys:  1 tile reveal   2 wheel sweep   3 spinning colour block   4 stop
;                                      + faster  - slower (jiffies per frame, 1/60 s)   Q quit
        .enc "none"
        .include "../../Ultimate64BBS/sdk/u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input

S_MODE  = PF_STATE              ; 0 idle, 1 setup, 2 tiles, 3 sweep, 4 block
S_STEP  = PF_STATE+1            ; setup step / tile step
S_DLY   = PF_STATE+2            ; jiffies per frame
S_PEND  = PF_STATE+3            ; 1 when a timer event is on its way
S_ROW   = PF_STATE+4            ; tile reveal position
S_IDX   = PF_STATE+5
S_POS   = PF_STATE+6            ; sweep position
S_FR    = PF_STATE+7            ; block frame
T1      = PF_STATE+8
T2      = PF_STATE+9
T3      = PF_STATE+10
T4      = PF_STATE+11
S_PTR   = PF_STATE+14
S_CNT   = PF_STATE+15           ; frames left in the running animation
S_SP    = PF_STATE+20           ; the mockup script pointer
S_C     = PF_STATE+21           ; spin: screen column
S_W     = PF_STATE+22           ; spin: wedge last coloured
S_P     = PF_STATE+23           ; spin: position in the ribbon
S_OFS   = PF_STATE+16           ; bytes waiting in the output buffer

CLR     = $93
HOME    = $13
DOWN    = $11
RIGHT   = $1D
RVON    = $12
RVOFF   = $92
BLOCK   = $A0                   ; a solid block (shifted space)

pf_enter:
        jsr enter_body
        pha
        jsr flush
        pla
        clc
        rts
enter_body:
        lda #1
        jsr api_mode
        lda #1
        sta S_MODE
        lda #0
        sta S_STEP
        sta S_PEND
        sta S_POS
        sta S_FR
        lda #3
        sta S_DLY
        jsr setup_step
        jsr arm
        clc
        lda #PF_STAY
        rts

; arm: a timer event after S_DLY jiffies (when none is waiting)
arm:
        lda S_PEND
        bne _x
        lda #1
        sta S_PEND
        lda S_DLY
        jsr api_after
_x      rts

pf_input:
        jsr input_body
        pha
        jsr flush
        pla
        clc
        rts
input_body:
        cpy #$FF
        beq timer
        cmp #'+'
        beq faster
        cmp #'-'
        beq slower
        cmp #'1'
        beq k1
        cmp #'2'
        beq k2
        cmp #'3'
        beq k3
        cmp #'4'
        beq k4
        cmp #'5'
        beq k5
        cmp #'6'
        beq k6
        cmp #'7'
        beq k7
        and #$DF
        cmp #'Q'
        beq quit
        clc
        lda #PF_STAY
        rts

faster: lda S_DLY
        cmp #2
        bcc dly_ok
        dec S_DLY
dly_ok  jsr show_dly
        clc
        lda #PF_STAY
        rts
slower: lda S_DLY
        cmp #30
        bcs dly_ok
        inc S_DLY
        jmp dly_ok

show_dly:
        lda #22
        ldx #0
        jsr at
        lda #<s_dly
        ldy #>s_dly
        jsr say
        lda S_DLY
        ldy #0
        sta PF_STATE+17
        jsr flush
        lda PF_STATE+17
        ldy #0
        jsr api_num
        lda #<s_sp
        ldy #>s_sp
        jmp say

quit:   lda #CLR
        jsr emit
        clc
        lda #PF_LEAVE
        rts

k1:     lda #0                  ; tiles: first all hidden again, then the reveal
        sta S_STEP
        sta S_ROW
        sta S_IDX
        lda #2
        bne setm
k2:     lda #72
        sta S_CNT
        lda #3
        bne setm
k3:     lda #120
        sta S_CNT
        lda #4
        bne setm
k5:     lda #13
        ldx #0
        jsr at
        lda #$60
        ldx #$80
        jsr range
        lda #14
        ldx #0
        jsr at
        lda #$A0
        ldx #$C0
        jsr range
        lda #15
        ldx #0
        jsr at
        lda #$C0
        ldx #$E0
        jsr range
        lda #16
        ldx #0
        jsr at
        lda #RVON
        jsr emit
        lda #16
        sta T3
_rv     lda #' '
        jsr emit
        dec T3
        bne _rv
        lda #RVOFF
        jsr emit
        clc
        lda #PF_STAY
        rts
k6:     lda #<mock
        sta S_SP
        lda #>mock
        sta S_SP+1
        lda #CLR
        jsr emit
        lda #$8E
        jsr emit
        lda #200
        sta S_CNT
        lda #5
        bne setm
k7:     lda #113
        sta S_CNT
        lda #6
        bne setm
k4:     lda #0
setm:   sta S_MODE
        jsr arm
        clc
        lda #PF_STAY
        rts

timer:  lda #0
        sta S_PEND
        lda S_MODE
        cmp #1
        beq t_setup
        cmp #2
        beq t_tiles
        cmp #3
        beq t_sweep
        cmp #4
        beq t_block
        cmp #5
        beq t_mock
        cmp #6
        beq t_spin
        clc
        lda #PF_STAY
        rts
t_setup: jsr setup_step
        jmp again
t_tiles: jsr tiles_step
        jmp again
t_sweep: jsr sweep_step
        jmp again
t_mock: jsr mock_step
        lda S_MODE
        beq _tm
        jsr arm
_tm     clc
        lda #PF_STAY
        rts
t_spin: jsr spin_step
        jmp again
t_block: jsr block_step
again:  lda #23              ; park the cursor on an empty row, in black (the cursor takes the last colour sent)
        ldx #0
        jsr at
        lda #$90
        jsr emit
        lda S_MODE
        cmp #3
        bcc _nc
        dec S_CNT
        bne _nc
        lda #0
        sta S_MODE
_nc     lda S_MODE
        bne _arm
        lda #$9B                ; the animation is over: grey again
        jsr emit
        jmp _d
_arm
        jsr arm
_d      clc
        lda #PF_STAY
        rts

; mock_step: one step of the mockup script (up to the next 0)
mock_step:
_ms     jsr getb
        cmp #0
        beq _msx
        cmp #2
        beq _mse
        cmp #1
        bne _lit
        jsr getb
        pha
        jsr getb
        tax
        pla
        jsr at
        jmp _ms
_lit    jsr emit
        jmp _ms
_mse    lda #0
        sta S_MODE
_msx    rts

getb:
        lda S_SP
        sta $FB
        lda S_SP+1
        sta $FC
        ldy #0
        lda ($FB),y
        inc S_SP
        bne _gb
        inc S_SP+1
_gb     rts

; emit: A = a byte for the caller, collected in PF_SCRATCH and sent with one api_print by flush
emit:
        ldx S_OFS
        sta PF_SCRATCH,x
        inx
        stx S_OFS
        cpx #240
        bcc _em
        jmp flush
_em     rts

flush:
        ldx S_OFS
        beq _fl
        lda #0
        sta PF_SCRATCH,x
        sta S_OFS
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jmp api_print
_fl     rts

; say: AY = a zero ended string (the buffer first, to keep the order)
say:
        sta PF_STATE+18
        sty PF_STATE+19
        jsr flush
        lda PF_STATE+18
        ldy PF_STATE+19
        jmp api_print

; range: print the characters A .. X-1
range:
        sta T3
        stx T4
_g      lda T3
        jsr emit
        inc T3
        lda T3
        cmp T4
        bne _g
        rts

; at: A = row, X = column
at:
        sta T1
        stx T2
        lda #HOME
        jsr emit
_r      lda T1
        beq _c
        lda #DOWN
        jsr emit
        dec T1
        jmp _r
_c      lda T2
        beq _e
        lda #RIGHT
        jsr emit
        dec T2
        jmp _c
_e      rts

; setup: 0 clear screen, title, help; 1 the wheel ring; 2 the hidden board
setup_step:
        lda S_STEP
        bne _s1
        lda #CLR
        jsr emit
        lda #$8E                ; the upper case / graphics character set
        jsr emit
        lda #<s_title
        ldy #>s_title
        jsr say
        lda #20
        ldx #0
        jsr at
        lda #<s_help
        ldy #>s_help
        jsr say
        jmp _next
_s1     cmp #1
        bne _s2
        lda #10
        ldx #8
        jsr at
        lda #RVON
        jsr emit
        lda #0
        sta T3
_ring   lda T3
        and #7
        tax
        lda pal,x
        jsr emit
        lda #' '
        jsr emit
        inc T3
        lda T3
        cmp #24
        bne _ring
        lda #RVOFF
        jsr emit
        jmp _next
_s2     jsr hidden_board
        lda #0
        sta S_MODE              ; setup done
        jmp show_dly
_next   inc S_STEP
        rts

; hidden_board: every letter of the puzzle as a blue block, rows 2, 4, 6, 8
hidden_board:
        lda #0
        sta T3                  ; the row
_hr     lda T3
        jsr rowbase
        stx S_PTR
        lda puz,x
        asl a
        tax                     ; column
        lda T3
        asl a
        clc
        adc #4                  ; screen row
        jsr at
        inc S_PTR               ; the first letter
_hc     ldx S_PTR
        lda puz,x
        beq _hrd
        cmp #' '
        beq _gap
        lda #RVON
        jsr emit
        lda #$1F
        jsr emit
        lda #' '
        jsr emit
        lda #RVOFF
        jsr emit
        lda #RIGHT
        jsr emit
        jmp _hn
_gap    lda #RIGHT
        jsr emit
        lda #RIGHT
        jsr emit
_hn     inc S_PTR
        jmp _hc
_hrd    inc T3
        lda T3
        cmp #3
        bne _hr
        rts

; rowbase: A = row 0..2 -> X = row * 10
rowbase:
        tax
        lda rb,x
        tax
        rts

; tiles: S_STEP 0 draws the hidden board, then one tile turns over per event
tiles_step:
        lda S_STEP
        bne _t1
        jsr hidden_board
        lda #1
        sta S_STEP
        rts
_t1
_find   lda S_ROW
        jsr rowbase
        txa
        clc
        adc S_IDX
        tax
        lda puz+1,x
        beq _eor
        cmp #' '
        beq _skip
        sta T4                  ; the letter
        jmp _have
_skip   inc S_IDX
        jmp _find
_eor    inc S_ROW
        lda #0
        sta S_IDX
        lda S_ROW
        cmp #3
        bne _find
        lda #0
        sta S_MODE              ; all turned
        rts
_have   lda S_ROW
        jsr rowbase
        lda puz,x
        asl a
        clc
        adc S_IDX
        adc S_IDX               ; start column + 2 per letter
        tax
        lda S_ROW
        asl a
        clc
        adc #4
        jsr at
        lda #RVON
        jsr emit
        lda #$05
        jsr emit
        lda T4
        jsr emit
        lda #RVOFF
        jsr emit
        inc S_IDX
        rts

; sweep: the pointer under the ring moves one cell
sweep_step:
        lda S_POS
        clc
        adc #8
        tax
        lda #11
        jsr at
        lda #' '
        jsr emit
        inc S_POS
        lda S_POS
        cmp #24
        bcc _sp
        lda #0
        sta S_POS
        lda #11
        ldx #8
        jsr at
_sp     lda #$05
        jsr emit
        lda #$5E                ; up arrow
        jsr emit
        rts

; block: 10 x 6 cells whose colours rotate (a stress test: about 320 bytes a frame)
block_step:
        lda #0
        sta T3                  ; row
_br     lda #13
        clc
        adc T3
        ldx #14
        jsr at
        lda #RVON
        jsr emit
        lda #0
        sta T4                  ; column
_bc     lda T4
        clc
        adc T3
        adc S_FR
        and #7
        tax
        lda pal,x
        jsr emit
        lda #' '
        jsr emit
        inc T4
        lda T4
        cmp #10
        bne _bc
        lda #RVOFF
        jsr emit
        inc T3
        lda T3
        cmp #6
        bne _br
        inc S_FR
        rts

; spin: the wedge row (screen row 17) is a ribbon of 12 wedges of 8 columns; each frame moves it one column and the
; delay between frames grows as S_CNT runs down, so the wheel slows to a stop
spin_step:
        lda S_CNT
        ldx #1
        cmp #54
        bcs _sd
        ldx #2
        cmp #34
        bcs _sd
        ldx #3
        cmp #22
        bcs _sd
        ldx #4
        cmp #14
        bcs _sd
        ldx #6
        cmp #8
        bcs _sd
        ldx #9
        cmp #4
        bcs _sd
        ldx #14
_sd     stx S_DLY
        lda #17
        ldx #0
        jsr at
        lda #RVON
        jsr emit
        lda #$FF
        sta S_W
        lda #0
        sta S_C
        lda S_POS
        sta S_P
_sl     lda S_P
        lsr a
        lsr a
        lsr a
        cmp S_W
        beq _ss
        sta S_W
        tax
        lda wcol,x
        jsr emit
_ss     lda S_P
        and #7
        sta T3
        lda S_P
        and #$F8
        clc
        adc T3
        tax
        lda wlab,x
        jsr emit
        inc S_P
        lda S_P
        cmp #96
        bcc _sn
        lda #0
        sta S_P
_sn     inc S_C
        lda S_C
        cmp #40
        bcc _sl
        lda #RVOFF
        jsr emit
        inc S_POS
        lda S_POS
        cmp #96
        bcc _sx
        lda #0
        sta S_POS
_sx     rts

wcol    .byte $9F, $1C, $9E, $1E, $81, $9C, $9A, $1C, $99, $9E, $9F, $05
wlab    .text "  $700  ", "BANKRUPT", "  $900  ", "  $300  ", "  LOSE  ", "  $500  "
        .text "  $800  ", "BANKRUPT", "  $600  ", " $2500  ", "  $400  ", "  FREE  "

rb      .byte 0, 10, 20
pal     .byte $1C, $81, $9E, $1E, $9F, $1F, $9C, $05    ; red orange yellow green cyan blue purple white

; the puzzle: start tile, the letters, zero filled to 10 bytes
puz     .byte 6
        .text "WHEEL OF", 0
        .byte 6
        .text "FORTUNE", 0, 0
        .byte 7
        .text "ON C64", 0, 0, 0

s_title .byte $9E
        .text "WHEEL OF FORTUNE - PETSCII SPIKE", 0
s_help  .byte $9B
        .text "1 TILES  2 SWEEP  3 BLOCK  4 STOP", 13, "5 CHARS  6 MOCKUP  7 SPIN  Q QUIT", 0
s_dly   .byte $9B
        .text "JIFFIES PER FRAME (+ -): ", 0
s_sp    .text "  ", 0
        .include "mock.inc"
