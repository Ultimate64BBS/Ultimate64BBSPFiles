# Wheel of Fortune for U64BBS: port plan

Source: "Wheel of Fortune" v6.80 by Dotoran of Frontiers (C-Net 5 ARexx door, ASCII/ANSI/IBM-ANSI modules).
Private: stays in the Golden Temple repos until Dotoran has seen the port and approved its quality (the sysop will ask him; permission comes after he approves of the quality).

## What the original is
One shared, persistent game: everyone works on the same puzzle over days. Spin a 24 spot wheel (cash values,
Bankrupt, Lose Turn, Free Spin, Surprise), call consonants, buy vowels, solve. Winning pays out, the winner may
play the Bonus Round (timed, RSTLNE given) and the Jackpot; lists: hall of fame, last winners, millionaires, bankers.
Data: GameData (current puzzle, letters, cash), Players, Winner(s), Millionaires, Bankers, Stats, per-user prefs.
Puzzles: PuzData, 16,772 puzzles, 90 byte records, reverse-ASCII coded (puzconv.py decodes it).

## What the board offers (PFile ABI 1)
4 KB of code per part (parts not built), 256 byte state per node, a store of 64 x 32 byte records, no disk access
except api_read_own (a whole text file, up to the 9 KB transient buffer), api_show (ANSI / PETSCII screens),
api_clock (added), api_rand, api_user, api_mode (single keys).

## Decisions made
- Shared persistent game (as the original).
- ANSI and ASCII first; 40 column PETSCII is new work (the original has no PETSCII module), later.
- Private repos; no redistribution before Dotoran approves.

## Data
`puzconv.py PuzData outdir` -> 83 files P000.TXT..P082.TXT of 200 puzzles ("CATEGORY|PUZZLE", CR ended, 16,559 kept,
213 skipped, listed in SKIPPED.TXT). The PFile reads one file by random (api_read_own) and picks a line.
Store use: record 0 = the game (puzzle shard/line, solved mask, letters called, cash letter, spin counter),
1 = the lock (node, clock time), 2..11 = last winners, 12..15 = hall of fame, 16..63 = players' stats (by account).

## Lessons carried over from the board (see Ultimate64BBS `docs/decisions.md`)
- The board's core is full: nothing for this game goes into the core. Missing services are added as small overlays.
- Test everything in the simulator first, run the whole suite before a deploy, deploy PRG and overlays from one build.
- The board has no PETSCII or 40 column version of this game to copy from: that part is new work.

## Phases
1. Converter (done). Check puzzle quality by eye (SKIPPED.TXT, a sample of each shard).
2. Playable core: menu, spin, consonant, vowel, solve, shared puzzle, next puzzle after a win. Text board.
3. Lock for concurrent callers (api_clock for expiry), last winners, hall of fame.
4. Bonus Round (needs a timer: api_clock polling on each key), Jackpot, Surprise spots.
5. ANSI art for the wheel and board (api_show), then 40 column PETSCII.
Fits in 4 KB only if tight: the plan is one part for the game, a second (api_part) for the lists and bonus round.

## Open
- api_part is not built; phase 4 and 5 likely need it.
- Dotoran's permission before anything leaves the private repos.

## Faithful port (decided 2026-12-02): follow Dotoran's v6.80 exactly
Original: D:\WOF680 (ARexx). Spec: SPEC.md (check each routine against `Game.IBM`, which is what ANSI callers
with the Board graphics see). Owner: be as faithful as possible, ANSI first; liberties only for Change Gfx and
40 columns. H2H later (multinode), menu features "as you see fit".

Findings that change the build:
- Output per event is NOT limited to 400 bytes in practice: 5 KB printed in one event reached the local console
  (to be confirmed over SyncTERM). Big redraws in one event are possible.
- ANSI board = Game.IBM `D19` frame + 20x4 tiles of 3x3 CP437 boxes (GR_unused/GR_hidden/GR_letter), menu at
  column 66, message box rows 18-23, positions in SPEC.md section 5. Intro: TITLE1 (Vanna.ANS + 13x4 last puzzle).
- Rules differ from the first build: 24-spot wheel (SPEC.md section 3), sticky spin, vowel $250 (needs $300),
  Y is a consonant, free spins, Surprise, cash letter, JACKPOT, exact-match solve, bonus round, millionaires.
- Text is large (host speech, random phrases): keep it in a text file read with api_read_own, not in code.
  Fixed art (frame, menus, Vanna, prizes) as .ANS files shown with api_show, generated from the originals by a script.
- The PFile will not fit in one 4 KB part: api_part (planned in the SDK, not built) is needed. That is a core change
  in src/pfile.asm + INIT; do it as small as possible and ask the owner first.

