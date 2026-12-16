# Mac Money — module Budget (enveloppes du quotidien)

Date : 2026-12-16. Décisions prises avec l'utilisateur pendant la conception.

## But

Fixer un **plafond mensuel** pour les dépenses variables (courses, horeca, voiture, frais journaliers…), voir
où l'on en est en cours de mois, et, une fois le mois terminé, **mettre de côté le reste** sur un livret par
un virement créé en un clic. Les charges fixes restent dans leur écran (plan 8) ; le budget ne les reprend pas.

## Décisions

| Sujet | Choix |
|---|---|
| Usage | enveloppes du quotidien, pas un budget complet du mois |
| Comptes pris en compte | comptes inclus dans le total, hors prêts (mêmes règles que les rapports) |
| Fin de mois | proposer de virer le reste en épargne, montant indiqué |
| Mise de côté | bouton qui crée le virement (compte de départ → livret choisis dans les réglages) |
| Montant proposé | le **net** : Σ plafonds − Σ dépensés ; rien si le total est dépassé |
| Création des enveloppes | propositions calculées sur les 6 derniers mois complets, à cocher |
| Approche | modèles dédiés en base (A) ; ni champ sur la catégorie, ni réemploi des charges fixes |
| Historique des plafonds | aucun : le plafond actuel vaut pour tous les mois |
| Import du budget iCompta | non |

## Modèle (SwiftData, migration légère)

- `BudgetEnvelope` : `uid`, `category: Category?` (relation ; catégorie supprimée → enveloppe ignorée dans
  les calculs, puis supprimée par `BudgetStore` à l'ouverture de l'écran Budget), `monthlyCents: Int` (plafond positif), `order: Int`.
  Une catégorie a au plus une enveloppe.
- `BudgetSetup` (une seule ligne) : `fromAccountKey: String?`, `savingsAccountKey: String?`,
  `startYear: Int`, `startMonth: Int` (mois de début du budget ; par défaut celui de la création de la première
  enveloppe).
- `BudgetMonth` : `year`, `month`, `transactionUID: UUID?` (virement créé), `savedCents: Int`,
  `skipped: Bool` (« Pas ce mois-ci »).

Les trois vivent dans la base : ils partent dans les sauvegardes et reviennent avec une restauration.

## Calculs (`Logic/Budget.swift`, pur, sans SwiftData)

Entrées : les `ReportEntry` du mois (via `ReportSource.entries`, comptes inclus dans le total, prêts ignorés,
virements internes et opérations prévues exclus, remboursements compris), les enveloppes (chemin de catégorie +
plafond), le jour courant.

- **Rattachement** : une entrée va à l'enveloppe dont le chemin de catégorie est le **plus long préfixe** de son
  chemin (enveloppe la plus précise) ; aucune → ignorée.
- **Dépensé** d'une enveloppe = −Σ montants signés de ses entrées (sorties − entrées d'argent) ; affiché
  `max(0, …)`. Le calcul du reste utilise la même valeur bornée à 0.
