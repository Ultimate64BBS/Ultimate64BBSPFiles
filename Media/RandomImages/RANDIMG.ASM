; RANDIMG.ASM - shows a random picture, never the same one twice until all have been seen (C-Net's RandomImage).
;   built by scripts/release.py (pfbuild.py of the board's SDK) from the root of the PFiles repository
; The layout is that of art/ in the repository, installed as it is: ANSI callers: ANSI/NAME.ANS, the names in ANSI.LST.
; PETSCII callers: PETSCII/NAME.P40 (or .P80, the board picks by the width), the names in PETSCII.LST. An ASCII
; caller is not shown anything (the PFile leaves at once).
; ANSI.LST / PETSCII.LST are one picture per line (the name without the extension, up to 12 characters): to add a
; picture, copy it into the folder and add its name, there is nothing to rebuild.
; Y or Return: another one, N leaves, R repeats the last one (debug), F (or S): asks for the file name of a picture to see (ANSI: ANSI/NAME.ANS, PETSCII: PETSCII/NAME). A PETSCII caller leaves with the screen cleared and the lower case set ($93, $0E).
        .enc "none"
        DEBUG = 0                       ; 1: after each picture say which one it was (set to 0 for the shipped build)
.include "u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input

MAXPICS = 176                   ; the size of the 'seen' bitmap in PF_STATE (22 bytes)
seen    = PF_STATE+22           ; how many pictures were shown since the bitmap was cleared
pet     = PF_STATE+23           ; 0 an ANSI caller, 1 a PETSCII caller
last    = PF_STATE+32           ; debug: the path of the picture shown last (24 bytes), for R
share   = PF_STATE+25           ; 1: the name in ANSI.LST had a + in front: the picture uses row 24 itself, only columns 1-57 are blanked for the question
ask     = PF_STATE+24           ; debug: 1: F was pressed, the next line is the file name of the picture to show
p_ptr   = PF_SCRATCH+200        ; the text of the list (it stays in the transient buffer while this event runs)
p_cnt   = PF_SCRATCH+202
p_idx   = PF_SCRATCH+203
p_msk   = PF_SCRATCH+204

pf_enter:
        jsr api_term
        ldy #0
        cmp #1                  ; ANSI
        beq _ok
        ldy #1
        cmp #2                  ; PETSCII
        beq _ok
        lda #PF_LEAVE           ; ASCII: nothing to show
        rts
_ok     sty pet
        lda #1
        jsr api_mode            ; single keys
        jmp show_one

pf_input:
.if DEBUG
        ldx ask                 ; debug: F was pressed, this is the line with the file name
        beq _key
        jmp name_in
.endif
_key    cmp #13
        beq show_one
        and #$DF
        cmp #'Y'
        beq show_one
.if DEBUG
        cmp #'S'                ; debug: F (or S) asks for the file name of a picture to see
        beq ask_name
        cmp #'F'
        beq ask_name
        cmp #'R'                ; debug: R shows the same picture again
        bne _nr
        ldx #23
_rs     lda last,x
        sta PF_SCRATCH,x
        dex
        bpl _rs
        jmp do_show
_nr
.endif
        cmp #'N'
        beq _bye
        lda #PF_STAY
        rts
_bye    lda pet
        beq _anl
        lda #<s_petexit         ; PETSCII: clear the screen and back to lower case
        ldy #>s_petexit
        jsr api_print
        lda #PF_LEAVE
        rts
_anl    lda #<s_nl
        ldy #>s_nl
        jsr api_mci
        lda #PF_LEAVE
        rts

show_one:
        ldx pet                 ; PF_SCRATCH = "ANSI.LST" or "PETSCII.LST" (the names differ in length: copy up to the zero)
        beq _x
        ldx #9
_x      ldy #0
_n      lda n_list,x
        sta PF_SCRATCH,y
        beq _nd
        inx
        iny
        bne _n
_nd     jsr api_read_own
        bcs p_gone
        sta p_ptr
        sty p_ptr+1
        sta $FB
        sty $FC
        ldy #0                  ; count the names: runs of characters above the space
        sty p_cnt
        ldx #0                  ; X = 1 inside a name
_c      lda ($FB),y
        beq _cd
        cmp #' '+1
        bcc _sep
        cpx #0
        bne _nx
        inc p_cnt
        ldx #1
        bne _nx
_sep    ldx #0
_nx     iny
        bne _c
        inc $FC
        bne _c
_cd     lda p_cnt
        beq p_gone
        cmp #MAXPICS+1
        bcc _cnt
        lda #MAXPICS
        sta p_cnt
_cnt    lda seen
        cmp p_cnt
        bcc _pick
        lda #0                  ; all of them were shown: start again
        ldx #21
_z      sta PF_STATE,x
        dex
        bpl _z
        sta seen
_pick   jsr api_rand
        cmp p_cnt
        bcs _pick
        sta p_idx
        and #7
        tay
        lda bits,y
        sta p_msk
        lda p_idx
        lsr a
        lsr a
        lsr a
        tax
        lda PF_STATE,x
        and p_msk
        bne _pick               ; seen already
        lda PF_STATE,x
        ora p_msk
        sta PF_STATE,x
        inc seen
        lda p_ptr               ; find the p_idx'th name
        sta $FB
        lda p_ptr+1
        sta $FC
        ldy #0
_sk     lda ($FB),y             ; skip the characters at or below the space
        beq p_gone
        cmp #' '+1
        bcs _nm
        jsr step
        jmp _sk
_nm     lda p_idx
        beq _cp
        dec p_idx
_ov     lda ($FB),y             ; over this name
        beq p_gone
        cmp #' '+1
        bcc _sk
        jsr step
        jmp _ov
_cp     sty p_idx               ; (Y = where the name starts)
        ldx #0                  ; PF_SCRATCH = "ANSI/" or "PETSCII/", then the name
        lda pet
        beq _f
        ldx #6
_f      ldy #0
_fl     lda n_dir,x
        beq _fd
        sta PF_SCRATCH,y
        inx
        iny
        bne _fl
_fd     tya
        tax
        ldy p_idx
        lda #0
        sta share
        lda ($FB),y             ; "+NAME": the picture shares the last row with the question
        cmp #'+'
        bne _cl
        inc share
        jsr step
_cl     lda ($FB),y
        cmp #' '+1
        bcc _ce
        cpx #20
        bcs _ce
        sta PF_SCRATCH,x
        inx
        jsr step
        jmp _cl
_ce     lda #0
        sta PF_SCRATCH,x
do_show
.if DEBUG
        ldx #23                 ; debug: remember the path for R
_sv     lda PF_SCRATCH,x
        sta last,x
        dex
        bpl _sv
.endif
        lda #<s_cls             ; clear, then the picture
        ldy #>s_cls
        ldx pet
        beq _cs
        lda #<s_pcls
        ldy #>s_pcls
_cs     jsr api_print
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_show
        bcc _shown
        lda #<s_miss            ; the list names a picture that is not in the folder
        ldy #>s_miss
        jsr api_mci
_shown  ldx pet                 ; an ANSI caller: the question is always on the last row (24), whatever the picture left the cursor on
        bne _np
        jsr row24
_np
.if DEBUG
        lda #<s_was             ; debug: "that was NAME. " on the line of the question
        ldy #>s_was
        jsr api_mci
        lda #5                  ; (the name starts after ANSI/ or PETSCII/ in the path the program opened)
        ldx pet
        beq _dn
        lda #8
_dn     clc
        adc #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_print
        lda #<s_dot
        ldy #>s_dot
        jsr api_mci
.endif
do_prompt
        lda #<s_more
        ldy #>s_more
        ldx pet
        beq _ms
        lda #<s_pmore
        ldy #>s_pmore
_ms     jsr api_mci
.if DEBUG
        lda #0                  ; (back to single keys after a name was asked)
        sta ask
        lda #1
        jsr api_mode
.endif
        jsr api_flush
        lda #PF_STAY
        rts
p_gone   lda #PF_LEAVE
        rts

.if DEBUG
; S or F: the question gives way to "Picture name:" (on the last row for ANSI), the board edits the line
ask_name:
        lda #1
        sta ask
        lda #0
        jsr api_mode            ; lines
        ldx pet
        bne _ap
        jsr row24
        jmp _an
_ap     lda #<s_nl
        ldy #>s_nl
        jsr api_mci
_an     lda #<s_name
        ldy #>s_name
        jsr api_mci
        lda #PF_STAY
        rts

; the line arrived (AY): empty = back to the question, else the picture of that name (upper case) is shown like a random one
name_in sta $FB
        sty $FC
        ldy #0
_lc     lda ($FB),y             ; (the line first: the services use $FB/$FC themselves)
        sta PF_SCRATCH+100,y
        beq _lcd
        iny
        cpy #12
        bcc _lc
        lda #0
        sta PF_SCRATCH+100,y
_lcd    lda PF_SCRATCH+100
        bne _go
        ldx pet                 ; nothing typed: the question again
        bne _pq
        jsr row24
_pq     jmp do_prompt
_go     ldx #0                  ; PF_SCRATCH = "ANSI/" or "PETSCII/", then the name
        lda pet
        beq _lf
        ldx #6
_lf     ldy #0
_lfl    lda n_dir,x
        beq _lfd
        sta PF_SCRATCH,y
        inx
        iny
        bne _lfl
_lfd    lda #0
        sta share
        ldx #0
_ln     lda PF_SCRATCH+100,x
        beq _lne
        cmp #'a'
        bcc _lu
        cmp #'z'+1
        bcs _lu
        and #$DF
_lu     sta PF_SCRATCH,y
        inx
        iny
        bne _ln
_lne    lda #0
        sta PF_SCRATCH,y
        jmp do_show

.endif
row24   lda share               ; ANSI: the question's row: whole row cleared, or only columns 1-57
        bne _rp
        lda #<s_rowf
        ldy #>s_rowf
        jmp api_print
_rp     lda #<s_row
        ldy #>s_row
        jmp api_print

step    iny
        bne _s
        inc $FC
_s      rts

bits    .byte 1, 2, 4, 8, 16, 32, 64, 128
n_dir   .null "ANSI/"                   ; the folders of art/ (api_show takes SUB/NAME, SUB 7 characters at most)
        .null "PETSCII/"
n_list  .null "ANSI.LST"                ; the lists of art/ (n_list+9 is the second: keep "ANSI.LST" 8 characters)
        .null "PETSCII.LST"
s_petexit .byte $93, $0E, 0
s_cls   .text 27, "[2J", 27, "[H", 0
s_pcls  .byte $93, 0
s_miss  .text 25, "n1", "(that picture is not in the folder)", 0
s_nl    .text 25, "n1", 0
.if DEBUG
s_name  .text 25, "c6", "File name (Return: none): ", 25, "cf", 0
.endif
s_row   .text 27, "[0m", 27, "[24;1H"          ; ANSI: the last row, columns 1-57 blanked (the right part of the row stays: a picture may end there)
        .fill 57, 32
        .text 27, "[24;1H", 0
s_rowf  .text 27, "[0m", 27, "[24;1H", 27, "[K", 0
s_was   .text 25, "c6", 0
s_dot   .text ": ", 0
s_more  .text 25, "c6Would you like to see another (", 25, "ca", "Y", 25, "c6", "/", 25, "cb", "n", 25, "c6"
.if DEBUG
        .text "/", 25, "cb", "f", 25, "c6", "/", 25, "cb", "r", 25, "c6"
.endif
        .text ")? ", 25, "cf", 0
s_pmore .text 25, "n1", 25, "c6would you like to see another (", 25, "ca", "y", 25, "c6", "/", 25, "cb", "n", 25, "c6"
.if DEBUG
        .text "/", 25, "cb", "f", 25, "c6", "/", 25, "cb", "r", 25, "c6"
.endif
        .text ")? ", 25, "cf", 0
