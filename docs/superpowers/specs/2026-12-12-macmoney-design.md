# Mac Money 2026 — logiciel de comptes personnels proche d'iCompta, personnalisable

Date : 2026-12-12. Remplace `2026-12-06-comptes95-design.md` (le style Windows 95 est abandonné ;
les parties toujours valables sont reprises ici).

## Objectif

Remplacer iCompta par une app macOS de comptes personnels dont la fenêtre reprend l'organisation
d'iCompta (comptes à gauche, registre, fiche de l'opération en bas), habillée par des thèmes au
choix, sans reprendre de nom, de logo ni d'image d'iCompta. L'app reprend toutes les données
d'iCompta, remplace la feuille Excel FFMO de charges fixes, importe les relevés bancaires et se
synchronise avec les banques belges via Enable Banking, ce qu'iCompta ne fait pas (son
téléchargement automatique ne couvre que la France et l'Italie).

Le socle construit dans le plan 1 de Comptes 95 (modèles, logique, services, import iCompta, tests)
est gardé ; seule l'interface est refaite.

## Nom

- Nom affiché : **Mac Money 2026**.
- Nom interne : `MacMoney` (cible XcodeGen, module, identifiant de bundle `…MacMoney`, schéma d'URL
  `macmoney://`).
- Remarque : un logiciel « MacMoney » (Survivor Software) a existé ; sans conséquence pour un usage
  personnel, à vérifier avant toute publication.
- Le dossier du code reste `Documents/XCODE/COMPTES95` pour l'instant ; dépôt GitHub prévu
  **privé**, créé seulement avec l'accord de l'utilisateur.

## Hors périmètre (version 1)

- App iPhone.
- Placements / titres, factures, devis.
- Multi-devises (une seule devise, EUR).
- Synchronisation entre plusieurs Mac (la base est un fichier dans iCloud Drive, ouverte par un seul
  Mac à la fois).
- Tableau de bord d'accueil personnalisable (envisagé avec les rapports, plan 6).

## Choix techniques

- SwiftUI + SwiftData, macOS 27, XcodeGen, Swift 5, scripts existants (`scripts/test.sh`,
  `build.sh`, `install.sh`, `make-dmg.sh`).
- Grille du registre en SwiftUI (`Table`) ; si le défilement de 10 000 opérations n'est pas fluide,
  la grille seule passe en AppKit (`NSTableView`) habillée par le thème.
- Données : `Documents/COMPTES/MacMoney/` (base `MacMoney.store` + `Sauvegardes/`). Au premier
  lancement, si `Documents/COMPTES/Comptes95/` existe et `MacMoney/` non : sauvegarde de l'ancienne
  base puis déplacement ; l'ancien dossier n'est jamais supprimé automatiquement.
- Aucun réseau sauf la synchronisation bancaire (Enable Banking), sans serveur intermédiaire.
  Exception demandée le 2026-12-12 : logo d'une banque, téléchargé depuis le site de la banque elle-même,
  seulement quand l'utilisateur clique « Chercher le logo ».

## Ce qui est gardé, remplacé, ajouté

**Gardé (plan 1, testé)** : `Models/`, `Logic/` (`Ledger`, `Reconciliation`, `PayeeCompleter`,
`CategoryPath`, `Money`, `RegisterEntry`), `Services/` (`AccountStore`, `TransactionStore`,
`Backup`, `DataLocation`), `Import/` (`IComptaReader`, `IComptaImporter` et son rapport de
contrôle), et tous leurs tests.

**Remplacé** : `Views/Win95/` et toutes les vues actuelles (`MainView`, `HomeView`, `Register/`,
`Accounts/`, `Import/`) ainsi que `Win95SmokeTests`.

**Ajouté** :
- `Theme/` : protocole / structure `Theme` et trois thèmes (voir plus bas). Les vues ne codent
  aucune couleur, police ni forme en dur : elles lisent le thème actif dans l'environnement SwiftUI.
- `Preferences/` : réglages de personnalisation, stockés dans les préférences de l'app
  (`UserDefaults`), jamais dans la base.
- `Bank/` et `Inbox/` (plan 2), puis les modules des plans suivants.

## Données (`Models/`)

Reprises de la conception Comptes 95 :

