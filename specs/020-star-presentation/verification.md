# Vérification : montrer les étoiles sur la grille

**Date** : 2026-12-04. **Statut** : **close le 2026-12-04**. Les tests automatisés du § 3 datent du 2026-12-03 et ne sont pas relancés : la clôture ne change que des documents. La validation manuelle du § 4 est un fait distinct, daté du 2026-12-04. Aucun push. Aucune bibliothèque réelle ouverte pour cette clôture. Aucune image, aucun sidecar et aucun droit de sandbox modifié. La commande d'ouverture reste `./Scripts/run-app.sh`.

## 1. Ce qui est livré

Le bouton « Étoiles » est à côté de « Mots-clés ». Il ouvre les sept choix déjà livrés, avec les mêmes nombres. Fermé, il dit « Étoiles », ou le nom du choix en cours. « Retirer le filtre » reste le seul retrait. Choisir une note ferme la liste des mots-clés. Sans bibliothèque, le bouton ne pose pas de filtre.

Sous chaque vignette, une bande de hauteur fixe montre la clé déjà calculée. Une clé de 1 à 5 peint ce nombre d'étoiles pleines, pêche, les autres en contour cuivre. Zéro, ou une clé encore absente, peint cinq contours : « Sans note ». Une clé négative peint le texte « À vérifier », sans étoile. La bande ne couvre pas la photo. La pastille de décision, la coche de sélection et les marques illisible ou indisponible restent sur l'image. Cliquer la bande sélectionne la cellule ; elle ne note pas.

La grille reçoit la carte `displayedRatingKeys`, calculée une fois pour la bibliothèque. Aucune vignette ne relit un fichier, ne recalcule la priorité, ni n'observe le catalogue. Une note posée, ou « Reprendre la note du fichier », change la clé publiée ; seules les cellules visibles dont la clé a changé sont repeintes. Le défilement et la sélection restent.

Pas de score. Pas de badge « Meilleur choix ». Pas de bande dans la vue agrandie ni dans la comparaison. Pas d'écriture.

## 2. Démonstration

`Scripts/demo-library.sh --stars` prépare `/tmp/culling-demo-stars`. `note-06.jpg` porte `xmp:Rating` 3. Cette vérification ne lance pas la démonstration, n'ouvre pas ce dossier et ne lance pas l'application.

## 3. Tests automatisés

**Passe complète** (`swift test`, 2026-12-03, après les corrections de la cellule) : **1 392 tests** (`MediaHubCullingTests` 593, `CullingMediaTests` 458, `CullingCoreTests` 341), **42 ignorés par conception**, **0 échec**. `swift build` réussit. L'application n'a pas été lancée.

Suites ajoutées : `NoteBandTests`, `StarGridTests`, `StarLayoutTests`. Les suites déjà là et relues pour cette livraison : `NoteFilterModelTests`, `DecisionGridTests`, `GridScrollTests`, `RatingShortcutMappingTests`, `RatingShortcutGridTests`, `RatingShortcutViewerTests`, `GridReloadCharacterizationTests`, `GridUpdatePathsTests`, `SelectionGridTests`.

Pas de campagne de mutations. Aucune protection critique nouvelle.

### Ce que ces tests établissent

- La clé 0 dit « Sans note » et n'est pas « À vérifier ». La clé 1 dit « 1 étoile ». Les clés 4 et 5 donnent ce nombre. La clé négative dit « À vérifier », sans nombre d'étoiles. Le menu reprend les sept choix et les nombres déjà comptés.
- La bande est sous l'image, sans intersection. La pastille de décision reste dans le cadre de l'image. Un clic sur la bande n'atteint ni un bouton, ni une étoile, ni le texte.
- Changer une clé repeint cette cellule et ne reconfigure pas les autres. L'origine du défilement ne bouge pas.
- Poser 4 étoiles, puis reprendre la note après une étoile de fichier 5, peint 5. Un rejet peint « À vérifier ». L'instantané du dossier de test ne change pas.
- À 1 020 × 640, le bouton fermé dit « Étoiles ». « Sans note » laisse la grille, ferme la liste des mots-clés, et « Retirer le filtre » reste dans la fenêtre. « Au moins 5 étoiles » ne fait pas grandir la taille minimale. Retirer le filtre rend « Étoiles » et la grille.
- Les flèches, la sélection multiple, les pastilles de décision et les raccourcis 1 à 5 et 0 passent encore. Une photo indisponible atténue la cellule. Le chemin reste lisible au survol. L'anneau et la coche restent sur la photo, pas sur la bande.

### Ce que ces tests ne prouvent pas

VoiceOver. Une photothèque personnelle. Le § 3 ne prouve pas les trois contrôles : ils sont le § 4, et seulement le § 4.

## 4. Contrôles manuels

**Validés par l'utilisateur le 2026-12-04.** Ce n'est pas un résultat de `swift test`. Les trois contrôles de [quickstart.md](quickstart.md) passent : le filtre se lit et se retire, la bande suit la note et reste distincte de « À vérifier », la pastille reste sur la photo, et la grille minimale garde le retrait, la sélection et les raccourcis.

## 5. Réserves

- **Amendement de présentation du 2026-12-04 (après la clôture)** : l'icône de décision a quitté le coin de la photo pour la droite de la bande, au bord de la photo, dans un disque plein, aligné avec les étoiles (moitié gauche) ; bande toujours à 18 pt. Les phrases « la pastille reste sur la photo » des § 3 et 4 décrivent l'état validé avant ce changement. Établi par `StarGridTests` (géométrie à 190, 300 et 760 pt, y compris la largeur minimale d'une cellule) et un rendu bitmap à 190 pt regardé par l'agent. **Non validé à la main par l'utilisateur** ; la fenêtre réelle n'a pas été essayée.

- Le tableau de [docs/02-architecture.md](../../docs/02-architecture.md), section 5, n'est pas réécrit. Sa ligne « Étoiles et coche sous chaque vignette » les attribue encore à `cull_decision`. La bande livrée peint la note déjà calculée. La coche et la pastille restent sur la photo. Le score chiffré et « Meilleur choix » restent absents.
- Les réserves de lecture de la slice 019 restent les siennes : GIF et WebP embarqués, `Rating` EXIF, catalogue digiKam. L'écriture de métadonnées reste reportée. Cette slice n'écrit rien.
- Une clé absente est peinte comme « Sans note ». Il n'y a pas de troisième état d'attente.

## 6. Checklist

`checklists/requirements.md` : 16 critères, 16 cochés avant le code. Le fichier n'a pas été modifié. Pas de `.specify/extensions.yml` : aucun hook.
