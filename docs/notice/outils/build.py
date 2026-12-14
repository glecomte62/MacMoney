# Notice d'utilisation de Mac Money 2026 (PDF A4), illustrée de captures sur données fictives.
import os, sys
from reportlab.lib.pagesizes import A4
from reportlab.lib.units import mm
from reportlab.lib import colors
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.enums import TA_LEFT, TA_CENTER
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (BaseDocTemplate, PageTemplate, Frame, Paragraph, Spacer, Image, PageBreak,
                                Table, TableStyle, KeepTogether, NextPageTemplate)
from reportlab.platypus.tableofcontents import TableOfContents
from PIL import Image as PILImage

CAPS = sys.argv[1]
OUT = sys.argv[2]
VERSION = "2.23"

SUP = "/System/Library/Fonts/Supplemental/"
pdfmetrics.registerFont(TTFont("Georgia", SUP + "Georgia.ttf"))
pdfmetrics.registerFont(TTFont("Georgia-Bold", SUP + "Georgia Bold.ttf"))
pdfmetrics.registerFont(TTFont("Arial", SUP + "Arial.ttf"))
pdfmetrics.registerFont(TTFont("Arial-Bold", SUP + "Arial Bold.ttf"))
pdfmetrics.registerFont(TTFont("Arial-Italic", SUP + "Arial Italic.ttf"))
pdfmetrics.registerFont(TTFont("Symbols", "/System/Library/Fonts/Apple Symbols.ttf"))
from reportlab.pdfbase.pdfmetrics import registerFontFamily
registerFontFamily("Arial", normal="Arial", bold="Arial-Bold", italic="Arial-Italic", boldItalic="Arial-Bold")

LEATHER = colors.HexColor("#5B3A22")
NAVY = colors.HexColor("#2F4562")
GREEN = colors.HexColor("#3E7B32")
PAPER = colors.HexColor("#FBF7EC")
INK = colors.HexColor("#2B2621")
SOFT = colors.HexColor("#6E6254")
LINE = colors.HexColor("#D9CBB0")

body = ParagraphStyle("body", fontName="Arial", fontSize=10, leading=14.5, textColor=INK, spaceAfter=5)
bullet = ParagraphStyle("bullet", parent=body, leftIndent=12, bulletIndent=2, spaceAfter=2.5)
h1 = ParagraphStyle("h1", fontName="Georgia-Bold", fontSize=20, leading=25, textColor=LEATHER, spaceBefore=0, spaceAfter=8, keepWithNext=1)
h2 = ParagraphStyle("h2", fontName="Georgia-Bold", fontSize=13, leading=17, textColor=NAVY, spaceBefore=9, spaceAfter=4, keepWithNext=1)
caption = ParagraphStyle("caption", parent=body, fontName="Arial-Italic", fontSize=8.5, leading=11, textColor=SOFT,
                         alignment=TA_CENTER, spaceBefore=3, spaceAfter=9)
note = ParagraphStyle("note", parent=body, fontSize=9.3, leading=13.2, textColor=INK, spaceAfter=0)
toc1 = ParagraphStyle("toc1", fontName="Arial", fontSize=11, leading=19, textColor=INK, leftIndent=0)

CMD = '<font name="Symbols">⌘</font>'

def P(text, style=body): return Paragraph(text, style)
def bullets(items): return [Paragraph(t, bullet, bulletText="•") for t in items]

def shot(name, text, width=170 * mm, crop=None):
    path = os.path.join(CAPS, name)
    im = PILImage.open(path)
    if crop:
        w, h = im.size
        box = (int(crop[0] * w), int(crop[1] * h), int(crop[2] * w), int(crop[3] * h))
        im = im.crop(box)
        path = os.path.join(CAPS, "crop-" + name)
        im.save(path)
    w, h = im.size
    img = Image(path, width=width, height=width * h / w)
    framed = Table([[img]], colWidths=[width + 2])
    framed.setStyle(TableStyle([("BOX", (0, 0), (-1, -1), 0.6, LINE), ("LEFTPADDING", (0, 0), (-1, -1), 1),
                                ("RIGHTPADDING", (0, 0), (-1, -1), 1), ("TOPPADDING", (0, 0), (-1, -1), 1),
                                ("BOTTOMPADDING", (0, 0), (-1, -1), 1)]))
    return KeepTogether([framed, P(text, caption)])

