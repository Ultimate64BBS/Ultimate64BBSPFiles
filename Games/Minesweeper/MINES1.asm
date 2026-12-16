; MINES1.asm - part 1 of Minesweeper: the PETSCII screens (a caller with api_term = 2; 40 columns, or 80 with the board 20 columns in).
; The main part calls it with api_part (A = 1, X = the function). The game itself is minesweeper.asm; the static screen (frame, title, hint) is
; MINES.P40 / MINES.P80 (mkmines.py). Everything here is in the upper case character set ($8E): letters are the codes $41-$5A.
;   1 paint: the screen, every row, the counters      2 flush: the rows marked dirty (dirl/dirh) are drawn again, the cursor parks
;   3 the counters (moves, mines)                      4 BOOM   5 won   6 quit?   7 play again?   8 nothing (yes, no)   10 leave
;   11 help                                            13 the leaderboard (phase PH_DONE: leaving, no "press a key" line)
        .enc "none"
        .include "u64bbs.inc"
        .include "MSDEF.INC"
        * = $E000
        #pf_header pf_enter, pf_input

OFF     = 20                    ; the 80 column board draws the 40 column screen 20 columns in
bix     = reck                  ; the end of the string being built at PF_SCRATCH
rtmp    = ddx
ctmp    = ddy
LB1     = PF_SCRATCH+160        ; the last winner's record and a counter record (32 bytes each)
LB2     = PF_SCRATCH+192

pf_enter:
        cmp #14
        bcs pf_input._x
        tax
        lda ft_lo,x
        sta $FD
        lda ft_hi,x
        sta $FE
        jmp ($00FD)

pf_input:
        clc
        lda #PF_LEAVE
        rts
_x      clc
        rts

ft_lo   .byte <pf_input._x, <f_paint, <f_flush, <f_count, <f_boom, <f_win, <f_quit, <f_again
        .byte <pf_input._x, <pf_input._x, <f_leave, <f_help, <pf_input._x, <f_lb
ft_hi   .byte >pf_input._x, >f_paint, >f_flush, >f_count, >f_boom, >f_win, >f_quit, >f_again
        .byte >pf_input._x, >pf_input._x, >f_leave, >f_help, >pf_input._x, >f_lb

; --- building and sending a string
; bat: A = row, X = column of the 40 column screen: the cursor-move bytes (home, down, right) are appended to PF_SCRATCH at bix
bat     sta rtmp
        txa
        ldx term
        cpx #2
        bcc _a0
        clc
        adc #OFF
_a0     sta ctmp
        ldx bix
        lda #$13
        sta PF_SCRATCH,x
        inx
_dn     lda rtmp
        beq _rt
        lda #$11
        sta PF_SCRATCH,x
        inx
        dec rtmp
        bne _dn
_rt     lda ctmp
        beq _end
        lda #$1D
        sta PF_SCRATCH,x
        inx
        dec ctmp
        bne _rt
_end    stx bix
        rts

; pout: the string at PF_SCRATCH (bix long) goes out
pout    ldx bix
        lda #0
        sta PF_SCRATCH,x
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jmp api_print

; pmsg: A/Y = lines: a row, the text (zero ended); the list ends with a row 0. Each line is put at its row, from column 0
pmsg    sta pml                 ; (the pointer is kept here: $FB-$FE may be changed by every service call, api_print too)
        sty pmh
_ln     lda pml
        sta $FB
        lda pmh
        sta $FC
        ldy #0
        lda ($FB),y
        beq _done
        sta ay
        lda #0
        sta bix
        tax
        lda ay
        jsr bat
        ldy #1
_c      lda ($FB),y
        beq _e
        ldx bix
        sta PF_SCRATCH,x
        inc bix
        iny
        bne _c
_e      tya
        sec
        adc $FB
        sta pml
        lda #0
        adc $FC
        sta pmh
        jsr pout
        jmp _ln
_done   clc
        rts

; --- 1 paint
f_paint lda #<c_cls
        ldy #>c_cls
        jsr api_print
        lda #<s_name
        ldy #>s_name
        jsr api_show
        lda #$FF
        sta dirl
        lda #$7F
        sta dirh
        jsr f_flush
        ; (the counters follow)
; --- 3 the counters
f_count lda #15+7
        ldy #5
        jsr cf
        lda moves
        ldy moves+1
        jsr api_num
        lda #36
        ldy #3
        jsr cf
        lda mines
        ldy #0
        jsr api_num
        clc
        rts

; cf: a field of row 0 at column A, Y wide: blanked, the cursor back at its first column
cf      pha
        sty ay
        lda #0
        sta bix
        pla
        tax
        lda #0
        jsr bat
        ldx bix
        lda #$9E
        sta PF_SCRATCH,x
        inx
        ldy ay
