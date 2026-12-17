# Logos des bénéficiaires (2.37) — plan exécuté

> Exécuté en direct le 2026-12-17 ; le code de chaque tâche est dans les fichiers cités (commit de la 2.37).

**Goal:** logos des bénéficiaires (annuaire d'enseignes + réglage manuel) dans le registre, « À valider », la fiche et les Rapports.

1. **Modèle** — `PayeeLogo` dans `MacMoney/Models/Models.swift`, ajouté à `SchemaModels.all`.
2. **Annuaire** — `MacMoney/Logic/MerchantDirectory.swift` (`match(payee:)`, mots entiers).
3. **Règles pures** — `MacMoney/Logic/PayeeLogoMatch.swift` ; tests `PayeeLogoMatchTests`.
4. **Catalogue** — `MacMoney/Services/PayeeLogos.swift` (chargement, choix gardé, recherches groupées, réglage
   manuel) ; injecté par `RootView` (`MacMoneyApp.swift`) ; tests `PayeeLogosCatalogTests` (faux réseau).
5. **Vues** — `Views/PayeeLogos/PayeeLogoView.swift`, `PayeeLogoSheet.swift` ; branchements : `RegisterTable`
   (cellule + clic droit), `AccountDetailView` (feuille), `TransactionInspector`, `InboxSection` (logo + clic droit),
   `ReportCharts` (listes) ; tests `ScreenSmokeTests.testPayeeLogosRender`, aperçu `PayeeLogoPreviewExportTests`.
6. **Livraison** — version 2.37, migration vérifiée sur copie, installation, DMG, release.
