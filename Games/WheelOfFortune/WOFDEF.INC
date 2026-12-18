; shared by WOF.ASM and its parts
        .enc "none"
        .include "u64bbs.inc"

ST          = PF_STATE
ST_CASH     = ST+0          ; round cash, 16 bit (low first)
ST_PHASE    = ST+2          ; 0 spin, 1 guess a consonant
ST_VAL      = ST+3          ; the value of the last spin (16 bit)
ST_TOTAL    = ST+5          ; total won by this caller (16 bit)
ST_LINE     = ST+8          ; the input line, upper case, 48 bytes
ST_CACHE    = ST+64         ; the current puzzle, "CATEGORY|PUZZLE", 80 bytes
ST_REC      = ST+160        ; the game record copy, 32 bytes
ST_LTR      = ST+200        ; temporaries
ST_IDX      = ST+201
ST_TMPM     = ST+202
ST_COUNT    = ST+203
ST_CUR      = ST+204
ST_KEYS     = ST+205        ; 1 while the caller types an answer key by key (api_mode 1)
ST_KLEN     = ST+206        ; the characters of that answer so far (ST_LINE+1 on, 53 at most)
ST_TERM     = ST+207        ; the caller's terminal: 0 ASCII, 1 ANSI, 2 PETSCII
ST_WIDE     = ST+208        ; 1 when the terminal has 80 columns or more
ST_POS      = ST+209        ; show_rows: where the row starts in ST_CACHE
ST_LEN      = ST+210        ; the end of the puzzle in ST_CACHE
ST_END      = ST+211        ; the end of the row
ST_NEXT     = ST+212        ; where the next row starts
ST_I        = ST+213        ; the tile being drawn
ST_COL      = ST+214        ; the colour code the terminal has now
ST_BRD      = ST+215        ; 1: the ANSI board (an ANSI caller with 80 columns): the game is drawn on the screen of GAME.ANS
ST_W        = ST+216        ; wrap: the words of the puzzle
ST_PI       = ST+217        ; wrap: the words per line being tried
ST_N        = ST+218        ; wrap: the lines found
ST_OX       = ST+219        ; the fill of SC_BUF (the output buffer of the board)
ST_ROW      = ST+220        ; the tile row being drawn (0..3)
ST_J        = ST+221        ; the tile in the row (0..19)
ST_K        = ST+222        ; the screen line in the tile row (0..2)
ST_PAD      = ST+223        ; blanks before the puzzle line in its row
ST_CH       = ST+224        ; the character in the tile
ST_TT       = ST+225        ; the kind of tile: 0 unused, 1 hidden, 2 shows a character
ST_SC       = ST+226        ; the colour the terminal has now (0 white, 1 yellow, 2 black), 255 unknown
ST_MV       = ST+227        ; a number to show (16 bit)
ST_CONS     = ST+229        ; consonants still hidden on the board
ST_VOW      = ST+230        ; vowels still hidden
ST_FREE     = ST+231        ; free spins held (0..99)
ST_SPOT     = ST+232        ; the last spot of the wheel: 0 none, 1..11 money, 12 FREESPIN, 13 SURPRISE, 14 LOSETURN, 15 BANKRUPT
ST_FVS      = ST+233        ; 1: a free vowel is waiting (from Surprise)
ST_WON      = ST+234        ; 1: the puzzle was solved: the main part picks the next one
ST_PEND     = ST+235        ; the free spin question is about: 1 Bankrupt, 2 Lose Turn
ST_T1       = ST+236        ; temporaries of part 2
ST_T2       = ST+237
ST_T3       = ST+238
ST_WL       = ST+239        ; win message: 0 first line, 1 second line
ST_T4       = ST+240
; the game record (ST_REC, 32 bytes): [0] used, [1] shard, [2] line, [3..6] letters called
R_LAST      = ST_REC+7      ; the last spot of the wheel (1..24, 0 = none yet): the wheel is sticky
R_CL        = ST_REC+8      ; the cash letter (A..Z)
R_CA        = ST_REC+9      ; the cash letter's amount (16 bit)
R_FL        = ST_REC+11     ; bit 0: the cash letter was found, bit 1: the wheel has its $1000 spot
RT          = PF_SCRATCH+16 ; the rows of the puzzle: start (4 bytes), length (4 bytes), 0 = no row
ROWMAX      = 38            ; puzzle characters per row (with a gap between the tiles: 76 columns)

SC_STORE    = PF_SCRATCH+64 ; a store record in transit (32 bytes)
SC_BUF      = PF_SCRATCH+128; the text being built for the screen (127 bytes)
PRICE_VOWEL = 250
SHARDS      = 81