Order: (1) art generator + board frame + tiles + status fields, (2) spin/letters/vowel/solve with the real rules and
messages, (3) intro + status page + play-now question, (4) main menu + lists (hall of fame, last 8, millionaires,
bonus puzzles, stats, instructions, prefs), (5) bonus round, jackpot, surprise prizes, (6) PETSCII 40/80 versions,
(7) H2H.

## Progress (2026-12-02)
- Step 1 done for ANSI 80 columns: `WOF1.ASM` is part 1 (the ANSI board, called with `api_part`, function 0 draws, 1 shows the
  box message); `WOF.ASM` shows the frame (`GAME.ANS` through `api_show`), routes messages into the box (row 19, the
  answer on row 22) and calls the part after every command. `WOFDEF.INC` holds the shared constants. Build both:
  `pfbuild.py WOF.ASM WOF` and `pfbuild.py WOF1.ASM WOF1`; WOF.PF, WOF1.PF and GAME.ANS go in the board folder.
- Tiles follow Game.IBM exactly (wrap by words/2, centred in 20, punctuation shown, digits hidden). Checked against a
  Python copy of the original algorithm for 1,120 puzzles. Free spins, cash letter, host name and the wheel field are placeholders.
- Not yet seen on a real terminal: the owner should look at it in SyncTERM (frame, tile colours, message box, prompt).
- Next: step 2 (real rules and messages), the intro, then the menus.

## Progress, step 2 (2026-12-02): the real rules, ANSI board and text
- `WOF2.ASM` is part 2 (the rules), called by the main part with `api_part` (A = 2, X = function): 0 spin, 1 consonant, 2 vowel,
  3 solve, 4 the free spin answer (Y = 1/0), 5 may the caller solve. State is PF_STATE (`WOFDEF.INC`: ST_FREE, ST_SPOT, ST_FVS,
  ST_WON, ST_PEND, temporaries) and the game record (R_LAST sticky wheel spot, R_CL/R_CA cash letter and amount, R_FL flags).
  A solved puzzle sets ST_WON and the main part picks the next one (`rules` in WOF.ASM). Sizes: WOF.PF 2400, WOF1.PF 1872, WOF2.PF 2307.
- Done: the 24 spot wheel (spots, values, spot 19 becomes $1000 once more than half of the letters are shown, with the message
  "We will now add $1000 to the Wheel!"), the sticky spin (12 to 24 spots on from the last), Free Spin (held, shown at 11;78),
  Surprise (free spin, free vowel, $1000-1500 for the next consonant), Lose Turn and Bankrupt (with a free spin the caller is asked
  "Use a FREE SPIN? [Yes]": Y/Enter keeps the cash, N counts), vowel $250 with $300 needed (a Surprise vowel is free), Y is a
  consonant, cash letter per puzzle ($1000-2000, multiplied by the count, `???` until found), exact-match solve, auto-solve when no
  letter is hidden, solve needs $100 or one spin, the Wheel field (21;67) shows the last spot, messages on row 19 and the second
  line on row 22. Tests: scratchpad `rules_test.py`, `t1.py`, `t2.py` (32 checks in the simulator); played on the real board.
- Not done / differs from the original (the original game could not be reached to compare wording):
  - Messages are my wording; only a few strings come from SPEC.md. The C-Net door (192.168.1.2:6800) refused my login.
  - A turn is not ended by leaving the game: the caller stays in WOF and keeps the round cash (the original keeps `moncur`
    per user between turns; that needs per-user records, part of step 4). The free spin question is asked for Bankrupt and Lose
    Turn only (a wrong letter has no effect on a caller who stays).
  - JACKPOT, `turn1` (first spin ignored), previous funds (U), and the bonus round are step 5; the totals are 16 bit
    (millionaires need 32).

## Progress, step 3 (2026-12-02): status page and play-now question
- `WOF3.ASM` is part 3 (3,443 bytes): function 0 the status page of the original Loader (last puzzle and winner, current puzzle
  number out of 16127, last player, current puzzle with `@` for hidden letters, clue, letters guessed, last bonus puzzle, footer
  with host names from `WOF.CFG` lines 4 and 5), 1 a win is recorded (the winner in store record 2, the player in 16..63 by a hash
  of the handle: wins and money won), 2 loads the player's totals (ST_TOTAL, ST_WINS), 3 the caller becomes the last player (record 3).
- `WOF.ASM`: an 80 column ANSI caller sees the status page first and is asked "Play Wheel of Fortune Now? (Y/n)" (ST_KEYS = 4,
  `play_key`). Y/Enter starts the game; N prints the LATER text and leaves. Text and PETSCII callers still go straight in.
