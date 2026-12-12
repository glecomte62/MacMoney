# Mac Money 2026 — Plan 6 : rapports et rapport mensuel PDF — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal :** écran Rapports (synthèse, dépenses par catégorie, revenus / dépenses par mois, patrimoine) et
rapport mensuel PDF à la demande, au style du thème.

**Architecture :** `Logic/Reports.swift` (mois civils, périodes, totaux, catégories, plus grosses dépenses,
bénéficiaires, moyennes : fonctions pures sur `ReportEntry`) ; `Services/ReportSource.swift` (du modèle vers
`ReportEntry`, soldes et patrimoine) ; `Views/Reports/` : composants partagés écran / PDF (Swift Charts),
`ReportsView`, pages du PDF et `MonthlyReport` (rendu A4 par `ImageRenderer` dans un contexte PDF).

**Spec :** `docs/superpowers/specs/2026-12-12-macmoney-design.md`, ordre de construction, point 6 (décisions
du 2026-12-12).

**Règles constantes :** celles des plans précédents (dépôt iCloud entre guillemets, `scripts/test.sh`,
TDD, données fictives, commits en français avec `Co-Authored-By`, jamais de push). Commit et installation
seulement si la sortie contient `TESTS OK`.

### Task 1 : logique des rapports (TDD)
- Tests : `MacMoneyTests/ReportsTests.swift` (mois civils, périodes, totaux, moyennes, catégories et
  sous-catégories, regroupement « Autres », plus grosses dépenses, bénéficiaires, variation en %).
- Code : `MacMoney/Logic/Reports.swift`.

### Task 2 : source des données (TDD)
- Tests : `MacMoneyTests/ReportSourceTests.swift` (virements liés et non liés exclus, prévues exclues,
  catégorie principale / sous-catégorie, type de catégorie, sans catégorie selon le signe, soldes début /
  fin de mois, patrimoine des comptes inclus dans le total).
- Code : `MacMoney/Services/ReportSource.swift`.

### Task 3 : écran Rapports
- `MacMoney/Views/Reports/ReportCharts.swift` (cartes de synthèse, anneau, tableau des catégories, barres
  mensuelles, courbe du patrimoine), `MacMoney/Views/Reports/ReportsView.swift` ; `Destination.reports`
  disponible ; test de fumée dans les six thèmes ; contrôle visuel.

### Task 4 : rapport mensuel PDF
- `MacMoney/Views/Reports/MonthlyReport.swift` (contenu, trois pages A4, PDF, dossier `Rapports/`, feuille
  de choix du mois) ; test : PDF de 4 pages A4 dont le texte contient le titre du mois ; contrôle visuel des
  pages rendues en PNG.

### Task 5 : documentation, version 2.6, essai, installation si `TESTS OK`.
