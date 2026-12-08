# Contrat : correspondance des commandes actuelles vers l’inspecteur simplifié

Inventaire fait par lecture de `PhotoPreview.swift`, `DecisionPanel.swift`, `DecisionCommandBar.swift`, `GroupActionPanel.swift`, `NoteCompactPresentation.swift`, `KeywordPanel.swift`, `CollectionMembershipPanel.swift`, `PersonPanel.swift`, `InspectorSection.swift`, `InspectorFold.swift` (état au 2026-12-07, `ed19a79`).

**Règle** : une ligne = une commande, un statut ou une information visible aujourd’hui. La colonne « Effet » est toujours « inchangé » : cette slice ne modifie aucune fonction. Un identifiant `C-xx` est cité par les tâches et par `verification.md` ; chaque ligne a au moins une assertion (SC-004).

Légende des états : **1** photo seule · **C** couple groupé · **S** entrée d’un couple affiché séparément · **G** sélection multiple · **∅** photo indisponible ou illisible.

## 1. Identité et aperçu

| ID | Aujourd’hui | Destination | Condition de présence | Effet |
|---|---|---|---|---|
| C-01 | Aperçu 220 pt, `imageArea` | Boîte d’aperçu 300 × 184 pt (`preview-box`), photo entière | toujours | inchangé (décodage, protection contre les chargements périmés) |
| C-02 | Nom de fichier, 2 lignes, sélectionnable | Titre de l’en-tête, 2 lignes, troncature au milieu, sélectionnable, nom complet en aide. Pour C : nom commun | 1, S, C, G (nom de la photo principale) | inchangé |
| C-03 | Ligne « JPG · 10,8 Mo · 7 décembre 2026 » (`fileSummary`) | Ligne compacte sous le sélecteur : « JPEG · 10,8 Mo · 7 déc. 2026 » ; en C, préfixée du membre consulté | toujours | inchangé ; **date abrégée** (texte modifié, voir § 9) |
| C-04 | « Photo indisponible » / « Image illisible » (placeholder), et message `message` (icône + phrase) | Placeholder dans la boîte d’aperçu et message sous l’en-tête, mêmes textes | ∅ ou décodage en échec | inchangé |
| C-05 | « Photo principale : nom » (`primary-photo-title`) | Sous-ligne de l’en-tête : « Photo principale · N photos sélectionnées » (le nom est le titre, il n’est plus répété) | G | inchangé ; **texte modifié** (§ 9) |
| C-06 | `GroupActionPanel` : titre « N photos sélectionnées » (`group-panel-title`) | Même sous-ligne que C-05 | G | inchangé |
| C-07 | Ouverture de la vue agrandie : Espace, double-clic dans la grille | Idem, et nouveau déclencheur : bouton d’agrandissement à droite du sélecteur (`preview-expand`) | 1, S, C, G (réduit à la photo principale, dit dans l’aide) | `openViewer()` inchangée |
| C-08 | Message de membre manquant (`couple-missing`) | Sous l’en-tête, toujours visible, jamais replié | C ou S avec membre manquant ou indisponible | inchangé |
| C-09 | Ligne des membres : « jpeg · nom.JPG · présent · dng · nom.DNG · présent » (`couple-members`) | Détails « 2 fichiers » : par membre nom complet, format, taille, disponibilité ; « présent » n’est plus écrit, seules « illisible » et « indisponible » le sont | C, S | inchangé |
| C-10 | « Consulté : JPEG » (`couple-consulted`) | Valeur accessible du sélecteur « Consulté : JPEG » + membre en préfixe de la ligne compacte | C | inchangé |
| C-11 | Bouton « Voir le JPEG » | Segment JPEG du sélecteur | C | `consultJPEG()` ; n’écrit rien, ne change ni entrée ni cible |
| C-12 | Bouton « Voir le DNG » | Segment DNG du sélecteur | C | `consultDNG()` ; idem. Désactivé, avec le motif existant, si le membre manque |
| C-13 | Bouton « Afficher séparément » | Détails « 2 fichiers » **et** menu « … » de l’en-tête (une seule fonction, deux accès) | C | `showSeparately()` inchangée |
| C-14 | Bouton « Revenir au regroupement » | Détails « 2 fichiers · séparés » **et** menu « … » de l’en-tête | S, avec fichiers encore liés | `regroup()` inchangée |
| C-15 | `memberWriteReport` (`couple-write-report`) | Sous le statut de la note, par fichier ; **catégorie « note » seulement** (`memberWriteReportCategory`) ; « JPEG écrit » exige une écriture vérifiée et fichier inchangé | C ou S après une **note** sur un membre | texte inchangé ; jamais de succès global ; une décision ou des mots-clés n’en produisent pas (FR-033) |
| C-16 | Badge et nom du couple dans `CoupleCaptureSection` | Badge « DNG + JPG » et ligne « 2 fichiers › » de l’en-tête | C | inchangé |