- `AccountGroup` : nom, ordre.
- `Account` : nom, type (`checking`, `savings`, `creditCard`, `loan`, `cash`, `other`), icône,
  **couleur**, groupe, ordre, caché, inclus dans le total, solde initial, numéro (IBAN),
  commentaire, seuil d'alerte, lien bancaire optionnel (`BankLink`).
- `Transaction` : compte, date, date de valeur, bénéficiaire, numéro, mémo, statut (`none`,
  `cleared` pointée, `reconciled` rapprochée), identifiant d'origine (iCompta / banque / fichier),
  virement lié (`transferPeer`), ventilations.
- `Split` : montant signé (négatif = débit), catégorie, mémo.
- `Category` : nom, parent, icône, type (dépense / revenu).
- `Payee` : nom, dernière catégorie utilisée.
- `ScheduledTransaction`, `Budget` / `BudgetLine`, `Rule`, `ImportProfile`, `FixedCharge`,
  `FixedChargeMonth` : inchangés par rapport à la conception Comptes 95 (plans 3 à 6).

Ajoutés au plan 2 :

- `BankLink` : fournisseur (`enableBanking`), identifiant de compte distant, identifiant de session,
  date d'expiration du consentement, dernière synchronisation, état (`active`, `expiringSoon`,
  `expired`, `error`). Clé privée, identifiant d'application et jetons dans le **Trousseau**.
- `InboxItem` : compte, date, date de valeur, montant, bénéficiaire brut et renommé, libellé
  bancaire, identifiant d'origine, source (`bank`, `file`), catégorie proposée, opération proposée
  pour le rapprochement, doublon probable (oui/non), état (`pending`, `ignored`).
  Une ligne validée devient une `Transaction` et la ligne est supprimée ; une ligne ignorée est
  gardée (état `ignored`) pour ne pas revenir à la prochaine synchronisation.

## Thèmes (`Theme/`)

Un `Theme` fournit, en variantes claire et sombre :
- couleurs : fond de fenêtre, barre d'outils, barre latérale (fond, texte, sélection, liseré),
  registre (fond, lignes alternées, sélection, marge), fiche, barre d'état, débit, crédit, accent ;
- matières : dégradés, relief (biseau, ombre), texture éventuelle ;
- formes : boutons (arrondi, bombé), champs (creusés ou plats), pastilles ;
- typographie : police et tailles de base (multipliées par le réglage de taille du texte).

Thèmes livrés :
- **Livre coloré** (`LedgerTheme`, défaut) : barre d'outils en dégradé cuir brun avec boutons
  crème en relief (bouton principal vert), barre latérale bleu nuit avec liseré jaune sur le compte
  sélectionné, registre papier crème avec marge rouge et lignes fines, champs creusés, fiche couleur
  parchemin ; variante sombre « papier de nuit » (papier brun foncé, encre claire).
- **Aqua** (`AquaTheme`) : dégradés gris, boutons bombés, barre latérale bleu-gris, sélection bleue
  brillante, champs creusés.
- **macOS** (`ModernTheme`) : composants système standard, couleur d'accent.

Débits toujours rouges, crédits toujours verts, teinte adaptée au thème et au mode. Le changement
de thème s'applique en direct.

## Préférences (`Preferences/`)

- `theme` (`ledger` par défaut), `appearance` (`system`, `light`, `dark`), accent par thème.
- `density` (`compact`, `normal`, `comfortable`), `textScale`, `alternatingRows`.
- Colonnes du registre **par compte** : liste ordonnée des colonnes visibles et leurs largeurs ;
  défaut commun pour les comptes jamais réglés ; option Débit/Crédit séparés ou Montant unique.
- Barre latérale : groupes repliés, affichage des soldes, comptes cachés visibles ou non.
- Hauteur et visibilité de la fiche du bas.
- Valeurs inconnues ou illisibles → valeurs par défaut, sans erreur.

## Écrans

Fenêtre macOS standard, menus Mac en haut de l'écran.

- **Barre d'outils** (personnalisable, système Mac standard) : Nouvelle opération, Pointer,
  Rapprocher, Importer, Synchroniser les banques, Recherche.
- **Barre latérale** :
  - en haut : Accueil, Charges fixes, Échéances, Budget, Rapports (grisés tant que leur plan n'est
    pas construit) ;
  - en dessous : groupes de comptes repliables ; pour chaque compte, pastille de couleur, icône,
    solde (affichable ou non), badge du nombre de lignes « À valider », marque « à reconnecter » ;
  - glisser-déposer pour l'ordre et les groupes, clic droit pour modifier / cacher.
