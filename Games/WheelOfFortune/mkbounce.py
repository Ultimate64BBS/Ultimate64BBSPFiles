#!/usr/bin/env python3
"""mkbounce.py - writes BOUNCE1.TXT, BOUNCE2.TXT and BOUNCE3.TXT: what the bouncer says (WOF1.ASM, function 4). 39 columns, for every board."""
import re, os
Y = "\x19"
def c(x): return Y + x
N = c("n1")
W = 39
def vis(s): return len(re.sub("\x19..", "", s))
def wrap(t):
    out = []
    for para in t.split("\n"):
        line = ""; res = ""
        for w in para.split(" "):
            if line and vis(line) + 1 + vis(w) > W:
                res += line + N; line = w
            else:
                line = (line + " " + w) if line else w
        out.append(res + line)
    return N.join(out)
cb, ca, c6, c9, cf, cd = c("cb"), c("ca"), c("c6"), c("c9"), c("cf"), c("cd")
T = {
 "1": N + c6 + "Ryan laughs in your face and signals for a bouncer to throw you out of the studio. You were the last player, and must wait for someone else to play.\n\nRyan tells you, " + cb + '"' + ca + "if no other players take a turn in the next " + cf + "two" + ca + " hours, we'll let you play again." + cb + '"',
 "2": N + c6 + "Ryan laughs in your face and signals for a bouncer to throw you out of the studio.\n\nAs the bouncer approaches you, you kick him in the groin and run onto the studio set. Ryan has no choice, but to let you play again!",
 "3": N + c6 + "Twiddling his thumbs, Ryan looks at his watch, then tells you, " + cb + '"' + ca + "it's been " + cf + "two" + ca + " hours since you last played, and we haven't had any new contestants, so come on down and take another spin!" + cb + '"',
}
here = os.path.dirname(os.path.abspath(__file__))
for k, t in T.items():
    data = (wrap(t) + N + N + c6 + ("Press a key" if k == "1" else "Press a key to play") + c9 + ": ").encode("latin1")
    for d in (here, os.path.join(here, "out")):
        open(os.path.join(d, "BOUNCE%s.TXT" % k), "wb").write(data)
    print(k, len(data))
