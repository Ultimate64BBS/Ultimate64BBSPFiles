; can_u: may the caller use previous funds? C=1: yes (not used yet this game, more than $300 won before, less than $300 of round cash)
can_u   lda ST_USED
        bne _no
        lda ST_TOTAL3
        bne _t1
        lda ST_TOTAL+1
        cmp #2
        bcs _t1
        cmp #1
        bne _no
        lda ST_TOTAL
        cmp #45
        bcc _no
_t1     lda ST_CASH+1
        cmp #2
        bcs _no
        cmp #1
        bne _yes
        lda ST_CASH
        cmp #44
        bcs _no
_yes    sec
        rts
_no     clc
        rts
