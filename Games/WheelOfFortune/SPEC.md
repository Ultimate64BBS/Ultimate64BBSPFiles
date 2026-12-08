# Wheel of Fortune v6.80 (Dotoran, C-Net Amiga ARexx door): port specification

Source: `D:\WOF680` (Game.ANS main logic; Game.IBM adds the tile board; Game.ASC is the plain variant).
Line numbers below refer to Game.ANS unless marked IBM. Colour codes are written `{c:X}` where X is the hex
digit after `^Y c` (byte 25, then `c`, then the digit). Other C-Net MCI codes: `{Y}f1` clear screen, `{Y}n1`/`n2`/`n9`
newlines, `{Y}h8` cursor left 8, `{Y}>5` indent, `{Y}r1`/`r0` reverse on/off, `{Y}z0` reset, `{Y}w1`/`w2` wait,
`{Y}b1` beep. The files do not define the colour mapping; the usual C-Net mapping is assumed (see section 8).

Written as research only. Nothing here has been run; it comes from reading the code.

## 1. Overall flow and command keys

Launcher chain: `PlayWOF` (teaser, last bonus puzzle in a 13x4 tile display) -> `Loader` (shows last, current and
bonus info; busy and closed paths; asks "Play Wheel of Fortune Now? (Y/n)") -> `Game.<ANS|ASC|IBM>`.

Main loop (lines 53-94). Main menu prompt:

    [<n> Min.Left] Menu: >>>--2,U,H,Y,A,P,L,B,V,S,I,Q,?=Menu-->

Index string `UHALBYPVSIQC!?/DWTM2`:

| Key | Action |
| --- | --- |
| U | user preferences (_WOF line 1) |
| H | hall of fame |
| A | all scores |
| L | last puzzles (max1 of them, default 8) |
| B | bonus puzzles list |
| Y | your stats |
| P | play |
| V | view logs (Log.NEW / Log.OLD) |
| S | millionaires (R regular or B bonus) |
| I | instructions (Texts\Docs.ANS) |
| Q | quit |
| 2 | head to head (H2H) |
| ? or / | redisplay menu |
| M | make a puzzle (anyone) |
| D | GIMME PuzData download; author handle only and voice number ending 9892 |
| C | cancel game (maintenance only) |
| ! | reset last player and play (maintenance only) |
| W | maintenance (maintenance only) |
| T | graphics test (maintenance only) |

Play prompt (PLAY, lines 161-241):

    [Play] >>>--S,B,C,G,Q-->

`,U` is inserted (`S,B,C,G,Q,U`) when previous funds can be used. Play keys:

| Key | Action |
| --- | --- |
| S | spin the wheel (SPINWHEEL 254-417) |
| B | buy vowel (BUYVOWEL 519-599) |
| C | Change Gfx (Q Quick, S Spinning, W Wedges, B Board; B blocked when ANSIb=0, see section 5) |
| G | guess the puzzle (GUESSPUZZLE 601-1105) |
| Q | quit game |
| U | use previous funds: +$300; needs monwon>300 and moncur<300; once per run |
| ! | maintenance only: peek at answer and cash letter |

Turn structure: PLAYGAME (96-148) sets up the player, then PLAY loops until the turn ends. A turn ends on a wrong
consonant, a wrong vowel, Lose Turn, Bankrupt (unless a Free Spin is used), a wrong solve, a solve, or quit.
After the turn, SAVEPLAYERS writes the player record and GameData.

## 2. Prompts and messages (in code order)

Verbatim strings that matter for the port. Where a string carries colours they are given in `{c:X}`.

- Header line: `CNet Amiga Wheel of Fortune ANSI Game Board by Dotoran!!` (IBM board only).
- Status lines before each prompt (all builds): `Current Puzzle:`, `Puzzle Clue:`, `Guessed Letters:`.
  Also `Cash Letter: Hidden` (becomes `Found` when the cash letter has been guessed). On the IBM board the
  cash letter shows as `???` until it is found, then the letter.