def tip(text, title="Astuce"):
    t = Table([[P(f'<font name="Arial-Bold" color="#3E7B32">{title}</font> — {text}', note)]], colWidths=[170 * mm])
    t.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, -1), colors.HexColor("#EEF5EA")),
                           ("LINEBEFORE", (0, 0), (0, -1), 3, GREEN),
                           ("LEFTPADDING", (0, 0), (-1, -1), 8), ("RIGHTPADDING", (0, 0), (-1, -1), 8),
                           ("TOPPADDING", (0, 0), (-1, -1), 6), ("BOTTOMPADDING", (0, 0), (-1, -1), 6)]))
    return [Spacer(1, 3), t, Spacer(1, 6)]

class Doc(BaseDocTemplate):
    def __init__(self, path):
        super().__init__(path, pagesize=A4, leftMargin=20 * mm, rightMargin=20 * mm, topMargin=22 * mm, bottomMargin=18 * mm,
                         title="Mac Money 2026 — Notice d'utilisation", author="Mac Money", subject="Notice d'utilisation")
        W, H = A4
        content = Frame(20 * mm, 18 * mm, W - 40 * mm, H - 40 * mm, id="content", leftPadding=0, rightPadding=0, topPadding=0, bottomPadding=0)
        self.addPageTemplates([PageTemplate(id="cover", frames=[content], onPage=self.cover_page),
                               PageTemplate(id="normal", frames=[content], onPage=self.normal_page)])

    def afterFlowable(self, f):
        if isinstance(f, Paragraph) and f.style.name == "h1":
            text = f.getPlainText()
            self.notify("TOCEntry", (0, text, self.page))
            key = "s%d" % self.page
            self.canv.bookmarkPage(key)
            self.canv.addOutlineEntry(text, key, level=0)

    def cover_page(self, c, doc):
        W, H = A4
        c.saveState()
        c.setFillColor(PAPER); c.rect(0, 0, W, H, stroke=0, fill=1)
        c.setFillColor(LEATHER); c.rect(0, H - 95 * mm, W, 95 * mm, stroke=0, fill=1)
        c.setFillColor(NAVY); c.rect(0, 0, 14 * mm, H - 95 * mm, stroke=0, fill=1)
        c.setStrokeColor(colors.HexColor("#C9473C")); c.setLineWidth(0.8)
        c.line(19 * mm, 0, 19 * mm, H - 95 * mm)
        c.setFillColor(colors.white)
        c.setFont("Georgia-Bold", 34); c.drawString(24 * mm, H - 45 * mm, "Mac Money 2026")
        c.setFont("Georgia", 17); c.drawString(24 * mm, H - 58 * mm, "Notice d'utilisation")
        c.setFont("Arial", 10.5); c.setFillColor(colors.HexColor("#EADBC6"))
        c.drawString(24 * mm, H - 72 * mm, f"Version {VERSION} · décembre 2026 · application de comptes personnels pour macOS")
        c.setFillColor(SOFT); c.setFont("Arial-Italic", 8.5)
        c.drawString(24 * mm, 14 * mm, "Toutes les captures montrent une base de démonstration : noms, banques et montants sont fictifs.")
        c.restoreState()

    def normal_page(self, c, doc):
        W, H = A4
        c.saveState()
        c.setFillColor(LEATHER); c.rect(0, H - 11 * mm, W, 11 * mm, stroke=0, fill=1)
        c.setFillColor(colors.white); c.setFont("Georgia", 9)
        c.drawString(20 * mm, H - 7.3 * mm, "Mac Money 2026 — Notice d'utilisation")
        c.setFont("Arial", 9); c.drawRightString(W - 20 * mm, H - 7.3 * mm, f"Version {VERSION}")
        c.setStrokeColor(LINE); c.setLineWidth(0.5); c.line(20 * mm, 12 * mm, W - 20 * mm, 12 * mm)
        c.setFillColor(SOFT); c.setFont("Arial", 8.5)
        c.drawString(20 * mm, 8 * mm, "Données des captures entièrement fictives")
        c.drawRightString(W - 20 * mm, 8 * mm, f"Page {doc.page}")
        c.restoreState()

