# Journal des versions

## 2.40 — décembre 2026 — 14 nouveaux thèmes de couleurs

- Réglages (⌘,) : nouvel onglet **Thème** avec une **galerie de vignettes** (barre d'outils, barre latérale, registre,
  boutons) ; un clic applique le thème, les vignettes suivent le mode clair ou sombre choisi ;
- 14 thèmes en plus des trois d'origine, chacun en **clair et en sombre** :
  - forme « Livre » (relief, papier à marge) : **Forêt**, **Bordeaux**, **Chocolat**, **Émeraude et or** ;
  - forme « Aqua » (bombé, arrondi) : **Océan**, **Provence**, **Pastel**, **Agrumes**, **Ciel d'ULM** ;
  - forme « Plat » : **Ardoise**, **Nordique**, **Lavande**, **Sakura** (titres arrondis), **Listing / Phosphore**
    (papier listing zébré vert, écran vert en sombre, titres à chasse fixe) ;
- toutes les palettes passent les contrôles de lisibilité (textes, soldes, boutons, et texte blanc sur la couleur
  d'accent de la ligne sélectionnée) ; la couleur d'accent reste réglable pour chaque thème.

## 2.39 — décembre 2026 — Rapport annuel PDF

- écran Rapports : bouton **« Rapport annuel PDF… »** (choix de l'année, l'année en cours s'arrête au mois actuel) ;
- **page de garde** (année, période, revenus, dépenses, solde, reste dû sur les prêts, soldes des comptes, graphique de
  l'année) puis **sommaire** avec les numéros de page, et **pagination** « Page n / N » sur chaque page ;
- **synthèse** : comparaison avec l'année précédente (mêmes mois pour l'année en cours), moyenne par mois, part des
  revenus épargnée, mensualités de crédits, taux d'endettement, mois le plus dépensier et le plus économe ;
- **évolution mois par mois** : tableau (revenus, dépenses, solde, épargne cumulée, dépenses de l'an dernier, écart),
  courbe de l'épargne cumulée, dépenses de l'année et de la précédente ;
- **dépenses par catégorie** (anneau, tableau avec part, moyenne par mois, variation), **catégories mois par mois**
  (grille 12 mois + barres empilées), **revenus** (tableau, grille, barres), **soldes des comptes** au 1er janvier et en
  fin d'année ;
- **crédits** : restant dû au début et à la fin, capital remboursé, intérêts et assurance, mensualités payées par mois,
  capital restant dû mois par mois, extinction de la dette année par année ; puis **une page par prêt** avec
  l'avancement, les **échéances de l'année** (tableau d'amortissement si les conditions sont saisies, sinon estimation
  d'après le compte) et la **suite du remboursement année par année** ;
- **plus grosses dépenses** et bénéficiaires principaux, **une page par mois** (chiffres, catégories comparées à la
  moyenne, plus grosses dépenses), **détail par catégorie** complet ; en option, le détail de toutes les opérations.

## 2.38.2 — décembre 2026 — Frais et taux de la BCE

- fiche Achat / Vente : champ **Frais** à côté du **Total** ; les deux sont liés (taper les frais calcule le total,
  taper le total calcule les frais), comme l'écran Revolut (valeur négociée, frais, débit / crédit total) ;
- bouton **↓** à côté du taux : télécharge le **taux officiel de la BCE** à la date de l'opération (un taux par jour
  ouvré ; week-end ou jour férié : dernier jour coté avant, indiqué sous le champ). Seules la date et la devise sont
  envoyées au service gratuit Frankfurter. Pas de taux à l'heure près (service payant) ;
- Portefeuille : bouton **« Taux BCE du jour »** ;
- la liste des titres de la fiche n'affiche que le symbole (NVDA), le nom reste dans le Portefeuille.

## 2.38.1 — décembre 2026 — Compte titres : saisie comme Revolut

- la fiche Achat / Vente demande ce qu'affiche Revolut : **quantité, prix et montant total** (frais compris, ex.
  39,99 $) ; les frais sont déduits tout seuls. Dividende : le montant reçu ;
- le taux 1 € = … $ est proposé tout seul (dernier taux connu) ; bouton **« € → $ »** pour le calculer d'après un change
  Revolut (ex. 37,14 € → 39,93 $ = 1,0751). Le premier taux saisi devient le taux du Portefeuille. Le message d'erreur
  explique quoi faire quand il manque (c'est ce qui empêchait l'enregistrement en 2.38) ;
- gain ou perte en **dollars et en euros** pour un titre en dollars ; titres vendus : « NVDA vendu : perte de 9,05 $
  (8,42 €) » ;
- « + » reprend un titre existant (même symbole, même devise) au lieu de créer un double ; les doublons sans opération
  sont retirés ; les titres sans opération sont listés à part.

## 2.38 — décembre 2026 — Compte titres

- compte de type **Placements** : la fiche propose **Achat**, **Vente** et **Dividende** ; on choisit le titre
  (« + » pour en créer un : nom, symbole, ISIN, devise EUR ou USD), la quantité (fractions permises), le prix, le taux
  1 € = … $ pour un titre en dollars et les frais (ou la retenue à la source). Le montant en euros est calculé et reste
  modifiable pour coller au débit réel ; le libellé « Achat 3 AAPL » est proposé ;
- achats et ventes ne comptent pas dans les rapports ; les dividendes sont des revenus « Placements › Dividendes » ;
- une vente de plus de titres que détenus à sa date est refusée ;
- sélecteur **Registre | Portefeuille** : une ligne par titre (quantité, prix de revient moyen frais compris, cours
  saisi dans sa cellule, valeur en euros, plus-value latente, dividendes), taux EUR/USD, titres soldés avec leur
  plus-value réalisée ; double-clic sur un titre pour voir ses opérations et les ouvrir dans le registre ;
- la **valeur du compte** (espèces + titres) est reprise par la barre latérale, l'Accueil et le net ; le registre
  garde le solde des espèces. Un cours de plus de 7 jours est signalé « à mettre à jour ».

## 2.37 — décembre 2026 — Logos des bénéficiaires

- petit logo devant le bénéficiaire dans le registre, « À valider », la fiche de l'opération et les listes des Rapports
  (pas dans le PDF) ;
- **automatique** pour une soixantaine d'enseignes courantes (Delhaize, Aldi, Lidl, Colruyt, SNCB, Proximus, Engie,
  Q8, McDonald's, Amazon, Netflix…) : logo cherché une seule fois sur le site de l'enseigne puis gardé ; seuls ces
  sites sont interrogés, jamais vos libellés ;
- **clic droit › Logo du bénéficiaire…** : mot repère (toutes les opérations qui le contiennent), logo cherché sur un
  site, image, symbole, ou « Pas de logo » ; un réglage à la main l'emporte sur l'annuaire.

## 2.36.1 — décembre 2026 — Charges fixes : écran vide corrigé

- un calcul des charges fixes raté une seule fois restait gardé jusqu'au prochain enregistrement : l'écran (et la carte
  de l'Accueil) montrait « Aucune charge fixe » et le compte « Aucun ». Un échec n'est plus gardé ; s'il se reproduit,
  l'écran affiche l'erreur et un bouton « Réessayer ».

## 2.36 — décembre 2026 — Plans de paiement

- module **Plans de paiement** (étalement d'une taxe, d'une facture) : compte de départ au choix, mensualités proposées
  à date fixe (écart d'arrondi sur la dernière) puis modifiables une à une ; chaque mensualité est une **opération
  prévue** du compte, avec IBAN et communication dans la note ;
- changer le montant d'une mensualité **répartit le reste dû** sur les suivantes (ou pas, au choix) ; changer de
  compte déplace les mensualités encore prévues ; opération supprimée par erreur : « Recréer l'opération » ;
- **Clôturer…** : un seul paiement du reste dû (modifiable) remplace les mensualités restantes ;
- entrée de la barre latérale visible tant qu'un plan est en cours ; **Fichier › Nouveau plan de paiement…** ;
- synchronisation et relevés : un débit de même montant à ± 5 jours d'une **opération prévue** (plan ou échéance) est
  proposé au rapprochement dans « À valider » ; le valider valide l'opération prévue à la date réelle du débit.

## 2.35.3 — décembre 2026 — Rapports allégés

- le patrimoine sur 12 mois n'est plus calculé à chaque ouverture des Rapports (la courbe avait été retirée en 2.35.2).

## 2.35.2 — décembre 2026 — Détail des opérations lisible en entier

- PDF du mois, **Détail des opérations** : bénéficiaire et catégorie affichés en entier, sur plusieurs lignes si
  besoin (avant : coupés par « … ») ; les pages sont découpées selon la hauteur réelle des lignes ;
- écran **Rapports** : courbe « Patrimoine » retirée (Revenus et dépenses sur toute la largeur).

## 2.35.1 — décembre 2026 — Plus de demande du Trousseau à chaque version

- la clé Enable Banking est maintenant lue et rangée par l'outil `security` d'Apple : macOS ne redemande plus
  l'accès au Trousseau après chaque mise à jour de Mac Money (avant : l'autorisation était liée à l'empreinte
  de chaque version) ; l'ancienne clé est reprise automatiquement — une dernière autorisation — puis remplacée.

## 2.35 — décembre 2026 — Budget à enveloppes

- écran **Budget** (barre latérale) : une enveloppe par catégorie de dépenses du quotidien, plafond mensuel ;
  tuiles plafond / dépensé / reste (avec « par jour jusqu'à la fin du mois »), barre par enveloppe (vert, orange
  à 80 %, rouge au-delà) et repère du rythme régulier ; double-clic : opérations du mois de l'enveloppe ;
- **propositions** à partir des 6 derniers mois (hors charges fixes, crédits, assurances, épargne, impôts,
  revenus), plafond = moyenne arrondie à la dizaine supérieure, à cocher ;
- **fin de mois** : le reste net (dépassements déduits) est proposé en épargne ; « Mettre de côté… » crée le
  virement vers le livret choisi (montant modifiable), « Pas ce mois-ci » sinon ;
- carte **Budget du mois** à l'Accueil.

## 2.34 — décembre 2026 — Plus fluide

- **Rapports** : les chiffres sont gardés tant que rien n'est enregistré (avant : tout recalculé à chaque affichage,
  ≈ 1,3 s) ; soldes et patrimoine calculés en un seul passage sur les opérations, ventilations chargées en une
  seule lecture : ≈ 1,1 s la première fois après une modification, ≈ 0,2 s ensuite ;
- **Charges fixes** : l'écran ne relit plus les ~10 000 opérations à chaque affichage (≈ 0,45 s → 0,1 s) ;
  **Échéances** : prochaines dates gardées entre deux enregistrements ;
- **registre** : même tableau d'un compte à l'autre (seules les lignes changent), lignes de hauteur fixe (plus de
  mesure de chaque cellule), registre de chaque compte gardé jusqu'au prochain enregistrement : changer de compte
  ≈ 0,4 s → 0,25 s ; la fiche ne prépare plus le menu des catégories à chaque affichage (seulement à l'ouverture).

## 2.33.1 — décembre 2026 — Taux d'endettement : salaires et pensions seulement

- le taux d'endettement ne retient plus que les **salaires et pensions** comme revenus (catégories dont le nom
  contient « salaire » ou « pension ») ; frais de mission, avances, remboursements et autres revenus exclus ; les
  mensualités restent celles des crédits.

## 2.33 — décembre 2026 — Accueil : billets en euros, taux d'endettement

- en-tête de l'Accueil (soldes résumés) dans un encadré, sur une toile de fond de billets dessinés aux couleurs des
  coupures en euros (5 à 500 €, évocation et non reproduction des billets de la BCE), estompée sous les montants ;
- badge **Taux d'endettement** : mensualités des prêts (capital vers les comptes de prêt et catégories crédits,
  emprunts, prêts, intérêts) ÷ revenus, en moyenne sur les 3 derniers mois complets ; vert jusqu'à 33 %, orange
  jusqu'à 40 %, rouge au-delà ; détail du calcul au survol.

## 2.32 — décembre 2026 — Registre : glisser-déposer, coller à la date du jour

- registre : une opération se **déplace en la glissant** entre deux lignes (registre trié par date, sans
  recherche) ; elle prend place dans la journée ; déposée parmi les opérations d'un autre jour, elle prend la date de
  la ligne du dessous (l'autre côté d'un virement et les contreparties suivent) ; une opération rapprochée ne change
  pas de date ;
- **Coller** (⌘V) crée l'opération à la **date du jour** ; Dupliquer (⌘D) garde la date de l'original.

## 2.31 — décembre 2026 — Charges fixes : relier une opération d'un autre compte

- Charges fixes, détail d'une case : bouton **Relier à une opération…** : liste des débits de **tous les comptes**
  du mois (à 10 jours près), d'abord ceux qui ressemblent à la charge (★), puis les plus proches du montant prévu,
  avec recherche ; un clic relie la charge du mois à l'opération (repère 🔗 dans la case, bouton « Délier ») ;
- une charge payée depuis un autre compte que celui des frais fixes est comptée payée mais sort des soldes de ce
  compte (ni « à payer » ni « payé ») ; une opération reliée à la main ne sert plus au rapprochement automatique.

## 2.30 — décembre 2026 — Rapports : opérations d'une catégorie, remboursements

- Rapports, détail par catégorie : un **double-clic** sur une catégorie ouvre la liste de ses opérations sur la
  période (date, compte, bénéficiaire, catégorie, montant ; totaux dépenses / revenus / solde) ; un double-clic sur
  une opération ouvre le registre de son compte, l'opération sélectionnée ;
- fiche d'un revenu : case **Remboursement** (mutuelle, achat rendu…) : dans les rapports, le montant réduit les
  dépenses de sa catégorie au lieu de compter en revenu (anneau, arbre, totaux, PDF) ; signalé dans la liste des
  opérations.

## 2.29 — décembre 2026 — Mensualités de prêt ventilées

- ventilations : une ligne peut viser un **[Compte]** (menu « Virement vers un compte ») ; l'opération en face est
  tenue dans ce compte (capital d'un prêt…) et suit la ligne (montant, date, compte, suppression). À l'enregistrement,
  une opération déjà présente là-bas (même montant opposé, 5 jours d'écart au plus, sans lien) est reprise au lieu
  d'être doublée ; une contrepartie rapprochée est protégée ;
- repère de lien sur chaque ligne vers un compte : tenue, à créer, ou compte seulement mémorisé (reprise d'iCompta),
  à relier d'un clic ;
- bouton **Mensualité de prêt…** : choix du prêt, intérêts et assurance préremplis d'après le tableau d'amortissement
  (échéance du mois) ou à saisir, catégories proposées ; le capital est calculé pour garder le total de l'opération ;
- la contrepartie, dans le compte de prêt, se modifie depuis l'opération ventilée (feuille en lecture seule) ;
- échéances ventilées : chaque ligne vers un compte crée son opération en face, validée avec l'échéance.

## 2.28 — décembre 2026 — Doublons : opérations similaires

- « À valider » : sous chaque **doublon probable**, une zone **Opérations récentes similaires** liste les opérations
  du registre de même montant ou de même bénéficiaire sur les 60 derniers jours (jusqu'à 7 jours après), les plus
  récentes d'abord (8 au plus) : date, bénéficiaire, catégorie, pointage et montant ; l'opération repérée comme
  doublon est surlignée ; la zone se replie d'un clic.

## 2.27 — décembre 2026 — Impression du registre

- nouveau menu **Fichier › Imprimer le registre…** (⌘P) : imprime le compte affiché tel qu'il est à l'écran (tri,
  recherche, échéances affichées ou non) sur des pages A4 à fond blanc : nom du compte, banque, soldes pointé, du jour
  et final, puis date, n°, bénéficiaire et mémo, catégorie, débit, crédit, pointage et solde ; opérations prévues en
  italique ; dialogue d'impression de macOS (aperçu, choix des pages, enregistrement en PDF) ;
- registre : le nom du compte n'apparaît plus deux fois (barre de titre et en-tête) ; il reste le titre de la fenêtre.

## 2.26 — décembre 2026 — Accueil : soldes en tuiles

- en-tête de l'Accueil repensé : une tuile par total (Comptes, Épargne, Cartes, Prêts, Net), de même taille, avec
  icône colorée, montant et détail (nombre de comptes ; pour les prêts, la mensualité totale) ;
- le Net est mis en avant (fond et bordure à sa couleur) ; tuiles sur une ligne si la fenêtre le permet, sinon en
  grille ;
- titres de groupes accentués hors de la barre latérale (« EPARGNE » → « Épargne »).

## 2.25 — décembre 2026 — Prêts triés par date de fin

- Accueil, « Durée restante des prêts » : prêts classés du plus proche de sa fin au plus lointain (chacun garde sa
  couleur) ;
- l'étiquette de la barre la plus longue (« fin … · … mens. ») n'est plus coupée à droite.

## 2.24 — décembre 2026 — Registre : logo et banque du compte

- en tête du registre : logo du compte (ou son symbole sur sa couleur), son nom et, dessous, la banque et le numéro ;
- banque affichée : celle saisie dans la fiche du compte (nouveau champ « Nom de la banque », rempli en choisissant
  une banque dans le menu « Banque »), sinon celle de la liaison bancaire, sinon une banque connue reconnue dans le nom
  du compte (« CRELAN - FACTURES » → Crelan) ;
- installeur : `scripts/make-dmg.sh` crée un DMG mis en page (fond, app signée, LISEZ-MOI et notice d'utilisation).

## 2.23 — décembre 2026 — Prêts : nombre de mensualités

- fiche d'un compte de prêt, « Durée connue » : dernière mensualité (mois, année), **nombre de mensualités** avec
  le mois de la première (ex. 240 à partir d'avril 2023), ou **mensualités restantes** ; la fiche affiche la
  dernière mensualité et le nombre restant ; la saisie est gardée et réaffichée ;
- la durée ainsi saisie alimente les graphiques de l'Accueil (durée restante, charge mensuelle) ; les barres de
  durée indiquent aussi le nombre de mensualités restantes.

## 2.22.1 — décembre 2026 — Logos de banque

- les adresses d'icônes contenant « &amp; » (Caisse d'Épargne…) sont décodées : le serveur répondait « introuvable » ;
- une image unie (favicon tout blanc, carré transparent) n'est plus prise pour un logo.

## 2.22 — décembre 2026 — Banques : type de solde

- à chaque synchronisation, tous les soldes envoyés par la banque sont notés (comptable, disponible,
  réservations comprises…) ; « Banque (comptable) : … » indique le type du solde comparé à Mac Money ;
- les autres soldes s'affichent dessous avec leur écart (ex. « Disponible du jour : 1 511,00 € (−6,40 €) ») :
  un écart négatif correspond à des opérations en cours à la banque, pas encore envoyées.

## 2.21.1 — décembre 2026 — Écran Sauvegardes corrigé

- l'écran Sauvegardes restait vide (la liste prenait toute sa hauteur et décalait la fenêtre) : en-tête fixe,
  liste qui défile, barre d'état (nombre et taille des sauvegardes) ;
- « Restaurer… » échouait (« unable to open database file ») : une sauvegarde est une base en mode WAL sans ses
  fichiers annexes ; elle est maintenant copiée, consolidée puis vérifiée ;
- le redémarrage après restauration garde les arguments de lancement.

## 2.21 — décembre 2026 — Sauvegardes et restauration ; montants en gras

- registre : montants des colonnes Débit, Crédit et Montant en gras (le solde reste en graisse normale) ;
- nouvel écran « Sauvegardes » (barre latérale) : liste des sauvegardes (date, motif, taille), « Sauvegarder
  maintenant » (sauvegardes manuelles jamais purgées), « Exporter une copie… » (fichier .store où l'on veut),
  « Restaurer… » une sauvegarde de la liste ou « Restaurer depuis un fichier… », afficher dans le Finder,
  supprimer ;
- restauration : la copie est vérifiée (base Mac Money), mise en attente, puis Mac Money redémarre ; au lancement,
  la base actuelle est sauvegardée (« Avant restauration ») avant d'être remplacée.

## 2.20 — décembre 2026 — Rapport PDF : détail des opérations

- nouvelles pages « Détail des opérations » à la fin du PDF du mois : date, compte, bénéficiaire, catégorie,
  dépense, revenu, une ligne par ventilation comptée dans le rapport (virements entre comptes exclus), 42 lignes
  par page, total en fin de liste ; le compte est raccourci (« CRELAN - FACTURES » → « FACTURES ») et la
  catégorie affichée sans son enveloppe principale ;
- le graphique « Patrimoine, 12 derniers mois » est retiré du PDF (il reste dans l'écran Rapports).

## 2.19 — décembre 2026 — « À valider » : solde futur, suggestions visibles

- en tête de la boîte « À valider » : solde actuel → solde une fois toutes les lignes validées ;
- sous le montant de chaque ligne : solde du compte après cette ligne et les précédentes (les doublons probables
  et les rapprochements ne le changent pas) ;
- les suggestions du champ Catégorie s'ouvrent sous le champ quand elles seraient coupées au-dessus (première
  ligne de la boîte) et passent devant les lignes suivantes.

## 2.18 — décembre 2026 — Solde validé (option d'iCompta)

- Réglages (⌘,) › Apparence › Comptes : « Afficher le solde », « Afficher le solde validé » ou « Afficher le
  solde et le solde validé » dans la barre latérale, comme dans iCompta ;
- solde validé = solde initial + opérations pointées ou rapprochées (quelle que soit leur date, échéances non
  validées exclues) ; en mode « solde validé », les totaux des groupes et « Tous les comptes » le suivent.

## 2.17 — décembre 2026 — Copier, coller, dupliquer une opération

- registre : ⌘C / ⌘V (menu Édition) copient et collent l'opération sélectionnée quand le registre a le focus ;
  dans un champ, ils copient le texte comme avant ;
- clic droit sur une opération : Copier, Coller, Dupliquer ; menu Opérations › Dupliquer l'opération (⌘D) ;
- la copie garde la date, le bénéficiaire, le mémo, les ventilations et catégories, le virement et le choix des
  rapports ; elle repart « non pointée » ; collée dans un autre compte, elle y est créée (un virement collé dans
  le compte d'en face est retourné) ;
- l'opération collée est sélectionnée : la fiche permet aussitôt de changer la date, le montant ou la
  ventilation (« Ventiler… »). Le presse-papiers du système reçoit aussi la ligne en texte.

## 2.16.1 — décembre 2026 — Ligne sélectionnée lisible

- registre : la ligne sélectionnée a un fond plein à la couleur d'accent et son texte passe en blanc (avant :
  texte foncé sur fond bleu foncé) ; même rendu quand on saisit dans la fiche du bas.

## 2.16 — décembre 2026 — Virements, registre rayé, catégories en couleur

- fiche de l'opération : Dépense / Revenu / **Virement** ; en virement, sens « Vers → » / « ← Depuis », choix
  du compte dans une liste par groupe (plus besoin de taper « [Compte] ») ;
- case « Ne pas compter dans les rapports » (cochée par défaut, sauf remboursement d'un prêt) ; le choix vaut
  pour les deux côtés du virement ; un virement compté l'est une fois, en dépense du compte qui paie
  (« Virements » ou « Remboursements de prêts ») ;
- registre : une ligne sur deux nettement teintée (réglage « Lignes alternées ») ;
- colonne Catégorie en pastilles de couleur : couleur de la catégorie, sinon couleur automatique par catégorie
  principale ; virement : couleur du compte en face.

## 2.15.1 — décembre 2026 — Plus rapide au clic

- soldes des comptes, totaux des groupes, projections des prêts et charges fixes de l'Accueil gardés en mémoire
  jusqu'au prochain enregistrement : la barre latérale et l'Accueil ne relisent plus toutes les opérations à
  chaque clic ;
- registre : plus de relecture de toutes les opérations à chaque clic sur une ligne ; ouverture d'un compte
  plus rapide (ventilations chargées en une requête, catégorie calculée une fois).
- Mesure sur une copie des données, même parcours de clics : temps de calcul de Mac Money ≈ 5 s → 0,3 s.

## 2.15 — décembre 2026 — Fin des prêts

- fiche d'un compte de prêt : « Fin du prêt » (mois et année de la dernière mensualité) ;
- sans conditions de prêt saisies, l'Accueil répartit le capital restant dû jusqu'à ce mois : durée restante et
  charge mensuelle suivent la date saisie au lieu de l'estimation sur 6 mois (qui reste le repli sans date).

## 2.14.3 — décembre 2026 — PDF économe à l'impression

- PDF du mois sur fond blanc : pages et encadrés blancs, sans ombre ni lignes alternées ;
- les comptes des groupes d'archives (masqués de l'Accueil) ne figurent plus dans les soldes, à l'écran comme
  dans le PDF.

## 2.14.2 — décembre 2026 — PDF du mois remis en page

- « Détail par catégorie » réparti sur autant de pages que nécessaire (plus de tableau coupé), noms entiers ;
- soldes des comptes : les comptes vides au début et à la fin du mois ne sont plus listés (le graphique du
  patrimoine ne sort plus de la page).

## 2.14.1 — décembre 2026 — Charges fixes : bon compte proposé

- sans compte choisi, Charges fixes propose d'abord un compte courant « FACTURES » ; la 2.13.1 pouvait prendre le
  livret « FRAIS FIXES ANNUELS », et rien ne se reliait.

## 2.14 — décembre 2026 — Rapports façon iCompta

- « Détail par catégorie » : arbre complet des catégories (principale › sous-catégorie › détail) avec Dépenses, %,
  Revenus, %, Solde ; parts prises sur la ligne parente ; replier / déplier, aussi dans le PDF ;
- comme iCompta, chaque catégorie a ses dépenses et ses revenus séparés (une mission remboursée montre les deux) ;
- période « Un mois au choix » ;
- les comptes de prêt sont ignorés (le capital emprunté à l'ouverture n'est plus une dépense) : les remboursements
  sont comptés du côté du compte qui paie.

## 2.13.1 — décembre 2026 — Crédits complets et compte FACTURES

- rapports : le capital remboursé (virement vers un compte de prêt) compte en dépense, dans sa catégorie
  (Crédits & emprunts) ou « Remboursements de prêts » ; avant, seuls les intérêts apparaissaient ;
- charges fixes : sans compte choisi, le compte dont le nom contient « factures » (ou « frais fixes ») est relié,
  y compris pour une année déjà créée par l'import FFMO.

## 2.13 — décembre 2026 — Rapports : dépenses et revenus par catégorie

- regroupement « Par sous-catégorie » (par défaut) : Courses, Crédits, Assurances… au lieu des seules catégories
  principales ; « Par catégorie principale » reste au choix ;
- une catégorie qui rapporte plus qu'elle ne coûte sur la période compte en revenus (salaire repris d'iCompta
  typé « dépense » : les revenus restaient à 0 et le salaire était déduit des dépenses) ;
- nouvel encadré « Revenus par catégorie », aussi dans le PDF ; opérations sans catégorie séparées en revenus et dépenses.

## 2.12.3 — décembre 2026 — Banques : dernière réception affichée

- sous chaque compte relié, « Dernière réception » rappelle ce que la banque a envoyé à la dernière synchronisation
  (nombre d'opérations par statut, date de la plus récente, période demandée), même après avoir fermé la fenêtre.

## 2.12.2 — décembre 2026 — Synchro : réservations de carte et diagnostic

- les opérations au statut HOLD (montant réservé, autorisation de carte) ou OTHR sont reçues comme « en cours » ;
- chaque synchronisation relit les 10 derniers jours (au lieu de 3) : une opération comptabilisée en retard n'est
  plus manquée ;
- le message de synchronisation indique ce que la banque a envoyé : nombre d'opérations par statut et date de la plus
  récente (sans montant).

## 2.12.1 — décembre 2026 — Opérations « en cours » de la banque

- la synchronisation reçoit aussi les opérations pas encore comptabilisées (paiements par carte des derniers jours),
  comme l'appli de la banque : elles arrivent dans « À valider » avec la mention « En cours à la banque » ;
- à chaque synchronisation, elles sont remises à jour (annulées : retirées ; toujours en cours : bénéficiaire et
  catégorie retouchés conservés) ;
- validée, une opération en cours est reliée à l'opération comptabilisée quand la banque l'envoie (jusqu'à 7 jours
  d'écart), sans doublon.

## 2.12 — décembre 2026 — La synchronisation reconnaît les opérations déjà au registre

- une ligne de la banque qui correspond à une opération déjà pointée du registre (même compte, même montant, à 3 jours
  près ; la plus proche, puis le bénéficiaire le plus ressemblant) n'arrive plus dans « À valider » : l'opération est
  reliée à la banque et ne sera plus proposée ; c'était le cas de toute la reprise d'iCompta ;
- les lignes déjà reçues dans « À valider » sont nettoyées de la même façon à l'ouverture du compte (sauvegarde avant) ;
- les saisies non pointées venues d'iCompta peuvent aussi être proposées au rapprochement ;
- le message de synchronisation indique le nombre d'opérations reliées ;
- tests : plus aucun accès au Trousseau ni à la banque réelle.

## 2.11.1 — décembre 2026 — Icônes en couleur dans le menu des catégories

- le menu « ⌄ » du champ Catégorie affiche l'icône colorée de chaque catégorie (et des sous-catégories), alignée ;
- « Virement vers… » montre le logo ou le symbole coloré de chaque compte ;
- le menu s'ouvre vers le haut, au-dessus du champ.

## 2.11 — décembre 2026 — Fiche de l'opération plus conviviale

- montant en vedette : choix **Dépense / Revenu** en pastilles et un seul grand champ montant coloré (au lieu de
  Débit et Crédit) ; date de valeur rappelée sous le montant ;
- statut en pastilles cliquables (Non pointée / Pointée / Rapprochée) ;
- date avec jour précédent / suivant et **Aujourd'hui** ;
- libellés avec icône au-dessus des champs, regroupés (Bénéficiaire et Date, Catégorie et N°, Mémo) ;
- pastille « Modifiée », rappel « ↩ pour enregistrer », bouton **Ajouter** pour une nouvelle opération ;
- hauteur minimale de la fiche portée à 210 points pour que tout tienne.

## 2.10.2 — décembre 2026 — Réordonner les comptes à la souris

- barre latérale : en glissant un compte, une **ligne repère** montre où il sera déposé ; moitié haute d'une
  ligne = avant, moitié basse = après (fin de groupe possible) ;
- clic droit sur un compte : **Monter** / **Descendre**.

## 2.10.1 — décembre 2026 — Accueil par groupes, sans les archives

- Accueil organisé comme la barre latérale : une liste et un total par groupe (Comptes, Epargne, Cartes, Prêts),
  chaque total aussi en tête de l'Accueil, puis le net ;
- groupes d'archives masqués de l'Accueil (par défaut, tout groupe dont le nom contient « archive ») ; clic droit
  sur un groupe dans la barre latérale : **Afficher dans l'Accueil** ;
- les sections sans compte compté dans le total (titulaire repris d'iCompta) ne sont plus listées.

## 2.10 — décembre 2026 — Accueil : comptes et prêts séparés, graphiques des prêts

- Accueil : totaux **Comptes**, **Prêts (capital restant dû)** et **Net** séparés ; deux listes (Comptes, Prêts),
  chaque prêt avec sa mensualité et sa fin prévue ;
- graphiques **Durée restante des prêts** (barre par prêt jusqu'à sa fin) et **Charge mensuelle des prêts**
  (empilée par prêt, diminue à mesure que les prêts finissent ; détail au survol) ;
- calcul exact si les conditions du prêt sont saisies, sinon **estimé** d'après les remboursements des 6 derniers
  mois (capital seulement), signalé « estimé » ;
- barre latérale : largeur réglable jusqu'à 640 points (noms des comptes lisibles en entier).

## 2.9.4 — décembre 2026 — Registre : plus récentes d'abord, échéances masquées

- registre trié par défaut des opérations **les plus récentes aux plus anciennes** (clic sur « Date » pour inverser) ;
- **échéances masquées** par défaut ; case **Échéances (n)** dans la barre du bas pour les afficher (choix
  mémorisé) ; colonne Solde : solde réel quand elles sont masquées, projection quand elles sont affichées ;
- bandeau quand des échéances sont **arrivées** sans être validées : **Afficher**, **Tout valider** ;
  clic droit sur une échéance : **Valider l'échéance** ou **Supprimer l'échéance…** ;
- les échéances ne comptent plus dans « à pointer ».

## 2.9.3 — décembre 2026 — Soldes comme iCompta, totaux par groupe

- les **opérations prévues** non validées (échéances) ne comptent plus dans le solde du compte ni dans
  « Aujourd'hui », même quand leur date est passée : soldes identiques à iCompta (elles restent dans le solde
  final projeté) ;
- **total de chaque groupe** dans son en-tête (pastille verte ou rouge) et **Tous les comptes** en bas de la
  barre latérale ;
- import iCompta : le titulaire (compte « sans groupe » qui porte des opérations) n'est plus compté dans le total.

## 2.9.2 — décembre 2026 — Barre d'outils et suppression de compte

- **barre d'outils** redessinée : chaque bouton montre une icône colorée et son nom (Comptes, Nouvelle, Pointer,
  Rapprocher, Importer, Banques), surlignage au survol ; boutons inutilisables estompés ;
- clic droit sur un compte de la barre latérale : **Supprimer le compte…** (confirmation, sauvegarde de la base
  avant).

## 2.9.1 — décembre 2026 — Double-clic sur la barre d'outils

- double-cliquer dans la zone colorée de la barre d'outils (brune dans le Livre coloré) agrandit de nouveau la
  fenêtre, ou la place dans le Dock, selon Réglages Système › Bureau et Dock ; sans effet sur les boutons.

## 2.9 — décembre 2026 — Synchronisation bancaire (Enable Banking)

- bouton **Banques** de la barre d'outils : assistant de configuration (application Enable Banking, clé privée
  rangée dans le Trousseau, adresse de retour `macmoney://enablebanking`, vérification) ;
- **Relier un compte…** : choix de la banque (Belgique), autorisation dans le navigateur, retour automatique ou
  adresse collée, association des comptes bancaires aux comptes Mac Money (IBAN reconnu si le numéro est saisi) ;
- **Synchroniser maintenant** : opérations comptabilisées des 90 derniers jours la première fois, puis depuis la
  dernière synchronisation, envoyées dans « À valider » (doublons, règles, rapprochement) ; solde de la banque
  comparé à celui de Mac Money ; sauvegarde avant ;
- autorisation : date de fin affichée, alerte 14 jours avant, « Reconnecter… » ; « Délier… » retire
  l'autorisation ; accueil : cadre « Banques ».

## 2.8 — décembre 2026 — Charges fixes (remplace FFMO)

- écran **Charges fixes** : charges mensuelles et annuelles (un ou plusieurs mois de paiement), **montant à
  verser chaque mois** (mensuelles + annuelles ÷ 12), grille charges × mois : payée (vert), écart ou non
  passée (rouge), attendue (jaune) ; début du mois, versement, à payer, payé, fins de mois prévue et réelle ;
- rapprochement automatique avec les opérations du **compte des frais fixes** (texte du bénéficiaire ou
  catégorie) ; montant saisi à la main ou « non due » sur une case ; versement d'un mois modifiable ;
- **Importer FFMO…** : reprend la feuille Excel (charges, montants réels des mois écoulés, solde de départ,
  versements) sans exécuter ses macros ;
- accueil : charges fixes du mois.

## 2.7 — décembre 2026 — Échéances

- écran **Échéances** : opérations récurrentes (tous les N jours, semaines, mois ou ans, ou une seule fois ;
  sans fin ou un nombre de fois), virements entre comptes compris ;
- comme dans iCompta, chaque échéance crée ses **opérations prévues** à l'avance (1 mois par défaut,
  réglable) ; arrivées à leur date, elles attendent d'être **validées** (rien n'est validé tout seul) ;
- par échéance : **Saisir maintenant**, **Sauter**, Modifier, Supprimer ;
- **Reprendre les échéances d'iCompta…** (les deux côtés d'un virement deviennent une seule échéance) ;
  l'import complet d'iCompta reprend aussi les échéances ;
- accueil : échéances des 10 prochains jours et rappel des opérations prévues à valider.

## 2.6 — décembre 2026 — Rapports

- écran **Rapports** : période au choix (ce mois-ci, le mois dernier, 3 ou 12 derniers mois, cette année,
  l'an dernier) ; revenus, dépenses et solde (comparés au mois précédent et à la moyenne sur 12 mois) ;
  dépenses par catégorie (anneau aux couleurs des catégories, tableau dépliable par sous-catégorie) ;
  revenus et dépenses par mois ; patrimoine en fin de mois ; plus grosses dépenses ; bénéficiaires
  principaux ; survol des graphiques pour lire les valeurs ;
- **Rapport PDF du mois…** : quatre pages A4 au style du thème (en clair), enregistrées dans le dossier
  `Rapports` à côté des données et ouvertes dans Aperçu ;
- virements entre vos comptes et opérations prévues exclus ; comptes inclus dans le total seulement.

## 2.5.2 — décembre 2026

- suggestions des champs Catégorie et Bénéficiaire : la liste s'ouvre bien au-dessus du champ, sans être
  recouverte par les champs suivants.

## 2.5.1 — décembre 2026

- saisie d'une opération : le champ Catégorie **propose les catégories pendant la frappe** (sans casse ni
  accents, « maison ener » trouve « Maison › Énergie »), chacune avec son icône et sa couleur ; flèches,
  Entrée, Tab et Échap comme pour le bénéficiaire ; « [ » propose les comptes pour un virement ;
- menu du champ Catégorie hiérarchique (sous-menus) avec les icônes en couleur ; idem dans la ventilation.

## 2.5 — décembre 2026 — Icônes et logos des comptes

- **logo de la banque** comme icône de compte : choisi dans une liste de banques belges, françaises et en
  ligne (proposée d'après le nom du compte) ou d'après l'adresse du site ; cherché directement sur le site
  de la banque, sans service tiers ;
- ou **une image à soi** (« Image… ») ; ou un symbole parmi plus de 200, avec recherche en français ;
- clic droit sur un compte › **Changer l'icône…** ; l'icône apparaît dans la barre latérale et l'accueil.

## 2.4.2 — décembre 2026

- écran Catégories : bouton **Reprendre les catégories d'iCompta…** (même reprise que dans Importer ;
  fichier habituel `Documents/COMPTES/2023.cdb`, sinon choisi).

## 2.4.1 — décembre 2026

- Importer : **Reprendre seulement les catégories** d'iCompta (ajoute celles qui manquent, avec hiérarchie,
  type et couleur, sans toucher aux comptes ni aux opérations ; relançable sans doublons) ;
- l'import complet reprend aussi les couleurs des catégories.

## 2.4 — décembre 2026 — Relevés et boîte « À valider »

- **import de relevés CSV** (Importer › Choisir un relevé…) : colonnes devinées d'après les titres
  (français, néerlandais, anglais) ou les valeurs, modifiables, mémorisées par compte ; aperçu avant
  import ; sauvegarde automatique de la base avant chaque import ;
- **boîte « À valider »** en tête du registre, avec un badge dans la barre latérale : Valider (entre
  au registre, pointée), Rapprocher (pointe l'opération déjà saisie), Ignorer (mémorisé), Tout valider ;
  bénéficiaire et catégorie modifiables avant validation ;
- lignes déjà importées reconnues (réimporter un relevé qui chevauche le précédent n'ajoute rien),
  doublons probables signalés ;
- **règles d'import** (écran Règles) : renommer le bénéficiaire et proposer une catégorie selon le
  libellé ; création depuis une ligne « À valider » (clic droit).

## 2.3 — décembre 2026 — Billets et nouvelle icône

- nouvelle icône : un registre relié cuir, un billet glissé dedans et une pile de pièces d'or ;
- série de billets originaux « Mac Money » (5 à 500 unités), teintés selon le thème ;
- accueil : une liasse dont l'épaisseur suit le total des comptes (billet froissé « à découvert »
  si le total est négatif) ;
- registre sans opération et accueil sans compte illustrés ;
- comptes Espèces : symbole billet, en-tête illustré, **comptage du portefeuille** (billets et
  pièces → total et écart avec le solde, mémorisé avec sa date ; aucune opération créée).

## 2.2 — décembre 2026 — Catégories et icônes

- chaque catégorie a une icône, déduite de son nom (environ 150 mots-clés français) ou choisie parmi
  environ deux cents symboles, et une couleur facultative ; une sous-catégorie sans icône reprend celle
  de son parent ;
- icônes dans la colonne Catégorie du registre, à côté du champ catégorie et dans ses suggestions, et
  dans la feuille des ventilations ;
- nouvel écran **Catégories** : arbre repliable, nombre d'opérations, création, modification,
  rangement par glisser-déposer, suppression avec catégorie de remplacement (sauvegarde avant).

## 2.1 — décembre 2026 — Comptes de crédit

- conditions de prêt sur les comptes de type « Prêt » : capital, taux fixe, durée, première échéance,
  mensualité de l'offre, assurance (montant fixe ou pourcentage du capital emprunté ou restant dû) ;
- onglet « Amortissement » : résumé (mensualité, capital restant dû, échéances restantes, fin, coût
  total) et tableau complet, échéance du mois mise en évidence ; export CSV et impression ;
- le solde d'un prêt dont les conditions sont saisies est le capital restant dû à la date du jour
  (barre latérale, accueil, total).

## 2.0 — décembre 2026 — Mac Money 2026

Comptes 95 devient Mac Money 2026 :

- nouvelle fenêtre façon iCompta : barre latérale des comptes (groupes repliables, couleur et icône
  par compte, soldes, glisser-déposer), registre en tableau, fiche de l'opération en bas ;
- trois thèmes (Livre coloré, Aqua, macOS), en clair et en sombre, couleur d'accent, densité et
  taille du texte réglables ;
- colonnes du registre affichables, déplaçables et mémorisées par compte ; recherche dans le compte ;
- barre d'outils personnalisable ; annulation (⌘Z) ;
- menu Opérations : nouvelle opération (⌘N), pointer / dépointer (⌘K), Rapprocher… ;
- la fiche du bas enregistre toute seule en changeant d'opération, sans écraser les modifications
  faites ailleurs (ventilation, pointage, rapprochement) ;
- reprise automatique de la base de Comptes 95 (copie, ancienne base conservée).

## 1.0 — décembre 2026

Premier socle utilisable au quotidien :

- registre au style Windows 95, avec ligne de saisie et complétion des bénéficiaires ;
- comptes et groupes de comptes, accueil avec les soldes ;
- ventilations d'une opération sur plusieurs catégories ;
- virements entre comptes (les deux côtés restent synchronisés) ;
- pointage, rapprochement bancaire et verrouillage des opérations rapprochées ;
- sauvegardes automatiques (quotidienne et avant import) ;
- reprise complète d'iCompta, avec rapport de contrôle par compte et avertissements.

Écrans annoncés mais pas encore disponibles : charges fixes, échéances, budget, rapports, relevés en
fichier, synchronisation bancaire.
