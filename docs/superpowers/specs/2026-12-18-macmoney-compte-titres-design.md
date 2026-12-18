# Mac Money — Compte titres (version 2.38)

Validé avec l'utilisateur le 2026-12-18. Premier usage : le compte titres Revolut (titres en EUR et en USD).
Aucune donnée réelle dans le dépôt : tests et aperçus sur données fictives.

## Objectif

Aujourd'hui le type de compte « Placements » (`AccountKind.investment`) n'est qu'une étiquette (icône, couleur) :
un compte de ce type est un registre en euros comme un autre. On veut suivre les **lignes de titres** :
quantité détenue, prix de revient, cours, valeur en euros, plus-values et dividendes.

## Décisions

1. **Registre + titres (approche A).** Le registre du compte Placements reste en euros et représente les
   **espèces** du compte (virements entrants, achats, ventes, dividendes). Un achat, une vente ou un dividende
   est une opération du registre à laquelle est attaché un détail titre (`SecurityTrade`). Une seule saisie.
2. **Saisie à la main uniquement.** Pas d'import CSV Revolut, pas de cours en ligne. Les cours et le taux
   EUR/USD sont saisis dans le panneau Portefeuille.
3. **Devises : EUR et USD** par titre. Le détail titre garde le prix dans la devise du titre et le taux du
   jour ; l'opération du registre est en euros. Les espèces du compte sont tenues en euros seulement (pas de
   solde en dollars).
4. **Prix de revient moyen pondéré, frais compris** (règle fiscale française). Une vente ne change pas le
   prix de revient moyen des titres restants.
5. **Base de coût = montant en euros de l'opération du registre** (valeur absolue). Le montant est proposé
   par calcul mais modifiable pour coller au débit réel Revolut ; le prix de revient suit cette correction.
6. **Valeur du compte = espèces + valeur des titres**, reprise par la barre latérale, l'Accueil et le
   patrimoine net. Le registre et son solde restent les espèces seules.
7. **Rapports** : achats et ventes ne comptent pas (`countsInReports = false`) ; les dividendes sont des
   revenus, catégorie « Placements › Dividendes » (créée si absente, proposée par défaut).
8. Pas de « position de départ » : l'historique Revolut est ressaisi à ses dates réelles.

## Données (SwiftData, migration légère : nouvelles tables + un réglage)

`Security` (un titre)
- `uid: UUID`, `name: String` (« Apple »), `symbol: String` (« AAPL »), `isin: String = ""`
- `currency: String` (`EUR` | `USD`)
- `priceMicros: Int?` — dernier cours saisi × 1 000 000, dans la devise du titre ; `priceDate: Date?`
- `account: Account?` (relation, inverse `Account.securities`, `.cascade` côté compte)
- `trades: [SecurityTrade]` (inverse `SecurityTrade.security`, `.nullify` ; la suppression d’un titre utilisé est bloquée par l’interface, pas par la base, pour que supprimer le compte reste possible)