_s      lda #' '
        sta PF_SCRATCH,x
        inx
        dey
        bne _s
        ldy ay
_l      lda #$9D
        sta PF_SCRATCH,x
        inx
        dey
        bne _l
        stx bix
        jmp pout

; --- 2 the rows marked dirty are drawn again
f_flush lda #0
        sta ay
_row    ldx ay
        cpx #8
        bcs _hi
        lda bits,x
        and dirl
        jmp _t
_hi     lda bits-8,x
        and dirh
_t      beq _nx
        lda #0
        sta bix
        lda ay
        clc
        adc #2
        ldx #1
        jsr bat
        lda #0
        sta ax
_col    jsr glyph_p
        inc ax
        lda ax
        cmp #WIDTH
        bne _col
        jsr pout
_nx     inc ay
        lda ay
        cmp #HEIGHT
        bne _row
        lda #0
        sta dirl
        sta dirh
        sta bix
        lda #18                 ; the cursor waits on the empty row under the frame
        tax
        ldx #0
        jsr bat
        jsr pout
        clc
        rts

; glyph_p: the square ax,ay as colour, reverse, character appended at bix
glyph_p lda ax
        ldy ay
        jsr is_flg
        beq _nf
        lda #$96                ; a flag: a light red F
        ldx #'F'
        ldy #0
        beq _set
_nf     lda ax
        ldy ay
        jsr is_rev
        beq _hid
        jsr count_adj
        beq _blank
        tax
        lda ctab,x
        pha
        txa
        ora #'0'
        tax
        pla
        ldy #0
        beq _set
_blank  lda #$05
        ldx #' '
        ldy #0
        beq _set
_hid    lda #$98                ; hidden: a grey block
        ldx #' '
        ldy #1
_set    sta dcol
        stx dsym
        sty akey
        lda showm               ; the end of a game: the mines show
        beq _nm
        lda ax
        ldy ay
        jsr is_mine
        beq _nm
        lda showm
        sta dcol
        lda #'*'
        sta dsym
        lda #0
        sta akey
_nm     lda ax                  ; the cursor: a yellow reverse over what is there
        cmp cx
        bne _out
        lda ay
        cmp cy
        bne _out
        lda #$9E
        sta dcol
        lda #1
        sta akey
_out    ldx bix
        lda dcol
        sta PF_SCRATCH,x
        inx
        lda #$92
        ldy akey
        beq _rv
        lda #$12
_rv     sta PF_SCRATCH,x
        inx
        lda dsym
        sta PF_SCRATCH,x
        inx
        stx bix
        rts

; the colours of the numbers 1-8: light blue, green, light red, purple, orange, cyan, white, light grey
ctab    .byte 0, $9A, $1E, $96, $9C, $81, $9F, $05, $9B

; --- the messages
f_boom  lda #<m_boom
        ldy #>m_boom
        jmp pmsg
f_win   lda #<m_win
        ldy #>m_win
        jmp pmsg
f_quit  lda #<m_quit
        ldy #>m_quit
        jmp pmsg
f_again lda #<m_again
        ldy #>m_again
        jmp pmsg
f_leave lda #<c_leave
        ldy #>c_leave
        jmp api_print
f_help  lda #<c_cls
        ldy #>c_cls
        jsr api_print
        lda #<m_help
        ldy #>m_help
        jmp pmsg

; --- 13 the leaderboard
f_lb    lda #<c_cls
        ldy #>c_cls
        jsr api_print
        lda #<m_lbt
        ldy #>m_lbt
        jsr pmsg
        lda #0
        ldx #<LB1
        ldy #>LB1
        jsr api_store_get
        bcc _have
        lda #<m_none
        ldy #>m_none
        jsr pmsg
        jmp _cnts
_have   lda #<m_lw1
        ldy #>m_lw1
        jsr pmsg
        ldx #0                  ; the handle in capitals (the upper case set shows $41-$5A)
_h      lda LB1+4,x
        beq _hd
        cmp #'a'
        bcc _hs
        cmp #'z'+1
        bcs _hs
        and #$DF
_hs     sta PF_SCRATCH,x
        inx
        cpx #27
        bcc _h
_hd     lda #0
        sta PF_SCRATCH,x
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_print
        lda #<m_lw2
        ldy #>m_lw2
        jsr pmsg                ; (a row message: its row byte must not go out raw)
        lda LB1+1
        ldy #0
        jsr api_num
        lda #<m_lw3
        ldy #>m_lw3
        jsr api_print
        lda LB1+2
        ldy LB1+3
        jsr api_num
        lda #<m_lw4
        ldy #>m_lw4
        jsr api_print
