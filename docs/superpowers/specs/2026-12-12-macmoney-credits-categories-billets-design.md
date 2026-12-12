# Mac Money 2026 — Crédits, icônes de catégories, billets de banque

Date : 12 décembre 2026. Complète `2026-12-12-macmoney-design.md`.

## Ordre de réalisation

1. Corrections de la relecture finale du plan 1, puis fusion du plan 1.
2. **Plan 2 — Crédits** (ce document, partie A).
3. **Plan 3 — Catégories et icônes** (partie B).
4. **Plan 4 — Billets de banque et icône de l'application** (partie C).
5. Puis la suite prévue par la spec principale : Enable Banking et boîte « À valider », charges fixes et FFMO,
   échéancier, budget, rapports (numérotation des plans décalée d'autant).

Chaque partie a son propre plan, ses tests, et est utilisable seule.

## A. Comptes de crédit

### Périmètre

- Prêts **amortissables à taux fixe et mensualités constantes**, avec assurance.
- Hors périmètre (plus tard si besoin) : différé, in fine, taux variable, remboursements anticipés.
- Le tableau d'amortissement est **informatif** : aucune opération n'est créée ni découpée
  automatiquement. Les prélèvements continuent d'être saisis comme aujourd'hui.

### Données

Nouveau modèle `LoanTerms`, relié 1–1 (facultatif) à un `Account` de type `loan` ; suppression en
cascade avec le compte :

- `principalCents: Int` — capital emprunté ;
- `annualRate: Decimal` — taux nominal annuel, en pourcentage (ex. 3,45) ;
- `months: Int` — durée ;
- `firstDueDate: Date` — date de la première échéance (jour normalisé) ;
- `offerPaymentCents: Int` — mensualité hors assurance indiquée par l'offre de prêt ;
- assurance : `insuranceModeRaw` ∈ { aucune, montant fixe mensuel, % annuel du capital emprunté,
  % annuel du capital restant dû } + `insuranceValue` (centimes pour le montant fixe, `Decimal` pour
  les pourcentages).

Rien d'autre n'est stocké : le tableau est recalculé à chaque affichage.

### Calcul (`Logic/Amortization.swift`, sans interface)

- Échéance `k` (1…n) : date = `firstDueDate` + (k−1) mois (fin de mois conservée : 31 → 30/28) ;
  intérêts = arrondi au centime (demi vers le haut) de `restant × taux/12` ; capital = mensualité −
  intérêts ; restant −= capital.
- La mensualité utilisée est **celle de l'offre**. La **dernière échéance** solde exactement le
  capital restant (son capital = restant ; sa mensualité = capital + intérêts), comme les banques.
- Assurance par échéance : fixe ; ou arrondi(capital emprunté × % / 12) ; ou arrondi(restant avant
  échéance × % / 12).
- Contrôle : mensualité théorique `P·r/(1−(1+r)^−n)` (ou `P/n` si taux nul) ; si l'écart avec la
  mensualité de l'offre dépasse **1 €**, avertissement « La mensualité saisie ne correspond pas au
  taux et à la durée » (le tableau est quand même calculé). Si la mensualité ne couvre pas les
  intérêts du premier mois, erreur bloquante.
- Résumé : mensualité totale (avec assurance), coût total des intérêts, de l'assurance, du crédit,
  date de fin, échéances restantes à une date, **capital restant dû à une date** (restant après la
  dernière échéance dont la date ≤ date donnée ; capital emprunté avant la première ; 0 après la fin).
- Tests : cas de référence fictif vérifié à la main (ex. 200 000 € à 3,45 % sur 240 mois), taux nul,
  1 mois, fin de mois, assurance dans les trois modes, mensualité incohérente, mensualité trop faible,
  capital restant dû avant / pendant / après.

### Solde d'un compte de crédit

Pour un compte `loan` **qui a des conditions**, le solde affiché (barre latérale, accueil, total,
barre d'état) vaut **− capital restant dû à la date du jour** (0 une fois le prêt terminé). Un
compte de prêt sans conditions garde le solde de ses opérations. Le calcul passe par un point
unique (`AccountBalance.current(account, today)`) utilisé par `SidebarModel`, l'accueil et le
registre, testé pour les deux cas.

### Écran

- Registre d'un compte de prêt : sélecteur en haut « Opérations | Amortissement ».
- Onglet Amortissement :
  - résumé : mensualité totale, capital restant dû, échéances restantes, date de fin, coût total
    (intérêts, assurance) ;
  - tableau : N°, Date, Mensualité, Capital, Intérêts, Assurance, Total, Capital restant dû ;
    échéances passées estompées, échéance du mois mise en évidence, défilement automatique jusqu'à elle ;
  - boutons « Conditions du prêt… », « Exporter en CSV » (séparateur `;`, virgule décimale, UTF-8),
    « Imprimer » ;
  - sans conditions : texte d'invitation + bouton « Saisir les conditions du prêt… ».
- Feuille « Conditions du prêt » : champs ci-dessus, aperçu immédiat de la mensualité théorique,
  de l'écart et du coût total ; validation refusée tant qu'une erreur bloquante existe.
- Fiche du compte : lien « Conditions du prêt… » quand le type est « Prêt ».

## B. Catégories et icônes

- `Category` gagne `symbolName: String?` et `colorHex: String?` (facultatifs).
- Icône affichée = choix de l'utilisateur, sinon **déduite du nom** (table française d'environ cent
  mots-clés → symbole SF : alimentation, courses, supermarché, restaurant, carburant, essence,
  péage, parking, loyer, électricité, gaz, eau, internet, téléphone, assurance, santé, pharmacie,
  médecin, impôts, taxe, salaire, revenus, remboursement, banque, frais, intérêts, épargne, loisirs,
  sport, voyage, vacances, ULM, aviation, voiture, entretien, vêtements, cadeaux, enfants, école,
  animaux, maison, travaux, jardin, abonnements…), comparaison insensible aux accents et à la casse,
  mot entier ; sinon icône du parent ; sinon étiquette neutre.
- Nouvel écran **Catégories** (barre latérale, sous Rapports) : arbre avec icônes ; renommer,
  déplacer (glisser-déposer), créer, supprimer (avec nombre d'opérations concernées et choix d'une
  catégorie de remplacement) ; choix d'icône par recherche dans une sélection d'environ deux cents
  symboles ; choix de couleur.
- Icônes visibles : colonne Catégorie du registre, champ catégorie et ses suggestions, feuille des
  ventilations ; plus tard budget et rapports.
- Tests : correspondance par nom (accents, casse, mot entier), héritage du parent, priorité au choix
  de l'utilisateur, suppression avec remplacement.

## C. Billets de banque et icône

- **Série de billets originaux** de 5 à 500 « unités Mac Money », dessinés en vectoriel (SwiftUI
  `Canvas`/`Shape`), sans image copiée ni reprise des billets en euros : couleur par valeur, rosace,
  valeur, filigrane « MM ». Teinte selon le thème (papier ancien / brillant Aqua / sobre macOS).
  Avant de dessiner : deux ou trois styles montrés dans le navigateur, l'utilisateur choisit.
  **Choix du 2026-12-12 : style « Moderne »** (aplats de couleur, très grand chiffre, monogramme « MM »
  dans un carré arrondi, bande irisée). Couleurs par valeur, distinctes de l'euro : 10 violet #5B3F8C,
  20 vert #3F6B4E, 50 bordeaux #8C2F39, 200 ocre #8A6418 (5, 100, 500 à définir dans la même famille).
  Planche de propositions : artifact « Mac Money — billets et icône : propositions ».
- **Accueil** : liasse en en-tête, épaisseur selon le total (5 paliers) ; total négatif → billet
  froissé avec mention discrète « à découvert ».
- **États vides** (registre sans opération, aucun compte, plus tard « À valider ») : billet illustré
  et texte.
- **Comptes Espèces** : icône billet, en-tête illustré du registre, **comptage du portefeuille**
  facultatif (nombre de billets et pièces par valeur → total et écart avec le solde ; contrôle seul,
  aucune opération créée ; comptage mémorisé avec sa date).
- **Icône de l'application** (demande du 2026-12-12 : « très belle », **pièces et billets**) : billets
  originaux et pièces (dorées / argentées) mis en scène, par exemple une liasse et une pile de pièces
  devant ou sur le registre relié cuir ; soignée à toutes les tailles (16 à 1024 px, lisible en petit).
  Avant de dessiner : deux ou trois propositions montrées, l'utilisateur choisit.
- Tests : rendu dans les six thèmes, paliers de la liasse, calcul du comptage.

## Règles constantes

Données de test toujours fictives ; jamais de données réelles dans le dépôt ni affichées ; essais
sur copie ; aucune installation, publication ou envoi sans accord ; messages de commit en français.
