# Mac Money 2026

Application macOS de comptes personnels, créée par Guillaume LECOMTE.

Fenêtre organisée comme iCompta : comptes et groupes à gauche, registre au centre, fiche de
l'opération en bas. Trois thèmes au choix dans les réglages (⌘,) : **Livre coloré** (par défaut),
**Aqua** et **macOS**, chacun en clair et en sombre, avec couleur d'accent, densité et taille du
texte réglables. Colonnes du registre personnalisables par compte (clic droit sur l'en-tête),
barre d'outils personnalisable (clic droit sur la barre).
Comptes de crédit : tableau d'amortissement (taux fixe, assurance), solde égal au capital restant dû.
Catégories avec icônes (déduites du nom ou choisies) et couleurs, écran Catégories.
Billets originaux sur l'accueil et dans les comptes Espèces (comptage du portefeuille).
Import de relevés CSV dans une boîte « À valider » par compte, règles d'import.

Au premier lancement, la base de Comptes 95 (`Documents/COMPTES/Comptes95/Comptes95.store`) est
copiée vers `Documents/COMPTES/MacMoney/MacMoney.store` ; l'ancien dossier n'est jamais supprimé.

## Utilisation

- Menu **Opérations** : nouvelle opération (⌘N), pointer / dépointer (⌘K), Rapprocher…
- La fiche du bas enregistre automatiquement quand on passe à une autre opération, et n'écrase
  jamais ce qui a été modifié ailleurs (ventilation, pointage, rapprochement).

Fonctions : comptes et groupes de comptes, registre avec ligne de saisie et complétion
des bénéficiaires, ventilations, virements entre comptes, pointage, rapprochement bancaire, sauvegardes
automatiques, reprise des données d'iCompta avec rapport de contrôle.

Les écrans Charges fixes, Échéances, Budget, Rapports (ainsi que les relevés en fichier et la
synchronisation bancaire) sont annoncés dans la barre d'outils mais pas encore disponibles.

## Prérequis

macOS 27, Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen). Swift 5 (mode de langage),
SwiftUI, SwiftData, SQLite3.

## Installation

```bash
scripts/install.sh      # compile en Release et copie l'app dans /Applications
```

L'app n'est pas signée : au premier lancement, clic droit sur MacMoney puis « Ouvrir ».
`scripts/make-dmg.sh` fabrique un installeur `dist/MacMoney-<version>.dmg`.

## Emplacement des données

Par défaut : `~/Library/Mobile Documents/com~apple~CloudDocs/Documents/COMPTES/MacMoney/` (iCloud Drive).
Le dossier contient la base `MacMoney.store` et le dossier `Sauvegardes/`. Si la base ne peut pas être
ouverte, l'app propose de choisir un autre dossier (le choix est mémorisé).

## Scripts

| Script | Rôle |
| --- | --- |
| `scripts/test.sh` | génère le projet, lance les tests, affiche `TESTS OK` ; une classe : `scripts/test.sh -only-testing:MacMoneyTests/<Classe>` |
| `scripts/build.sh` | compile (Debug, ou `CONFIGURATION=Release`) |
| `scripts/install.sh` | compile en Release et installe dans `/Applications` |
| `scripts/make-dmg.sh` | fabrique le `.dmg` |

Le projet Xcode est généré par XcodeGen à partir de `project.yml` (non versionné).

## Documentation

- [Guide utilisateur](docs/GUIDE-UTILISATEUR.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Journal des versions](CHANGELOG.md)
- Spécification et plan : `docs/superpowers/`

## Données et confidentialité

Les données réelles (`*.cdb`, `*.store*`, `*.xlsm`) ne sont jamais versionnées ; les tests n'utilisent que
des données fictives.
