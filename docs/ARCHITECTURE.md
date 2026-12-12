# Architecture — Mac Money 2026

SwiftUI + SwiftData, Swift 5 (mode de langage), macOS 27. Projet généré par XcodeGen (`project.yml`).

## Principes

- **Montants en centimes entiers** (`Int`), jamais en `Double` : `Money` convertit « 1 234,56 » et les
  centimes dans les deux sens.
- **Logique pure séparée des vues et testée** (`Logic/`) : soldes, complétion, saisie, rapprochement.
- **Écritures par des services** (`TransactionStore`, `AccountStore`) : les vues ne manipulent pas
  directement les relations ; chaque écriture fait un `save()` ou un `rollback()`.
- **Thèmes maison** (`Theme/` : palettes testées pour le contraste, injectées par l'environnement SwiftUI), sans dépendance externe.

## Fichiers

```
project.yml                     XcodeGen
scripts/                        test.sh, build.sh, install.sh, make-dmg.sh, LISEZ-MOI.txt
MacMoney/
  MacMoneyApp.swift            point d'entrée, RootView (sauvegarde du jour, ouverture de la base)
  AppSettings.swift             dossier des données
  Logic/
    Money.swift                 centimes <-> texte
    Ledger.swift                tri, soldes courants, soldes pointé / du jour / final
    CategoryPath.swift          « Maison › Énergie » <-> arbre, clés de comparaison
    PayeeCompleter.swift        suggestions de bénéficiaires
    RegisterEntry.swift         ligne de saisie -> brouillon d'opération
    Reconciliation.swift        écart de rapprochement, passage à « rapprochée »
  Models/Models.swift           AccountGroup, Account, Transaction, Split, Category, Payee
  Services/
    DataLocation.swift          emplacement et ouverture de la base
    Backup.swift                sauvegardes (API de sauvegarde en ligne de SQLite)
    TransactionStore.swift      création / modification / suppression, virements, brouillons
    AccountStore.swift          suppression de compte
  Import/
    IComptaReader.swift         lecture SQLite brute du fichier iCompta -> lignes
    IComptaImporter.swift       lignes -> modèles + rapport de contrôle
  Views/
    (voir le plan 1 dans docs/superpowers/plans pour le détail : Theme/, Preferences/, Views/Sidebar, Register, Home…)
    MainView.swift              barre d'outils + écran courant
    HomeView.swift              accueil
    Register/                   registre, ligne, ligne de saisie, éditeur, rapprochement
    Accounts/AccountsView.swift comptes et groupes
    Import/ImportView.swift     import et rapport
MacMoneyTests/                 un fichier de tests par unité ; IComptaFixture fabrique un faux .cdb
```

## Modèle de données

Un compte appartient à un groupe (optionnel). Une opération (`Transaction`) porte une ou plusieurs
ventilations (`Split` : montant, catégorie, mémo, ordre) ; son montant est la somme des ventilations.
Un **virement** est une paire d'opérations (une par compte) partageant le même `transferGroupID`,
maintenues synchrones par `TransactionStore`. Une ventilation peut aussi mémoriser `transferAccount`
(compte de l'autre côté), utile pour les virements importés non liés ; il est conservé tant que la
catégorie reste vide. Les bénéficiaires (`Payee`) retiennent leur nombre d'usages et leur dernière
catégorie pour la complétion.

## Sauvegardes

`Backup.run` copie la base via l'API de sauvegarde en ligne de SQLite (cohérente avec le journal WAL)
dans un dossier temporaire puis le renomme. Purge : 30 sauvegardes « jour », 10 des autres motifs.

## Conversion iCompta

`IComptaReader` lit le fichier `.cdb` (SQLite) depuis une **copie temporaire** ; l'original n'est jamais
ouvert en écriture. `IComptaImporter` convertit dans un contexte dédié, sans enregistrement automatique :
comptes, groupes, catégories, opérations, ventilations, virements, bénéficiaires.

Choix de conversion : opérations annulées ignorées ; état verrouillé -> rapprochée, pointé -> pointée,
planifié -> opération prévue ; avec `useSumOfSplits = 0`, les ventilations sont ramenées au montant de
l'opération (la première sans montant reçoit le reste, sinon une ventilation d'écart est ajoutée) ; deux
opérations ne sont liées en virement que si chacune a une seule ventilation, sans chaîne, et
`transferAccount` n'est pas renseigné quand les deux côtés sont dans le même compte.

**Contrôle indépendant** : le côté « source » (nombre d'opérations et somme par compte, ventilations,
montants illisibles) est calculé à partir des lignes brutes, sans passer par le code d'insertion, puis
comparé à une relecture du contexte. Le contexte n'est enregistré que si tout concorde ; sinon rollback
et rien n'est importé. Les avertissements (catégorie inconnue, virements non liés, ventilations
rééquilibrées) ne bloquent pas.