- **Registre** :
  - colonnes disponibles : Date, Date de valeur, N°, Bénéficiaire, Catégorie, Mémo, Débit, Crédit
    (ou Montant), Statut, Solde ;
  - clic droit sur l'en-tête pour afficher / masquer, colonnes déplaçables et redimensionnables,
    réglages mémorisés par compte ;
  - tri par colonne, recherche dans le compte ;
  - clic sur la colonne Statut = pointer / dépointer ;
  - section repliable « À valider » en tête (plan 2).
- **Fiche en bas** (redimensionnable, masquable) : date, date de valeur, bénéficiaire (complétion
  et catégorie associée), montant, catégorie, n°, mémo, statut, ventilations (petite liste),
  virement vers un autre compte. Enregistrement au fil de la saisie, Annuler (⌘Z). Sans sélection :
  « Nouvelle opération ».
- **Barre d'état** : solde pointé, à pointer, solde final, solde à date.
- **Rapprochement** : feuille ; solde de fin du relevé saisi, différence affichée pendant le
  pointage, validation qui passe les opérations pointées en rapprochées.
- **Accueil** : soldes par compte et total ; plus tard échéances des 10 jours, charges fixes du
  mois, banques à reconnecter.
- **Fiche d'un compte** : nom, type, groupe, couleur, icône, IBAN, solde initial, seuil d'alerte,
  inclus dans le total, caché, liaison bancaire (plan 2).
- **Importer** : iCompta (une fois, avec son rapport de contrôle) ; plus tard relevés et FFMO.
- **Réglages (⌘,)**, onglet Apparence : thème, clair / sombre / système, accent, densité, taille du
  texte, lignes alternées. Plan 2 : onglet Banques (connexion Enable Banking, synchronisation au
  lancement).

## Synchronisation bancaire (plan 2)

`Bank/EnableBankingClient` : API Enable Banking en mode restreint gratuit (comptes de l'utilisateur
uniquement), requêtes signées par un JWT RS256 produit par l'app.

- **Mise en place** : assistant pas à pas pour créer l'application sur le portail Enable Banking,
  import du fichier de clé privée ; clé et identifiant d'application dans le Trousseau.
- **Relier un compte** : depuis la fiche du compte, choix du pays (Belgique par défaut) et de la
  banque, autorisation dans le navigateur (itsme / app bancaire), retour dans l'app, association
  compte distant ↔ compte local. Le mode de retour (`macmoney://` ou adresse locale de bouclage)
  est fixé au début du plan 2 selon ce que le portail accepte, vérifié dans le bac à sable.
- **Synchroniser** : bouton de la barre d'outils, et option « au lancement ». Pour chaque compte
  relié : opérations depuis la dernière synchronisation moins 3 jours, puis chaîne d'import.
- **Consentement** (180 jours) : alerte 14 jours avant dans l'accueil et sur le compte ; compte
  « à reconnecter » une fois expiré.

## Relevés en fichier (plan 2)

