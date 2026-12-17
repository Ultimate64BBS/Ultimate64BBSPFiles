; MUSIC.ASM - a test PFile for ANSI music on SyncTERM / CTerm. Sends a few notes with each of the three introducers
; (CSI |, CSI N = BananaCom, CSI M) and can ask the terminal whether it has a MIDI route (APC SyncTERM:Q;midi).
; Keys: B background show (a timer prints a line per second while a song plays), 1 CSI |   2 CSI N (after CSI = 1 M)   3 CSI M (after CSI = 2 M)   4 a short tune   5 note numbers N12 to N83   6 legato and staccato
;       7 tempos   8 foreground (MF): is the text after the notes?   9 background (MB): is the text at once?   D device attributes   V version   Q quit
; (a query's answer is shown as it comes, Return ends it. 2026-12-17 on SyncTERM 1.9, CTerm revision 326: 1 to 4 play, the MIDI query
; APC SyncTERM:Q;midi gets no answer, CSI c answers CSI = 67;84;101;114;109;1;326 c and APC SyncTERM:VER answers SyncTERM 1.9)
; ANSI callers only. A music string is the introducer, the notes (BASIC PLAY syntax) and $0E.
        .enc "none"
        .include "u64bbs.inc"
        * = $E000
        #pf_header pf_enter, pf_input

S_CNT   = PF_STATE+1            ; the background show: the ticks so far (0 = not running)
S_WAIT  = PF_STATE              ; 1: the answer to the MIDI query is on its way: every byte is shown until the final n or a Return

pf_enter:
        jsr api_term
        cmp #1
        beq _ok
        lda #<s_need
        ldy #>s_need
        jsr api_print
        lda #PF_LEAVE
        clc
        rts
_ok     jsr api_caps            ; music only for a CTerm caller whose EP Music is Enabled
        bne _mu
        lda #<s_off
        ldy #>s_off
        jsr api_print
        lda #PF_LEAVE
        clc
        rts
_mu     lda #0
        sta S_WAIT
        lda #1
        jsr api_mode
        lda #<s_menu
        ldy #>s_menu
        jsr api_print
        lda #<s_menu3
        ldy #>s_menu3
        jsr api_print
        lda #<s_menu4
        ldy #>s_menu4
        jsr api_print           ; (the menu is three prints: one event may send about 400 bytes)
        lda #PF_STAY
        clc
        rts

pf_input:
        cpy #$FF                ; a timer event (api_after): A = 0, Y = $FF
        bne _kk
        jmp _tick
_kk     ldx S_WAIT
        bne _echo
        and #$DF                ; upper case
        cmp #'Q'
        beq _quit
        cmp #$11                ; (the digits lose bit 5 too: "1" is $31 and $DF = $11)
        bcc _nk
        ldx #0
_f      cmp keys,x
        beq _k
        inx
        cpx #12
        bne _f
_nk     lda #PF_STAY
        clc
        rts
