# Research : Inspecteur droit simplifié

Constats tirés de la lecture du code au 2026-12-07 (aucune modification). Les références de lignes sont celles de l’état actuel du dépôt, `ed19a79`.

## 1. Où vit l’inspecteur aujourd’hui

**Constat** : `PhotoPreview` (`Sources/MediaHubCulling/PhotoPreview.swift`) monte `PreviewBody` dans un `ScrollView` de 340 pt, posé par `LibraryWindow` seulement si `model.selectedPhoto != nil`. L’ordre est : aperçu 220 pt, nom, ligne format · taille · date, bloc couple (`CoupleCaptureSection`), « Photo principale : … » (sélection multiple), message d’état, `DecisionPanel` ou `GroupActionPanel`, puis `TechnicalReadingPanel`, `KeywordPanel`, `CollectionMembershipPanel`, `PersonPanel`, puis `PreviewOptions` (« Options », avance automatique, calcul à la sélection).

**Constat** : la bascule entre `DecisionPanel` (une photo) et `GroupActionPanel` se fait sur `actionTargetPhotoIDs().count >= 2`, pas sur le nombre d’entrées sélectionnées. **Un couple groupé sélectionné a donc deux fichiers cibles et reçoit le panneau de groupe**, avec son titre « 2 fichiers · 1 prise de vue », ses étoiles groupées et sans le statut compact de la note (le statut compact est `NoteCompactInput.hasSelection = false` pour un groupe). Le bilan par membre (`memberWriteReport`) est le seul retour d’écriture d’un couple.

**Decision** : la refonte garde cette bascule. Un couple se présente comme un groupe de deux fichiers : décision et note de groupe, bilan par membre. L’en-tête compact (badge, « 2 fichiers ») remplace le titre « 2 fichiers · 1 prise de vue », qui devient redondant pour un couple seul.

**Alternatives considered** : donner au couple le panneau d’une photo (statut d’écriture du JPEG). Écarté : il ferait croire que l’état d’écriture du JPEG est celui du couple, ce que la slice 039 interdit.

## 2. Lecture de la maquette `Maquette/decision.png`

De haut en bas, à 838 × 1 024 px pour un panneau de 452 px de contenu :

| Zone | Contenu | Mesure déduite à 300 pt de contenu |
|---|---|---|
| En-tête | nom gras (`R0009872`), menu « … » à droite ; dessous badge « DNG + JPG » et « 2 fichiers › » | ~ 52 pt |
| Aperçu | boîte à coins arrondis fond carte, photo entière centrée (452 × 277 px) | boîte de proportion 300 : 184, largeur = contenu (300 pt à 340 pt), référence de disposition et non largeur fixe |
| Sélecteur | segments JPEG / DNG à largeur égale, bouton d’agrandissement à droite | ~ 32 pt |
| Ligne compacte | « JPEG · 10,8 Mo · 7 déc. 2026 », tertiaire | ~ 16 pt |
| Décision | titre + gomme à droite ; trois boutons bas, Conserver actif (contour cuivre, fond bronze translucide) | ~ 28 + 34 pt |
| Note | titre, cinq étoiles creuses, « … » à droite ; ligne ⓘ « Dans Culling uniquement » | ~ 32 + 20 pt |
| Sections | Mots-clés 0 « + », Collections 0 « + », Personnes 0, Détails techniques (chevrons) | 4 × 32 pt |
| Pied | « → Avance automatique » avec interrupteur cuivre ; « ⚙ Réglages » | ~ 60 pt |

La date de la maquette est abrégée (« 7 déc. 2026 »). Les boutons de décision n’affichent pas de raccourci. L’aperçu est plus bas que le 220 pt actuel et reste entier.

## 3. Hauteur : où elle est dépensée aujourd’hui

D’après le code (pas une mesure) :

- aperçu 220 pt ; nom 2 lignes + format ; couple : jusqu’à 5 lignes plus trois boutons ;
- trois cartes de décision : `rowHeight = (72 + marque) × échelle` ≈ 76 pt, plus la ligne d’état, plus « Sans décision U » ;
- bloc « Options » : titre, case d’avance sur deux lignes avec aide, case de calcul sur deux lignes.

**Decision** : la cible est relative, mesurée avant tout changement (T002) : −30 % pour une photo JPEG seule, sections fermées. Le budget absolu est fixé après cette mesure. Aucune réduction n’est autorisée par rétrécissement d’une cible ou d’une police.

**Alternatives considered** : fixer d’emblée une hauteur absolue. Écarté : sans mesure de départ, un chiffre inventé ne se contrôle pas.