- Wheel Spots / Odds bar (Game.ANS) prints the wheel values with colours from `whe` (section 3).
- Good Luck box: `{c:b}{r1} Good Luck! {r0}`, centred in 87 columns. Alternatives shown instead when applicable:
  `There are ONLY Vowels left in this Puzzle!` and `There are NO MORE Vowels left in this Puzzle!`.
- Board menu labels (IBM): `[S]pin Wheel`, `[B]uy Vowel`, `[C]hange Gfx`, `[G]uess It!`, `[Q]uit Game`,
  `Free Spins:`, `Winnings`, `Previous`.
- Wheel add message: `We will now add $1000 to the Wheel!` (when 50% or more of the puzzle's letters are revealed).
- Free spin question: `use a FREE SPIN right now? [Yes]` (the full sentence is built around this; the answer N sets
  freeF=1 and ends the turn).
- Cash letter flashes: three `*BEEP*` flashes when the cash letter is guessed.
- Instructions text is in Texts\Docs.ANS (rules text) and the 20 prize captions are in Graphics\Prize01-20, for
  example `A New Refrigerator!`, `A New Home Entertainment Center!`, `A New Sailboat!`, `A Trip To New York City!`,
  `Your Own Business Office!`.
- Bonus round and solve prompts are in GUESSPUZZLE and BONUSROUND (902+). The solve prompt is an input line
  (`i4225 N}` style, N is the max length, the answer is at most 50 characters).
- Make-puzzle choice after a win: `1: Create a New Puzzle` / `2: Let <bbs> generate`.
- First player offer: `FIRST player of the NEW Game`.
- Access message (IBM and ANS): the Change Gfx B path prints a message that the BBS `does NOT allow you to use the
  ANSI Game Board`.

Open: the exact wording of every message was read from the files but only the strings above are copied verbatim.
Before porting a screen, re-read its routine in the source (list in section 8).

## 3. The wheel

24 spots. Game.ANS line 20 onward:

    wheel='15 10 4 5 3 1 8 6 5 12 3 1 13 2 7 14 6 4 3  2 6 9 4 5'

That is 24 words (the double space before `2` is padding for the overlay). Each number is an index into `whe`.

`whe` words 1-16 and colours:

| Index | Word | Colour |
| --- | --- | --- |
| 1 | 100 | e |
| 2 | 150 | c |
| 3 | 200 | d |
| 4 | 250 | b |
| 5 | 300 | c |
| 6 | 400 | 9 |
| 7 | 450 | d |
| 8 | 500 | f |
| 9 | 600 | f |
| 10 | 750 | a |
| 11 | 1000 | d |
| 12 | FREESPIN | a |
| 13 | SURPRISE | b |
| 14 | LOSETURN | e |
| 15 | BANKRUPT | 9 |
| 16 | JACKPOT | b |

Each word carries a 3-byte colour prefix. `left(word,11)` and `{Y}h8` are used for the quick spin. Money list for
codes 1-11: `'100 150 200 250 300 400 450 500 600 750 1000'`.

Spot order (1-24): BANKRUPT, 750, 250, 300, 200, 100, 500, 400, 300, FREESPIN, 200, 100, SURPRISE, 150, 450,
LOSETURN, 400, 250, 200 (spot 19, becomes $1000 or JACKPOT), 150, 400, 600, 250, 300.

Counts for the standard wheel: 1x750, 1x600, 1x500, 1x450, 3x400, 3x300, 3x250, 3x200 (one of them is spot 19),
2x150, 2x100, plus Free Spin, Lose Turn, Bankrupt, Surprise (one each). That adds up to 24.

Overlays:
- `wheal=overlay('11',wheel,42)` replaces spot 19 (character position 42) with 1000 (value index 11). This
  applies when `wh=2`.
- `jpwheel=overlay('16',wheel,42)` replaces spot 19 with JACKPOT in a jackpot game.
- wh becomes 2 once at least half of the puzzle's letters are revealed: `b/a>.50` where `a=length(space(answer,0))`
  and `b=a-(consonants+vowels)`.

Spin logic:
- `lastspot=0`: `a1=random(1,24)`.
- Otherwise the wheel is "sticky" (v6.80): start at lastspot, advance `random(12,24)` steps, wrap past 24.
- lastspot is saved in GameData line 7 (field 3).
- Graphic modes (`spin` pref): 0 Quick, 1 Spinning (D18, an `*` runs over the `locs` coordinates), 2 Wedges
  (D1-D16, five-line digit art for each value), 4 Board (IBM only). Speed is `slow` (config default 10); D18 uses
  `slow%5`.

## 4. Detailed rules

Vowels and consonants
- Vowels: AEIOU, plus Y when `yvow=1` (default 0, so Y is a consonant). `cons='BCDFGHJKLMNPQRSTVWXZ'`.
- Buy vowel costs $250 and needs moncur >= $300. A correct vowel deducts 250. A wrong vowel also deducts 250 and
  ends the turn.
- A consonant earns spot value times the number of occurrences. A wrong consonant ends the turn, no deduction.
- Cash letter, `fvs=1` (free vowel from Surprise) means a wrong vowel does not end the turn.

Spot results
- Money spot: choose a consonant (see above).
- Free Spin: +1 free spin, play continues.
- Bankrupt: moncur=0, turn ends (unless a free spin is used).
- Lose Turn: turn ends (unless a free spin is used).
- Surprise (random 1-6):
  1. free spin
  2. free vowel (+$250, then a vowel purchase; a wrong guess does not end the turn)
  3. a random $1000-1500 value for the next consonant
  4/5/6. custom suPR1-3: 0 Time, 1 GameP, 2 ByteC, 3 FileC, 4 money like 3, 5 free vowel, 6 free spin
  If the winner has infinite resources, the code falls back to `random(1,3)`.
- JACKPOT: see below.

Free spins
- After a wrong guess, Lose Turn or Bankrupt: if free>0 and freespins>0, ask the question in section 2. N sets
  freeF=1 and ends the turn.
- free=0 (Direct): spins are consumed automatically without a prompt.
- SAVEPLAYERS: free<2 zeroes freespins; free=2 caps it at 5; free=3 is unlimited (shown as `++` above 99).

turn1 (0 none, 1 LoseTurn, 2 Bankrupt, 3 both): when it applies to a player's first spin of their turn (condition
`Lhan~=handle`), the result is ignored and they spin again.