story = []
# Couverture
story.append(NextPageTemplate("normal"))
story.append(Spacer(1, 88 * mm))
cover_img = os.path.join(CAPS, "01-accueil.png")
im = PILImage.open(cover_img); w, h = im.size
story.append(Table([[Image(cover_img, width=150 * mm, height=150 * mm * h / w)]], colWidths=[152 * mm],
                   style=[("BOX", (0, 0), (-1, -1), 0.8, LINE), ("LEFTPADDING", (0, 0), (-1, -1), 1), ("RIGHTPADDING", (0, 0), (-1, -1), 1),
                          ("TOPPADDING", (0, 0), (-1, -1), 1), ("BOTTOMPADDING", (0, 0), (-1, -1), 1)], hAlign="RIGHT"))
story.append(Spacer(1, 8 * mm))
story.append(Table([[P("Vos comptes, vos relevés bancaires, vos prêts et vos charges fixes réunis dans une seule fenêtre. "
                       "Les données restent sur votre Mac ; rien n'entre dans vos comptes sans votre validation.", ParagraphStyle(
                           "lead", parent=body, fontName="Georgia", fontSize=12, leading=17, textColor=INK))]],
                   colWidths=[150 * mm], hAlign="RIGHT"))
story.append(PageBreak())

# Sommaire
story.append(P("Sommaire", ParagraphStyle("tocTitle", parent=h1)))
toc = TableOfContents(); toc.levelStyles = [toc1]; toc.dotsMinLevel = 0
story.append(toc)
story.append(PageBreak())

def section(title):
    story.append(P(title, h1))

# 1
section("1. Découvrir Mac Money")
story.append(P("Mac Money tient vos comptes personnels : comptes courants, épargne, cartes, prêts. La fenêtre se compose de "
               "trois parties : la <b>barre latérale</b> à gauche (écrans et comptes), la <b>partie centrale</b> (l'écran choisi) "
               "et, dans un compte, la <b>fiche de l'opération</b> en bas."))
story += bullets([
    "<b>Barre d'outils</b> : Comptes (afficher ou masquer la barre latérale), Nouvelle, Pointer, Rapprocher, Importer, Banques.",
    "<b>Barre latérale</b> : Accueil, Charges fixes, Échéances, Rapports, Catégories, Règles, Sauvegardes, puis vos comptes "
    "rangés par groupes. Chaque groupe affiche son total dans une pastille verte (positif) ou rouge (négatif) ; "
    "« Tous les comptes » en bas donne le total général.",
    "Le petit chiffre vert à côté d'un compte indique le nombre d'opérations <b>à valider</b> (voir chapitre 4).",
])
story += tip("faites glisser un compte dans la barre latérale pour le déplacer (une ligne repère montre où il sera déposé), "
             "ou clic droit › Monter / Descendre. Clic droit sur un compte : Modifier…, Changer l'icône…, Cacher, Supprimer le compte…")

# 2
section("2. L'Accueil")
story.append(P("L'Accueil résume votre situation à la date du jour : total des <b>Comptes</b>, de l'<b>Épargne</b>, des <b>Cartes</b>, "
               "le <b>capital restant dû</b> des prêts et le <b>Net</b> (ce que vous avez moins ce que vous devez). Une liste par groupe "
               "reprend chaque compte ; cliquez sur un compte pour ouvrir son registre."))
story.append(shot("01-accueil.png", "L'Accueil : totaux par groupe et liste des comptes."))
story.append(P("Plus bas, deux graphiques montrent l'avenir de vos prêts : la <b>durée restante</b> de chacun (date de fin, durée et "
               "nombre de mensualités restantes) et la <b>charge mensuelle</b>, qui diminue à mesure que les prêts se terminent."))
