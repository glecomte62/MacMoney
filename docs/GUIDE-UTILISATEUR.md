# Guide utilisateur — Mac Money 2026

## Premier lancement

Clic droit sur l'app puis « Ouvrir » (app non signée). Mac Money crée sa base dans
`Documents/COMPTES/MacMoney` (iCloud Drive). Si une base de Comptes 95 existe, elle y est copiée (l'ancienne est conservée). Si ce dossier ne convient pas, ou si la base ne s'ouvre
pas, choisissez un autre dossier dans l'écran d'erreur.

Deux façons de commencer :

- **Importer** vos données d'iCompta (voir plus bas) ;
- ou créer vos comptes à la main dans l'écran **Comptes** (« Nouveau compte… »).

La barre d'outils en haut donne accès aux écrans : Accueil, Registre, Importer, Comptes. Charges fixes,
Échéances, Budget et Rapports sont grisés : ils arriveront dans les versions suivantes (ainsi que les
relevés en fichier et la synchronisation bancaire).

## Accueil

Liste des comptes visibles avec leur solde du jour, et le total des comptes « inclus dans le total ».
Double-cliquez sur un compte pour ouvrir son registre.

## Comptes et groupes

Écran **Comptes** : « Nouveau compte… » (nom, type, groupe, solde initial, numéro, caché, inclus dans le
total) et « Nouveau groupe ». « Modifier… » ouvre le compte, qui peut aussi y être supprimé (avec ses
opérations ; les virements vers d'autres comptes y deviennent des opérations simples). Les comptes se
réordonnent par glisser-déposer dans leur groupe. Un compte caché n'apparaît ni dans les onglets ni sur
l'accueil.

## Le registre

Un onglet par compte (les premiers comptes, plus un menu pour les autres). Colonnes : date, n°,
bénéficiaire, catégorie, mémo, débit, R (pointage), crédit, solde. La barre d'état indique le solde
pointé, le nombre d'opérations à pointer, le solde d'aujourd'hui et le solde final.

### Saisir une opération

La ligne de saisie est tout en bas du registre.

1. **Date** (conservée d'une saisie à l'autre), **N°** facultatif.
2. **Bénéficiaire** : en tapant, une liste de noms connus apparaît au-dessus du champ.
   ↑ / ↓ choisissent, **Entrée** ou **Tab** acceptent la suggestion, **Échap** referme la liste.
   Accepter un bénéficiaire remplit sa dernière catégorie si le champ est vide, et place le curseur
   sur Débit.
3. **Catégorie** : tapez un chemin (« Maison › Énergie »). Le petit menu à droite liste les catégories et
   les comptes. Une catégorie qui n'existe pas encore est créée à l'enregistrement.
4. **Virement** : écrivez le nom du compte entre crochets, par exemple `[Épargne]`, dans la catégorie.
   L'opération miroir est créée automatiquement dans l'autre compte (montant inversé).
5. **Mémo**, puis **Débit** ou **Crédit** (un seul des deux).
6. **Entrée** (bouton « Enregistrer ») valide ; le curseur revient sur le bénéficiaire.

### Modifier, ventiler, supprimer

**Double-clic** sur une ligne (ou menu contextuel « Modifier… ») ouvre l'éditeur : date, bénéficiaire,
n°, mémo, statut. Les **ventilations** répartissent une opération sur plusieurs catégories : « Ajouter
une ligne », un montant par ligne (négatif = dépense), le total s'affiche en bas. Un virement n'a qu'un
seul montant et ne peut pas être ventilé. Le menu contextuel permet aussi de supprimer ; supprimer un
virement supprime les deux côtés.

Une opération importée peut mémoriser le compte de l'autre côté d'un virement non lié : il reste affiché
entre crochets tant qu'aucune catégorie n'est choisie.

### Pointer

Un **clic sur la colonne R** bascule l'opération entre non pointée et pointée (✓).

### Rapprocher

« Rapprocher… » (barre d'état) : pointez les opérations qui figurent sur le relevé, saisissez le solde de
fin du relevé ; l'écart avec le solde pointé s'affiche. Quand il vaut 0, « Terminer » passe les opérations
pointées à l'état **rapprochée** (R).

Une opération rapprochée est **verrouillée** : l'éditeur prévient et demande de cocher « Modifier quand
même » avant de changer date, statut ou montants, et un clic sur R ne la dépointe pas.

## Importer iCompta

Écran **Importer** : par défaut `Documents/COMPTES/2023.cdb` ; « Choisir… » pour un autre fichier `.cdb`.

- Le fichier est **copié** avant lecture : l'original n'est jamais modifié.
- Une **sauvegarde** de la base est faite avant l'import.
- L'import n'est accepté que si le **contrôle** passe : pour chaque compte, nombre d'opérations et somme
  du fichier d'origine comparés à ce qui est importé. S'il y a un écart, rien n'est importé.
- Le **rapport** affiche, par compte, « importées / dans le fichier », le solde du jour (à comparer avec
  iCompta) et OK / ÉCART.
- **Avertissements** (non bloquants) : ventilations avec catégorie inconnue, virements vers une opération
  absente ou annulée, virements impliquant une opération ventilée ou en chaîne (non liés), opérations
  dont les ventilations ont été ramenées au montant de l'opération.
- Si la base contient déjà des données, « Importer » est désactivé : utilisez **Tout remplacer…**, qui
  efface les données de Mac Money puis réimporte (confirmation demandée).

## Sauvegardes

Dossier `Sauvegardes/` à côté de la base, un sous-dossier par sauvegarde
(`aaaa-mm-jj_hhmmss-motif`).

- **Quotidienne** : à la première ouverture de chaque jour (motif « jour »).
- **Avant import** : avant chaque import iCompta.
- Conservation : les 30 dernières sauvegardes « jour » et les 10 dernières des autres.

**Restauration manuelle** :

1. Quittez l'app.
2. Dans le dossier des données, supprimez `MacMoney.store-wal` et `MacMoney.store-shm` (s'ils existent) :
   ce sont des fichiers de travail de l'ancienne base, qui fausseraient la base restaurée.
3. Copiez le `MacMoney.store` de la sauvegarde choisie à la place de celui du dossier des données
   (conservez l'ancien à part tant que vous n'avez pas vérifié).
4. Relancez l'app.

**Copie supplémentaire** : le dossier des données et ses sauvegardes sont dans iCloud Drive. Faites aussi
une copie hors d'iCloud, par exemple avec Time Machine, pour ne pas dépendre d'un seul service.

## Raccourcis

| Geste | Effet |
| --- | --- |
| Tab / Entrée (liste de bénéficiaires ouverte) | accepte la suggestion |
| ↑ / ↓ | choisit une suggestion |
| Échap | referme la liste |
| Entrée (ligne de saisie) | enregistre l'opération |
| Double-clic sur une ligne | modifier |
| Clic sur R | pointer / dépointer |
| Double-clic sur un compte (accueil) | ouvrir son registre |
| Entrée / Échap dans une fenêtre | OK / Annuler |
