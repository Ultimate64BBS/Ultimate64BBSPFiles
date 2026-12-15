; LASTCALL.ASM - Last Callers for the Ultimate64 BBS (placeholder: it only says that it is under construction).
; Later it will list the last callers of the board. PETSCII callers get the same words in upper case (the board's PETSCII set).
        .enc "none"
        .include "u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input

pf_enter:
        jsr api_term
        cmp #2
        beq _pet
        lda #<s_msg
        ldy #>s_msg
        bne _pr
_pet    lda #<s_msgp
        ldy #>s_msgp
_pr     jsr api_print
        lda #PF_LEAVE
        clc
        rts

pf_input:
        lda #PF_LEAVE
        clc
        rts

s_msg   .null 13, 10, "Last Callers is under construction.", 13, 10
s_msgp  .null 13, "LAST CALLERS IS UNDER CONSTRUCTION.", 13
