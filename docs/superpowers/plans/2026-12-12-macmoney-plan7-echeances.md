# Mac Money 2026 — Plan 7 : échéances — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal :** opérations récurrentes (échéances) : création, reprise depuis iCompta, génération des opérations
prévues, validation quand elles arrivent, écran Échéances et rappel sur l'accueil.

**Décisions (2026-12-12, valeurs par défaut prises sans question, l'utilisateur ayant demandé de continuer) :**
- comme iCompta : chaque échéance crée ses opérations **prévues** (`isPlanned`) à l'avance, jusqu'à
  « aujourd'hui + horizon » (1 mois par défaut ; réglable : aucun, 1 semaine, 1, 2 ou 3 mois) ;
- une opération prévue dont la date est arrivée n'est **jamais validée toute seule** : section « Arrivées à
  échéance » (Valider, Supprimer, Tout valider) et rappel sur l'accueil ;
- « Saisir maintenant » crée tout de suite l'occurrence suivante comme opération réelle ; « Sauter » la passe ;
- récurrence : tous les N jours / semaines / mois / ans (mois et ans calculés depuis la première date : un
  31 reste en fin de mois), ou une seule fois ; nombre d'occurrences limité ou sans fin ;
- virement : ventilation vers un autre compte ; l'opération en face est créée comme pour une saisie ;
- iCompta (`ICScheduledTransaction(+Split)`) : `frequencyUnit` 0 jour, 1 semaine, 2 mois, 3 an (seul 2
  observé dans le fichier de l'utilisateur), `frequency` 0 = une seule fois, `numberOfOccurrences` total,
  `nextOccurrence` = rang de la prochaine occurrence à créer ; deux échéances dont les ventilations sont liées
  (`linkedSplit`) = un virement : une seule échéance, ventilation vers l'autre compte (celle qui a le plus de
  ventilations, sinon celle qui débite) ;
  - import complet : rang suivant d'iCompta (ses opérations prévues sont reprises avec l'historique) ;
  - « Reprendre les échéances d'iCompta » (base déjà en service) : comptes retrouvés par identifiant puis par
    nom, échéances déjà reprises ignorées, rang suivant = première occurrence à partir d'aujourd'hui.

**Fichiers :** `Logic/Recurrence.swift` ; `Models.swift` (`ScheduledTransaction`, `ScheduledSplit`) ;
`TransactionStore.createGenerated` ; `Services/ScheduleEngine.swift` ; `Import/IComptaReader.swift`,
`Import/IComptaScheduleImport.swift`, `IComptaImporter` ; `Views/Schedules/` (écran, fiche) ; accueil.

**Règles constantes :** celles des plans précédents. Commit et installation seulement sur `TESTS OK`.

### Task 1 : récurrence (TDD) — `RecurrenceTests`.
### Task 2 : modèles, génération, saisir / sauter / valider (TDD) — `ScheduleEngineTests`.
### Task 3 : reprise iCompta (TDD) — `IComptaScheduleImportTests` (fixture avec tables d'échéances).
### Task 4 : écran Échéances, fiche, accueil ; tests de fumée ; contrôle visuel.
### Task 5 : documentation, version 2.7, essai de lecture sur une copie (totaux seulement), installation si `TESTS OK`.