story.append(shot("01b-accueil-prets.png", "Durée restante et charge mensuelle des prêts."))
story += tip("un groupe d'archives peut être masqué de l'Accueil : clic droit sur le groupe dans la barre latérale › « Afficher dans l'Accueil ».")

# 3
section("3. Le registre d'un compte")
story.append(P("Cliquez sur un compte dans la barre latérale : son <b>registre</b> liste les opérations, des plus récentes aux plus "
               "anciennes (cliquez sur l'en-tête « Date » pour inverser). Les montants des colonnes Débit et Crédit sont en gras ; "
               "la colonne Solde donne le solde après chaque opération. La colonne <b>✓</b> indique le statut : vide (non pointée), "
               "coche (pointée) ou rapprochée."))
story.append(shot("02b-registre-fiche.png", "Registre du compte courant, avec la boîte « À valider » en haut et la fiche de l'opération sélectionnée en bas."))
story.append(P("Saisir ou modifier une opération", h2))
story += bullets([
    f"<b>Nouvelle</b> ({CMD}N) prépare une opération vide dans la fiche du bas ; sélectionner une ligne l'ouvre dans la fiche.",
    "Choisissez <b>Dépense</b>, <b>Revenu</b> ou <b>Virement</b>, puis tapez le montant dans le grand champ coloré.",
    "<b>Bénéficiaire</b> : des suggestions apparaissent pendant la frappe ; en choisir une reprend sa dernière catégorie.",
    "<b>Catégorie</b> : tapez quelques lettres (suggestions avec icône et couleur) ou ouvrez le menu au bout du champ. Pour un virement, "
    "choisissez « Vers » ou « Depuis » et le compte d'en face.",
    "<b>Date</b> : flèches ‹ › pour le jour précédent ou suivant, bouton Aujourd'hui. Mémo et numéro de chèque sont facultatifs.",
    "<b>Ventiler…</b> répartit une opération sur plusieurs catégories.",
    "Appuyez sur Entrée ou cliquez sur <b>Enregistrer</b> (<b>Ajouter</b> pour une nouvelle opération).",
])
story.append(P("Pointer, copier, rapprocher", h2))
story += bullets([
    f"<b>Pointer</b> ({CMD}K) marque l'opération comme vue sur le relevé ; les pastilles Non pointée / Pointée de la fiche font de même.",
    f"<b>Copier</b> ({CMD}C), <b>Coller</b> ({CMD}V) et <b>Dupliquer</b> ({CMD}D) quand le registre est actif, ou par clic droit. "
    "La copie repart non pointée ; collée dans un autre compte, elle y est créée.",
    "<b>Rapprocher…</b> compare le compte avec un relevé : indiquez le solde du relevé et pointez les opérations jusqu'à ce que l'écart soit nul.",
    "La barre du bas affiche le solde pointé, le nombre d'opérations à pointer, le solde du jour et le solde final. "
    "La case <b>Échéances</b> affiche ou masque les opérations prévues.",
    "Le champ <b>Rechercher dans le compte</b> (en haut à droite) filtre le registre.",
])

# 4
section("4. Relevés et boîte « À valider »")
story.append(P("Rien n'entre dans vos comptes sans votre accord. Les opérations venues d'un <b>relevé</b> (fichier CSV, bouton "
               "<b>Importer</b>) ou de la <b>banque</b> (synchronisation, chapitre 5) arrivent d'abord dans la boîte <b>À valider</b>, "
               "en tête du registre du compte."))
