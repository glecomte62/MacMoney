# Comptes 95

Application macOS de comptes personnels, au style des anciens logiciels Windows 95 : un registre dense,
une ligne de saisie en bas, des soldes qui se lisent d'un coup d'œil. Créée par Guillaume LECOMTE.

Fonctions de la version 1.0 : comptes et groupes de comptes, registre avec ligne de saisie et complétion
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

L'app n'est pas signée : au premier lancement, clic droit sur Comptes95 puis « Ouvrir ».
`scripts/make-dmg.sh` fabrique un installeur `dist/Comptes95-<version>.dmg`.

## Emplacement des données

Par défaut : `~/Library/Mobile Documents/com~apple~CloudDocs/Documents/COMPTES/Comptes95/` (iCloud Drive).
Le dossier contient la base `Comptes95.store` et le dossier `Sauvegardes/`. Si la base ne peut pas être
ouverte, l'app propose de choisir un autre dossier (le choix est mémorisé).

## Scripts

| Script | Rôle |
| --- | --- |
| `scripts/test.sh` | génère le projet, lance les tests, affiche `TESTS OK` ; une classe : `scripts/test.sh -only-testing:Comptes95Tests/<Classe>` |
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