_cnts   lda #1
        ldx #<m_wins
        ldy #>m_wins
        jsr one_cnt
        lda #2
        ldx #<m_booms
        ldy #>m_booms
        jsr one_cnt
        lda phase
        cmp #PH_DONE
        beq _x
        lda #<m_any
        ldy #>m_any
        jsr pmsg
_x      clc
        rts

; one_cnt: A = the record, X/Y = its label (a one line message): the label, then the number, when there is such a record
one_cnt stx pml
        sty pmh
        ldx #<LB2
        ldy #>LB2
        jsr api_store_get
        bcs _r
        lda pml
        ldy pmh
        jsr pmsg
        lda LB2+1
        ldy LB2+2
        jmp api_num
_r      rts
pml     .byte 0                 ; the line pointer of pmsg and one_cnt (not $FB-$FE: a service call may change them)
pmh     .byte 0

        .include "MSBITS.INC"

c_cls    .byte $93, $8E, 0
c_leave  .byte $05, $0E, $0D, 0
s_name   .text "MINES", 0

; the messages: a row, the text with its colour codes ($96 light red, $9A light blue, $9E yellow, $99 light green, $9F cyan, $1E green,
; $05 white, $9B light grey), a zero; the list ends with a zero row. At most 40 characters a line.
m_boom   .byte 21, $96
         .text "BOOM! ", $9A, "YOUR BODY PARTS ARE EVERYWHERE.", 0, 0
m_win    .byte 21, $9A
         .text "CONGRATULATIONS!", 0
         .byte 22, $99
         .text "YOU CLEARED THE MINEFIELD!", 0, 0
m_quit   .byte 21, $9A
         .text "ARE YOU SURE YOU WISH TO QUIT YOU", 0
         .byte 22
         .text "YELLOW BELLIED COWARD? ", $9E, "(Y/N)", 0, 0
m_again  .byte 23, $9E
         .text " PLAY AGAIN? (Y/N)?", 0, 0
m_any    .byte 22, $9E
         .text "PRESS ANY KEY TO RETURN TO THE GAME.", 0, 0
m_lbt    .byte 1, $9E
         .text "     MINESWEEPER LEADERBOARD", 0, 0
m_none   .byte 3, $99
         .text "NOBODY HAS CLEARED THE MINEFIELD YET.", 0, 0
m_lw1    .byte 3, $99
         .text "LAST WINNER: ", $9E, 0, 0
m_lw2    .byte 4, $99
         .text "CLEARED MINE LEVEL ", $9E, 0, 0
m_lw3    .text $99, " IN ", $9E, 0
m_lw4    .text $99, " MOVES.", 0
m_wins   .byte 6, $99
         .text "WINS: ", $9E, 0, 0
m_booms  .byte 7, $99
         .text "MINES HIT: ", $9E, 0, 0
m_help   .byte 1, $9E
         .text "         MINESWEEPER HELP", 0
         .byte 3, $9A
         .text "OBJECTIVE: ", $99, "CLEAR THE MINEFIELD", 0
         .byte 4, $99
         .text "WITHOUT DETONATING ANY MINES.", 0
         .byte 6, $9A
         .text "CONTROLS:", 0
         .byte 7, $9E
         .text "CURSOR KEYS", $05, " OR ", $9E, "WASD", $05, " OR ", $9E, "IJKM", $05, " MOVE", 0
         .byte 8, $9E
         .text "SPACE", $05, " OR ", $9E, "RETURN", $05, " REVEAL", 0
         .byte 9, $9E
         .text "F", $05, " FLAG   ", $9E, "L", $05, " LEADERBOARD", 0
         .byte 10, $9E
         .text "H", $05, " HELP   ", $9E, "Q", $05, " QUIT", 0
         .byte 12, $9A
         .text "GAMEPLAY:", 0
         .byte 13, $9B
         .text "A REVEALED SQUARE IS EMPTY (NO MINE", 0
         .byte 14
         .text "NEXT TO IT), A NUMBER (HOW MANY MINES", 0
         .byte 15
         .text "TOUCH IT) OR A MINE: THE GAME ENDS.", 0
         .byte 17
         .text "AN EMPTY SQUARE OPENS ALL THE EMPTY", 0
         .byte 18
         .text "SQUARES NEXT TO IT, AND THE NUMBERS", 0
         .byte 19
         .text "BORDERING THEM.", 0
         .byte 22, $9E
         .text "PRESS ANY KEY TO RETURN TO THE GAME.", 0, 0