`Import/StatementImporter` : CSV et JSON selon `ImportProfile` (profils repris d'iCompta), aperçu
des premières lignes avant import, puis même chaîne d'import que la banque.

## Chaîne d'import commune (plan 2, fonctions pures)

1. **Doublons** : même identifiant d'origine → écarté sans affichage ; sinon même montant, date
   ±2 jours et bénéficiaire proche → « doublon probable » signalé dans la boîte.
2. **Règles** : catégorie proposée, bénéficiaire renommé.
3. **Rapprochement proposé** : opération du registre non pointée, même montant, date ±5 jours
   (saisie à la main ou générée par une échéance).

## Boîte « À valider » (plan 2)

- Section repliable en tête du registre du compte, badge dans la barre latérale.
- Par ligne : **Valider** (entre dans le registre, statut pointée), **Rapprocher** (fusion avec
  l'opération proposée, qui reçoit l'identifiant d'origine et passe pointée), **Ignorer**
  (mémorisé).
- Correction possible dans la fiche du bas avant validation ; « Tout valider » pour les lignes sans
  doublon probable.

## Charges fixes, échéances, budget, rapports (plans 3 à 6)

Conception inchangée par rapport à `2026-12-06-comptes95-design.md` (import FFMO,
`FixedChargesCalculator`, `FixedChargeMatcher`, grille charges × mois ; échéances ; budget ;
rapports). Leurs écrans s'ouvrent depuis la barre latérale et suivent le thème actif. Le pointage
automatique des charges fixes s'appuie sur les opérations validées depuis la boîte.

## Erreurs

| Cas | Comportement |
|---|---|
| Écart au contrôle de l'import iCompta | import annulé en entier, comptes en écart listés |
| Migration `Comptes95/` → `MacMoney/` impossible | message, ancienne base intacte, choix du dossier |
| Relevé illisible / colonnes changées | message clair + aperçu, rien importé |
| Consentement expiré ou refusé | compte « à reconnecter », les autres comptes continuent |
| Erreur réseau / API sur un compte | message, nouvelle tentative possible ; pour ce compte tout ou rien dans la boîte |
| Clé Enable Banking absente ou invalide | synchronisation désactivée, assistant proposé |
| Base inaccessible (iCloud) | message et choix du dossier |
| Préférences illisibles | valeurs par défaut |

Sauvegarde automatique de la base avant chaque import, chaque synchronisation et une fois par
jour ; 30 dernières gardées.

## Tests

Données fictives uniquement, générées par les tests ; aucune donnée réelle dans le dépôt.

- Plan 1 (interface) : tests du socle gardés et verts ; préférences (lecture / écriture, colonnes
  par compte, défauts, valeurs illisibles) ; complétude des trois thèmes (clair et sombre) ;
  migration du dossier de données ; tests de fumée de chaque écran dans les trois thèmes.
- Plan 2 : chaîne d'import (doublons, règles, rapprochement) ; boîte (valider, rapprocher, ignorer,
  tout valider) ; client Enable Banking contre des réponses fictives enregistrées ; signature JWT ;
  états du consentement ; puis essai dans le bac à sable Enable Banking avant les vrais comptes.
- Essais réels uniquement sur des **copies** de la base et de `2023.cdb` ; seuls des totaux sont
  regardés.

## Ordre de construction

1. **Nouvelle interface** : renommage MacMoney, migration du dossier de données, thèmes,
   préférences, fenêtre (barre latérale, registre, fiche du bas, barre d'état), rapprochement,
   comptes, écran d'import iCompta. Retrait des vues Windows 95.
2. **Enable Banking + boîte « À valider » + relevés CSV/JSON** (bascule depuis iCompta possible).
3. Charges fixes + import FFMO.
4. Échéances.
5. Budget.
6. Rapports (et éventuellement tableau de bord personnalisable).
   Demande du 2026-12-12 : **rapport mensuel en PDF, très agréable à lire** (mise en page soignée,
   graphiques). Contenu, présentation et déclenchement (à la demande ou automatique) à concevoir avec
   l'utilisateur au début du plan 6.
   **Décidé le 2026-12-12** (avancé avant charges fixes, échéances et budget, à la demande de l'utilisateur) :
   - écran Rapports : période au choix (ce mois, mois dernier, 3 mois, 12 mois, cette année, l'an dernier) ;
     revenus / dépenses / solde ; dépenses par catégorie (anneau + tableau dépliable par sous-catégorie) ;
     revenus et dépenses par mois sur 12 mois (barres) ; patrimoine sur 12 mois (courbe) ;
   - rapport mensuel PDF **à la demande** (« Rapport PDF du mois… », mois au choix, enregistré dans
     `Rapports/` à côté des données puis ouvert dans Aperçu), **au style du thème** en version claire,
     A4, trois pages : synthèse du mois (comparée au mois précédent et à la moyenne des 12 mois
     précédents) et dépenses par catégorie ; détail des catégories, soldes des comptes début / fin de mois
     et patrimoine sur 12 mois ; plus grosses dépenses, bénéficiaires principaux, revenus et dépenses sur
     12 mois ;
   - **virements entre comptes exclus** des revenus et dépenses (liés ou non) ; opérations prévues exclues ;
   - revenu ou dépense selon le type de la catégorie principale (un remboursement réduit la dépense), sans
     catégorie : selon le signe ; comptes « inclus dans le total » seulement.

iCompta reste installé pendant toute la transition.