Cash letter
- Each puzzle has cashLV (random A-Z) and cashLA (`random(10,20)*100`), stored encoded in GameData line 6.
- cashL: 0 off, 1 any, 2 only if the letter is present, 3 multiplied by the count (default 3).

Solving
- GUESSPUZZLE: the whole answer is typed and compared exactly (`solve=answer`), spaces and punctuation included.
  No partial credit.
- Formats `gans`: 0 Regular, 1 Regular plus timer (timer only in the bonus), 2 Fill-In-Knowns, 3 Fill-In-Holes,
  4 Ask.
- Needs moncur >= $100 (config `zero`: 0 No, 1 Yes, 2 Spin once and only FREESPIN, SURPRISE, LOSETURN, BANKRUPT
  count).
- Wrong guess ends the turn. For JACKPOT (JPremove), wh and the wheel are reset.
- Auto-solve happens when consonants=0 and vowels=0.
- Win: puzzles won +1, monwon += moncur, jackpot (jptry) added, prizes puPR (Time/GameP/ByteC/FileC), CLUE
  sub-puzzle (clue `Dotoran`; guessing the word pays $10,000-30,000; CLUE puzzles were removed in v6.74 per the
  history file but the code remains; 255 puzzles in PuzData are CLUE).
- monwon >= 1,000,000 gives a millionaire entry: monwon -= 1,000,000, mills++. When mills reaches mills3
  (default 10) the player becomes a Banker.