## 2. Décision

| ID | Aujourd’hui | Destination | Condition | Effet |
|---|---|---|---|---|
| C-20 | Titre « Votre décision » et ligne d’état « Conservée » (`decision-state`, affichée quand une décision existe) | Titre « Décision » ; ligne d’état **supprimée** quand la valeur est uniforme ; valeur accessible du groupe de boutons « Conservée » / « Sans décision » | 1, C, S | inchangé |
| C-21 | Carte « Conserver » (raccourci P) | Bouton bas « Conserver », actif = contour, marque, graisse (`DecisionChoiceStyle`) ; aide et libellé accessible actuel `DecisionChoiceCopy.accessibilityLabel` (« Conserver, raccourci P ») | toujours | inchangé |
| C-22 | Carte « À revoir » (R) | Bouton bas « À revoir », idem « raccourci R » | toujours | inchangé |
| C-23 | Carte « Rejeter » (X), marque X bronze incrustée (038) | Bouton bas « Rejeter », idem « raccourci X » ; repère bronze conservé | toujours | inchangé |
| C-24 | Lettre de raccourci en coin de carte | Aide au survol + libellé accessible + `ShortcutHint` de la fenêtre (non modifié) | — | inchangé |
| C-25 | « Sans décision, raccourci U » (carte `decision-choice-clear`) | Gomme à droite du titre, libellé « Retirer la décision » ; aide « Sans décision, raccourci U » (libellé actuel conservé en aide) | inactive quand déjà sans décision | `DecisionAction.clear` inchangée |
| C-26 | Décisions divergentes : « Décisions variées : conservées 1 · rejetées 1 » (`group-state`) | Ligne sous les boutons, aucun bouton actif | G, C aux valeurs différentes ; absente si identiques | inchangé |
| C-27 | `PickNoticeView` : conflit, « Enregistrer », « Réessayer », illisible, invalide | Sous les boutons, non repliée, mêmes boutons | quand `pickNotice != nil` | inchangé |
| C-28 | Raccourcis P, R, X, U et leurs gardes | Inchangés | — | inchangé |
| C-29 | Case « Passer à la photo suivante après une décision » (`DecisionAdvanceToggle`, dans `PreviewOptions`) | Interrupteur « Avance automatique » en pied (voir § 6, C-60) | 1, C, G | `advanceAfterDecision` inchangée |

## 3. Note

La zone de note de 037 existe déjà pour une photo seule (`DecisionRatingRow.compactBody`). Elle est conservée, déplacée sous la décision, et reçoit la ligne de statut d’attention (C-43). Voir [note.md](note.md).

| ID | Aujourd’hui | Destination | Condition | Effet |
|---|---|---|---|---|
| C-30 | Titre « Note » | idem | 1, C, S, G | inchangé |
| C-31 | Cinq étoiles (`decision-rating-star-n`), parité avec `ThumbnailStarClick` | idem ; reclic sur l’étoile 1 déjà à 1 → sans note | 1, C, S, G | inchangé |
| C-32 | Menu « … » (`note-options-menu`), libellé « Options de la note » | idem, marque d’attention si statut d’attention | 1, C, S, G | inchangé |
| C-33 | Entrées A1 à A8 du menu (037) : écrire, réessayer, annuler l’écriture, choisir le dossier, activer, désactiver, reprendre la note du fichier, écrire la note de Culling, reprendre la note du fichier/sidecar | idem, mêmes conditions et libellés, mêmes confirmations | 1, S (pas en G) | `NoteMenuActionID` inchangé |
| C-34 | Statut court + icône (`note-compact-status`) | idem, avec teinte et icône d’attention pour les états à intervention | 1 | inchangé sauf C-43 |
| C-35 | ⓘ (`note-info-button`) et son détail | idem | statut avec détail | inchangé |
| C-36 | « Sans note, raccourci 0 » (bouton du panneau de groupe, `decision-rating-clear`) | Entrée « Sans note » du menu « Options de la note » ; raccourci 0 inchangé ; l’étoile 1 re-cliquée ne s’applique qu’à une note de 1 | G, C | `rateGroup(nil)` inchangé |
| C-37 | « Reprendre la note du fichier » (bouton du panneau de groupe, `decision-rating-release`) | Entrée du menu « Options de la note » | G, C si `canReleaseGroupNote` | `releaseNote()` inchangé |
| C-38 | Phrase de groupe : « Notes variées : … » / nom de l’état (`group-rating-state`, `GroupRatingSummary`) | Ligne de statut sous les étoiles | G, C | inchangé |
| C-39 | Légende de provenance (`decision-rating-provenance`) et ligne de stockage (`NoteStorageLine`) dans les corps non compacts | Statut court et ⓘ (déjà le cas en 037 pour une photo) ; en G, phrase de C-38 | — | inchangé |
| C-40 | Carte de différence `note-difference` et « Résoudre » | Statut « Notes différentes » + entrées A7/A8 du menu | 1 | inchangé |
| C-41 | Ligne d’écriture `decision-file-write-state` avec boutons « Écrire », « Annuler l’écriture », « Choisir le dossier » | Menu « Options de la note », statut court | 1 | inchangé |
| C-42 | Bilan par fichier d’un couple (C-15) | Sous le statut de la note, pour la catégorie note seulement | C, S | catégorie ajoutée (FR-033) |
| C-43 | Statut « Écrite dans le fichier » dès que la relecture concorde | « Écrite dans le fichier » **seulement** si le fichier est inchangé depuis ; sinon « Fichier modifié depuis l’écriture » ou « État du fichier non confirmé » | 1 | **présentation corrigée**, aucune écriture (research.md § 5) |