## 4. Boutons de décision bas

**Constat** : `DecisionChoiceCard` fixe le texte à `12.5 × min(échelle, 1,35)`, l’icône à `20 × min(échelle, 1,2)`, la hauteur à `(72 + marque) × min(échelle, 1,25)`, et affiche le raccourci en haut à droite. `DecisionChoiceStyle` fait distinguer l’état actif par épaisseur du contour, hauteur de marque et graisse (marque 4, 6 ou 8 pt selon contraste renforcé et « sans la couleur »).

**Decision** : `DecisionChoiceStyle.resolve` ne change pas. La carte devient un bouton de 36 pt, symbole à gauche du libellé ; la marque active s’y loge dans une réserve identique pour les trois boutons. À une taille de texte qui ne tient plus, le bouton passe à symbole au-dessus du libellé et grandit. Le raccourci quitte la face ; il reste dans `help(for:)` et `accessibilityLabel(for:)`, et le rappel `ShortcutHint` de la fenêtre n’est pas touché.

**Alternatives considered** : réduire la police sous 11,5 pt (rejeté : lisibilité) ; garder la lettre en coin à 9,5 pt (rejeté : bruit que la demande retire).

## 5. Statut d’écriture trompeur (risque de l’existant)

**Constat** : dans `NoteCompactPresentation.resolveStatus`, la branche `.verified` rend « Écrite dans le fichier » dès que `readAgrees`, sans conflit et sans différence. `readAgrees` compare la note lue au contenu de la dernière écriture (`NotePanelPresentation.readAgrees`) ; il ne regarde pas si le fichier a changé depuis. Le détail ⓘ, lui, vient de `FileWriteCopy.caption`, qui ajoute « Le fichier a changé depuis cette écriture. » ou « L’état du fichier n’est pas confirmé. » via `stale(record, photoSize, photoMTime)` (privée). Le libellé court peut donc annoncer une réussite pendant que le détail dit le contraire. Le contrat de la slice 037 (`contracts/statuts.md`, ligne S7) demandait pourtant « pas de succès si relecture stale » : l’exigence n’a été tenue que dans le détail.

**Decision** : `NoteCompactInput` reçoit un fait de présentation, `writtenFileFreshness` (`fresh`, `changed`, `unconfirmed`, défaut `.fresh`), calculé à partir des mêmes entrées que `FileWriteCopy.stale` (que l’on expose en interne sous la forme `freshness`). La branche `.verified` rend :

- « Écrite dans le fichier » si `readAgrees` et non périmée ;
- « Fichier modifié depuis l’écriture » (icône `exclamationmark.circle`, attention) si le record porte une taille et une date adoptées qui ne correspondent plus ;
- « État du fichier non confirmé » (icône `questionmark.circle`, attention) si le record n’a pas de taille adoptée.

Le détail ⓘ et les actions du menu ne changent pas. Ce n’est pas une règle de synchronisation : aucune écriture, aucune relecture, aucun changement de `FileWriteKind`.

**Alternatives considered** : ne rien changer puisque ⓘ le dit (rejeté : la demande exige qu’une ancienne écriture ne produise pas un statut de réussite trompeur, et ⓘ n’est pas toujours lu) ; relire le fichier pour vérifier (rejeté : une lecture à l’affichage est hors périmètre).

## 6. Couples : où est chaque information

**Constat** : `CoupleCaptureSection` affiche, empilés sous le nom : message de membre manquant, ligne « jpeg · JPG · présent · dng · DNG · présent », « Consulté : JPEG », trois boutons (`consultJPEG`, `consultDNG`, `showSeparately`), ou « Revenir au regroupement » en séparé, et `memberWriteReport`. `AppModel.consult(dng:)` ne change ni `selectedPhotoID` ni la sélection, remplace le fichier montré, resynchronise la vue agrandie et la comparaison.

**Decision** : chaque élément a une place ([contracts/entete-apercu.md](contracts/entete-apercu.md)) : manquant sous l’en-tête (jamais replié), noms, formats, tailles et disponibilités dans le dépliage « 2 fichiers », « Consulté » dans la valeur du sélecteur et le préfixe de la ligne compacte, consultation dans le sélecteur, séparation et regroupement dans le dépliage et le menu « … », bilan sous la note.

**Conséquence** : la commande « Afficher séparément » existe à deux endroits (dépliage et menu) qui appellent la même fonction. C’est une présentation double d’une commande unique, pas deux commandes ; le test d’effet est unique.

## 7. Où vont les commandes du panneau de groupe