- Then the bonus round, reset checks, and "1: Create a New Puzzle" or "2: Let <bbs> generate" (GENERATE).

Jackpot game
- A game is a jackpot game when `puzplay/(JPgames*4-1)` is a whole number (Game.ANS 1537). With the default
  JPgames=1 that is every 3rd game. JPgames=0 disables it.
- JackPot file holds the amount; if missing it starts at JPstart (2500). JPletter (200) is added per wrong letter.
  Spot 19 is JACKPOT. JPremove (1) removes it after a failed solve. The `JackPot` file is deleted on a new puzzle.

Bonus round
- Puzzle chosen from PuzData counting down from nextbonpuz, length >= minB (15) and not a CLUE puzzle.
- Prize = `random(100,500)*100`.
- RSTNLE are given. The player enters 3 more consonants and 1 vowel. `smart` (0/1/2) forbids RSTNLE and E for
  those entries; smartB ($1500) is paid if only RSTNLE letters are used, skipB asks whether to enter more.
- Timer 30 s (`maygetchar` polling), exact compare. showB controls whether the answer is shown.
- On a win: boncash += prize (+ smartB), a random Prize01-20 graphic, history `date|prize|bpPR|bpVA|Bprize|smartB|NN|x`
  (max 20), stats, BWinner(s), BMillionaires, Bankers updates.

Millionaires and bankers: lists Millionaires / BMillionaires / Bankers with the max counts mills1, mills2, max3.

Winners and hall of fame: Winner / Winners, BWinner / BWinners files, HintTips used on the screens.

H2H (key 2): head-to-head play between two logged-in users; not specified further here.

RESETGAME modes: 0 Never, 1 Monthly, 2 RegMils, 3 BonMils, 4 AnyMils, 5 Banker. A reset clears monwon, moncur,
boncash, mills and bmills for all players and writes LastReset (date, handle).

Last-player rules
- `Last` 0 (Simple) compares sid and handle; 1 (Complex) also compares street, voice and data.
- `chance`: 0 none, 1 about 1/9 random, 2-5 wait `(chance-1)*2` hours.
- A winner cannot play first if `play=0` (Lhan is `No One`). The author cannot play their own puzzle
  (unless the author is Dotoran). `newplay=0` blocks new users and guests.

Busy and closed
- CHECKPORTS locks other ports with the Busy graphic. The Closed graphic is shown when closed=1. Six suspension
  slots (ID and YYMMDD or Never).

GENERATE: nextpuznum++ through PuzData, new puzzle plus cash letter, Log.NEW rotated to Log.OLD, LastPlayer reset
to `0|No One|No Where|0|0|1|0|x`, JackPot deleted. If `play=1` and the player is not the author, the winner is
offered "FIRST player of the NEW Game".

## 5. Screen layout

Game.ANS has no tile board: it prints the header, status lines, and one SHOWPUZZLE line
(`Current Puzzle:`, `Puzzle Clue:`, `Guessed Letters:`) plus the Wheel Spots / Odds bar. The tile board exists
only in Game.IBM (spin=4).

Hidden letters: the puzzle string is the answer with A-Z replaced by the hide character (ANS/IBM default `@`,
ASC default `+`). Digits and punctuation show from the start (on the board digits and `*` stay hidden and can never
be revealed; punctuation `.,!?'-():/~;<>&"` is shown from the start).

IBM tile board
- Grid is 20x4 (the "14x4" in the request was not found; PlayWOF/TITLE1 teaser uses 13x4).
- Wrap algorithm: `do i=words%2 to 1 by -1 while puz>""`: take the first i words if length<20, repeat with the
  same i. A single word goes on row 3; rows shift when there are fewer than 3 lines.
- Over the 16772 puzzles the wrap gives 0 lines for 8, 1 line for 744, 2 for 8882, 3 for 7023, 4 for 81, 5 or more
  for 34. Rows beyond 4 are not displayed.
