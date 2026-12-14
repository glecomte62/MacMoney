#!/bin/zsh
S=/private/tmp/claude-501/s/470136172390/scratchpad; D=$S/drive
APP=~/Library/Developer/Xcode/DerivedData/MacMoney-cli/Build/Products/Release/MacMoney.app/Contents/MacOS/MacMoney
($APP -dataFolderPath $S/demo/donnees > $S/app.log 2>&1 &); sleep 7
PID=$(pgrep -f "MacMoney -dataFolderPath $S/demo"); echo $PID > $S/pid.txt
$D $PID size 1440 900; sleep 1.5; rm -f $S/demo/captures/*.png
$S/shot.sh $PID 01-accueil; $D $PID scroll 1; sleep 1.5; $S/shot.sh $PID 01b-accueil-prets
$D $PID press "Banque Exemple - Courant" prefix; sleep 2.5; $S/shot.sh $PID 02-registre
$D $PID press "Hypermarché Exemple"; sleep 1.5; $S/shot.sh $PID 02b-registre-fiche
for pair in "Charges fixes:03-charges-fixes" "Échéances:04-echeances" "Rapports:05-rapports" "Catégories:06-categories" "Règles:07-regles" "Sauvegardes:08-sauvegardes"; do
  name=${pair%%:*}; file=${pair##*:}; $D $PID press "$name" >/dev/null; sleep 2.5; $S/shot.sh $PID $file
done
$D $PID press "Rapports" >/dev/null; sleep 2; $D $PID scroll 1; sleep 1.5; $S/shot.sh $PID 05b-rapports-suite
$D $PID press "Accueil" >/dev/null; sleep 1.5
$D $PID menu "Prêt immobilier"; sleep 1; $D $PID press "Modifier…"; sleep 2; $S/shot.sh $PID 09-fiche-pret
$D $PID button "Annuler"; sleep 1.5
$D $PID button "Banques"; sleep 2; $S/shot.sh $PID 10-banques; $D $PID button "Fermer" || $D $PID button "Terminé"; sleep 1
