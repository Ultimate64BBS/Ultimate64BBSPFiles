; WOF.ASM - Wheel of Fortune, a PFile for the Ultimate64 BBS. Phase 2: the ASCII playable core.
;   python sdk/pfbuild.py <Ultimate64BBS>/... (see the README) or:
;   64tass -b -C -B -I <Ultimate64BBS>/sdk -o WOF.PF WOF.ASM
;
; One shared puzzle at a time (store record 0, shared by all callers), a shard of puzzles per file
; P000.TXT .. P082.TXT (from puzconv.py, shipped in this PFile's folder). Per caller (PF_STATE): round cash,
; phase, last spin value, total won, the input line and a copy of the current puzzle line.
;
; Commands: S spin (phase 0)  A..Z guess a consonant (phase 1, after a spin)
;           B A buy a vowel for $250 (phase 0)   G guess the puzzle   Q quit
; Phases: 0 = spin next, 1 = a spin is on, guess a consonant.
;
; Store record 0 (32 bytes): [0] used, [1] shard, [2] line, [3..6] letters called (A = bit 0 of byte 3).
; State layout: see the ST_ constants below. PF_SCRATCH is used for the file name and the store copy only.
        .include "WOFDEF.INC"

        * = $E000
        #pf_header pf_enter, pf_input

; ---------------------------------------------------------------- events

pf_enter
        lda #1                  ; muffle online messages and mail notices while playing (the board restores the caller's setting on exit)
        jsr api_muf
        jsr set_term
        lda ST_BRD
        bne _nt
        jsr api_origin          ; text callers go straight into the game, but not when the WELCOME screen started this
        beq start_game
        clc
        lda #PF_LEAVE
        rts
_nt     jsr api_origin
        bne welcome_enter       ; started by the WELCOME screen: the splash and one question
        jsr load_game           ; the ANSI board first shows the status page of the original Loader
        bcs _err
        lda ST_BRD
        cmp #2
        beq _pet
        lda #<s_cls
        ldy #>s_cls
        jsr api_print
        lda #6                  ; part 6, function 0: the status page
        ldx #0
        beq _go
_pet    lda #5                  ; the PETSCII board: part 5, function 2 (it clears the screen itself)
        ldx #2
_go     ldy #0
        jsr api_part
        lda #4
        sta ST_KEYS
        lda #1
        jsr api_mode
        clc
        lda #PF_STAY
        rts
_err    sec
        lda #PF_LEAVE
        rts

; welcome_enter: WELCOME.ANS (the splash, from this folder; a line of text when there is none), then one question
welcome_enter
        lda #<s_cls
        ldy #>s_cls
        ldx ST_BRD
        cpx #2
        bne _wc
        lda #<s_exit40          ; PETSCII: a clean screen in the mixed case set (the game switches to capitals when it starts)
        ldy #>s_exit40
_wc     jsr api_print
        lda #<s_wname
        ldy #>s_wname
        jsr api_show
        bcs _wt
        lda #6                  ; part 6, function 1: the last bonus puzzle into WP of the last bonus puzzle over the teaser art
        ldx #1
        ldy #0
        jsr api_part
        lda #3                  ; part 3, function 7: draw the tiles
        ldx #7
        ldy #0
        jsr api_part
        jmp _ask
_wt     lda #<s_wtitle
        ldy #>s_wtitle
        jsr api_mci
_ask    lda #<s_wask
        ldy #>s_wask
        jsr api_mci
        lda #11
        sta ST_KEYS
        lda #1
        jsr api_mode
        clc
        lda #PF_STAY
        rts

; welcome_key: A = the key of "Want to PLAY Wheel of Fortune right now? [No]": Y plays, N or Enter leaves quietly
welcome_key
        cmp #'Y'
        beq _y
        cmp #'y'
        beq _y
        cmp #'N'
        beq _n
        cmp #'n'
        beq _n
        cmp #13
        beq _n
        clc
        lda #PF_STAY
        rts
_n      lda #0
        sta ST_KEYS
        jsr api_mode
        clc
        lda #PF_LEAVE
        rts
_y      jsr load_game
        bcs _e
        lda #'Y'
        jmp play_key
_e      sec
        lda #PF_LEAVE
        rts

; play_key: A = the key of "Play Wheel of Fortune Now? (y/N)"
play_key
        cmp #13
        beq _pn                 ; Enter: No (the default, here and after "Load anyways? (y/N)")
        cmp #'Y'
        beq _py
        cmp #'y'
        beq _py
        cmp #'N'
        beq _pn
        cmp #'n'
        beq _pn
        clc
        lda #PF_STAY
        rts
_pn     jsr api_origin          ; only WELCOME gets the message: a caller who asked for WOF just leaves
        bne _pm
        clc
        lda #PF_LEAVE
        rts
_pm     lda #10                 ; the answer was No: the message, then any key leaves (key_event, 10)
        sta ST_KEYS
        jsr api_flush           ; eat the keys typed ahead, so none of them answers Press any key
        lda #<s_later
        ldy #>s_later
        jsr api_mci
        clc
        lda #PF_STAY
        rts
_py     lda #3                  ; this caller's totals, then the main menu
        ldx #2
        ldy #0
        jsr api_part
        jmp show_menu

; show_menu: the main menu box and its prompt; the next key goes to menu_key
show_menu
        lda #0                  ; no game: others may come in
        jsr api_door
        lda #1
        ldx #2
        ldy #0
        jsr api_part            ; part 1, function 2: the box
        lda #4
        ldx #0
        jsr api_part            ; part 4, function 0: the last player and the prompt
        lda #5
        sta ST_KEYS
        lda #2                  ; single keys that do not wait for a timer (the menu theme runs on timers)
        jsr api_mode
        clc
        lda #PF_STAY
        rts

; menu_key: A = a key of the main menu. Enter draws it again, P plays, Q quits, the rest is part 4's
menu_key
        jsr upkey
        cmp #13                 ; Enter draws the menu again
        beq show_menu
        cmp #'P'
        bne _mk1
        lda #2                  ; claim the door: C=1 when another caller has a game running
        jsr api_door
        bcs _mkb
        lda #0
        sta ST_KEYS
        sta ST_TH               ; the theme stops sending
        jsr api_mode
        jmp start_game
_mkb    lda #4                  ; part 4, function 6: "another caller is playing", then the prompt again
        ldx #6
        jsr api_part
        jmp _mkx
_mk1    cmp #'Q'
        bne _mk2
        lda #6                  ; part 6, function 8: the PETSCII board's question (a blank line, centred); A = 1: say it here
        ldx #8
        jsr api_part
        cmp #1
        bne _mkq
        lda #<s_quit
        ldy #>s_quit
        jsr say_box             ; (lower case for the PETSCII board's upper case set)
_mkq    lda #6
        sta ST_KEYS
        jmp _mkx
_mk2    tay
        lda #4
        ldx #2
        jsr api_part
        cmp #2
        beq show_menu
        cmp #3                  ; 3: not a menu key, the theme plays on
        beq _mkx
        ldx #0
        stx ST_TH               ; a valid command: no more of the theme is sent
        cmp #1
        bne _mkx
        lda #7                  ; the instructions: a key for each page
        sta ST_KEYS
_mkx    clc
        lda #PF_STAY
        rts

; quit_key: A = the key of "really quit?"
quit_key
        jsr upkey
        cmp #13
        beq _qy
        cmp #'Y'
        beq _qy
        cmp #'N'
        bne _qx
        lda #0
        sta ST_KEYS
        jsr api_mode
        lda #<s_no
        ldy #>s_no
        jsr api_mci
        jmp show_menu
_qy     lda #0
        sta ST_KEYS
        jsr api_mode
        lda #<s_cls            ; the blue frame colours off and a clean screen for the area list
        ldy #>s_cls
        ldx ST_BRD
        cpx #2
        bne _qz
        lda #<s_exit40         ; PETSCII: a clean screen in the mixed case set
        ldy #>s_exit40
_qz     jsr api_print
        clc
        lda #PF_LEAVE
        rts
_qx     clc
        lda #PF_STAY
        rts

; doc_key: A = a key while the instructions are shown: Q ends them, any other key is the next page
doc_key jsr upkey
        cmp #'Q'
        bne _dk1
        lda #4
        ldx #1
        ldy #0
        jsr api_part
        lda #5
        sta ST_KEYS
        clc
        lda #PF_STAY
        rts
_dk1    lda #4
        ldx #3
        ldy #0
        jsr api_part
        cmp #1
        beq _dk2
        lda #5
        sta ST_KEYS
_dk2    clc
        lda #PF_STAY
        rts

upkey   cmp #'a'
        bcc _uk
        cmp #'z'+1
        bcs _uk
        and #$DF
_uk     rts

start_game
        lda #1                  ; part 1, function 4: the bouncer (the last player waits)
        ldx #4
        ldy #0
        jsr api_part
        bcc _sg0
        clc                     ; (it showed its message: a key leads back to the menu)
        lda #PF_STAY
        rts
_sg0    lda #1                  ; a game is running: the door is shut for others (show_menu opens it)
        jsr api_door
        lda ST_BRD
        beq _txt
        cmp #2
        bne _ansi
        lda #<s_cls40           ; the PETSCII board: clear the screen; the frame (GAME.P40) comes after the game is loaded,
        ldy #>s_cls40           ; so the frame and what is on it arrive together
        jsr api_print
        jmp _ent
_ansi   lda #<s_cls             ; the board: clear the screen, the frame (GAME.ANS), then what is on it
        ldy #>s_cls
        jsr api_print
        lda #<s_game
        ldy #>s_game
        jsr api_show
        jmp _ent
_txt    lda #<s_title
        ldy #>s_title
        jsr say
_ent    lda #0
        sta ST_USED
        jsr load_game
        bcs _err
        lda #3                  ; part 3: this caller's totals, then the caller is the last player
        ldx #2
        ldy #0
        jsr api_part
        lda #3
        ldx #3
        ldy #0
        jsr api_part
        lda ST_BRD
        cmp #2
        bne _nf
        lda #<s_game
        ldy #>s_game
        jsr api_show
_nf     jsr show_board
        lda ST_BRD
        cmp #1
        bne _nb
        lda #1                  ; part 1, function 1: the message the new board starts with
        ldx #1
        ldy #0
        jsr api_part
_nb     jsr to_game
        clc
        lda #PF_STAY
        rts
_err
        jsr newturn
        lda #<s_nopuz
        ldy #>s_nopuz
        jsr say
        sec
        lda #PF_LEAVE
        rts

pf_input
        cpy #$FF                ; a timer event (api_after): the next step of the tile reveal
        bne _nt
        cmp #0
        bne _nt
        lda ST_SW               ; the wedges turn: the next step of them
        beq _nt1
        lda ST_BRD
        cmp #2
        beq _nt1w
        lda #2
        ldx #7
        bne _nt1x
_nt1w   lda #4                  ; the PETSCII board: part 4, function 5
        ldx #5
_nt1x   ldy #0
        jsr api_part
        cmp #1
        bne _nt2
        jmp spin_done           ; they stopped and blinked: the result of the spin
_nt1    lda ST_REV              ; (a step only while a reveal is running)
        beq _nt3
        lda ST_BRD
        cmp #2
        beq _nt1r
        lda #1
        ldx #3
        bne _nt1y
_nt1r   lda #3                  ; the PETSCII board: part 3, function 10
        ldx #10
_nt1y   ldy #0
        jsr api_part
_nt2     clc
        lda #PF_STAY
        rts
_nt3    lda ST_TH               ; the menu theme: the next chunk (WOF1 function 5)
        beq _nt2
        lda #1
        ldx #5
        ldy #0
        jsr api_part
        jmp _nt2
_nt     ldx ST_KEYS             ; typing an answer: A = one key
        beq _line
        cmp #10                 ; the LF or NUL that telnet sends after the CR of an Enter is not a key (the board hands a PFile every byte)
        beq _nt2
        cmp #0
        beq _nt2
        jmp key_event
_line
        jsr copy_line           ; A/Y = the line; copied first, the service calls may change it
        lda ST_LINE
        cmp #'Q'
        bne run_line
        lda ST_LINE+1
        bne run_line
        lda ST_PHASE            ; after a spin Q is a consonant, not Quit
        bne run_line
        lda ST_BRD
        beq _leave
        jsr turn_save
        jmp show_menu           ; the boards: Q goes back to the main menu
_leave  clc
        lda #PF_LEAVE
        rts
run_line
        jsr newturn             ; the board does not echo the Enter: a new line (the ANSI board: a clear message box)
        jsr load_game
        bcs _err
        jsr dispatch
        jsr save_rec
        lda ST_SW
        bne _stay               ; the wedges turn: the board comes when they have stopped (spin_done)
        lda ST_KEYS
        beq _sb
        cmp #8
        bne _stay               ; waiting for the answer: no board yet
_sb        jsr show_board
_stay   clc
        lda #PF_STAY
        rts

_err
        sec
        lda #PF_LEAVE
        rts

; end_turn: a wrong guess, Lose a Turn or Bankrupt (ST_PHASE 2) without a free spin to save it: the round cash and the free
; spins are kept for the next turn, and the caller goes back to the menu on a key. turn_save: part 3, function 5.
end_turn
        jsr turn_save
        lda ST_BRD
        cmp #2
        beq _e2
        lda #<s_turn
        ldy #>s_turn
        jsr say
        lda ST_BRD
        beq _et
_e2     lda #12
        sta ST_KEYS
        lda #1
        jmp api_mode
_et     rts

turn_save
        lda #0
        sta ST_MSG
        lda #3
        ldx #5
        ldy #0
        jmp api_part

; spin_done: the wedges stopped (a timer event): as a line that spun the wheel, the result and then the board
spin_done
        jsr load_game
        bcs _sdx
        ldx #0
        jsr rules               ; part 2, function 0: ST_SW = 255 gives the result of the spot that was picked
        jsr save_rec
        lda ST_KEYS
        beq _sd1
        cmp #8
        bne _sdx                ; waiting for an answer: no board yet
_sd1    jsr show_board
_sdx    clc
        lda #PF_STAY
        rts

; ---------------------------------------------------------------- commands

; to_game: the ANSI board takes its commands key by key (ST_KEYS 8), the others by lines
to_game lda ST_BRD
        beq _tg
        lda #8
        sta ST_KEYS
        lda #1
        jmp api_mode
_tg     lda #0
        sta ST_KEYS
        jmp api_mode

; game_key: A = a key of the ANSI board. S, B, G, Q need no Enter: the key is completed to the word and runs;
; after a spin every letter is a consonant (no Enter either)
game_key
        jsr upkey
        cmp #'A'
        bcc _gx
        cmp #'Z'+1
        bcs _gx
        sta ST_LINE
        lda #0
        sta ST_LINE+1
        lda ST_PHASE
        beq _gp
        lda ST_BRD
        cmp #2
        beq _gcn                ; (no echo on the PETSCII board)
        lda ST_LINE
        jsr api_putc            ; a consonant: the letter itself
_gcn    jmp run_line
_gp
        lda ST_LINE
        ldx #0
        cmp #'S'
        beq _gw
        ldx #1
        cmp #'B'
        beq _gw
        ldx #2
        cmp #'G'
        beq _gw
        ldx #3
        cmp #'Q'
        beq _gw
        ldx #4
        cmp #'U'
        bne _gx
_gw     stx ST_T1
        lda ST_BRD
        cmp #2
        beq _gnq                ; (the PETSCII board has no room for the echo behind the prompt)
        lda ST_LINE
        jsr api_putc            ; the key itself
        ldx ST_T1
        lda gw_lo,x
        ldy gw_hi,x
        jsr api_print           ; the word, completed
_gnq    lda ST_LINE
        cmp #'Q'
        bne _gc
        jsr turn_save
        jmp show_menu
_gc     jmp run_line
_gx     clc
        lda #PF_STAY
        rts

gw_lo   .byte <w_spin, <w_buy, <w_guess, <w_quit, <w_use
gw_hi   .byte >w_spin, >w_buy, >w_guess, >w_quit, >w_use
w_use   .text "SE FUNDS", 0
w_spin  .text "PIN", 0
w_buy   .text "UY", 0
w_guess .text "UESS", 0
w_quit  .text "UIT", 0

dispatch
        lda ST_LINE
        bne _d1
        rts                     ; an empty line: just show the board
_d1
        lda ST_LINE+1
        bne _multi
        lda ST_LINE             ; one character
        cmp #'A'
        bcc _other
        cmp #'Z'+1
        bcs _other
        ldx ST_PHASE
        bne _cons               ; phase 1: any letter is a consonant guess
        cmp #'S'
        beq _spin
        cmp #'G'
        beq _guess              ; G: guess the puzzle (in phase 1 it is a consonant)
        cmp #'U'
        beq _usef               ; U: use previous funds
        cmp #'B'
        beq _buy                ; B: buy a vowel, asks which one
        lda #<s_huh
        ldy #>s_huh
        jmp say
_usef   ldx #6
        jsr rules
        lda #3
        ldx #5
        ldy #0
        jmp api_part            ; the player's total is saved
_cons   jmp do_consonant
_guess  ldx #5                  ; $100 needed (or one spin)
        jsr rules
        bcs _gno
        jmp ask_answer
_gno    rts
_buy    jmp ask_vowel
_spin   jmp do_spin
_other
        lda #<s_huh
        ldy #>s_huh
        jmp say
_multi
        lda ST_LINE
        cmp #'B'                ; B A buys a vowel
        bne _m3
        jmp do_vowel
_m3
        lda #<s_huh
        ldy #>s_huh
        jmp say

; the rules are in part 2 (WOF2.ASM): X = the function, Y = a byte. A solved puzzle brings the next one.
rules   lda #2
        jsr api_part
        bcs _rx
        cmp #2
        bne _rj
        jmp ask_answer          ; JACKPOT: the puzzle must be guessed
_rj     lda ST_WON
        beq _rx
        lda #3                  ; part 3, function 1: the win goes into the records
        ldx #1
        ldy #0
        jsr api_part
        lda #0
        sta ST_WON
        sta ST_CASH
        sta ST_CASH+1
        sta ST_PHASE
        sta ST_SPOT
        sta ST_FVS
        jsr pick_new
        bcs _rn
        jsr new_rec
        jsr load_cache
        bcs _rn
        lda ST_BRD              ; the winner may play the bonus round (not on the text board)
        beq _rx
        jmp bonus_start
_rn     lda #<s_nopuz
        ldy #>s_nopuz
        jsr say
_rx     rts

; new_rec: a new puzzle was picked: part 3 counts it and may make it a jackpot game
new_rec lda #3
        ldx #4
        ldy #0
        jmp api_part

; bonus_start: the offer of the bonus round (part 5, function 0); the keys go to bonus_key until it is over
bonus_start
        lda #9
        sta ST_KEYS
        lda #1
        jsr api_mode
        lda #5
        ldx #0
        ldy #0
        jmp api_part

; bonus_key: A = a key during the bonus round
bonus_key
        tay
        lda #5
        ldx #1
        jsr api_part
        cmp #1
        bne _bk
        lda #0
        sta ST_BON
        lda ST_BRD              ; (the PETSCII menu clears the screen itself)
        cmp #2
        beq _bk9
        lda #<s_cls
        ldy #>s_cls
        jsr api_print
_bk9    jmp show_menu
_bk     clc
        lda #PF_STAY
        rts

do_spin ldx #0
        jmp rules
do_consonant
        ldx #1
        jmp rules
do_vowel
        ldx #2
        jmp rules
do_solve
        ldx #1                  ; just "*": the answer comes key by key
_s1     lda ST_LINE,x
        cmp #' '
        bne _s2
        inx
        jmp _s1
_s2     cmp #0
        bne _s2a
        jmp ask_answer
_s2a    ldx #3
        jmp rules

; ask_answer: "*" alone. The board's line editor holds 16 characters, a puzzle can have 50, so the answer is typed
; key by key (api_mode 1) into ST_LINE+1 on, and key_event sends it to do_solve when Enter comes.
ask_answer
        lda ST_BRD
        beq _aa
        cmp #2
        bne _aa1
        lda #3                  ; the PETSCII board: the box shows "ANSWER (ESC CANCELS):", the answer is typed from row 22
        ldx #9
        ldy #2
        jsr api_part
        jmp _aa2
_aa1    lda #<s_r22             ; the ANSI board: the answer is typed on the line under the prompt
        ldy #>s_r22
        jsr api_print
_aa     lda #<s_ask
        ldy #>s_ask
        jsr say
_aa2    lda #1
        sta ST_KEYS
        lda #0
        sta ST_KLEN
        sta ST_LINE+1
        lda #1
        jmp api_mode

; ask_vowel: "B" alone: which vowel? One key (api_mode 1), handled by vowel_key.
ask_vowel
        lda ST_PHASE
        beq _av
        lda #<s_vfirst
        ldy #>s_vfirst
        jmp say
_av     lda #<s_askv
        ldy #>s_askv
        jsr say
        lda #2
        sta ST_KEYS
        lda #1
        jmp api_mode

; vowel_key: A = the key; a vowel buys it (as "B x"), Esc cancels, anything else is ignored
vowel_key
        cmp #27
        beq _vcancel
        cmp #$C1                ; PETSCII shifted letters
        bcc _v1
        cmp #$DB
        bcs _v1
        sec
        sbc #$80
        jmp _v2
_v1     cmp #$61
        bcc _v2
        cmp #$7B
        bcs _v2
        sec
        sbc #$20
_v2     jsr is_vowel
        bcc _vignore
        sta ST_LINE+2
        lda #'B'
        sta ST_LINE
        lda #' '
        sta ST_LINE+1
        lda #0
        sta ST_LINE+3
        lda ST_LINE+2
        jsr api_putc
        jsr to_game             ; back to the commands
        jsr newturn
        jsr load_game
        bcs _verr
        jsr do_vowel
        jsr save_rec
        jsr show_board
_vignore
        clc
        lda #PF_STAY
        rts
_vcancel
        jsr to_game
        jsr newturn
        jsr load_game
        bcs _verr
        jsr show_board
        clc
        lda #PF_STAY
        rts
_verr   sec
        lda #PF_LEAVE
        rts

; spin_key: A = the key of the free spin question: Y or Enter uses a free spin, N does not (part 2, function 4)
spin_key
        cmp #13
        beq _sy
        cmp #'Y'
        beq _sy
        cmp #'y'
        beq _sy
        ldy #0
        cmp #'N'
        beq _sk
        cmp #'n'
        bne _sx
        beq _sk
_sy     ldy #1
_sk     tya
        pha
        jsr to_game
        jsr newturn
        jsr load_game
        pla
        tay
        bcs _serr
        ldx #4
        jsr rules               ; (Y = yes or no)
        jsr save_rec
        jsr show_board
_sx     clc
        lda #PF_STAY
        rts
_serr   sec
        lda #PF_LEAVE
        rts

; any_key: a key after the "maybe later" message: leave the door
any_key lda #0
        sta ST_KEYS
        jsr api_mode
        clc
        lda #PF_LEAVE
        rts

; key_event: A = one key of the answer (the caller's raw byte: ASCII, or PETSCII from a C64)
key_event
        ldx ST_KEYS
        cpx #10
        beq any_key             ; 10: Press any key to continue (after No)
        cpx #11
        beq welcome_key         ; 11: the question after the WELCOME splash
        cpx #13
        beq start_game          ; 13: the bouncer let the caller in: a key starts the game
        cpx #12
        beq show_menu           ; 12: the turn is over, a key goes back to the menu
        cpx #9
        beq bonus_key           ; 9: the bonus round
        cpx #8
        beq game_key            ; 8: the commands of the ANSI board, one key each
        cpx #2
        beq vowel_key           ; 2: waiting for the vowel to buy
        cpx #3
        beq spin_key            ; 3: the free spin question
        cpx #4
        beq play_key            ; 4: Play Wheel of Fortune now?
        cpx #5
        beq menu_key            ; 5: the main menu
        cpx #6
        beq quit_key            ; 6: really quit?
        cpx #7
        beq doc_key             ; 7: the instructions
        cmp #13
        beq _kdone
        cmp #27
        beq _kcancel
        cmp #8
        beq _kbs
        cmp #$7F
        beq _kbs
        cmp #$14
        beq _kbs
        sta ST_LTR              ; the byte as it came, for the echo
        cmp #$C1                ; PETSCII shifted letters $C1-$DA
        bcc _k2
        cmp #$DB
        bcs _k2
        sec
        sbc #$80
        jmp _k3
_k2     cmp #$61                ; a-z
        bcc _k3
        cmp #$7B
        bcs _k3
        sec
        sbc #$20
_k3     cmp #$20                ; only ' ' to '_' (letters, digits and the punctuation of the puzzles)
        bcc _kx
        cmp #$60
        bcs _kx
        ldx ST_KLEN
        cpx #53
        bcs _kx                 ; the line is full
        sta ST_LINE+1,x
        inx
        stx ST_KLEN
        lda #0
        sta ST_LINE+1,x
        lda ST_LINE,x           ; the echo is the capital
        jsr api_putc
_kx     clc
        lda #PF_STAY
        rts
_kbs    ldx ST_KLEN
        beq _kx
        dex
        stx ST_KLEN
        lda #0
        sta ST_LINE+1,x
        jsr api_term            ; A = 0 ASCII, 1 ANSI, 2 PETSCII
        cmp #2
        beq _kbp
        lda #<s_bs
        ldy #>s_bs
        jsr api_print
        jmp _kx
_kbp    lda #$14
        jsr api_putc
        jmp _kx
_kcancel
        lda #0
        sta ST_LINE+1
        sta ST_KLEN
_kdone  jsr to_game
        jsr newturn
        jsr load_game           ; the shared game, as it is now
        bcs _kerr
        lda ST_LINE+1
        bne _ksolve
        lda #0
        sta ST_JPTRY
        lda #<s_noans
        ldy #>s_noans
        jsr say
        jmp _kshow
_ksolve lda #'*'
        sta ST_LINE
        jsr do_solve
        jsr save_rec
_kshow  jsr show_board
        clc
        lda #PF_STAY
        rts
_kerr   sec
        lda #PF_LEAVE
        rts

; ---------------------------------------------------------------- the game record

; load_game: the record into ST_REC and the puzzle into ST_CACHE. C=1: no puzzles at all.
load_game
        lda #0
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_get
        bcs _lg_new
        lda SC_STORE
        bne _lg_have
_lg_new
        jsr pick_new
        bcs _lg_err
        jsr new_rec
        jsr save_rec
        jmp _lg_cache
_lg_have
        ldx #31
_lg_cp  lda SC_STORE,x
        sta ST_REC,x
        dex
        bpl _lg_cp
_lg_cache
        jsr load_cache
        rts
_lg_err
        sec
        rts

; save_rec: ST_REC back into the store (record 0)
save_rec
        ldx #31
_sv     lda ST_REC,x
        sta SC_STORE,x
        dex
        bpl _sv
        lda #0
        ldx #<SC_STORE
        ldy #>SC_STORE
        jsr api_store_put
        rts

; pick_new: a random shard and line into ST_REC, letters cleared. C=1 no puzzle could be read.
pick_new
        ldx #31
        lda #0
_pz     sta ST_REC,x
        dex
        bpl _pz
        jsr api_rand
_pn1    cmp #SHARDS
        bcc _pn2
        sbc #SHARDS
        jmp _pn1
_pn2    sta ST_REC+1
        jsr shard_name
        jsr api_read_own
        bcs _pnerr
        sta PTR
        sty PTR+1
        jsr count_lines         ; A = the number of lines in this shard
        beq _pnerr
        sta ST_COUNT
        jsr api_rand
_pn3    cmp ST_COUNT
        bcc _pn4
        sbc ST_COUNT
        jmp _pn3
_pn4    sta ST_REC+2
        lda #1
        sta ST_REC
        jsr api_rand            ; the cash letter of the puzzle and its amount ($1000 to $2000)
_pn5    cmp #26
        bcc _pn6
        sbc #26
        jmp _pn5
_pn6    clc
        adc #'A'
        sta R_CL
        jsr api_rand
_pn7    cmp #11
        bcc _pn8
        sbc #11
        jmp _pn7
_pn8    tax
        lda #<1000
        sta R_CA
        lda #>1000
        sta R_CA+1
_pn9    cpx #0
        beq _pna
        lda R_CA
        clc
        adc #100
        sta R_CA
        bcc _pnb
        inc R_CA+1
_pnb    dex
        jmp _pn9
_pna    clc
        rts
_pnerr  sec
        rts

; load_cache: the line ST_REC+2 of shard ST_REC+1 into ST_CACHE. C=1 if the shard is not there.
load_cache
        jsr shard_name
        jsr api_read_own
        bcs _lcerr
        sta PTR
        sty PTR+1
        ldx ST_REC+2
        beq _lcopy
_lskip  jsr next_line
        dex
        bne _lskip
_lcopy  ldy #0
_lc1    lda (PTR),y
        beq _lcend
        cmp #13
        beq _lcend
        sta ST_CACHE,y
        iny
        cpy #79
        bne _lc1
_lcend  lda #0
        sta ST_CACHE,y
        clc
        rts
_lcerr  sec
        rts

; next_line: PTR moves past the next CR (or to the zero at the end)
next_line
_nx     ldy #0
        lda (PTR),y
        beq _nxe
        inc PTR
        bne _nx2
        inc PTR+1
_nx2    cmp #13
        bne _nx
_nxe    rts

; count_lines: A = the number of CRs from PTR to the zero at the end
count_lines
        ldy #0
        ldx #0
_cl     lda (PTR),y
        beq _cle
        cmp #13
        bne _cn
        inx
_cn     iny
        bne _cl
        inc PTR+1
        jmp _cl
_cle    txa
        rts

; shard_name: PF_SCRATCH = "P0tt.TXT" for the shard in ST_REC+1 (0..82)
shard_name
        lda ST_REC+1
        ldx #0
_sn1    cmp #10
        bcc _sn2
        sbc #10
        inx
        jmp _sn1
_sn2    ora #'0'
        sta PF_SCRATCH+3
        txa
        ora #'0'
        sta PF_SCRATCH+2
        lda #'P'
        sta PF_SCRATCH
        lda #'0'
        sta PF_SCRATCH+1
        lda #'.'
        sta PF_SCRATCH+4
        lda #'T'
        sta PF_SCRATCH+5
        lda #'X'
        sta PF_SCRATCH+6
        lda #'T'
        sta PF_SCRATCH+7
        lda #0
        sta PF_SCRATCH+8
        rts

; ---------------------------------------------------------------- letters

; is_vowel: A = a letter. C=1 for A E I O U
is_vowel
        cmp #'A'
        beq _yes
        cmp #'E'
        beq _yes
        cmp #'I'
        beq _yes
        cmp #'O'
        beq _yes
        cmp #'U'
        beq _yes
        clc
        rts
_yes    sec
        rts

; letter_called: A = a letter. C=1 when it has been called already. Keeps X and Y.
letter_called
        sta ST_IDX              ; (the letter first: txa below overwrites A)
        txa
        pha
        tya
        pha
        lda ST_IDX
        sec
        sbc #'A'
        sta ST_IDX
        lsr
        lsr
        lsr
        tax
        lda ST_REC+3,x
        sta ST_TMPM
        lda ST_IDX
        and #7
        tay
        lda ST_TMPM
_lc1b   cpy #0
        beq _lc2b
        lsr
        dey
        bne _lc1b
_lc2b   and #1
        cmp #1
        pla
        tay
        pla
        tax
        rts

; mask_char: A = a character of the puzzle; a letter not called yet shows as _
mask_char
        cmp #'A'
        bcc _mk
        cmp #'Z'+1
        bcs _mk
        pha
        jsr letter_called
        pla
        bcs _mk
        lda #'*'                ; not '_': PETSCII shows that as a left arrow
_mk     rts

; ---------------------------------------------------------------- the screen

say     ldx ST_BRD
        bne say_box
        jsr api_mci
        rts

; say_box: say for the ANSI board: the message goes in the box of the board, so the new line at its end is left out
say_box
        sta PTR
        sty PTR+1
        ldy #0
_sb1    lda (PTR),y
        sta PF_SCRATCH,y
        beq _sb2
        iny
        cpy #100
        bcc _sb1
        lda #0
        sta PF_SCRATCH,y
_sb2    tya                     ; (the PETSCII board plays in the mixed case set: the message goes out as it is written)
        cpy #3
        bcc _sb3
        lda PF_SCRATCH-3,y
        cmp #25
        bne _sb3
        lda PF_SCRATCH-2,y
        cmp #'n'
        bne _sb3
        lda PF_SCRATCH-1,y
        cmp #'1'
        bne _sb3
        lda #0
        sta PF_SCRATCH-3,y
_sb3    lda PF_SCRATCH
        beq _sb4                ; nothing left: it was a new line
        lda #<PF_SCRATCH
        ldy #>PF_SCRATCH
        jsr api_mci
_sb4    rts

; newturn: the Enter of a command was seen: the next message starts on a new line, or in the ANSI board a clear box
newturn
        lda ST_BRD
        beq _nt
        cmp #2
        bne _ntA
        lda #3                  ; the PETSCII board: the message box (rows 21-23) is cleared
        ldx #9
        ldy #0
        jmp api_part
_ntA    lda #<s_box
        ldy #>s_box
        jsr api_print           ; two short writes: a long one came out garbled on the real board
        lda #<s_box2
        ldy #>s_box2
        jmp api_print
_nt     lda #<s_nl
        ldy #>s_nl
        jmp say

; set_term: ST_TERM, ST_WIDE and ST_BRD for this caller
set_term
        jsr api_term
        sta ST_TERM
        ldy #0
        cpx #60                 ; the board stores 79 for an 80-column caller, 39 for 40
        bcc _nw
        iny
_nw     sty ST_WIDE
        lda #0
        sta ST_BRD
        lda ST_TERM
        cmp #1
        bne _st2
        lda ST_WIDE
        sta ST_BRD
_stx    rts
_st2    cmp #2                  ; PETSCII: the PETSCII board (80 columns: the same board, 20 columns to the right, GAME.P80)
        bne _stx
        lda #2
        sta ST_BRD
        rts

; copy_line: A/Y = the line (zero ended), upper case, into ST_LINE (47 characters at most)
copy_line
        sta PTR
        sty PTR+1
        ldy #0
_cl2    lda (PTR),y
        beq _clend
        cmp #'a'
        bcc _clu
        cmp #'z'+1
        bcs _clu
        and #$DF
_clu    sta ST_LINE,y
        iny
        cpy #55
        bne _cl2
_clend  lda #0
        sta ST_LINE,y
        rts

; app_str: AY = a zero ended string, appended to SC_BUF at X
app_str
        sta PTR
        sty PTR+1
        ldy #0
_as     lda (PTR),y
        beq _ase
        sta SC_BUF,x
        inx
        iny
        bne _as
_ase    rts

; put_col: A = a colour digit ('0'-'9', 'A'-'F'), appended at X as ^Y C n (not for ASCII callers)
put_col
        ldy ST_TERM
        beq _pc
        pha
        lda #25
        sta SC_BUF,x
        inx
        lda #'C'
        sta SC_BUF,x
        inx
        pla
        sta SC_BUF,x
        inx
_pc     rts

; show_rows: the puzzle, wrapped at word breaks into rows of ROWMAX characters. A letter not called yet is a '*' in
; yellow, called letters are bright white; 80 column callers get a gap between the tiles.
show_rows
        ldy #0
_f      lda ST_CACHE,y
        beq _nor
        iny
        cmp #'|'
        bne _f
        sty ST_POS
_len    lda ST_CACHE,y
        beq _lend
        iny
        bne _len
_lend   sty ST_LEN
_row    ldy ST_POS
        cpy ST_LEN
        bcs _nor
        tya
        clc
        adc #ROWMAX
        cmp ST_LEN
        bcc _brk
        ldy ST_LEN              ; the rest fits
        sty ST_END
        sty ST_NEXT
        jmp _emit
_brk    sta ST_END              ; cut at the last space up to here
        tay
_bs     lda ST_CACHE,y
        cmp #' '
        beq _bf
        dey
        cpy ST_POS
        bne _bs
        lda ST_END              ; no space: cut at the limit
        sta ST_NEXT
        jmp _emit
_bf     sty ST_END
        iny
        sty ST_NEXT
_emit   ldx #0
        lda #<s_ind2
        ldy #>s_ind2
        jsr app_str
        lda ST_WIDE
        beq _ni
        lda #<s_ind4
        ldy #>s_ind4
        jsr app_str
_ni     lda #'F'
        sta ST_COL
        jsr put_col
        lda ST_POS
        sta ST_I
_tile   lda ST_I
        cmp ST_END
        bcs _rend
        tay
        lda ST_CACHE,y
        jsr mask_char           ; keeps X and Y
        pha
        ldy #'F'
        cmp #'*'
        bne _nc
        ldy #'3'
_nc     tya
        cmp ST_COL
        beq _same
        sta ST_COL
        jsr put_col
_same   pla
        sta SC_BUF,x
        inx
        lda ST_WIDE
        beq _ng
        lda #' '
        sta SC_BUF,x
        inx
_ng     inc ST_I
        cpx #100
        bcc _tile
        lda #0                  ; the buffer is nearly full: send it
        sta SC_BUF,x
        lda #<SC_BUF
        ldy #>SC_BUF
        jsr say
        ldx #0
        jmp _tile
_rend   lda #<s_nl
        ldy #>s_nl
        jsr app_str
        lda #0
        sta SC_BUF,x
        lda #<SC_BUF
        ldy #>SC_BUF
        jsr say
        lda ST_NEXT
        sta ST_POS
        jmp _row
_nor    rts

; show_called: the letters already called, into SC_BUF at X
show_called
        lda #'A'
        sta ST_CUR
_sc1    lda ST_CUR
        jsr letter_called
        bcc _sc2
        lda ST_CUR
        sta SC_BUF,x
        inx
_sc2    inc ST_CUR
        lda ST_CUR
        cmp #'Z'+1
        bne _sc1
        rts

show_board
        lda ST_BON              ; the bonus round has the screen
        beq _sbo
_sbq    rts
_sbo    lda ST_KEYS
        cmp #3
        beq _sbq                ; the free spin question is waiting: no board yet
        lda ST_PHASE
        cmp #2                  ; the turn is over (a wrong guess, Lose a Turn, Bankrupt): the board as it is, then the message
        bne _sbn
        lda ST_BRD              ; the PETSCII board says "turn over" in its prompt row (phase 3), the others in the box
        lsr a
        beq _sbm
        lda #3
_sbm    sta ST_PHASE
        jsr show_board
        lda #0
        sta ST_PHASE
        jmp end_turn
_sbn    jsr set_term
        lda ST_BRD
        beq _sbt
        cmp #2
        bne _sba
        lda #3                  ; the PETSCII board is drawn by part 3 (function 8)
        ldx #8
        ldy #0
        jsr api_part
        lda ST_REV              ; a letter was found: its tiles turn over (function 10)
        beq _sbx
        lda #3
        ldx #10
        ldy #0
        jsr api_part
        jmp _sbx
_sba    lda #1                  ; the ANSI board is drawn by part 1 (function 0)
        ldx #0
        ldy #0
        jsr api_part
        lda ST_REV              ; then the tiles of a letter just found turn over (function 3)
        beq _sbx
        lda #0                  ; the first tile: from the top left
        sta ST_ROW
        sta ST_J
        sta ST_N
        lda #255                ; the prompt changed the colours: the first frame must set them again
        sta ST_SC
        lda #<s_save            ; the cursor stays at the prompt (part 1 puts it back at the end)
        ldy #>s_save
        jsr api_print
        lda #1
        ldx #3
        ldy #0
        jsr api_part
_sbx    clc
        lda #0
        rts
_sbt    ldx #0
        lda #<s_cat
        ldy #>s_cat
        jsr app_str
        ldy #0
_sb1    lda ST_CACHE,y
        beq _sb2
        cmp #'|'
        beq _sb2
        sta SC_BUF,x
        inx
        iny
        bne _sb1
_sb2    lda #<s_nl
        ldy #>s_nl
        jsr app_str
        lda #0
        sta SC_BUF,x
        lda #<SC_BUF
        ldy #>SC_BUF
        jsr say
        jsr show_rows
        ldx #0
        lda #<s_called
        ldy #>s_called
        jsr app_str
        jsr show_called
        lda #<s_nl
        ldy #>s_nl
        jsr app_str
        lda #0
        sta SC_BUF,x
        lda #<SC_BUF
        ldy #>SC_BUF
        jsr say
        lda #<s_round
        ldy #>s_round
        jsr say
        lda ST_CASH
        ldy ST_CASH+1
        jsr api_num
        lda #<s_nl
        ldy #>s_nl
        jsr say
        lda ST_PHASE
        bne _ph1
        lda #<s_prompt0
        ldy #>s_prompt0
        jmp say
_ph1    lda #<s_prompt1
        ldy #>s_prompt1
        jmp say


; ---------------------------------------------------------------- text (ends with a new line code where it is shown on its own)
s_nl      .text 25, "n1", 0

s_game    .text "GAME", 0
s_cls40   .byte $93, $0E, $05, 0           ; clear the screen, the mixed case set (CCGMS does not switch sets: the board is all capitals in it, $41-$5A go out as $C1-$DA)
s_exit40  .byte $93, $0E, 0                 ; leaving: clear
s_wname   .text "TEASER", 0
s_wtitle  .text 25, "n1", 25, "ce", "The Wheel of Fortune, v6.80 by Dotoran!", 25, "n1", 0
s_wask    .text 25, "n1", 25, "c6", "Want to ", 25, "ca", "PLAY ", 25, "ce", "Wheel of Fortune ", 25, "c6", "right now? [", 25, "cc", "No", 25, "c6", "]: ", 0
s_cls     .text 27, "[0m", 27, "[2J", 27, "[H", 0
s_r22     .text 27, "[22;3H", 0
s_box     .text 27, "[0m", 27, "[19;3H"
          .fill 56, 32
          .text 0
s_box2    .text 27, "[22;3H"
          .fill 73, 32
          .text 27, "[19;3H", 0

s_ind2    .text "  ", 0
s_ind4    .text "    ", 0
s_title   .text 25, "F", "1", 25, "C", "B", "*** Wheel of Fortune ***", 25, "n1", 0
s_save    .text 27, "[s", 0
s_later   .text 25, "c6", "No.", 25, "n1", 25, "n1", 25, "ce", "OK then, maybe later. Play any time: PFILES or the WOF command.", 25, "n1", 25, "n1", 25, "c6", "Press any key to continue", 0
s_quit    .text 25,"n1",25,"c6","You ",25,"cf","really ",25,"c6","wish to ",25,"cb","QUIT",25,"c6","? (",25,"ca","Y",25,"c6","/",25,"cb","n",25,"c6",")",25,"c9",": ",0
s_turn    .text 25, "C", "E", "Turn over. Press a key", 0
s_no      .text 25,"cb","No.",25,"n1",0
s_nopuz   .text "No puzzle is available", 25, "n1", 0
s_cat     .text 25, "C", "B", "Category: ", 25, "C", "E", 0
s_called  .text 25, "C", "B", "Called: ", 25, "C", "A", 0
s_round   .text 25, "C", "B", "Round cash: $", 0
s_prompt0 .text 25, "C", "E", "[", 25, "C", "A", "Play", 25, "C", "E", "] ", 25, "C", "F", ">>>--", 25, "C", "B", "S", 25, "C", "F", ",", 25, "C", "E", "B", 25, "C", "F", ",", 25, "C", "B", "G", 25, "C", "F", ",", 25, "C", "D", "Q", 25, "C", "F", "--> ", 0
s_prompt1 .text 25, "C", "E", "[", 25, "C", "A", "Spin", 25, "C", "E", "] ", 25, "C", "F", ">>>--", 25, "C", "B", "Pick a consonant", 25, "C", "F", "--> ", 0
s_huh     .text "S spin, B buy a vowel, G guess the puzzle, Q quit", 25, "n1", 0
s_vfirst  .text "Guess a consonant first", 25, "n1", 0
s_ask     .text "Answer (Esc cancels): ", 0
s_askv    .text "Buy which vowel (A E I O U)? ", 0
s_noans   .text "No answer given", 25, "n1", 0
s_bs      .byte 8, 32, 8, 0