- Cell placement: `{ESC}[ (2+i*3-2) ; (2+j*3-2) H`, so row=3i, col=3j; each cell is 3x3 (`┌─┐ │ │ └─┘`). The letter
  goes at byte 29 of GR_letter. `^W` (0x17) marks an unused cell and `^S` (0x13) a hidden tile.
- Reveal animation: SPIN uses GR_spin1/2/3 with delay 5 or 15.
- Status positions (row;col): clue 16;12, author 16;41, free spins 11;78, current winnings 14;68 (16 wide),
  previous 17;68, cash letter 19;73, message box row 19 col 3 (66 wide), guessed 20;20, prompt 21;3, wheel text
  21;67, message GR line 22;3 (75 wide), "Use funds" 8;66.
- Frame drawn by D19 (CP437 box art) and D19B (double-line message box at row 18). The spinning wheel strip is
  at rows 19-22 (cols 36, 26/46, 16/56, 6/66). Code in Game.IBM: board 214-286, D19/D19B 2123-2148,
  SPIN/GR/KEY 2150-2166, TITLE1/TITLE2 2182+, board spin 429-490.

Change Gfx (C): Q Quick, S Spinning, W Wedges, B Board. B is blocked when ANSIb=0.

## 6. Data file formats and defaults

Puzzle encryption: translate over `!`..`~` reversed, so character c maps to 0x9F-c. Space and non-printables are
untouched. Applies to PuzData, GameData lines 2, 3, 5 and the author and cash fields.

- `!Settings`: 14 lines, `|` separated (see section 7).
- `GameData` (7 lines): 1 puzplay, 2 puzzle (hidden form), 3 answer, 4 guessed, 5 clue, 6 `author|cashLV|cashLA|nextpuznum|nextbonpuz|x`,
  7 `consonants|vowels|lastspot|x`. If the clue is `[0+0->1` (encoded CLUE) the author field holds the clue word
  (READDATA, Game.IBM 1740-1765).
- `PuzData`: 5-byte count (`16772`), then 90-byte records: 50 puzzle, 20 clue, 20 author, NUL padded, reverse
  encoded. Longest puzzle 50 characters, longest word 34. Authors: Dotoran 7294, Sally Weeks 6491, Pat & Vanna 1934
  (the last is replaced by `hosts`).
- `Players` (12 fields), `Stats` (6 lines), `Winner`/`BWinner`, `Winners`/`BWinners`,
  `Millionaires`/`BMillionaires`/`Bankers`, `LastPlayer`, `LastReset`, `HintTips` (first line is a count, then hints),
  `Log.NEW`/`Log.OLD` in `.ANS`/`.ASC`/`.IBM`, `Docs.ANS`, and per-user `mail:users/<handle>/_WOF`.
- User prefs (_WOF line 1): `olm|shomil|shobmi|shoban|vanna|OLog|NLog|wasc|wans|wibm|gasc|gans|gibm|badG|ASCmac|ANSmac|IBMmac|x`.
  New-user defaults: `0|0|0|0|1|0|0|ASCgra|ANSgra|IBMgra|0|2|3|0|macros|x`.
- SetUp creates the files, shuffles PuzData 7 times, writes puzzle number 1 with next=2 and cash `N|nioo`, and
  creates the first log.
- Game log lines are written to Log.NEW.* by WL().

## 7. Config options and defaults

!Settings line 12 (Gdata): `5|N/A|0|1|0|+|@|@|2|8|1|3|20|20|20|10|2|1|10|1|2|0|0|10|0|15|0|20|3|2|3|x`
- resetM=5 (Banker), badGM=0 (Exit), Play=1, Last=0, ASC hide `+`, ANS hide `@`, IBM hide `@`
- zero=2 (Spin), max1=8, vannaA=1, maint=3 (Group31), max3=20, mills1=20, mills2=20, mills3=10
- chance=2 (2 hr), newplay=1, slow=10, Banked=1, olmM=2 (Ask), yvow=0
- suPR1/suVA1=0/10 (Time 10), suPR2/suVA2=0/15, suPR3/suVA3=0/20
- turn1=3 (both), free=2 (Future 5), cashL=3 (multiplied)

