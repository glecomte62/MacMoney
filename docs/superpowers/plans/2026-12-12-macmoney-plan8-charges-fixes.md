# Mac Money 2026 — Plan 8 : charges fixes (remplace FFMO) — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal :** remplacer la feuille Excel FFMO : charges mensuelles et annuelles, montant à verser chaque mois sur
le compte des frais fixes, grille charges × mois (payé / écart / manquant / attendu), soldes prévus et réels,
import du fichier FFMO.

**Structure du fichier FFMO** (relevée sur une copie, sans lire intitulés ni montants), feuille
`FraisFixesMensuels` :
- bloc « Frais fixes Mensuels obligatoires » (B2) : lignes jusqu'à « Total Frais Fixes Mensuels obligatoires »,
  B = intitulé, D = montant prévu, E…P = montant réellement payé de janvier à décembre (positif) ;
- bloc « Frais obligatoires durant l'année » (ligne d'en-tête des mois E…P) : lignes jusqu'à « Moyenne frais
  annuels », B = intitulé, E…P = montant dans le ou les mois de paiement ;
- « Montant Sur Compte Debut Mois » : E = solde du compte au 1er janvier ;
  « Mettre Mensuellement Sur Compte » : E…P = versement de chaque mois ;
- calculs : à payer du mois = Σ mensuelles + annuelles du mois ; fin de mois prévue = début + versement − à
  payer ; réellement payé = Σ réel des mensuelles + annuelles du mois ; fin réelle = début + versement − payé ;
  début du mois suivant = fin réelle ; montant à verser = Σ mensuelles + Σ annuelles / 12.
- Les lignes sont repérées par leurs titres (pas par numéro de ligne) ; une ligne « Solde restant du » figure
  dans le bloc mensuel et dans son total : importée comme les autres (désactivable).

**Décisions (2026-12-12, sans question : l'utilisateur a dit « oui » pour faire les charges fixes) :**
- charges indépendantes de l'année ; montants réels par mois et réglages (solde de départ, versements, compte)
  par année ;
- montant réel d'une charge pour un mois : saisi ou importé (prioritaire), sinon opération du compte des frais
  fixes rapprochée (débit du mois, hors prévues, dont bénéficiaire + mémo contiennent le texte de
  rapprochement — par défaut l'intitulé — ou de la catégorie choisie ; plus proche du montant prévu ; une
  opération ne sert qu'une fois) ;
- état : payé (égal), écart (différent), manquant (rien et mois passé, ou jour habituel + 5 jours dépassé),
  attendu, non dû (charge annuelle hors de ses mois, charge inactive) ; « non dû » forçable ;
- début de mois : solde réel du compte (s'il est choisi) jusqu'au mois en cours, sinon fin réelle du mois
  précédent (janvier : solde de départ) ;
- import FFMO : année = celle du nom du fichier (`_2026`), sinon l'année en cours ; réels importés seulement
  pour les mois déjà écoulés (les mois à venir du fichier sont des copies du prévu) ; annuelles des mois
  écoulés : réel = prévu (comme FFMO) ; macros jamais exécutées (lecture XML seule) ; sauvegarde avant.

**Fichiers :** `Logic/FixedCharges.swift` (calcul, rapprochement, états : pur) ; `Models.swift`
(`FixedCharge`, `FixedChargeMonth`, `FixedChargeYear`) ; `Import/XLSXReader.swift`,
`Import/FFMOImporter.swift` ; `Services/FixedChargeSource.swift` ; `Views/FixedCharges/` ; accueil.

**Règles constantes :** celles des plans précédents. Commit et installation seulement sur `TESTS OK`.

### Task 1 : calcul, rapprochement, états (TDD) — `FixedChargesTests`.
### Task 2 : modèles et source (TDD) — `FixedChargeSourceTests`.
### Task 3 : lecture XLSX et import FFMO (TDD, faux `.xlsm` fabriqué par le test) — `FFMOImporterTests`.
### Task 4 : écran Charges fixes, fiche d'une charge, case du mois, accueil ; fumée ; contrôle visuel.
### Task 5 : documentation, version 2.8, essai sur une copie (totaux seulement), installation si `TESTS OK`.
