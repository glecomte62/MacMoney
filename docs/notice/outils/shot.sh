#!/bin/zsh
# shot.sh <pid> <nom> : capture la fenêtre principale de l'app
S=/private/tmp/claude-501/s/470136172390/scratchpad
WID=$(swift -e "import CoreGraphics; let l = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as! [[String:Any]]; for w in l where (w[\"kCGWindowOwnerPID\"] as? Int) == $1 && (w[\"kCGWindowLayer\"] as? Int) == 0 { print(w[\"kCGWindowNumber\"]!) }" 2>/dev/null | head -1)
mkdir -p $S/demo/captures
screencapture -x -o -l $WID $S/demo/captures/$2.png && echo "capture $2"
