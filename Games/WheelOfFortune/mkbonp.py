#!/usr/bin/env python3
"""mkbonp.py - writes BONUP.TXT, the texts of the PETSCII bonus round (40 columns, mixed case set).

Same 41 sections (ended by 0) in the same order as BONUS.TXT, because WOF5.ASM prints them by number (psec). On the PETSCII board psec reads
BONUP.TXT instead of BONUS.TXT. Lines are wrapped here at 39 columns: the text of a section may continue a line that the program started
(the handle, an amount), so a token stands for what the program prints in between: {H} the handle (13), {M} an amount (6), {B} nothing.
Usage: python3 mkbonp.py   (writes BONUP.TXT next to this file and out/BONUP.TXT)
"""
import re, os

W = 39
Y = "\x19"
def c(x): return Y + x
N = c("n1")
TOK = {"{H}": ("\x03", 13), "{M}": ("\x02", 6), "{B}": ("\x01", 0)}


def vis(w):
    w = re.sub("\x19..", "", w)
    n = 0
    for ch in w:
        n += {"\x03": 13, "\x02": 6, "\x01": 0}.get(ch, 1)
    return n


def wrap(text):
    """text: words, colour codes (^Yxx), tokens and \n for a hard break. Returns the text with n1 at the wrapped places."""
    for t, (ch, _) in TOK.items():
        text = text.replace(t, ch)
    out = []
    for para in text.split("\n"):
        line = ""
        n = 0
        res = ""
        for w in para.split(" "):
            wl = vis(w)
            if line != "" and n + 1 + wl > W:
                res += line + N
                line, n = w, wl
            else:
                line = (line + " " + w) if line != "" else w
                n = vis(line)
        res += line
        out.append(res)
    return N.join(out)


def split(text):
    return re.split("[\x01\x02\x03]", wrap(text))


S = [""] * 41
S[0] = ""                                              # (the screen is cleared by the program)
S[1] = N + c("ca")
s = split("{H}" + c("c6") + "\nis eligible to play the " + c("cf") + "BONUS Round" + c("c6") + "...\n\n" + c("c6") + "Would " + c("cb") + "YOU " + c("c6")
          + "like to " + c("ca") + "Play " + c("c6") + "the " + c("cf") + "Bonus Round" + c("c6") + "?\n" + c("c7") + "[" + c("ca") + "Yes" + c("c7") + "]" + c("c6") + ": " + c("ca"))
S[2] = s[1]
S[3] = "Yes!" + N
S[4] = c("c9") + "No." + N
S[5] = c("c6") + " declines playing! Why?!?" + N
S[6] = c("cf") + "Alright" + c("c6") + ", the challenge is accepted..." + N
S[7] = c("c9") + "No bonus puzzle could be found." + N
# the title: a thin frame like the rest of the board
S[8] = N + c("c9") + "o" + "-" * 34 + "o" + N + c("c9") + "|" + c("cb") + ">X<" + c("ce") + " Welcome to the Bonus Round " + c("cb") + ">X<" + c("c9") + "|" + N \
       + c("c9") + "o" + "-" * 34 + "o" + N + N
s = split(c("c6") + "Ryan explains the " + c("cf") + "Bonus Round" + c("c6") + ", " + c("cb") + '"' + c("ca")
          + "You'll be trying to solve a puzzle in a set amount of time. We'll give you the letters " + c("ce") + "R" + c("ca") + ", " + c("ce") + "S" + c("ca") + ", "
          + c("ce") + "T" + c("ca") + ", " + c("ce") + "N" + c("ca") + ", " + c("ce") + "L" + c("ca") + ", and " + c("ce") + "E" + c("ca") + ". {B}You can also be asked for "
          + c("c6") + "three" + c("ca") + " more consonants, and " + c("c6") + "one" + c("ca") + " more vowel. If you can solve the " + c("cf") + "Bonus Puzzle " + c("ca")
          + "before time runs out, you'll win today's " + c("cb") + "Cash " + c("cd") + "Prize" + c("ca") + " of " + c("c2") + "$" + c("cb") + "{M}" + c("ca") + " "
          + c("cf") + "bucks" + c("ca") + "!" + c("cb") + '"' + "\n\n")
S[9], S[10], S[11] = s[0], s[1], s[2]
S[12] = wrap(c("c6") + "Would " + c("cb") + "YOU " + c("c6") + "like to use " + c("cf") + "Smart Bonus Letters" + c("c6") + "? " + c("c7") + "[" + c("ca") + "No" + c("c7") + "]" + c("c6") + ": " + c("ca"))
S[13] = N + wrap(c("c6") + "If you think you can solve the Bonus Puzzle " + c("c9") + "without any additional letters" + c("c6") + ", and you " + c("cb") + "SOLVE " + c("c6")
                 + "the puzzle, we'll give you " + c("c2") + "$" + c("cb") + "1,500 " + c("cf") + "bucks" + c("c6") + ", in addition to your other winnings!\n\nWant to enter "
                 + c("ca") + "additional " + c("c6") + "letters now? " + c("c7") + "[" + c("ca") + "Yes" + c("c7") + "]" + c("c6") + ": ")
S[14] = N + c("c6") + "Enter " + c("ca") + "three" + c("c7") + "(" + c("ca") + "3" + c("c7") + ") " + c("c6") + "more " + c("cb") + "consonants" + c("c9") + ": " + c("ca")
S[15] = N + c("c6") + "  Enter " + c("ca") + "one" + c("c7") + "(" + c("ca") + "1" + c("c7") + ") " + c("c6") + "more  " + c("cb") + "vowel " + c("c6") + "now" + c("c9") + ": " + c("ca")
S[16] = N + N + wrap(c("c6") + "Vanna nudges Ryan to bring him out of his stupor, " + c("cb") + '"' + c("ca")
                     + "Start typing your answer as soon as you see the entire screen, as the timer will begin counting down immediately! Alright, press any key when you're ready to start the "
                     + c("cf") + "Bonus Round" + c("ca") + "!" + c("cb") + '"') + N