story.append(shot("02-registre.png", "La boîte « À valider » : quatre opérations reçues, avec le solde avant et après validation."))
story += bullets([
    "Pour chaque ligne, corrigez si besoin le <b>bénéficiaire</b> et la <b>catégorie</b> (proposés par vos règles ou d'après le "
    "dernier usage du bénéficiaire), puis <b>Valider</b> ou <b>Ignorer</b>.",
    "<b>Tout valider</b> valide d'un coup les lignes sans doublon probable ni rapprochement proposé.",
    "Sous chaque montant, la flèche indique le <b>solde du compte après cette ligne</b> ; l'en-tête montre le solde actuel "
    "et le solde une fois tout validé.",
    "<b>Doublon probable</b> : une opération semblable existe déjà ; <b>Rapprocher</b> : une saisie manuelle correspond, "
    "Mac Money la pointe au lieu d'en créer une nouvelle.",
    "Clic droit sur une ligne › <b>Créer une règle à partir de cette ligne…</b> pour que les prochaines soient reconnues.",
])

# 5
section("5. Synchronisation bancaire")
story.append(P("Le bouton <b>Banques</b> relie vos comptes à votre banque par Enable Banking (Belgique). La première fois, un assistant "
               "vous guide : application Enable Banking, clé privée (gardée dans le Trousseau de votre Mac), puis "
               "<b>Relier un compte…</b> : vous choisissez la banque et donnez votre accord sur le site de la banque."))
story += bullets([
    "<b>Synchroniser maintenant</b> reçoit les opérations comptabilisées (90 jours la première fois, puis depuis la dernière "
    "synchronisation) et celles <b>en cours</b> (paiements par carte récents), signalées comme telles dans « À valider ».",
    "Une opération déjà présente et pointée dans le registre est reconnue et n'est pas proposée une seconde fois.",
    "Chaque compte relié affiche le <b>solde de la banque</b> avec son type (comptable, disponible…) et le solde dans Mac Money. "
    "Un écart négatif sur le solde disponible correspond en général à des paiements par carte réservés, pas encore envoyés.",
    "L'autorisation de la banque est limitée dans le temps (jusqu'à 180 jours) : Mac Money prévient 14 jours avant la fin ; utilisez « Reconnecter… ».",
])

# 6
section("6. Échéances")
story.append(P("Les <b>échéances</b> sont vos opérations récurrentes : salaire, abonnements, assurances… Chacune crée à l'avance ses "
               "<b>opérations prévues</b> (un mois par défaut, réglable en haut de l'écran). Une opération prévue ne compte pas dans "
               "le solde tant qu'elle n'est pas validée."))
story.append(shot("04-echeances.png", "L'écran Échéances : prochaine date, compte, catégorie, fréquence et montant.", crop=(0, 0, 1, 0.38)))
story += bullets([
    "<b>Nouvelle échéance…</b> : bénéficiaire, montant, catégorie ou virement, fréquence (jours, semaines, mois, années, ou une seule fois), fin éventuelle.",
    "<b>Saisir maintenant</b> crée l'opération dans le registre ; <b>Sauter</b> passe une occurrence.",
    "Quand une échéance arrive, un bandeau dans le registre propose de l'afficher ou de tout valider.",
])

# 7
section("7. Charges fixes")
story.append(P("L'écran <b>Charges fixes</b> calcule le <b>montant à verser chaque mois</b> sur votre compte des frais fixes pour "
               "couvrir les charges mensuelles et annuelles, et suit leur paiement mois par mois."))
story.append(shot("03-charges-fixes.png", "Charges fixes de l'année : vert = payée, rouge = écart ou non passée, jaune = attendue."))
story += bullets([
    "Choisissez le <b>compte des frais fixes</b> en haut ; les opérations de ce compte sont rapprochées automatiquement "
    "des charges (texte cherché dans le bénéficiaire ou le mémo).",
    "<b>Nouvelle charge…</b> : nom, montant, mensuelle ou annuelle (un ou plusieurs mois de paiement), jour d'échéance.",
    "Cliquez une case pour voir le détail du mois ; double-cliquez une charge pour la modifier.",
    "Les encadrés du haut donnent le versement mensuel, les charges déjà passées ce mois-ci et le solde prévu en fin de mois.",
    "<b>Importer FFMO…</b> reprend une feuille Excel de suivi des frais fixes.",
])

