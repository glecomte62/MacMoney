# Mac Money — Plans de paiement (version 2.36)

Validé avec l'utilisateur le 2026-12-17. Premier usage : un plan d'étalement d'une taxe (7 mensualités en 2027).
Aucune donnée réelle dans le dépôt : tests et aperçus sur données fictives.

## Objectif

Suivre un étalement de paiement fini (taxe, facture) : des mensualités datées, au montant modifiable, payées
depuis un compte au choix, avec clôture anticipée. Module « temporaire » : visible seulement tant qu'un plan
est en cours.

## Décisions

1. Chaque mensualité est une **opération prévue** (`Transaction.isPlanned`) dans le compte de départ, créée dès
   la création du plan (pas d'horizon). Validée dans le registre comme une échéance.
2. Module générique **« Plans de paiement »**, plusieurs plans possibles. Entrée de la barre latérale visible
   seulement si au moins un plan est en cours (ou si l'écran est affiché) ; création aussi par
   **Fichier › Nouveau plan de paiement…**.
3. Création par **formulaire + tableau modifiable** : nom, bénéficiaire, IBAN et communication (facultatifs),
   catégorie, compte de départ, montant total, première date, nombre de mensualités, jour du mois (celui de la
   première date). Mensualités égales arrondies au centime inférieur, l'écart sur la dernière. Pas de lecture de PDF.
4. Changer le montant d'une mensualité **répartit le reste** à parts égales sur les suivantes encore prévues
   (écart d'arrondi sur la dernière), sauf choix « Ne pas répartir ».
5. **Clôture anticipée** : date, compte, montant proposé = reste dû (modifiable) → une seule opération
   (validée si la date est passée ou aujourd'hui, prévue sinon) ; mensualités encore prévues supprimées et
   marquées « annulée » ; plan « clôturé ».
6. **Synchro bancaire / relevés** : une opération prévue du même compte, même montant, à ± 5 jours devient
   candidate au **rapprochement proposé** (comme une opération non pointée aujourd'hui). La ligne arrive dans
   « À valider » avec « rapprochement proposé » ; la valider valide l'opération prévue (plus prévue, pointée,
   empreinte de la banque). Ajustement par rapport à la discussion (« validée sans passer par À valider ») :
   la règle de l'app reste « rien n'entre dans le registre sans validation ». Vaut aussi pour les échéances.

## Données (SwiftData, migration légère : nouvelles tables seulement)

`PaymentPlan`
- `uid: UUID`, `name: String`, `payee: String`, `iban: String = ""`, `reference: String = ""` (communication)
- `category: Category?` (relation, inverse `Category.paymentPlans`, `.nullify`), `accountKey: String?` (`Account.key`, comme `BudgetSetup`)
- `totalCents: Int` (dû, positif), `stateRaw: String` (`open` | `paid` | `closed`), `createdAt: Date`
- `installments: [PaymentPlanInstallment]` (`.cascade`)

`PaymentPlanInstallment`
- `number: Int` (1…n ; la clôture prend n+1), `date: Date`, `amountCents: Int` (positif)
- `transactionUID: UUID?` (opération du registre), `isCancelled: Bool = false`, `isClosure: Bool = false`
- `plan: PaymentPlan?`

Les opérations créées portent `sourceID = "plan:<uid du plan>#<numéro>"`, le bénéficiaire du plan, la
catégorie du plan, un montant négatif, et la note « IBAN … · Communication … » si renseignés.

Statut **calculé** d'une mensualité (jamais stocké) :
- `cancelled` si `isCancelled` ;
- `missing` si l'opération n'existe plus (supprimée à la main) ;
- `paid` si l'opération existe et n'est plus prévue ;
- `late` si prévue et date < aujourd'hui ; sinon `planned`.

Totaux : payé = somme des `paid` ; reste dû = `totalCents` − payé (clôture comprise quand payée). Un plan dont
toutes les mensualités non annulées sont payées passe à `paid` (recalculé à l'affichage de l'écran et après
chaque action du module).

## Unités

- `Logic/PaymentPlanMath.swift` (pur, testé) : `split(totalCents:count:)` ; `rebalance(amounts:changedIndex:newAmount:lockedIndices:)`
  (répartit le reste sur les indices suivants non verrouillés ; refuse si le nouveau montant dépasse le reste) ;
  `monthlyDates(first:count:)` (même jour chaque mois, ramené au dernier jour du mois si besoin) ;
  `status(…)`, `remaining(…)`.
- `Services/PaymentPlanStore.swift` (@MainActor, base) : `create(draft:)`, `updateInstallment(_:date:amount:rebalance:)`,
  `move(plan:to:)` (déplace les opérations encore prévues), `recreate(_:)`, `close(plan:date:account:amount:)`,
  `delete(plan:)` (supprime aussi les opérations encore prévues ; les payées restent), `refreshState(_:)`.
  S'appuie sur `TransactionStore.createGenerated` et sauvegarde/annule comme les autres magasins.
- `Views/PaymentPlans/` : `PaymentPlansView` (liste + détail), `PaymentPlanEditor` (formulaire de création et
  de modification avec aperçu des lignes), `PaymentPlanCloseSheet`.
- `Destination.paymentPlans` (« Plans de paiement », symbole `calendar.badge.clock`) ; navigation filtrée.
- `ImportPipeline.run` : les opérations prévues deviennent candidates au rapprochement (même montant, ± 5 jours,
  la plus proche) ; `ImportInbox.reconcile` valide l'opération prévue (`ScheduleEngine.validate`) avant de poser
  l'empreinte. `Existing.isPlanned` est déjà fourni.

## Écran

Gauche : plans (nom, reste dû, pastille d'état ; soldés/clôturés en dessous, grisés). Droite : tuiles Payé /
Reste dû / Prochaine mensualité, barre de progression ; tableau N°, Date, Montant, Statut, Solde restant ; ligne
en retard en rouge ; double-clic sur une ligne → modifier date/montant (case « Répartir le reste », cochée) ;
clic droit : Ouvrir dans le registre, Recréer l'opération (si manquante). Boutons : Modifier le plan…,
Clôturer…, Supprimer… (confirmation). Écran vide : explication + « Nouveau plan… ».

## Erreurs

- Montant modifié supérieur au reste à répartir → refus avec message.
- Plan sans compte (compte supprimé) → bandeau « Choisissez un compte » ; rien n'est créé.
- Chaque action enregistre ou annule entièrement (`context.rollback()`).

## Tests (fictifs)

Math : répartition 1 185,06 / 7 → 6 × 169,29 + 169,32 ; rebalance ; dates (31 → fin de mois). Magasin :
création (opérations prévues, sourceID, note), modification + répartition, déplacement de compte, opération
supprimée → missing → recréer, clôture (passée et future), suppression, état « paid ». Import : opération prévue
rapprochée à ± 5 jours, la plus proche des deux. Migration vérifiée sur une copie de la base réelle (totaux seulement).