## 4. Sections

| ID | Aujourd’hui | Destination | Condition | Effet |
|---|---|---|---|---|
| C-50 | Section Mots-clés (résumé, pastilles, « +N », compteur, avertissements, lecture) | 1ʳᵉ section, comportement inchangé | 1, C, S, G | inchangé |
| C-51 | « + » des mots-clés (sélecteur de 036) | idem, sur la ligne de la section | 1, C, S, G selon 036 | inchangé |
| C-52 | Section Collections (compteur, pastilles, retrait par pastille, « + » avec « Nouvelle collection… ») | 2ᵉ section, comportement inchangé | 1, C, S | inchangé |
| C-53 | « Ajouter la sélection à une collection… » (`group-add-menu`) | « + » de la ligne Collections en G, sans compteur ; contenu déplié : « Sélectionnez une seule photo pour la retirer d’une collection. » | G | `GroupCollectionModel` inchangé |
| C-54 | Section Personnes (lecture seule, « +N », phrases de lecture) | 3ᵉ section, inchangée ; aucun « + » | 1, C, S, G | inchangé |
| C-55 | `TechnicalReadingPanel` : mesures, mention de portée | 4ᵉ section « Détails techniques » | 1, C, S, G | inchangé |
| C-56 | « Détails du calcul » (repliage intérieur, `calculationDetailsOpen`) | idem, dans Détails techniques | quand ouverte | inchangé |
| C-57 | « Lire les indicateurs » / « Recalculer… » / « Lecture en cours… » / « Annuler la lecture » / progression / refus | idem, dans Détails techniques | mêmes conditions | `TechnicalReadingController` inchangé |
| C-58 | Dépliages `EtatDepliage` (technique, mots-clés, collections, personnes, détails du calcul) | idem ; ajout de `fileDetailsOpen` pour « 2 fichiers » | — | mémoire de la fenêtre |
| C-59 | Ordre actuel : Technique, Mots-clés, Collections, Personnes | Mots-clés, Collections, Personnes, Détails techniques | — | présentation seulement |

## 5. Pied et réglages

| ID | Aujourd’hui | Destination | Condition | Effet |
|---|---|---|---|---|
| C-60 | Case « Passer à la photo suivante après une décision » et son aide (`decision-advance`) | Interrupteur « Avance automatique » en pied ; l’aide complète est l’aide au survol et la description accessible ; la phrase d’inhibition reste visible quand l’interrupteur est inactif | 1, C, G | `advanceAfterDecision`, mêmes inhibitions (comparaison, 2 photos et plus) |
| C-61 | Case « Calculer à la sélection » (`technical-reading-automatic`) | Feuille « Réglages de l’inspecteur », ouverte par la commande « Réglages » du pied | toujours | `automaticTechnicalReading` inchangée |
| C-62 | Titre « Options » | **Supprimé** (ne porte aucune fonction) | — | — |
| C-63 | Aide de la case de calcul | Texte d’aide dans la feuille | — | inchangé |

## 6. États qui n’ont pas de commande mais une information

| ID | Aujourd’hui | Destination |
|---|---|---|
| C-70 | Colonne droite absente sans sélection | inchangé (`LibraryWindow`) |
| C-71 | Défilement de repli du panneau (`ScrollView`) | contenu défilant ; pied fixe tant que la hauteur le permet |
| C-72 | `LayoutMarker preview-effective-state` | conservé |

## 7. Vérification de complétude