**Constat** : `GroupActionPanel` porte le titre « N photos sélectionnées », l’état des décisions, la légende de note, `DecisionCommandBar`, et le menu « Ajouter la sélection à une collection… ». `CollectionMembershipPanel` est absent en groupe.

**Decision** : le titre de groupe devient la sous-ligne de l’en-tête (« Photo principale · 3 photos sélectionnées »), ce qui retire la ligne « Photo principale : nom » qui répétait le nom. L’état des décisions n’apparaît que s’il est varié. Le menu d’ajout devient le « + » de la ligne Collections, présente en groupe avec la phrase `GroupActionText.removeNeedsOnePhoto` dans son contenu. « Sans note » et « Reprendre la note du fichier » vont dans le menu « … » de la note.

**Alternatives considered** : laisser le menu d’ajout en bas du bloc décision (rejeté : l’ordre demandé est Mots-clés, Collections, Personnes, Détails techniques, et le « + » de Collections est le geste attendu) ; masquer la ligne Collections en groupe (rejeté : le menu d’ajout y perdrait sa destination).

## 8. Pied de panneau fixe

**Constat** : `PreviewBody` met tout dans un `ScrollView`. « Options » est en dernier, donc hors de vue quand les sections sont ouvertes.

**Decision** : le pied (« Avance automatique », « Réglages ») est hors du défilement, sous un filet, tant que la hauteur disponible laisse au moins 120 pt au contenu défilant. En dessous, il défile avec le contenu pour ne rien rendre inaccessible. `LibraryWindow` ne change pas : la largeur reste 340 pt, la hauteur est celle de la colonne.

**Alternatives considered** : pied toujours défilant (rejeté : « visible en pied de panneau ») ; pied fixe inconditionnel (rejeté : à 640 pt de fenêtre, avec du texte agrandi, il pourrait rendre le contenu inatteignable).

## 9. Bouton d’agrandissement

**Constat** : aucune commande de l’aperçu n’ouvre la vue agrandie aujourd’hui. `AppModel.openViewer()` est appelée par Espace et par le double-clic de la grille, et `openViewer()` réduit la sélection à la photo principale quand elle compte au moins deux photos.

**Decision** : la maquette montre un bouton d’agrandissement. Il appelle `openViewer()` sans modification. Son aide est « Agrandir (Espace) » ; pour une sélection multiple elle ajoute « Réduit la sélection à la photo principale ». Pas de seconde règle.

## 10. Menus qui pourraient être vides

- Menu « … » de l’en-tête : absent sans action (une photo seule n’a aucune action secondaire existante).
- Menu « … » de la note : présent seulement s’il a au moins une entrée (`note-options-menu`) ; sans entrée il n’est pas affiché (FR-034, ajustement du 2026-12-07 qui remplace l’entrée inactive « Aucune action disponible »).

## 11. Focus et clavier

**Constat** : `InspectorLine` est `focusable()` avec un liseré cuivre ; `InspectorTextHit` (« +N ») aussi. Les cartes de décision, les étoiles, « Sans décision », les cases à cocher et les boutons d’écriture sont `focusable(false)`, pour que la grille garde le clavier (les raccourcis P, R, X, U, 1–5, 0 sont l’équivalent). Le détail ⓘ est un `popover`.

**Decision (révisée le 2026-12-07, remplace « conserver cette partition »)** : aucune commande de l'inspecteur n'est réservée à la souris. Décisions, gomme, étoiles, menus, ⓘ, « + », « +N », sections, Réglages et interrupteur sont atteignables au clavier et à VoiceOver, avec liseré cuivre. Les raccourcis de la grille restent inchangés et gardés par `gridIsFirstResponder`. Un clic de souris rend le clavier à la grille (`requestGridFocus`) ; une activation au clavier ou par VoiceOver laisse le focus sur la commande, sauf si la photo change. Règles F1 à F10 : [contracts/focus.md](contracts/focus.md). Hors écran, on ne peut démontrer que l'ordre, le premier répondeur après des événements synthétiques et l'absence de reprise de focus ; le comportement réel du clavier système et VoiceOver restent des réserves de `verification.md`.

## 12. Écarts avec les livrables antérieurs

Cette slice remplace des présentations validées. Le détail est dans [plan.md](plan.md), section « Écarts ». Principe : un contrat antérieur n’est réécrit que là où la présentation change, et seulement dans cette spécification ; les fichiers des slices 035 à 039 ne sont pas modifiés.

## 13. Questions ouvertes

Aucune question bloquante. Les choix par défaut de la section « Clarifications » de [spec.md](spec.md) sont à confirmer à la relecture, aucun n’empêche l’implémentation.