- **Reste du mois** = Σ plafonds − Σ dépensés (net : les dépassements mangent les restes).
- **Rythme** (mois en cours seulement) : repère = plafond × jour ÷ jours du mois ; « par jour » =
  reste ÷ jours restants (aujourd'hui compris) ; rien si le reste est ≤ 0.
- **Couleur de barre** : vert < 80 %, orange 80–100 %, rouge > 100 %.
- **Propositions** : 6 derniers mois complets, une ligne par sous-catégorie (regroupement « Par sous-catégorie »
  des rapports) ; écartées : catégories de type revenu, catégories reliées à une `FixedCharge`, chemins
  contenant (sans casse ni accents) credit, emprunt, pret, assurance, epargne, impot, salaire, pension ; gardées
  si dépenses au moins 3 mois sur 6 ; plafond = moyenne mensuelle (sur 6) arrondie à la dizaine d'euros
  supérieure ; catégories ayant déjà une enveloppe non proposées ; toutes décochées par défaut.
- **À mettre de côté** pour un mois terminé = reste net s'il est > 0, sinon rien.

Le résultat d'un mois est gardé dans `DataCache` (clé `budget|année-mois`), vidé à chaque enregistrement.

## Services (`Services/BudgetStore.swift`)

- Enveloppes : ajouter, modifier le plafond, supprimer, réordonner ; refuse une seconde enveloppe sur la même
  catégorie.
- `setup(context:)` : lit ou crée la ligne `BudgetSetup` (compte de départ par défaut : premier compte courant
  inclus dans le total).
- `saveAside(year:month:amountCents:from:to:date:context:)` : crée le virement par le même chemin que la saisie
  d'un virement dans la fiche (`TransactionStore`), non pointé, bénéficiaire « Épargne budget », mémo « Épargne
  budget <mois> <année> », puis enregistre `BudgetMonth` (uid, montant) ; tout ou rien (rollback si erreur).
- `skip(year:month:)`, `status(year:month:)` : `none` / `saved(montant, date, uid)` / `skipped` ; un
  `transactionUID` dont l'opération n'existe plus → `none`.

## Écran Budget (`Views/Budget/`)

Entrée « Budget » de la barre latérale (plus grisée).

- **En-tête** : mois ‹ › et « Ce mois-ci » ; tuiles Plafond total, Dépensé, Reste (vert / rouge, « ≈ x €/jour
  jusqu'à la fin du mois » pour le mois en cours).
- **Lignes** : icône et couleur de la catégorie, nom, barre dépensé / plafond avec repère du jour (mois en cours),
  « dépensé / plafond » et « reste x € » ou « dépassé de x € ».
- **Double-clic** sur une enveloppe → `CategoryOperationsSheet` (opérations du mois de l'enveloppe), double-clic
  sur une opération → registre du compte (comme les Rapports).
- **Bandeau du mois terminé** (mois ≥ mois de début, mois passé) :
  - reste > 0, rien de fait : « <Mois> : il reste x € — Mettre de côté… » + « Pas ce mois-ci » ;
  - fait : « Mis de côté : x € le jj/mm » + lien vers l'opération ;
  - passé : « Pas de mise de côté ce mois-ci » (annulable) ;
  - dépassé : « <Mois> dépassé de x € ».
- **Feuille « Mettre de côté »** : montant (modifiable, prérempli), de / vers (listes de comptes), date du jour ;
  sans livret choisi, le choix est demandé dans la feuille ; Valider crée le virement.
- **Feuille « Modifier les enveloppes… »** : liste (catégorie, plafond, glisser pour l'ordre, supprimer),
  ajout d'une enveloppe (champ Catégorie existant), bouton « Proposer à partir des 6 derniers mois » (liste à
  cocher avec plafonds modifiables), réglages compte de départ / livret / mois de début.
- **État vide** : « Aucune enveloppe » + bouton « Proposer mes enveloppes ».
- **Accueil** : carte « Budget du mois » (reste total, enveloppes dépassées ; bandeau du mois précédent s'il y a
  quelque chose à mettre de côté) ; clic → écran Budget. Masquée sans enveloppe.

Tout suit le thème actif, clair et sombre.

## Cas limites

| Cas | Comportement |
|---|---|
| Virement d'épargne supprimé ensuite | le mois redevient « à mettre de côté » |
| Virement d'épargne | jamais compté dans les enveloppes (virement interne) |
| Plafond modifié | vaut pour tous les mois ; montant déjà mis de côté inchangé |
| Catégorie supprimée | son enveloppe disparaît |
| Pas de livret choisi | demandé dans la feuille « Mettre de côté » |
| Mois antérieur au début du budget | aucune proposition |
| Enveloppes imbriquées | une opération compte dans l'enveloppe la plus précise |

## Tests

- `BudgetTests` (logique pure) : rattachement au plus long préfixe, dépensé avec remboursement, borne à 0,
  reste net, rythme, couleurs, propositions (exclusions, 3 mois sur 6, arrondi).
- `BudgetStoreTests` : unicité par catégorie, virement créé (deux côtés, montants, comptes), `BudgetMonth`,
  statut après suppression du virement, « Pas ce mois-ci ».
- Rendu de l'écran sur données fictives (clair / sombre) ; test de fumée des écrans complété.
- Migration vérifiée sur une copie de la base réelle (uniquement des totaux).
