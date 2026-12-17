# Mac Money — Logos des bénéficiaires (version 2.37)

Validé avec l'utilisateur le 2026-12-17. Données fictives seulement dans le dépôt.

## Décisions
1. **Source** : annuaire intégré d'enseignes (surtout belges) + réglage manuel ; jamais de recherche à partir d'un
   libellé quelconque (seuls les sites de l'annuaire, ou un site saisi, sont interrogés).
2. **Affichage** : registre (colonne Bénéficiaire), « À valider », champ Bénéficiaire de la fiche, listes des Rapports
   (plus grosses dépenses, bénéficiaires principaux). Pas dans le PDF. Pas de pastille d'initiales.

## Modèle
`PayeeLogo` (nouvelle table) : `uid`, `pattern` (mot repère normalisé, mots entiers), `domain`, `imageData` (vignette
PNG 128 px), `symbolName`, `isManual`, `isDisabled` (« Pas de logo »), `lastAttempt`.

## Règles (`PayeeLogoMatch`, pur)
- Réglage manuel dont le mot repère apparaît dans le libellé, le plus long d'abord : image ou symbole affiché ;
  « Pas de logo » masque tout, même l'annuaire.
- Sinon enseigne de l'annuaire (`MerchantDirectory.match`) : logo déjà trouvé → affiché ; recherche ratée il y a moins
  de 30 jours → rien ; sinon recherche à lancer.
- Mot repère proposé : mot-clé de l'enseigne, sinon premier mot de 3 lettres ou plus (hors nombres).

## Catalogue (`PayeeLogos`, @Observable, environnement)
Chargé à l'ouverture de la base ; choix gardé par libellé normalisé ; recherches automatiques (`BankLogo.find`)
groupées puis enregistrées en une fois dans un contexte à part (jamais la saisie en cours). Absent (tests, PDF) →
aucun logo.

## Interface
Clic droit « Logo du bénéficiaire… » (registre, « À valider ») : mot repère, site + « Chercher le logo », image,
symbole, « Pas de logo », « Retirer mon réglage ».

## Tests
Annuaire (mots entiers, un site par enseigne), priorités, « Pas de logo », recherche unique et délai de 30 jours,
réglage manuel, rendu dans tous les thèmes, aperçu du registre. Essai réseau ponctuel (non commité) : 61/65 sites
avec logo ; Cora, Makro, Gamma, Lukoil retirés.