# 8
section("8. Prêts")
story.append(P("Un compte de type <b>Prêt</b> a un solde négatif : le capital restant dû. Les remboursements sont des virements "
               "depuis un compte courant vers le compte de prêt. Pour que l'Accueil calcule la durée restante et la charge mensuelle, "
               "ouvrez la fiche du prêt (clic droit sur le compte › <b>Modifier…</b>)."))
story.append(shot("09-fiche-pret.png", "Fiche d'un prêt : durée saisie par le nombre de mensualités (300 à partir de mai 2019)."))
story.append(P("Cochez <b>Durée connue</b> et choisissez la façon la plus simple pour vous :"))
story += bullets([
    "<b>Dernière mensualité</b> : mois et année de la dernière échéance ;",
    "<b>Nombre de mensualités</b> : le total et le mois de la première (par exemple 240 à partir d'avril 2023) ;",
    "<b>Mensualités restantes</b> : par exemple 120, après le mois en cours.",
])
story.append(P("La fiche affiche aussitôt la dernière mensualité et le nombre restant. Pour un calcul exact (intérêts, assurance), "
               "saisissez plutôt les <b>Conditions du prêt…</b> : montant, taux, durée ; Mac Money calcule alors le tableau d'amortissement."))

# 9
section("9. Catégories et règles d'import")
story.append(P("L'écran <b>Catégories</b> présente l'arbre des catégories (principale › sous-catégorie) avec, pour chacune, le nombre "
               "d'opérations. Chaque catégorie a une icône et une couleur, reprises dans le registre et les rapports."))
story.append(shot("06-categories.png", "L'arbre des catégories ; la mention « revenu » signale les catégories qui rapportent plus qu'elles ne coûtent."))
story += bullets([
    "<b>Nouvelle catégorie…</b> ; glissez une catégorie sur une autre pour l'y ranger, ou sur la zone du haut pour la remettre au premier niveau.",
    "Double-cliquez une catégorie (ou clic droit › Modifier…) pour changer son nom, son icône ou sa couleur.",
])
story.append(P("Les <b>règles d'import</b> font gagner du temps : quand le libellé d'une opération reçue contient le motif, la règle "
               "renomme le bénéficiaire et propose la catégorie. La première règle active qui correspond l'emporte ; "
               "réordonnez-les avec les flèches."))
story.append(shot("07-regles.png", "Trois règles : « supermarche », « station » et « streaming ».", crop=(0, 0, 1, 0.34)))

# 10
section("10. Rapports et PDF du mois")
story.append(P("L'écran <b>Rapports</b> analyse une période au choix (ce mois-ci, le mois dernier, 3 ou 12 derniers mois, cette année, "
               "un mois au choix…) : revenus, dépenses et solde comparés au mois précédent et à la moyenne, répartition des dépenses, "
               "détail par catégorie, évolution sur 12 mois, plus grosses dépenses et bénéficiaires principaux."))
story.append(shot("05-rapports.png", "Rapports : synthèse, répartition et détail par catégorie."))
story.append(shot("05b-rapports-suite.png", "Suite de l'écran : revenus et dépenses sur 12 mois, patrimoine, plus grosses dépenses."))
story.append(P("Les virements entre vos comptes ne sont pas comptés, sauf les remboursements de prêts. Dans la fiche d'une opération, "
               "la case « Ne pas compter dans les rapports » permet d'en exclure une."))
story.append(P("Le bouton <b>Rapport PDF du mois…</b> crée un rapport A4 économe à l'impression : synthèse, détail par catégorie, "
               "soldes des comptes, plus grosses dépenses et <b>détail de toutes les opérations</b>. Il est enregistré dans le dossier "
               "« Rapports » à côté de vos données, puis ouvert dans Aperçu."))
im = PILImage.open(os.path.join(CAPS, "11-rapport-pdf-p1.png")); w, h = im.size
pdf_img = Table([[Image(os.path.join(CAPS, "11-rapport-pdf-p1.png"), width=85 * mm, height=85 * mm * h / w)]], colWidths=[87 * mm],
                style=[("BOX", (0, 0), (-1, -1), 0.6, LINE), ("LEFTPADDING", (0, 0), (-1, -1), 1), ("RIGHTPADDING", (0, 0), (-1, -1), 1),
                       ("TOPPADDING", (0, 0), (-1, -1), 1), ("BOTTOMPADDING", (0, 0), (-1, -1), 1)])