Hosts: `Ryan & Vanna|Ryan|Vanna`.
Line 3: `0|7|0|5|1|WOF|x` (closed=0, load=7, Lpor=0, Hpor=5, defL=1, command WOF).
Keys (ASC): `1|<< [M] is Waiting>>{Y}g1|x`. ANS keys: `6|{Y}ce<<{Y}z5{Y}cf [M] is Waiting {Y}z0{Y}ce>>{Y}g1|x` and
`8|{Y}c9<< {Y}cf[F] Wants You {Y}c9>>{Y}w2{Y}h2{Y}ceto Follow Her {Y}c9>>{Y}g1|x`.

Line 13 (Bdata): `30|8|15|2|2|1500|0|0|0|0|0|0|1|15|0|0|0|0|x`
- timer=30, max2=8, minB=15, smart=2 (Ask), showB=2 (If out of time), smartB=1500
- puPR/puVA 0/0 x3 (no regular prizes); bpPR1/bpVA1=1/15 (15 minutes for bonus winners), then 0/0, 0/0.

Line 14 (Jdata): `1|2500|200|1|1|1||||0|1|4|x`
- JPgames=1, JPstart=2500, JPletter=200, JPremove=1, ANSIb=1, ANSIt=1, empty macros, ASCgra=0, ANSgra=1, IBMgra=4.

Option names and screens are documented in the C-Net Config script and ReadMeFiles\CONFIG.ReadMe.

## 8. Open questions

1. Colour digit mapping is not defined in the files. Assumed standard C-Net: 0 black, 1-7 dark red, green, yellow,
   blue, magenta, cyan, white, 8 dark grey, 9 bright red, a bright green, b bright yellow, c bright blue,
   d bright magenta, e bright cyan, f bright white. `{Y}z` codes (z0 reset, z1 black, z7 white background) likewise.
2. "14x4" tile grid from the task was not found; the code has 20x4 (IBM board) and 13x4 (PlayWOF teaser).
3. CLUE puzzles: removed in v6.74 per WOF_History.ReadMe but the code and 255 PuzData records remain.
4. Jackpot divisor expression `JPgames*4-1` (Game.ANS 1537, IBM 1753, ASC 1438): with JPgames=1 it is every 3rd game;
   the in-game wording says "every 3rd", but verify against the config text if other values matter.
5. Surprise fallback to `random(1,3)` when the winner has infinite resources: check the exact condition.
6. nextbonpuz skip behaviour (stored value = used-2) is inferred from reading; confirm before porting.
7. Game.ASC was only compared, not read line by line. H2H (key 2) and the Maint/AMaint sysop menus were only skimmed.
8. Exact prompt wording for most messages (section 2 lists only the strings copied verbatim). Port each screen
   from its routine: SPINWHEEL 254-417, BUYVOWEL 519-599, GUESSPUZZLE 601-1105, BONUSROUND 902+, data helpers
   1116-1710, D1-D18 wheel art 1740-1910, TITLE 1911.

## 9. Differences from the TV show

- Vowel costs $250 and needs $300 cash (TV: $250 with enough money; same price).
- No per-round structure: one shared puzzle on the whole board for all callers until someone solves it.
- Solving needs the full exact string and costs nothing, but needs moncur >= $100 (config `zero`).
- Spots: Free Spin, Surprise, Cash Letter, JACKPOT and a sticky wheel are additions; wheel top value is $1000
  after half the letters are revealed (spot 19) and normally 750.
- First-spin rules (turn1) and free-spin banking (up to 5 or unlimited) are board-specific.
- Bonus round: timed (30 s), RSTNLE given, 3 consonants plus 1 vowel, prize $10,000-$50,000 in cash (not a car),
  smartB bonus of $1500 for using only RSTNLE.
- Long-term play: millionaire and banker lists, resets by month or by banker count, "use previous funds" ($300).
