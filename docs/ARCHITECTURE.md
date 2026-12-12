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
scripts/                        test.sh, build.sh, install.sh, make-dmg.sh, make-icon.sh, LISEZ-MOI.txt
MacMoney/
  MacMoneyApp.swift             point d'entrée, RootView (préparation / reprise, sauvegarde du jour,
                                ouverture de la base, écran d'erreur avec « Créer une base vide »)
  AppSettings.swift             dossier des données, dossier par défaut, ancien dossier Comptes 95
  Logic/
    Money.swift                 centimes <-> texte
    Ledger.swift                tri, soldes courants, soldes pointé / du jour / final
    CategoryPath.swift          « Maison › Énergie » <-> arbre, clés de comparaison
    CategoryIcons.swift         mots-clés français -> symbole SF d'une catégorie
    SymbolCatalog.swift         symboles proposés pour une catégorie, recherche
    CategoryTree.swift          arbre des catégories aplati pour l'affichage
    FixedCharges.swift          charges fixes : à verser, rapprochement, états, soldes du mois
    Recurrence.swift            échéances : dates des occurrences, libellés
    Reports.swift               rapports : mois, périodes, totaux, catégories, plus grosses dépenses
    CategoryCompleter.swift     suggestions du champ Catégorie
    AccountIcon.swift           icône d'un compte : vignette d'image, choix de symboles
    BankLogo.swift              logo cherché sur le site de la banque, annuaire des banques
    CSVText.swift               lecture CSV (encodage, séparateur, guillemets)
    StatementProfile.swift      colonnes d'un relevé, lignes lues
    ImportPipeline.swift        chaîne d'import : empreintes, doublons, rapprochement, règles
    Banknotes.swift             billets : valeurs, couleurs, paliers de la liasse
    WalletCount.swift           comptage des espèces : coupures, total, encodage
    Amortization.swift          tableau d'amortissement d'un prêt ; LoanExport, LoanTermsForm, AccountBalance
    PayeeCompleter.swift        suggestions de bénéficiaires
    RegisterEntry.swift         fiche -> brouillon d'opération ; rebase : report d'une saisie sur l'état relu
    RegisterModel.swift         lignes du registre, index par identifiant, résumé, révision, filtre de recherche
    Reconciliation.swift        écart de rapprochement, passage à « rapprochée »
    AccountOrdering.swift       ordre d'affichage des comptes, déplacement (glisser-déposer, groupe)
    SidebarModel.swift          sections de la barre latérale, soldes
  Models/Models.swift           AccountGroup, Account, Transaction, Split, Category, Payee
  Preferences/AppPreferences.swift  thème, apparence, densité, colonnes par compte, fiche, groupes repliés
  Theme/                        palettes (Livre coloré, Aqua, macOS), contraste, composants thémés
  Bank/
    JWT.swift                   jeton RS256 (clé PKCS#1/PKCS#8) ; clé dans le Trousseau
    EnableBankingClient.swift   API Enable Banking (transport injectable)
    BankStatement.swift         opérations bancaires → lignes d'import
  Services/
    BankSync.swift              liaisons, autorisations, synchronisation vers « À valider »
    FixedChargeSource.swift     charges fixes : modèle → calcul, saisies
    ScheduleEngine.swift        échéances : opérations prévues, saisir, sauter, valider
    ReportSource.swift          rapports : ventilations hors virements, soldes, patrimoine
    DataLocation.swift          emplacement et ouverture de la base
    DataMigration.swift         préparation avant ouverture : iCloud évincé, base absente, reprise unique de Comptes 95
    Backup.swift                sauvegardes (API de sauvegarde en ligne de SQLite), purge
    TransactionStore.swift      création / modification / suppression, virements, brouillons ; live : relecture
                                d'une opération encore existante
    AccountStore.swift          clés de comptes, suppression de compte
    ImportInbox.swift           boîte « À valider » : mettre en attente, valider, rapprocher, ignorer
    CategoryStore.swift         catégories : créer, renommer, déplacer, compter, supprimer avec remplacement
  Import/
    XLSXReader.swift            lecture des cellules d'un classeur Excel (sans macros)
    FFMOImporter.swift          import de la feuille FFMO
    IComptaScheduleImport.swift échéances d'iCompta (paires de virements regroupées)
    IComptaReader.swift         lecture SQLite brute du fichier iCompta -> lignes
    IComptaImporter.swift       lignes -> modèles + rapport de contrôle
  Views/
    Bank/                       fenêtre Banques, configuration, relier un compte, retour macmoney://
    FixedCharges/               écran Charges fixes, fiche d'une charge, case du mois
    Schedules/                  écran Échéances et fiche d'une échéance
    Reports/                    écran Rapports, graphiques partagés, rapport mensuel PDF
    MainWindow.swift            fenêtre : barre latérale, écran courant, barre d'outils personnalisable
    RegisterCommands.swift      menu « Opérations » (⌘N, ⌘K, Rapprocher…)
    Sidebar/SidebarView.swift   groupes, comptes, glisser-déposer, menus contextuels
    Home/HomeView.swift         accueil (soldes)
    Register/                   AccountDetailView, RegisterTable, TransactionInspector (fiche), EntryFields,
                                SplitEditorSheet (Ventiler…), ReconcileSheet (Rapprocher…)
    Accounts/AccountEditorSheet.swift  création / modification / suppression d'un compte
    Import/ImportView.swift     import et rapport
    Settings/AppearanceSettingsView.swift  Réglages (⌘,)
    Loans/                      conditions du prêt, onglet Amortissement
    Categories/                 écran Catégories, feuilles d'édition et de suppression, CategoryIconView
    Inbox/                      section « À valider » du registre, import de relevé
    Rules/                      écran Règles et éditeur
    Banknotes/                  billet, liasse, billet froissé, états vides, en-tête et comptage Espèces
    AppIcon/                    dessin de l'icône et export PNG (scripts/make-icon.sh)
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
dans un dossier temporaire puis le renomme. Purge : 30 sauvegardes « jour », 10 des autres motifs, seulement
dans le dossier `Sauvegardes/` visé et seulement pour les sauvegardes du même fichier de base (celles de
Comptes 95 et la copie « avant-migration » ne sont jamais purgées). Une sauvegarde précède l'import iCompta,
la suppression d'un compte et celle d'une catégorie.

## Démarrage et reprise de Comptes 95

`DataMigration.prepare` est appelé avant chaque ouverture :

1. `MacMoney.store` (ou son journal) seulement présent sous forme de marqueur iCloud : téléchargement lancé,
   erreur « pas encore téléchargé » ; ni reprise ni base vide.
2. Base présente : marqueur « reprise faite » posé, ouverture.
3. Marqueur posé (préférence `legacyMigrationDone` ou fichier `MacMoney-reprise-faite.txt`) ou dossier choisi
   à la main : erreur « base introuvable », création d'une base vide seulement sur demande explicite.
4. Dossier par défaut (ou dossier de Comptes 95), sans marqueur : reprise de `Comptes95.store` si elle existe
   (sauvegarde « avant-migration » dans `MacMoney/Sauvegardes`, copie temporaire puis renommage, note dans
   l'ancien dossier), sinon premier lancement : base vide.

L'historique d'annulation est vidé après « Tout remplacer » et après la suppression d'un compte ; le registre
se recharge après ⌘Z / ⇧⌘Z.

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
