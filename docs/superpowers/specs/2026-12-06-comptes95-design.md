# Comptes 95 — logiciel de comptes personnels au style Windows 95

Date : 2026-12-06

## Objectif

Remplacer iCompta par une app macOS de comptes personnels dont l'intérieur reprend l'esprit des
logiciels de comptes de l'époque Windows 95 (gris biseauté, barre d'outils à gros boutons,
registre « livre de comptes »), sans reprendre de nom ni de logo existant. L'app reprend toutes les
données d'iCompta, remplace la feuille Excel FFMO de charges fixes, importe les relevés bancaires
et se synchronise avec les banques.

## Hors périmètre (version 1)

- App iPhone (iCompta Mobile n'est plus utilisé après la bascule).
- Placements / titres (une seule opération d'investissement dans iCompta), factures, devis.
- Multi-devises (une seule devise, EUR).
- Synchronisation iCloud entre plusieurs Mac (la base est un fichier dans iCloud Drive, ouverte par
  un seul Mac à la fois).

## Choix techniques

- SwiftUI + SwiftData, macOS 27, XcodeGen, Swift 5, mêmes scripts que SuiviSanté
  (`scripts/test.sh`, `build.sh`, `install.sh`, `make-dmg.sh`).
- Grille du registre en SwiftUI ; si le défilement de 10 000 opérations n'est pas fluide, la grille
  seule passe en AppKit (`NSTableView` habillée Windows 95).
- Code : `Documents/XCODE/COMPTES95`, dépôt GitHub **privé**.
- Données : `Documents/COMPTES/Comptes95/` (base SwiftData `Comptes95.store` + `Sauvegardes/`).
- Aucun réseau sauf la synchronisation bancaire (Enable Banking).

## Données (`Models/`)

- `AccountGroup` : nom, ordre.
- `Account` : nom, type (`checking`, `savings`, `creditCard`, `loan`, `cash`, `other`), icône,
  groupe, ordre, caché, inclus dans le total, solde initial, numéro (IBAN), commentaire, seuil
  d'alerte, lien bancaire optionnel (`BankLink`).
- `Transaction` : compte, date, date de valeur, bénéficiaire, numéro (CB, VIR, CHQ…), mémo, statut
  (`none`, `cleared` pointée, `reconciled` rapprochée), identifiant d'origine (iCompta / banque /
  fichier) pour les doublons, virement lié (`transferPeer`), ventilations.
- `Split` : montant signé (négatif = débit), catégorie, mémo. Une opération simple = une ventilation.
- `Category` : nom, parent (arbre « Maison › Énergie »), icône, type (dépense / revenu).
- `Payee` : nom, dernière catégorie utilisée (complétion).
- `ScheduledTransaction` : modèle d'opération + récurrence (jours, semaines, mois, années, intervalle),
  prochaine date, date de fin optionnelle, saisie automatique ou proposée, rappel N jours avant.
- `Budget` / `BudgetLine` : année, catégorie, montant par mois (ou montant unique réparti).
- `Rule` : conditions (bénéficiaire/mémo contient, montant entre, compte) → actions (catégorie,
  bénéficiaire renommé, statut).
- `ImportProfile` : banque, format (CSV/JSON), encodage, séparateur, format de date, séparateur
  décimal, correspondance des colonnes, compte cible — repris d'iCompta.
- `FixedCharge` : nom, montant prévu, périodicité (`monthly` ou `annual` avec mois de paiement),
  compte (« Frais fixes »), critère de rapprochement (bénéficiaire contient / règle), actif.
- `FixedChargeMonth` : charge, année, mois, montant réel, opération liée, état (`paid`, `mismatch`,
  `missing`, `expected`), forcé à la main.
- `BankLink` : fournisseur (`enableBanking`), identifiant de compte distant, date d'expiration du
  consentement, dernière synchronisation. Clé privée et jetons dans le **Trousseau**, jamais en base.

## Import iCompta (une fois)

`Import/IComptaImporter` ouvre le `.cdb` (SQLite, tables `ICAccount`, `ICAccountsGroup`,
`ICTransaction`, `ICTransactionSplit`, `ICCategory`, `ICScheduledTransaction(+Split)`, `ICBudget*`,
`LARule`/`LACondition`/`LAAction`, `ICImportPlugin`) **en lecture seule** sur une copie.

- Reprend comptes, groupes, opérations, ventilations, catégories, bénéficiaires, échéances, budgets,
  règles et profils d'import ; relie les virements entre comptes.
- Les opérations futures d'iCompta (échéances déjà générées) sont reprises telles quelles.
- **Rapport de contrôle** : par compte, solde et nombre d'opérations côté iCompta et côté Comptes 95.
  Tout écart → import annulé (rien n'est enregistré), comptes en écart listés.
- Le fichier source est choisi par l'utilisateur (par défaut `Documents/COMPTES/2023.cdb`).

## Charges fixes (remplace FFMO)

`Import/FFMOImporter` lit le `.xlsm` (OOXML, macros jamais exécutées) : feuille
`FraisFixesMensuels`, lignes du bloc « Frais fixes Mensuels obligatoires » → charges mensuelles
(montant de la colonne D), lignes du bloc « Frais obligatoires durant l'année » → charges annuelles
(mois = colonne non vide, montant de la cellule), solde de début d'année du compte.

`Logic/FixedChargesCalculator` (pur) :
- versement du mois = Σ charges mensuelles actives + Σ charges annuelles de l'année / 12 ;
- par mois : solde début, versement, à payer prévu, solde prévu fin de mois ; réellement payé
  (opérations rapprochées), solde réel fin de mois.

`Logic/FixedChargeMatcher` (pur) : pour chaque charge et mois, cherche dans le compte « Frais
fixes » une opération débit du mois qui répond au critère ; montant égal → `paid`, différent →
`mismatch` (écart affiché), aucune après la date habituelle + 5 jours → `missing`, sinon
`expected`. Un état forcé à la main n'est jamais écrasé.

## Relevés bancaires (fichiers)

`Import/StatementImporter` : CSV et JSON selon `ImportProfile`. Aperçu des premières lignes avant
import ; doublons détectés (identifiant d'origine, sinon date ±2 jours + montant + bénéficiaire
proche) ; règles appliquées ; rapprochement avec les opérations saisies à la main ou générées par
les échéances (même montant, date ±5 jours) ; statut « pointée » par défaut selon le profil.

## Synchronisation bancaire

`Bank/EnableBankingClient` : API Enable Banking en mode restreint gratuit (comptes de l'utilisateur
uniquement). Application enregistrée par l'utilisateur sur le portail Enable Banking (guide pas à
pas dans l'app) ; clé privée importée dans le Trousseau ; JWT signé RS256.

- Relier un compte : choix de la banque, autorisation dans le navigateur (itsme / app bancaire),
  retour par une URL `comptes95://`, association compte distant ↔ compte local.
- « Synchroniser les banques » : nouvelles opérations depuis la dernière synchronisation (moins
  3 jours de recouvrement), puis même chaîne que les fichiers (doublons, règles, rapprochement,
  pointage des charges fixes).
- Consentement valable 180 jours : alerte 14 jours avant l'échéance, compte « à reconnecter » après.
- Banque absente ou en erreur : les autres comptes continuent ; l'import de fichiers reste disponible.

## Écrans

Fenêtre macOS standard (menus Mac en haut de l'écran) ; tout l'intérieur en style Windows 95 :
composants `Win95Button`, `Win95Panel` (relief / creusé), `Win95Tabs`, `Win95Toolbar`,
`Win95StatusBar`, police Tahoma 11, palette gris `#c0c0c0`, bleu marine `#000080`, sélection bleu
marine, lignes alternées vert pâle.

- **Barre d'outils** : Accueil, Registre, Charges fixes, Échéances, Budget, Rapports, Importer,
  Comptes.
- **Registre** : onglets des comptes visibles (les autres dans « ▸ N autres ») ; colonnes Date, N°,
  Bénéficiaire, Catégorie, Mémo, Débit, R, Crédit, Solde ; ligne de saisie en bas (Tab entre
  champs, complétion du bénéficiaire et de sa catégorie, Entrée pour enregistrer) ; ventilation dans
  une feuille ; clic sur R = pointer ; barre d'état : solde pointé, à pointer, solde final ;
  rapprochement avec un relevé (solde de fin saisi, différence affichée).
- **Charges fixes** : grille charges × mois (vert payé, rouge écart / non passé, jaune attendu),
  montant à verser, soldes prévu et réel ; clic sur une case : opération liée, forcer l'état.
- **Échéances** : liste avec prochaine date, saisir maintenant / sauter / modifier.
- **Budget** : par mois, barres prévu / réel par catégorie (rouge si dépassé).
- **Rapports** : dépenses par catégorie (camembert), revenus / dépenses par mois (histogramme),
  évolution du patrimoine (courbe) ; période au choix ; impression.
- **Accueil** : soldes par compte et total, échéances des 10 jours, charges fixes du mois
  (passées / attendues, montant à verser), banques à reconnecter.
- **Importer** : iCompta (une fois), FFMO, fichier de relevé, synchroniser les banques.
- **Comptes** : liste, création, modification, ordre, groupes, liaison bancaire.

## Erreurs

| Cas | Comportement |
|---|---|
| Écart au contrôle de l'import iCompta | import annulé en entier, comptes en écart listés |
| Relevé illisible / colonnes changées | message clair + aperçu, rien importé |
| Consentement bancaire expiré ou refusé | compte « à reconnecter », autres comptes synchronisés |
| Erreur réseau / API | message, nouvelle tentative possible, aucune donnée partielle |
| Base inaccessible (iCloud) | message et choix du dossier |

Sauvegarde automatique de la base avant chaque import et une fois par jour, 30 dernières gardées.

## Tests

Données fictives uniquement, générées par les tests.

- Logique : soldes, rapprochement, récurrences, règles, doublons, calculs et rapprochement des
  charges fixes, budgets, agrégats des rapports.
- Importeurs : faux `.cdb` (SQLite créé par le test avec le schéma iCompta utile), faux `.xlsm`,
  CSV/JSON fictifs ; client Enable Banking contre des réponses enregistrées fictives.
- Essai réel sur des **copies** de `2023.cdb` et de `FFMO_GUILLAUME_2026.xlsm` : seuls les totaux du
  rapport de contrôle sont regardés.
- Synchronisation testée dans le bac à sable Enable Banking avant les vrais comptes.

## Ordre de construction

1. Socle : modèles, composants Windows 95, registre et saisie, comptes.
2. Import iCompta + rapport de contrôle (bascule possible à partir d'ici).
3. Charges fixes + import FFMO.
4. Relevés en fichier.
5. Échéances.
6. Budget.
7. Rapports.
8. Synchronisation bancaire.

iCompta reste installé pendant toute la transition.