- `WOF.CFG` (in the PFile folder, lines separated by CR): host line, two host names, sysop ("Enlightener"), board ("The Golden Temple").
- Checked in the simulator (t2 32 checks, t3/t4 status page and the win records) and live on the board as Claude (`/\` and `\/` come
  out right, N and Y paths work).
- Differs / open: the footer is not centred like the original; the last player must wait rule is not enforced; the bonus winner
  record (4) is read but not written until step 5; the intro (PlayWOF teaser) is not built; money totals are 16 bit.

## Progress, step 4 (2026-12-02): main menu and lists (ANSI 80 columns)
- After "Play now? Y" the caller gets the main menu of the original (box in part 1, function 2, from `WOFMENU.INC`; prompt from part 4).
  Keys (ST_KEYS 5): P plays (the game as before; Q in the game comes back to the menu), Q asks "really QUIT?" (ST_KEYS 6),
  H hall of fame, Y your stats, A all scores, L last 8 winners, I instructions (DOCS.TXT, paged, ST_KEYS 7), B and S are empty
  lists until the bonus round (step 5), `?` redraws, V U M 2 say "not built yet".
- `WOF4.ASM` is part 4 (needs the board with NAME4.PF support: `api_part` accepts part 1..4 since this change); the output helpers
  shared with part 3 are in `WOFOUT.INC`. `WOF3.ASM` now also keeps the player record (wins, money, games started), the ring of the
  last 8 winners (store records 56..63, counter in record 1), and the hall of fame records 5..10 (most games played, most money,
  most puzzles won, most in one game; the two bonus ones wait for step 5). Player records are 16..55 (handle hash mod 40).
- Status page now follows the original more closely: commas in the puzzle numbers, guessed letters joined with `-` ("None Yet."),
  the footer band 77 wide with the dashes that fit, blank rows around it.
- Not done: millionaires and bonus lists (step 5), view logs, user preferences, make a puzzle, H2H, the "All Time Best" list.

## Progress, step 5 (2026-12-02), first half: records, jackpot, one-key commands
- Parts now: 1 board + menu box, 2 rules, 3 records only (f_win 1, f_load 2, f_last 3, f_new 4, f_save 5), 4 menu keys and lists, 6 status page,
  7 lists (your stats, all scores; bonus and millionaire lists are stubs). The core accepts parts 1..7 (deployed 2026-12-02, whole suite passed).
- 24 bit money (`ST_TOTAL3`, `o_m24`), millionaires (1,000,000 is taken off the total, ST_MILLS +1, ten make a banker), player records
  16..47 by hash (layout `P_*` in WOFDEF.INC), hall of fame records 5..8 with 24 bit values.
- Jackpot game: every 3rd puzzle (counter in record 1[5..6]), starts at $2500, +$200 per letter found, spot 19 is JACKPOT; landing on it asks for the
  answer, a wrong answer removes the spot, a right one adds the jackpot to the round cash. Tests: scratchpad `t6.py`.
- Owner request: the ANSI board takes commands by one key (S, B, G, Q complete to SPIN, BUY, GUESS, QUIT; after a spin any letter is the consonant;
  vowels and the answer need no Enter except the answer's own Enter) and everything typed is echoed in capitals. ST_KEYS 8 = the game.
- Still to do in step 5: bonus round (timed), turn1, previous funds (U), prizes (PRIZE01..20.ANS), the bonus and millionaire lists, jackpot banner.

## Progress, step 5 (2026-12-02), second half: bonus round and the rest (deployed, played live as Claude)
- Part 5 (`WOF5.ASM`, texts in `BONUS.TXT`, sections ended by 0, printed with `psec`): the offer after a win (ANSI board only), smart letters question,
  "additional letters now?" (skipB), 3 consonants + 1 vowel key by key, Vanna's nudge, the guess screen, 30 second timer, win/lose texts,
  PRIZE01..20.ANS, records through part 3 function 6 (bonus wins and money, millionaire at 1,000,000, last bonus winner = record 4, ring 48..55,
  hall of fame 9 and 10). Bonus puzzle: counted down from record 1[3..4], at least 15 characters (shards P000..P082).
- The timer is checked on every key (the board cannot wait): time runs out when the first key after 30 seconds arrives.
- Lists in part 7: B bonus winners, S millionaires (regular and bonus counts, date of the last million). `Y` shows the Yes/No of the millionaire and banker lines.
- turn1 (the first spin of a turn that is Lose Turn or Bankrupt is spun again; "turn" = the caller is not the last player), U (use $300 of the previous funds,
  once per game, only with less than $300 round cash; `,U` appears in the prompt), all parts 1..7 of the PFile are now in use.
- Not done: the CLUE sub-puzzle (removed in v6.74), view game logs (V), user preferences (U on the menu), make a puzzle (M), H2H (2), PETSCII.

## Status page speed (2026-12-02)
Profiled with the jiffy clock: 51 jiffies on the board, four file reads of about 13 jiffies each (current puzzle shard, last puzzle shard, last bonus shard, WOF.CFG). Now cached in the store: records 11/12 last puzzle text, 13/14 last bonus puzzle text (keyed by shard and line), record 15 the two WOF.CFG names with an hourly stamp (the file is read again at most once an hour). The status page took about 1.4 s to paint from the keypress, now about 0.76 s.

## PETSCII 40 column board (2026-12-05): first playable version
- `ST_BRD` = 2 for a PETSCII caller with 40 columns (set_term). Start: `$93 $0E` (clear, the MIXED character set since 2026-12-17, so CCGMS and SyncTERM agree: the board's own prompts switch the global set to mixed, and the art writes its capitals as `$C1-$DA`; `WOFP40.INC` and `WOFSPN.INC` map `$41-$5A` to `$C1-$DA` when they store letters; `q40` puts `$93 $0E` back on Q),
  then the game loads, `GAME.P40` (made by `mkgame.py`, 1,125 bytes: title, thin frame, green slots, bands, letters, status labels) is shown, then the board is drawn.
- `WOFP40.INC` (in part 3, functions 8, 9, 10): 8 the live board (puzzle tiles on rows 4/6/8/10 for the greedy wrap of 12/14/14/12 tiles, category row 12, letters rows 14-15,
  status rows 19-20, prompt row 24 `[PLAY] S)PIN B)UY VOWEL G)UESS Q)UIT`), 9 the message box (rows 21-23; Y 0 clear, 1 row 22, 2 "ANSWER (ESC CANCELS):" and the answer from row 22), 10 the letter reveal
  (each tile of the found letter flashes yellow, cyan, white, then shows the letter in yellow). The cursor is tracked (PCR, PCC) and moved with CR and right; row 24 column 39 is never written.
- `WOFSPN.INC` (in part 4, functions 4, 5, 7): the wheel is a ribbon of the 24 places, 9 columns each (8 of text, a black gap), on row 17; it scrolls past the pointer, slows down, and stops with the
  place of the result at columns 16-23; function 7 draws it at rest from R_LAST. Each spot has its own colour (`scol2`).
- Messages go through `say_box`, which sends the text as it is (the `lowr` routine is gone with the move to the mixed set; `api_mci` turns A-Z into `$C1-$DA`). The PETSCII board skips the status page, menu and bonus round (not built).
- Puzzles: `puzconv.py` drops the puzzles whose greedy wrap does not fit 12/14/14/12 (423): 16,127 puzzles in 81 shards.
- The main part (WOF.PF) is 4,074 of 4,080 bytes: nothing more fits without moving something out. Free: WOF1 404, WOF2 ~110, WOF3 ~245, WOF4 ~380, WOF5 ~1,150, WOF7 ~925.
- Not done: messages are written for the 80 column box (long ones wrap), PETSCII status page/menu/bonus round, 80 column PETSCII, remove the temporary board-only `WSP` command. CCGMS (real Kernal screen) shows the board in capitals since 2026-12-17; the full game still needs a play-through there.
- **Static 40 column screens on a Kernal screen (2026-12-17).** The board's `mc_rawcol` sends cursor-left and CR after the 40th printable byte of a row (made for 80 column terminals set to 40). A real C64 screen wraps by itself, so that CR skips a row: every full row double-spaced and the top of the screen scrolled away. `mkgame.py`, `mkmenu.py`, `mkstat.py` (and Minesweeper's `mkmines.py`) now end a full row with CR, then HOME and the right number of cursor-downs (`row_end`); the last cell of row 23 is drawn alone, and must be blank in the stream (the script asserts it). Check a new screen with the Kernal model (`build/art2/kern.py`, git-ignored): 0 scrolls and the same screen in both models.

## PETSCII 80 column board (2026-12-05): the 40 column board in the middle
- A PETSCII caller with 80 columns (SyncTERM C128 80 col) plays the same board (`ST_BRD` 2); `ST_WIDE` = 1 shifts everything 20 columns to the right.
  `p_goto` (WOFP40.INC) adds the 20 and keeps `PCC` as the column of the board (`p_pz` sets it after a home); the wheel row (`w_draw`) and the
  message box (`w_box`) move 20 columns with `w_off` (WOFSPN.INC). `GAME.P80` (mkgame.py) is the 40 column grid 20 columns in, with the two
  thin rules around the title across the whole width; `api_show` picks `.P80` before `.P40`.
- The message box clear is 240 blanks from screen column 0 (p_goto column 236 = physical 0). Long messages still wrap, now at column 80.
- Not tried on a C128 terminal yet. Next: use the width (more wedges in the ribbon, messages without wrapping, status on one line).
