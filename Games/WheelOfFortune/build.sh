#!/bin/bash
# Builds the PFile parts (WOF.PF, WOF1.PF .. WOF7.PF) into build/<NAME>/ with sdk/pfbuild.py of the Ultimate64BBS repo.
# Usage: bash build.sh [path to Ultimate64BBS, default ../Ultimate64BBS]
cd "$(dirname "$0")"
U64="${1:-../Ultimate64BBS}"
for n in "WOF.ASM WOF" "WOF1.ASM WOF1" "WOF2.ASM WOF2" "WOF3.ASM WOF3" "WOF4.ASM WOF4" "WOF5.ASM WOF5" "WOF6.ASM WOF6" "WOF7.ASM WOF7"; do
  python3 "$U64/sdk/pfbuild.py" $n --title "Wheel of Fortune" --out build || exit 1
done
echo "Deploy: build/*/*.PF + BONUS.TXT DOCS.TXT WOF.CFG GAME.ANS PRIZE*.ANS + out/P*.TXT -> LOCAL/MODULES/PFILES/WOF/ (parts are named WOF1.PF ..)"
