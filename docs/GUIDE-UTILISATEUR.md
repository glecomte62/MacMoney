# Guide utilisateur — Mac Money 2026

## Premier lancement et emplacement des données

Clic droit sur l'app puis « Ouvrir » (app non signée). Les données sont dans
`Documents/COMPTES/MacMoney` (iCloud Drive), fichier `MacMoney.store`.

- **Reprise de Comptes 95** : au tout premier lancement, si une base `Comptes95.store` existe, elle est
  **copiée** dans le dossier de Mac Money (une seule fois ; l'ancienne n'est jamais modifiée ni supprimée).
  Une copie de sécurité de la base de Comptes 95 est faite juste avant, dans
  `MacMoney/Sauvegardes/aaaa-mm-jj_hhmmss-avant-migration/Comptes95.store`. Un fichier
  `LISEZ-MOI-donnees-deplacees.txt` est déposé dans l'ancien dossier : gardez ce dossier, il contient aussi
  les sauvegardes de Comptes 95. N'utilisez plus Comptes 95 ensuite : ce que vous y saisiriez n'apparaîtrait
  pas dans Mac Money.
- **Sans Comptes 95**, le premier lancement crée une base vide.
- **Fichier pas encore téléchargé depuis iCloud** : Mac Money lance le téléchargement et affiche une erreur ;
  cliquez sur « Réessayer » un instant plus tard. Il ne crée jamais de base vide à la place.
- **Base introuvable** (dossier vide, fichier déplacé) : l'écran d'erreur propose « Réessayer »,
  « Choisir un dossier… » (le dossier où se trouve votre `MacMoney.store`) ou « Créer une base vide »
  (seulement si c'est vraiment ce que vous voulez). Un dossier choisi à la main ne reçoit jamais la reprise
  de Comptes 95.

Pour commencer : **importez** vos données d'iCompta (voir plus bas) ou créez vos comptes
(clic droit dans la barre latérale, « Nouveau compte… »).

## La fenêtre

À gauche la **barre latérale**, à droite l'écran choisi (Accueil, un compte, Importer). Charges fixes,
Échéances, Budget et Rapports arriveront dans les versions suivantes (ainsi que la synchronisation bancaire).

### Barre latérale : comptes et groupes

- Les comptes sont rangés par **groupes** (repliables) ; chaque compte montre son icône, sa couleur et son
  solde (masquable dans les Réglages).
- **Glisser-déposer** un compte pour le réordonner ou le changer de groupe ; « Retirer du groupe » au clic droit.
- Clic droit sur un compte : « Modifier… » (nom, type, groupe, couleur, icône, solde initial, seuil d'alerte,
  numéro, caché, inclus dans le total), « Afficher » / « Cacher ».
- Clic droit dans la barre latérale : « Nouveau compte… », « Nouveau groupe » ; sur un groupe : « Renommer… »,
  « Supprimer le groupe ».
- **Supprimer un compte** (fenêtre « Modifier… », bouton « Supprimer… ») supprime ses opérations ; les
  virements vers d'autres comptes y deviennent des opérations simples. Une sauvegarde
  (« avant-suppression-compte ») est faite d'abord : si elle échoue, rien n'est supprimé.
- Un compte caché n'apparaît pas, sauf si « Afficher les comptes cachés » est coché dans les Réglages.

### Synchronisation bancaire (Enable Banking)

Bouton **Banques** de la barre d'outils. Enable Banking relie Mac Money à votre banque (DSP2), gratuitement pour
vos propres comptes.
1. **Configuration** (une fois) : sur le portail Enable Banking, créez une application **Production**, clé
   **générée par le navigateur** (fichier `<identifiant>.pem` téléchargé), adresse de retour
   `macmoney://enablebanking` (bouton « Copier »). Si le portail la refuse, enregistrez une adresse https
   (ex. `https://localhost/macmoney`) et mettez la même dans Mac Money. « Choisir la clé… » : la clé va dans le
   Trousseau du Mac (jamais dans les données ni les sauvegardes de Mac Money) ; le fichier peut ensuite être
   supprimé. Activez l'application sur le portail avec « Activate by linking accounts » (vos comptes KBC,
   Crelan…), puis « Vérifier la configuration ».