PTR         = $FB           ; zero page pointer, used only between service calls


; shared by the parts that write lists (WOF3, WOF4)
CY      = 25                    ; the C-Net code character
HB      = ST_LINE               ; the handle of the caller (24 characters)
WP      = ST_LINE               ; the puzzle of a winner (while the page is made)
DB      = PF_SCRATCH+16         ; a date as text
GB      = PF_SCRATCH+36         ; the letters called
ST_PL   = ST+243
ST_PH   = ST+244
ST_IY   = ST+245
ST_N2   = ST+250
CA      = PF_SCRATCH+96         ; a cache record in transit (32 bytes, between SC_STORE and SC_BUF)
SYP     = PF_SCRATCH+62         ; the sysop name of the footer

ST_WINS = ST+241                ; 16 bit: the wins of the caller
ST_PLAYED = ST+251              ; 16 bit: the games the caller started

; step 5 (bonus round, jackpot, millionaires)
ST_TOTAL3   = ST+7              ; the third byte of ST_TOTAL (24 bit: the money won, below 1,000,000)
ST_JPTRY    = ST+192            ; 1: the caller landed on JACKPOT and must solve the puzzle
ST_MSG      = ST+193            ; the win page: bit 0 a millionaire, 1 most games played, 2 most puzzles won, 3 most money, 4 most in one game
ST_USED     = ST+194            ; 1: the previous funds were used (U)
ST_BON      = ST+195            ; the bonus round: 0 none, else the step it waits at (WOF5)
ST_BFL      = ST+196            ; bonus flags: bit 0 smart letters, bit 1 the smart bonus prize can be won, bit 2 skip the extra letters
ST_MILLS    = ST+198            ; the millions won in regular play (0..9)
ST_BANKS    = ST+199            ; times 10 millions were won
ST_FIRST    = ST+249            ; 1: the first spin of the turn (Lose Turn and Bankrupt are ignored: turn1)
ST_DT       = ST+156            ; a date: year, month, day (two digits each)
ST_HV       = ST+253            ; a 24 bit number (lists, hall of fame)
ST_BA       = ST+144            ; the 4 letters of the bonus round
ST_BPR      = ST+148            ; the bonus prize (16 bit)
ST_BT       = ST+150            ; the time the bonus guess started (seconds in the hour, 16 bit)
ST_BN       = ST+152            ; the letters entered so far
ST_BSH      = ST+154            ; the bonus puzzle: shard, line
R_JP        = ST_REC+12         ; the jackpot (16 bit)
; R_FL bits: 0 cash letter found, 1 wheel $1000, 2 jackpot game, 3 jackpot spot removed, 7 the puzzle was solved (the game record is dead)
; store records: 0 game, 1 counters (1 ring of winners, 2 ring of bonus winners, 3-4 next bonus puzzle, 5-6 puzzles played),
; 2 last winner, 3 last player, 4 last bonus winner, 5-10 hall of fame, 16..47 players, 48..55 bonus winners, 56..63 winners
; player record: 0 used, 1-2 wins, 3-5 money won (24 bit, below 1,000,000), 6 millions, 7 bonus millions, 8 bonus wins (up to 255), 9 round cash in $50 (kept between turns),
;   10-12 bonus money (24 bit), 13-14 games started, 15 bankers (low half) and free spins (high half), 16..28 handle (12 characters), 29-31 date of the last million
P_WINS      = 1
P_MONEY     = 3
P_MILLS     = 6
P_BMILLS    = 7
P_BWINS     = 8
P_BCASH     = 10
P_PLAYED    = 13
P_BANKS     = 15
P_HANDLE    = 16
P_DATE      = 29
ST_SW      = ST+247        ; the wedges of the ANSI board: 0 none, 1 first picture next, 2 turning, 3 blinking, 255 stopped
ST_SX      = ST+197        ; the place on the wheel at the top of the arc (0..23)
ST_SN      = ST+159        ; the places the wedges still turn
ST_SB      = ST+63         ; the blinks left (counted in halves)
ST_ANY     = ST+246        ; 1: the caller was the last player (the status page asks "Load anyways? (y/N)", Enter = No)
ST_REV     = ST+252        ; the letter whose tiles are about to be revealed one by one (0 none)
ST_FW      = ST+248        ; the width of the last player field (status page)
ST_PRZ     = ST_BT             ; what the bonus round won (16 bit, with the smart bonus; the timer is over by then)
ST_TH    = ST+62                ; the menu theme: 0 off, else the chunk of THEME.MUS to send next (WOF1 th_step; byte 62 is past the longest input line)