_k      txa
        asl a
        tax
        pha                     ; (the key's place in the table: a service call may change X)
        lda tab,x
        ldy tab+1,x
        jsr api_print
        pla
        tax
        cpx #18                 ; B (index 9): the background show: a timer prints a line every second while the song plays
        beq _bgs
        cpx #20                 ; D and V (index 10 and 11) are queries: wait for the answer
        bcc _nk
        lda #1
        sta S_WAIT
        bne _nk
_bgs    lda #1
        sta S_CNT
        lda #60
        jsr api_after
        jmp _nk
; a timer event: one line of text per second (1 to 9), then the end
_tick   lda S_CNT
        beq _nk
        cmp #10
        bcs _bgd
        ldx #0
_tc     lda s_tick,x            ; (the line is built in the scratch page: the number is put in)
        sta PF_SCRATCH,x
        beq _tn
        inx
        bne _tc
_tn     lda S_CNT
        ora #'0'
        sta PF_SCRATCH+5
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_print
        inc S_CNT
        lda #60
        jsr api_after
        jmp _nk
_bgd    lda #0
        sta S_CNT
        lda #<s_bgend
        ldy #>s_bgend
        jsr api_print
        lda #<s_menu2
        ldy #>s_menu2
        jsr api_print
        jmp _nk
_quit   lda #<s_bye
        ldy #>s_bye
        jsr api_print
        lda #PF_LEAVE
        clc
        rts
_echo   cmp #13
        beq _end
        cmp #27
        bne _pc
        lda #<s_esc
        ldy #>s_esc
        jsr api_print
        jmp _nk
_pc     cmp #$20
        bcc _nk
        cmp #$7F
        bcs _nk
        sta PF_SCRATCH
        lda #0
        sta PF_SCRATCH+1
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_print
        jmp _nk
_end    lda #0
        sta S_WAIT
        lda #<s_menu2
        ldy #>s_menu2
        jsr api_print
        jmp _nk

keys    .byte $11, $12, $13, $14, $15, $16, $17, $18, $19, 'B', 'D', 'V'     ; "1" to "9" after the and #$DF
tab     .word m_bar, m_bn, m_m, m_tune, m_rng, m_art, m_tmp, m_fg, m_bg, m_show, m_da, m_ver

s_off   .null 13, 10, "Music is off for you: it needs SyncTERM (a CTerm) on ANSI and EP Music set to Enabled.", 13, 10
s_need  .null 13, 10, "MUSIC needs an ANSI terminal (SyncTERM or CTerm).", 13, 10
s_menu  .text 27, "[2J", 27, "[H", "ANSI MUSIC TEST", 13, 10, 13, 10
        .text "1  a scale with CSI | (CTerm's own introducer)", 13, 10
        .text "2  a scale with CSI N (BananaCom), after CSI = 1 M", 13, 10
        .text "3  a scale with CSI M (the original), after CSI = 2 M", 13, 10
        .text "4  a short tune with CSI |", 13, 10
        .byte 0
s_menu3 .text "5  note numbers N12 N36 N60 N71 N72 N83 (the range)", 13, 10
        .text "6  normal, legato, staccato (MN ML MS)", 13, 10
        .text "7  three tempos (T60 T120 T200)", 13, 10
        .text "8  foreground MF: does the text wait for the notes?", 13, 10
        .text "9  background MB: does the text come at once?", 13, 10
        .byte 0
s_menu4 .text "B  background show: a long song, a line of text every second", 13, 10
        .text "D  ask the terminal for its device attributes (CSI c)", 13, 10
        .text "V  ask the terminal for its version (APC SyncTERM:VER)", 13, 10
        .text "Q  quit", 13, 10, 13, 10
        .byte 0
s_menu2 .null 13, 10, "Key: "
s_bye   .null 13, 10, "Bye.", 13, 10
s_esc   .null "<ESC>"
m_bar   .null "playing: CSI |", 13, 10, 27, "[|MFT120O4L8CDEFGAB>C", $0E
m_bn    .null "playing: CSI = 1 M, then CSI N", 13, 10, 27, "[=1M", 27, "[NMFT120O4L8CDEFGAB>C", $0E
m_m     .null "playing: CSI = 2 M, then CSI M", 13, 10, 27, "[=2M", 27, "[MMFT120O4L8CDEFGAB>C", $0E
m_tune  .null "playing: a tune, CSI |", 13, 10, 27, "[|MBT140O4L8CCGGAAL4GL8FFEEDDL4C", $0E
m_rng   .null "playing: N12 N36 N60 N71 N72 N83 (rising; the last two may be silent on an older terminal)", 13, 10, 27, "[|MFT120L8N12N36N60N71N72N83", $0E
m_art   .null "playing: normal, legato, staccato", 13, 10, 27, "[|MFT120O4L8MNCDEC MLCDEC MSCDEC", $0E
m_tmp   .null "playing: T60, T120, T200", 13, 10, 27, "[|MFO4L8T60CDEC T120CDEC T200CDEC", $0E
m_fg    .null "foreground (MF): the line below should appear after the notes", 13, 10, 27, "[|MFT120O4L8CDEFGAB>C", $0E, "TEXT AFTER THE NOTES", 13, 10
m_bg    .null "background (MB): the line below should appear at once", 13, 10, 27, "[|MBT120O4L8CDEFGAB>C", $0E, "TEXT AT ONCE", 13, 10
m_show  .null "background show: a song of about 12 seconds (MB); a line of text should appear every second while it plays", 13, 10, 13, 10, 27, "[|MBT120O4L4CCGGAAG2FFEEDDC2 GGFFEEDC2", $0E
s_tick  .null "tick ?  text keeps coming while the song plays", 13, 10
s_bgend .null 13, 10, "end of the show: the song should be finishing about now", 13, 10
m_da    .null "asking... (answer, then Return)", 13, 10, 27, "[c"
m_ver   .null "asking... (answer, then Return)", 13, 10, 27, "_SyncTERM:VER", 27, "\"
