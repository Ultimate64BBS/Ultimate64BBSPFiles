; get_handle: the caller's handle (12 characters at most) into HB
get_handle
        jsr api_user
        sta PTR
        sty PTR+1
        ldy #0
_gh1    lda (PTR),y
        sta HB,y
        beq _gh2
        iny
        cpy #12
        bcc _gh1
        lda #0
        sta HB,y
_gh2    rts