`SecurityTrade` (détail titre d'une opération)
- `kindRaw: String` (`buy` | `sell` | `dividend`)
- `transaction: Transaction?` (inverse `Transaction.securityTrade`, `.cascade` côté opération : supprimer
  l'opération supprime le détail)
- `security: Security?`
- `quantityE8: Int` — quantité × 10⁸ (fractions d'action Revolut) ; 0 pour un dividende
- `unitPriceMicros: Int` — prix unitaire × 10⁶, devise du titre ; pour un dividende : montant brut total
- `feesMicros: Int = 0` — frais (achat/vente) ou retenue à la source (dividende), devise du titre
- `fxRateMicros: Int` — 1 € = x devise, × 10⁶ ; 1 000 000 pour un titre en EUR

Réglage : `AppPreferences.usdPerEurMicros: Int?` et `usdPerEurDate: Date?` (taux actuel saisi).

Montant € proposé (arrondi au centime) :
- achat : − (quantité × prix + frais) ÷ taux
- vente : + (quantité × prix − frais) ÷ taux
- dividende : + (brut − retenue) ÷ taux

Libellé proposé : « Achat 3 AAPL », « Vente 1,5 AAPL », « Dividende AAPL » (modifiable).

## Calculs — `PortfolioMath` (pur, sans SwiftData, testé)

Entrée : les détails d'un titre triés par date puis `sortIndex`, avec le montant € de leur opération.
Opérations prévues (`isPlanned`) ignorées, comme pour les soldes.

Par titre :
- **quantité** = Σ achats − Σ ventes
- **coût total** : achat → + |montant €| ; vente → coût × (quantité vendue ÷ quantité avant vente)
- **prix de revient moyen** = coût total ÷ quantité
- **plus-value réalisée** (vente) = montant € reçu − coût des titres vendus ; cumulée par titre
- **dividendes** = Σ montants € nets
- **valeur** = quantité × cours ÷ taux actuel (taux 1 pour EUR) ; nil si cours ou taux absent
- **plus-value latente** = valeur − coût total, en € et en %

Compte : **valeur des titres** = Σ valeurs connues ; **valeur totale** = solde du registre + valeur des titres.
Un titre sans cours compte pour son coût total et est signalé « cours manquant ».

`AccountBalance.current` renvoie la valeur totale pour un compte Placements qui a au moins un titre ; les
autres comptes ne changent pas. Résultats mis en cache dans `DataCache` (clé : compte, cours, taux).

## Écrans

**En-tête du compte** : sélecteur **Registre | Portefeuille** (comme Registre | Tableau des prêts) ; cases
Espèces, Titres, Valeur totale, Plus-value latente (vert/rouge).

**Fiche de l'opération** (compte Placements seulement) : à côté de Dépense / Revenu / Virement, les choix
**Achat titre**, **Vente titre**, **Dividende**.
- Achat / Vente : Titre (liste + « Nouveau titre… » : nom, symbole, ISIN, devise), Quantité, Prix unitaire +
  devise, Taux (masqué en EUR), Frais, Montant € (calculé, modifiable).
- Dividende : Titre, Brut, Retenue, Taux, Net €.
- Une vente de plus de titres que détenus à cette date est refusée avec un message.
- Repasser une opération en Dépense/Revenu/Virement supprime son détail titre (après confirmation).

**Panneau Portefeuille** : tableau Titre, Quantité, Prix de revient moyen €, Cours (modifiable dans la
cellule, date du cours affichée), Devise, Valeur €, Plus-value latente € et %, Dividendes €. Ligne Total +
Espèces en bas. Champ **1 € = … $** et sa date en haut. Section repliée **Titres soldés** (quantité nulle)
avec plus-value réalisée. Double-clic sur un titre → liste de ses opérations ; double-clic sur une opération
→ registre, opération sélectionnée (mécanisme `RegisterCommands.reveal` des Rapports).

**Accueil** : le compte affiche sa valeur totale, mention de la plus-value latente ; « cours à mettre à jour »
si un cours ou le taux a plus de 7 jours.

## Garde-fous

- Changer le type d'un compte qui a des titres vers autre chose que Placements : refusé avec un message.
- Supprimer un titre qui a des opérations : refusé par l’interface ; proposé seulement pour un titre inutilisé. Supprimer le compte supprime ses opérations, détails titres et titres.
- Valeurs nulles ou négatives (quantité, prix, taux) refusées à la saisie.
- Sauvegarde / restauration : les nouvelles tables suivent la base comme les autres (vérifié par test).

## Tests

- `PortfolioMathTests` : achats successifs (prix moyen), vente partielle (prix moyen inchangé, plus-value
  réalisée), vente totale (titre soldé), frais, dividende avec retenue, titre USD avec taux, cours manquant,
  opérations prévues ignorées, montant € corrigé à la main.
- `SecurityTradeAmountTests` : montants € proposés et arrondis.
- Migration vérifiée sur une copie de la base (jamais la vraie) avec `-dataFolderPath`.
- Aperçu visuel fictif du panneau Portefeuille (clair/sombre) via l'export d'aperçu existant.

## Hors périmètre

Import CSV Revolut, cours en ligne, espèces en dollars, autres devises que EUR/USD, fiscalité (IFU, PEA),
graphique d'évolution de la valeur.