S[17] = N + c("c9") + "o" + "-" * 36 + "o" + N + c("c9") + "|" + c("cc") + ">X<" + c("cf") + " Can You Win the Bonus Round? " + c("cc") + ">X<" + c("c9") + "|" + N \
        + c("c9") + "o" + "-" * 36 + "o" + N + N
S[18] = c("c6") + "The Bonus Prize is" + c("c9") + ": " + c("c2") + "$" + c("cb")
S[19] = " " + c("cf") + "bucks" + c("c6") + "!" + N + N
S[20] = c("c6") + "Letters given" + c("c9") + ": "
S[21] = c("cd") + "R" + c("ce") + "-" + c("cd") + "S" + c("ce") + "-" + c("cd") + "T" + c("ce") + "-" + c("cd") + "N" + c("ce") + "-" + c("cd") + "L" + c("ce") + "-" + c("cd") + "E"
S[22] = N + N + c("c6") + "The Bonus Clue is" + c("c9") + ": " + c("ca")
S[23] = N + N + c("c6") + "The Bonus Puzzle is" + c("c9") + ":" + N + c("cb")
S[24] = N + N + c("c6") + "Your Bonus Guess is" + c("c9") + ":" + N + c("cd")
S[25] = N + N + c("ca")
s = split("{H}" + c("c9") + "\nran out of time " + c("c6") + "in the " + c("cf") + "Bonus Round" + c("c6") + "!\nRyan looks at Vanna and frowns, " + c("cb") + '"' + c("ca")
          + "I'm sorry, but time has run out. Hopefully, we'll see you in another " + c("cf") + "Bonus Round " + c("ca") + "sometime soon!" + c("cb") + '"' + "\n")
S[26] = s[1]
S[27] = N + c("cf") + "The " + c("ce") + "Bonus Puzzle " + c("cf") + "was" + c("c9") + ":" + N + c("cb")
S[28] = N + N + c("ca")
s = split("{H}" + c("c9") + "\nincorrectly guessed " + c("c6") + "the " + c("cf") + "Bonus Puzzle" + c("c6") + "!\nLooking at the white card in his hand, Ryan walks over to you, "
          + c("cb") + '"' + c("ca") + "I'm sorry, but that's an incorrect guess of this " + c("cf") + "Bonus Puzzle" + c("ca") + ". Better luck next time, eh?" + c("cb") + '"' + "\n")
S[29] = s[1]
S[30] = N + N + c("cf") + "Congratulations " + c("c6") + "to " + c("ca")
s = split("{H}" + c("c6") + "\nwho just " + c("cb") + "SOLVED " + c("c6") + "the " + c("cf") + "BONUS Puzzle" + c("c6") + "!\nJumping up and down, you grab Vanna in a bear hug and she squeals. Ryan confronts you, "
          + c("cb") + '"' + c("ca") + "Calm down, great job, you solved today's " + c("cf") + "Bonus Puzzle" + c("ca") + ", and win\n" + c("c2") + "$" + c("cb") + "{M} " + c("cf") + "bucks " + c("ca") + "doing it!" + c("cb") + '"')
S[31] = s[1]
S[32] = s[2] + N + N + wrap(c("c6") + "Ryan continues, " + c("cb") + '"' + c("ca") + "you've also just won:" + c("cb") + '"') + N
s = split(N + c("c6") + "You have also won " + c("c2") + "$" + c("cb") + "{M} " + c("cf") + "bucks " + c("c6") + "as the " + c("ce") + "Smart Bonus Prize " + c("c6") + "winner!\n")
S[33] = s[0]
S[34] = s[1]
s = split(N + c("c6") + "Ryan says, " + c("cb") + '"' + c("cd") + "{H}" + c("ca") + ", you " + c("c9") + "broke " + c("ca") + "the old " + c("cf") + "MOST BONUS WINS " + c("ca") + "Record!" + c("cb") + '"' + "\n")
S[35] = s[0]
S[36] = s[1]
s = split(N + c("c6") + "Ryan says, " + c("cb") + '"' + c("cd") + "{H}" + c("ca") + ", you " + c("c9") + "broke " + c("ca") + "the old " + c("cf") + "MOST BONUS CASH " + c("ca") + "Record!" + c("cb") + '"' + "\n")
S[37] = s[0]
S[38] = s[1]
S[39] = N + wrap(c("c6") + "Ryan says, " + c("cb") + '"' + c("ca") + "you've won more than " + c("cb") + "One Million " + c("ca") + "dollars! Adding you to the " + c("ce")
                 + "Bonus Round Millionaires List" + c("ca") + "!" + c("cb") + '"') + N
S[40] = N + c("c6") + "Press any key" + c("c9") + ": "

# the handle is printed at the start of a section that follows a line break: sections 26, 29 and 31 begin with the wrapped line break of the paragraph
here = os.path.dirname(os.path.abspath(__file__))
data = "\x00".join(S).encode("latin1") + b"\x00"
bad = 0
for i, t in enumerate(S):
    for ln in t.split(N):
        if vis(ln) > W:
            print("section", i, "line over", W, ":", repr(re.sub("\x19..", "", ln)))
            bad += 1
for d in (here, os.path.join(here, "out")):
    open(os.path.join(d, "BONUP.TXT"), "wb").write(data)
print(len(S), "sections,", len(data), "bytes,", bad, "long lines")