story.append(KeepTogether([pdf_img, P("Première page du rapport PDF de novembre (données fictives).", caption)]))

# 11
section("11. Sauvegardes et restauration")
story.append(P("Mac Money sauvegarde votre base <b>chaque jour</b> (les 30 dernières sont gardées) et <b>avant chaque opération "
               "risquée</b> (import, synchronisation, suppression…). L'écran <b>Sauvegardes</b> les liste avec leur date, leur motif et leur taille."))
story.append(shot("08-sauvegardes.png", "L'écran Sauvegardes : chaque sauvegarde avec sa date, son motif et sa taille.", crop=(0, 0, 1, 0.38)))
story += bullets([
    "<b>Sauvegarder maintenant</b> crée une sauvegarde manuelle, jamais effacée automatiquement.",
    "<b>Exporter une copie…</b> enregistre la base où vous voulez (clé USB, autre disque) : idéal avant un voyage ou une mise à jour.",
    "<b>Restaurer…</b> (une sauvegarde de la liste) ou <b>Restaurer depuis un fichier…</b> (une copie exportée) : après confirmation, "
    "Mac Money redémarre et remplace la base. La base d'avant est d'abord rangée dans une sauvegarde « Avant restauration » : "
    "vous pouvez toujours revenir en arrière.",
    "Les boutons dossier et corbeille de chaque ligne l'affichent dans le Finder ou la suppriment.",
])

# 12
section("12. Réglages et raccourcis")
story.append(P(f"Les <b>Réglages</b> ({CMD},) › Apparence permettent de choisir le thème (Livre coloré par défaut, Aqua ou macOS), "
               "l'apparence claire ou sombre, la couleur d'accent, la densité et la police, les lignes alternées du registre, "
               "et le solde affiché dans la barre latérale (solde, solde validé ou les deux)."))
rows = [["Raccourci", "Action"],
        [f"{CMD}N", "Nouvelle opération dans le compte affiché"],
        [f"{CMD}K", "Pointer / dépointer l'opération sélectionnée"],
        [f"{CMD}C  ·  {CMD}V", "Copier / coller l'opération (registre actif) ou le texte (champ actif)"],
        [f"{CMD}D", "Dupliquer l'opération"],
        ["Entrée", "Enregistrer la fiche de l'opération"],
        ["Tab", "Accepter la suggestion du bénéficiaire ou de la catégorie"],
        [f"{CMD},", "Réglages"]]
t = Table([[P(a, note), P(b, note)] for a, b in rows], colWidths=[40 * mm, 130 * mm])
t.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, 0), NAVY), ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                       ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, colors.HexColor("#F5EFE2")]),
                       ("BOX", (0, 0), (-1, -1), 0.5, LINE), ("LINEBELOW", (0, 0), (-1, -1), 0.3, LINE),
                       ("TOPPADDING", (0, 0), (-1, -1), 4), ("BOTTOMPADDING", (0, 0), (-1, -1), 4)]))
t._cellvalues[0] = [P('<font color="white"><b>Raccourci</b></font>', note), P('<font color="white"><b>Action</b></font>', note)]
story.append(Spacer(1, 4)); story.append(t)
story.append(Spacer(1, 10))
story.append(P("Vos données", h2))
story.append(P("La base de Mac Money est un fichier « MacMoney.store » dans votre dossier de données (iCloud Drive › Documents › "
               "COMPTES › MacMoney), avec les sous-dossiers « Sauvegardes » et « Rapports ». Rien n'est envoyé ailleurs, à "
               "l'exception de la synchronisation bancaire, qui passe par Enable Banking avec votre autorisation."))

doc = Doc(OUT)
doc.multiBuild(story)
print("OK", OUT)