- Toute commande de `DecisionCommandID` : `panel`, `state` (C-20), `bar`, `rating` (C-30), `clearRating` (C-36), `releaseRating` (C-37), `provenance` (C-39), `fileWriteState` (C-41), `fileWrite`, `fileRestore`, `fileGrant` (C-33), `noteDifference` (C-40), `resolve` (C-33), `noteOptionsMenu` (C-32), `noteInfo` (C-35), `noteStatus` (C-34), `advance` (C-60), `star(n)` (C-31), `activeMark` (C-21 à C-23), `choice(…)` (C-21 à C-25) est placée.
- Tout identifiant `couple-*` : `couple-missing` (C-08), `couple-members` (C-09), `couple-consulted` (C-10), `couple-write-report` (C-15), `couple-capture` (remplacé par `inspector-header`, C-16).
- `technical-reading-automatic` (C-61), `technical-reading-action` (C-57), `primary-photo-title` (C-05), `group-panel-title` (C-06), `group-state` (C-26), `group-rating-state` (C-38), `group-add-menu` (C-53), `selection-counter` et `group-result` (hors inspecteur, C-80 et C-81) : voir ci-dessous.

| ID | Aujourd’hui | Destination |
|---|---|---|
| C-80 | Compteur de sélection (`SelectionCounterBanner`, `selection-counter`) | Hors de l’inspecteur (au-dessus de la grille) : inchangé, hors périmètre |
| C-81 | Bandeau de résultat d’une action de groupe (`GroupResultBanner`, `group-result`) avec « Réessayer l’écriture », « Annuler » et fermeture | Hors de l’inspecteur (au-dessus de la grille) : inchangé, hors périmètre. L’inspecteur ne reprend aucune de ses commandes |

## 8. Aucune destination à créer

Aucune ligne n’est « supprimée sans équivalent ». Sont retirés de l’affichage normal, mais pas des états : la ligne d’état « Conservée » (C-20, valeur accessible conservée), le mot « présent » (C-09, l’indisponibilité reste dite), le titre « Options » (C-62), la lettre de raccourci en coin (C-24, équivalent dans l’aide et le libellé), la répétition du nom (C-05).

## 9. Textes nouveaux ou modifiés

Tout autre texte est réutilisé tel quel (FR-003).

| Texte | Statut | Emplacement | Raison |
|---|---|---|---|
| « Décision » | modifié (était « Votre décision ») | titre de zone | maquette |
| « Retirer la décision » | nouveau (libellé accessible) | gomme | icône seule |
| « Conserver, raccourci P », « À revoir, raccourci R », « Rejeter, raccourci X. Ne supprime pas la photo. » | réutilisés (`DecisionChoiceCopy.accessibilityLabel`) | boutons | le raccourci quitte la face, le libellé le garde |
| « Photo principale · N photos sélectionnées » | modifié | sous-ligne d’en-tête (G) | fusion de C-05 et C-06 |
| « 2 fichiers » ; « 2 fichiers · séparés » | nouveau | ligne d’en-tête | dépliage |
| « Consulté : JPEG » / « Consulté : DNG » | réutilisé (`CapturePairText`) en valeur accessible | sélecteur | — |
| « Agrandir (Espace) » ; « Agrandir. Réduit la sélection à la photo principale. » | nouveau | bouton d’agrandissement | bouton nouveau, fonction inchangée |
| Date « 7 déc. 2026 » | modifié (« 7 décembre 2026 ») | ligne compacte | maquette |
| « Fichier modifié depuis l’écriture » ; « État du fichier non confirmé » | nouveau | statut court de la note | FR-016 |
| (menu absent) | retiré de la liste | menu de la note ou de l’en-tête sans entrée | FR-034 : le menu n’est pas affiché ; aucun texte « Aucune action disponible » |
| « Avance automatique » | modifié (était « Passer à la photo suivante après une décision ») ; l’ancien texte devient l’aide | pied | maquette |
| « Réglages » ; « Réglages de l’inspecteur » | nouveau | commande et feuille | C-61 |
| « Actions du fichier » ; « Actions du couple » ; « Fichier consulté » ; « Agrandir » | nouveaux (libellés accessibles) | menu d’en-tête, sélecteur, bouton | icônes ou segments sans texte parlant ([accessibilite.md](accessibilite.md)) |
| « Options de la note », « Sans note, raccourci 0 », « Reprendre la note du fichier » | réutilisés | menu | — |
| « Mots-clés », « Collections », « Personnes », « Détails techniques » | réutilisés (titres actuels : `ManualCollectionText.panelTitle`, `PeopleText.panelTitle`, `TechnicalCopy.title`) | sections | — |