2. **Relier un compte…** : choisissez la banque, la page de la banque s'ouvre dans le navigateur ; après votre
   accord, Mac Money reprend la main (ou collez l'adresse affichée par le navigateur). Associez chaque compte
   bancaire à un compte Mac Money.
3. **Synchroniser maintenant** : les nouvelles opérations arrivent dans « À valider » de chaque compte (90 jours
   la première fois). Le solde de la banque est affiché à côté de celui de Mac Money (rouge s'ils diffèrent).

L'autorisation de la banque dure jusqu'à 180 jours : Mac Money prévient 14 jours avant ; « Reconnecter… » la
renouvelle. Les banques limitent souvent la consultation à quelques fois par jour.

### Charges fixes

Barre latérale › **Charges fixes** : remplace la feuille FFMO.
- **Importer FFMO…** : choisissez votre fichier `FFMO_…_2026.xlsm`. Les charges mensuelles et annuelles,
  les montants réellement payés des mois déjà écoulés, le solde de départ et les versements sont repris
  (l'année vient du nom du fichier). Les macros ne sont jamais exécutées. Réimporter met à jour les charges
  de même intitulé.
- **Compte des frais fixes** (en haut) : ses opérations sont rapprochées des charges et son solde réel donne
  le début et la fin de chaque mois écoulé. Choisissez « Aucun » si vous n'avez pas ce compte dans Mac Money.
- La grille : une ligne par charge, une colonne par mois. **Vert** : payée au montant prévu ; **rouge** :
  montant différent, ou pas encore passée alors que le mois (ou le jour habituel + 5 jours) est dépassé ;
  **jaune** : attendue. Le crayon signale un montant saisi ou importé.
- Cliquez une case : opération trouvée, saisie d'un montant, « Non due ce mois-ci », « Automatique » (retour
  au rapprochement). Cliquez un versement pour le modifier (ou revenir au montant calculé).
- **Nouvelle charge…** ou double-clic sur une charge : intitulé, mensuelle (un montant) ou annuelle (montant
  par mois de paiement), texte cherché dans le bénéficiaire des opérations (ex. « ENGIE ») ou catégorie,
  jour habituel, active.
- **À verser chaque mois** = charges mensuelles + charges annuelles ÷ 12, comme dans FFMO.

### Échéances

Barre latérale › **Échéances** : vos opérations récurrentes (loyer, abonnements, salaire, virements vers
l'épargne…).
- **Nouvelle échéance…** : compte, bénéficiaire, catégorie (ou « [Compte] » pour un virement), montant,
  première date, répétition (tous les N jours / semaines / mois / ans, ou une seule fois) et fin (sans fin
  ou après N occurrences). L'aperçu montre les prochaines dates. Un 31 reste en fin de mois.
- Chaque échéance crée ses **opérations prévues** à l'avance (réglage en haut : aucune avance, 1 semaine,
  1, 2 ou 3 mois) ; elles apparaissent en grisé dans le registre.
- Quand leur date arrive, elles passent dans **Arrivées à échéance** : **Valider** quand l'opération est
  bien passée sur le compte, ou **Supprimer**. Rien n'est validé tout seul. L'accueil vous le rappelle.
- **Saisir maintenant** passe tout de suite la prochaine occurrence dans le compte ; **Sauter** l'ignore ;
  menu ⋯ : Modifier (aussi par double-clic), Supprimer (ses opérations prévues partent avec elle).
- **Reprendre les échéances d'iCompta…** : ajoute celles des comptes déjà présents dans Mac Money
  (reprenez d'abord vos catégories) ; les occurrences passées ne sont pas recréées. Une échéance ventilée
  reprise garde ses lignes ; on peut en modifier les dates et le bénéficiaire.

### Rapports

Barre latérale › **Rapports**. Choisissez la période en haut à droite. Vous y trouvez revenus, dépenses et
solde (pour un mois : comparés au mois précédent et à la moyenne des 12 mois d'avant), les dépenses par
catégorie (cliquez une catégorie du tableau pour ses sous-catégories), les revenus et dépenses par mois, le
patrimoine, les plus grosses dépenses et les bénéficiaires principaux. Survolez un graphique pour lire les
valeurs.

Un remboursement classé dans une catégorie de dépense réduit cette dépense. Les virements entre vos comptes
ne sont ni des revenus ni des dépenses : ils sont exclus, comme les opérations prévues et les comptes non
inclus dans le total.

**Rapport PDF du mois…** : choisissez le mois (le mois dernier par défaut) puis « Créer le PDF ». Le
fichier « Rapport AAAA-MM.pdf » est enregistré dans le dossier **Rapports** à côté de vos données et
s'ouvre dans Aperçu (impression : ⌘P). Quatre pages : synthèse et catégories ; détail des catégories ;
soldes des comptes et patrimoine ; plus grosses dépenses et bénéficiaires.

### Icône d'un compte

Clic droit sur un compte › **Changer l'icône…** (ou dans « Modifier… ») :
- **Banque** : choisissez votre banque dans la liste (Belgique, France, en ligne), ou tapez l'adresse de son
  site (ex. `kbc.be`) puis **Chercher le logo** : Mac Money télécharge le logo depuis le site de la banque
  elle-même (seule connexion faite, à votre demande). Le site est proposé d'après le nom du compte.
  Certaines banques ne publient pas de logo sur leur site (Belfius, par exemple) : utilisez alors « Image… ».
- **Image…** : une image de votre Mac (PNG, JPEG, PDF…), réduite et gardée dans la base.
- **Symbole** : cliquez un symbole, ou cherchez-en un (« voiture », « maison »…). « Symbole du type »
  revient au symbole par défaut du type de compte.

### Accueil

Soldes du jour des comptes visibles et total des comptes « inclus dans le total ». Cliquez sur un compte
pour ouvrir son registre.

En tête, une liasse de billets dont l'épaisseur suit le total (cinq paliers : moins de 1 000 €, 5 000 €,
20 000 €, 100 000 €, au-delà) ; si le total est négatif, un billet froissé « à découvert ». Sans aucun
compte, l'accueil indique comment en créer un.

## Le registre d'un compte

Tableau des opérations avec solde courant. La barre d'état indique le solde pointé, le nombre d'opérations
à pointer, le solde d'aujourd'hui et le solde final.

- **Colonnes personnalisables par compte** : clic droit sur l'en-tête pour afficher ou masquer (Date, Valeur,
  N°, Bénéficiaire, Catégorie, Mémo, Débit, Crédit, Montant, Solde, pointage), glisser pour réordonner ou
  élargir. Chaque compte garde sa disposition.
- **Tri** : clic sur un en-tête. **Recherche** : champ de la barre d'outils (« Rechercher dans le compte »).
- **Pointer** : clic sur la case de pointage, ⌘K, ou clic droit « Pointer / dépointer ».
- **Supprimer** : clic droit « Supprimer… » (confirmation). Supprimer un virement supprime les deux côtés.
  Une opération rapprochée se supprime depuis « Ventiler… » après avoir coché « Modifier quand même ».

### La fiche de l'opération (en bas)

La fiche sous le registre affiche l'opération sélectionnée (« Afficher / Masquer la fiche » dans la barre
d'état ; hauteur réglable en glissant la poignée).

- **Nouvelle opération** : ⌘N (menu « Opérations ») ou bouton de la barre d'outils.
- Champs : date, date de valeur, n°, statut, bénéficiaire, catégorie, débit ou crédit, mémo.
- **Bénéficiaire** : une liste de noms connus apparaît en tapant ; ↑ / ↓ choisissent, Entrée ou Tab
  acceptent, Échap referme. Accepter un bénéficiaire remplit sa dernière catégorie si elle est vide.
- **Catégorie** : chemin « Maison › Énergie » (créée à l'enregistrement si elle n'existe pas).
  **Virement** : nom du compte entre crochets, par exemple `[Épargne]` ; l'opération miroir est créée dans
  l'autre compte.
- **Enregistrement automatique** : quitter l'opération (en sélectionner une autre, changer de compte, masquer
  la fiche) enregistre les modifications. « Enregistrer » enregistre tout de suite ; « Annuler les
  modifications » revient à l'état enregistré.
- **Protection contre l'écrasement** : si l'opération est modifiée ailleurs pendant que vous la modifiez
  (pointage, ventilations, rapprochement), votre saisie est reportée sur l'état à jour au lieu de l'écraser.
  Si elle a été rapprochée ou ventilée ailleurs, ou supprimée, vos modifications sont abandonnées et un
  message le dit.

**Catégorie** : tapez quelques lettres, Mac Money propose les catégories correspondantes avec leur icône et
leur couleur (sans tenir compte des majuscules ni des accents ; plusieurs mots possibles : « maison ener »).
↑ ↓ pour choisir, Entrée ou Tab pour prendre, Échap pour fermer. Commencez par « [ » pour un virement : les
comptes sont proposés. Le petit menu à droite du champ liste les catégories par niveau, en couleur.

### Ventiler…

« Ventiler… » répartit l'opération sur plusieurs catégories : une ligne par catégorie, montant négatif =
dépense, total en bas, « Ajouter une ligne ». Un virement n'a qu'un montant et ne se ventile pas.

### Rapprocher…

« Rapprocher… » (barre d'état, barre d'outils ou menu « Opérations ») : pointez les opérations du relevé,
saisissez le solde de fin du relevé ; la différence avec le solde pointé s'affiche. À 0, « Terminer » passe
les opérations pointées à l'état **rapprochée**. La fiche enregistre d'abord la saisie en cours.

Une opération rapprochée est **verrouillée** : cochez « Modifier quand même » pour la changer ; un clic
sur la case de pointage ne la dépointe pas.

### Annuler

⌘Z annule la dernière modification des données, ⇧⌘Z la rétablit ; le registre se met à jour. L'historique
d'annulation est vidé après « Tout remplacer » (import) et après la suppression d'un compte.

## Comptes de crédit

Pour un compte de type **Prêt**, saisissez les conditions de l'offre : onglet **Amortissement** en haut
du compte (« Saisir les conditions du prêt… »), ou fiche du compte (clic droit « Modifier… »,
« Conditions du prêt… » ; le compte doit déjà être enregistré).

- **Capital emprunté**, **taux nominal annuel** (3 décimales au plus), **durée** en mois, date de la
  **première échéance**, **mensualité de l'offre** hors assurance.
- **Assurance** : aucune, montant fixe par mois, ou pourcentage annuel du capital emprunté ou du
  capital restant dû.
- L'aperçu montre la mensualité théorique, la mensualité avec assurance et le coût total. Si la
  mensualité saisie s'écarte de plus d'un euro de la mensualité théorique, un avertissement s'affiche
  (le tableau suit quand même la mensualité de l'offre). Une mensualité qui ne couvre pas les intérêts
  est refusée.
- Le tableau suit la mensualité de l'offre ; l'écart d'arrondi est reporté sur la **dernière échéance**.

**Onglet Amortissement** : résumé (mensualité, capital restant dû, échéances restantes, date de fin,
coût total) puis tableau complet ; l'échéance du mois est mise en évidence, les échéances passées sont
estompées. « Exporter en CSV… » (lisible dans Numbers ou Excel) et « Imprimer… ».

**Solde** : une fois les conditions saisies, le solde du prêt (barre latérale, accueil, total) est
**moins le capital restant dû** à la date du jour, et la barre d'état du registre l'affiche. Les
opérations du compte de prêt n'entrent plus dans ce solde. Les prélèvements se saisissent comme avant
dans le compte courant. « Supprimer les conditions… » rend au compte le solde de ses opérations.

## Comptes Espèces

Un compte de type **Espèces** affiche en haut de son registre un en-tête illustré avec le dernier
comptage. **Compter le portefeuille…** ouvre la liste des billets (500 € à 5 €) et des pièces (2 € à
1 centime) : indiquez le nombre de chacun ; le total compté, le solde du compte et l'écart s'affichent.
« Enregistrer le comptage » le mémorise avec sa date (le comptage suivant repart de celui-ci). C'est un
contrôle : aucune opération n'est créée ; s'il y a un écart, saisissez vous-même l'opération qui
l'explique.

## Catégories

**Reprendre les catégories d'iCompta…** (en haut de l'écran) ajoute les catégories d'iCompta qui manquent,
avec leur hiérarchie, leur type et leur couleur, sans toucher aux comptes ni aux opérations (voir « Importer
iCompta »).

Écran **Catégories** (barre latérale, sous Rapports) :

- l'arbre des catégories, repliable, avec pour chacune son icône et le nombre d'opérations qui
  l'utilisent ;
- **Nouvelle catégorie…** (bouton) ou, au clic droit sur une catégorie, **Nouvelle sous-catégorie…** ;
- **Modifier…** (double-clic ou clic droit) : nom, couleur, icône. « Automatique » laisse Mac Money
  choisir l'icône d'après le nom (« Carburant » → pompe à essence, « Électricité » → éclair…) ; sinon
  cherchez une icône par mot (« voiture », « santé »…) et cliquez-la. Une sous-catégorie sans icône ni
  couleur reprend celles de son parent ;
- **ranger** : glissez une catégorie sur une autre pour en faire une sous-catégorie, ou sur la bande
  « Déposer ici… » (ou clic droit « Ranger au premier niveau ») ;
- **Supprimer…** : indique combien d'opérations l'utilisent et propose de les reporter sur une autre
  catégorie (sinon elles restent sans catégorie) ; ses sous-catégories remontent d'un niveau. Une
  sauvegarde « avant-suppression-categorie » est faite d'abord.

Les icônes apparaissent aussi dans la colonne Catégorie du registre, à côté du champ catégorie de la
fiche et dans sa liste, et dans « Ventiler… ».

## Réglages (⌘,)

Thème (Livre coloré, Aqua, macOS), apparence (comme le système, clair, sombre), couleur d'accent, densité,
taille du texte, lignes alternées, soldes dans la barre latérale, comptes cachés, fiche sous le registre.

**Barre d'outils** : clic droit sur la barre d'outils puis « Personnaliser la barre d'outils… » pour
ajouter, retirer ou déplacer les boutons (Nouvelle opération, Pointer, Rapprocher, Importer, Nouveau
compte…). Les raccourcis du menu « Opérations » restent actifs même si un bouton est retiré.

## Relevés bancaires et boîte « À valider »

**Importer › Choisir un relevé…** ouvre un fichier CSV exporté depuis votre banque. Choisissez le
compte ; les colonnes (date, montant ou débit / crédit, bénéficiaire, communication, référence) sont
devinées : corrigez-les si l'aperçu est faux. Elles sont retenues pour ce compte. « Mettre dans
« À valider » » range les lignes en tête du registre du compte (une sauvegarde de la base est faite
avant) ; le nombre de lignes en attente s'affiche dans la barre latérale.

Pour chaque ligne :
- **Valider** : elle entre au registre, pointée, avec le bénéficiaire et la catégorie affichés
  (modifiables ; « [Compte] » pour un virement) ;
- **Rapprocher** (si une opération non pointée, saisie à la main, a le même montant à 5 jours près) :
  cette opération est pointée, aucune n'est créée ;
- **Ignorer** : la ligne disparaît et ne reviendra pas aux imports suivants.

« Tout valider » traite les lignes sans alerte. « Doublon probable » signale une opération déjà au
registre (même montant, dates proches, bénéficiaire ressemblant). Réimporter un relevé qui chevauche
le précédent n'ajoute que les nouvelles lignes.

### Règles

L'écran **Règles** liste les règles d'import : si le libellé ou la communication contient le motif
(sans tenir compte des majuscules ni des accents), le bénéficiaire est renommé et la catégorie
proposée. La première règle active dans l'ordre l'emporte (flèches pour réordonner). Sans règle, la
dernière catégorie utilisée pour ce bénéficiaire est proposée. Clic droit sur une ligne « À valider »
› « Créer une règle… » ; une règle enregistrée s'applique aussitôt aux lignes en attente.

## Importer iCompta

Écran **Importer** (barre d'outils) : par défaut `Documents/COMPTES/2023.cdb` ; « Choisir… » pour un autre
fichier `.cdb`.

- Le fichier est **copié** avant lecture : l'original n'est jamais modifié.
- Une **sauvegarde** de la base (« avant-import-icompta ») est faite avant l'import.
- L'import n'est accepté que si le **contrôle** passe : pour chaque compte, nombre d'opérations et somme du
  fichier comparés à ce qui est importé. Au moindre écart, rien n'est importé.
- Le **rapport** affiche par compte « importées / dans le fichier », le solde du jour (à comparer avec
  iCompta) et OK / ÉCART, plus les avertissements non bloquants.
- Si la base contient déjà des données, utilisez **Tout remplacer…** (efface les données de Mac Money puis
  réimporte, confirmation demandée).
- **Reprendre seulement les catégories** ajoute les catégories d'iCompta qui manquent dans Mac Money, avec
  leur hiérarchie, leur type (dépense / revenu) et leur couleur ; une catégorie de même nom au même niveau
  est considérée comme déjà présente (sa couleur choisie dans Mac Money est gardée). Comptes et opérations
  ne sont pas touchés ; une sauvegarde est faite avant. Peut être relancé sans créer de doublons.

## Sauvegardes

Dossier `Sauvegardes/` à côté de `MacMoney.store`, un sous-dossier par sauvegarde
(`aaaa-mm-jj_hhmmss-motif`) :

- **jour** : à la première ouverture de chaque jour ;
- **avant-import-icompta** : avant chaque import ;
- **avant-suppression-compte** : avant la suppression d'un compte ;
- **avant-migration** : la base de Comptes 95 telle qu'elle était avant la reprise (fichier
  `Comptes95.store`) ; jamais purgée.

Conservation : les 30 dernières « jour » et les 10 dernières des autres motifs. Mac Money ne purge que ses
propres sauvegardes (`MacMoney.store`), jamais celles de Comptes 95.

**Restauration manuelle** :

1. Quittez l'app.
2. Dans le dossier des données, mettez de côté `MacMoney.store`, `MacMoney.store-wal` et
   `MacMoney.store-shm` (déplacez-les dans un autre dossier) : les fichiers -wal et -shm fausseraient la base
   restaurée.
3. Copiez le `MacMoney.store` de la sauvegarde choisie dans le dossier des données.
4. Relancez l'app et vérifiez avant de jeter les fichiers mis de côté.

**Copie supplémentaire** : faites aussi une copie hors d'iCloud (Time Machine, par exemple).

## Raccourcis

| Geste | Effet |
| --- | --- |
| ⌘N | nouvelle opération |
| ⌘K | pointer / dépointer l'opération sélectionnée |
| ⌘Z / ⇧⌘Z | annuler / rétablir |
| ⌘, | Réglages |
| Tab / Entrée (liste de bénéficiaires ouverte) | accepte la suggestion |
| ↑ / ↓ | choisit une suggestion |
| Échap | referme la liste |
| Entrée / Échap dans une fenêtre | OK / Annuler |
