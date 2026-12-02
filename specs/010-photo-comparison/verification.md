# Vérification : 010 Comparer deux prises

**Date** : 2026-12-02 | **Statut** : **close le 2026-12-02** : implémentée et testée automatiquement ; **cinq contrôles manuels réalisés et réussis par l'utilisateur le 2026-12-02** (§ 7, à distinguer des tests). Commit local dédié, aucun push.

Ce document sépare ce qui est **vérifié par test automatisé**, ce qui est **mesuré** et ce qui est **non vérifié**. Tout a été fait sur des **images, dossiers et catalogues synthétiques temporaires** : aucune bibliothèque réelle, image réelle, sidecar, catalogue digiKam ni application installée n'a été touché ; rien n'a été installé dans `/Applications` ; aucune touche système synthétique (les touches des tests sont des `NSEvent` remis directement au premier répondeur de la fenêtre hors écran, comme pour la 009) ; aucun commit ni push. **Aucun essai graphique** (capture de la vraie fenêtre) n'a été fait pour cette slice : le rendu réel n'est pas vérifié.

## 1. Résultat de la suite

`swift build` : réussi. `swift test` (**une** passe complète, après la dernière modification de code) : **1 041 tests, 0 échec, 26 sautés par construction**. Par cible : `MediaHubCullingTests` 472 (1 sauté), `CullingMediaTests` 302 (25 sautés), `CullingCoreTests` 267. Avant la slice : 944 tests, 17 sautés ; la 010 en ajoute **97** (dont 9 sautés d'eux-mêmes : mesure T004 ×6, exportations de fixtures ×2, grandes images ×1, tous activés par variable d'environnement). Les suites ciblées ont été rejouées pendant le développement ; **la passe complète a été lancée deux fois en cours de route à titre de vérification de régression** (avant les tests de la slice) puis **une fois à la fin** : seule la dernière compte.

| Fichier | Tests | Ce qu'il prouve |
|---|---|---|
| `CullingMediaTests/ComparePairRulesTests` | 13 | `markAction`, `neighbour` (saute l'autre photo, extrémités, jamais l'une des deux), règle de sélection extérieure ; **C1** (gauche ≠ droite) sur entrées aléatoires, graine fixe |
| `CullingMediaTests/ViewerMemoryBudgetTests` | 11 | billets : accordé / refusé **avec chiffres**, pré-contrôle sans réservation, remplacement du billet livré d'un volet, libération, annulé avant / pendant, journal, registre vide |
| `CullingMediaTests/CompareLoaderTests` | 11 | chargeur à ressources partagées : **un** décodage de pleine résolution, refus de budget **sans décodage**, annulation avant et pendant le limiteur, plafond de 2 images ajustées (annulées comprises), ajustée non bloquée par une pleine résolution ; le chargeur sans ressources partagées reste celui de la 009 (`ViewerImageLoaderTests` inchangés) |
| `CullingMediaTests/CompareDemoFixturesTests`, `CompareFixtureExportTests`, `CompareMeasureTests` | 6 (1 sauté) + 2 + 6 (sautés) | fixtures lisibles (portrait EXIF 6 lu en portrait, voisines distinguables) ; étapes `--compare` et `--compare-move` : refus (marqueur, lien symbolique, autre contenu), une seule application, **aucun `rm -rf`**, garde des répertoires temporaires ; mesure T004 **sur demande** (§ 4) |
| `MediaHubCullingTests/CompareTextTests` | 6 | textes, refus de budget (pixels de la photo et déjà chargés arrondis **vers le haut**, total **vers le bas**), accessibilité, **aucun mot de jugement** (meilleure, gagnante, recommandée, net, flou, netteté vérifiée, qualité, HD) |
| `MediaHubCullingTests/CompareShortcutTests` | 4 | `C`, Tab, Maj + Tab **sous la même garde** que `P` `R` `X` `U` (répétition, ⌘ ⌃ ⌥, champ de saisie, fenêtre inactive, feuille, panneau modal, sans sélection) ; **Contrôle + Tab jamais pris** ; touches existantes inchangées |
| `MediaHubCullingTests/CompareControllerTests` | 10 | deux photos distinctes, **la seconde active** ; activer ne change ni image, ni niveau, ni position ; remplacer l'actif ne touche pas l'autre et ne la duplique jamais ; **vingt remplacements rapides** (décodeur retardé dans le désordre) : seule la dernière photo est publiée, **l'autre volet sans nouvelle publication** ; résultats d'une session précédente jamais publiés ; **résultat périmé présenté directement** à un volet (mauvaise photo, mauvaise génération) rejeté ; **refus de budget chiffré dans son propre volet** (60 + 60 Mpx > 100), l'autre garde son 100 %, **levé** quand l'autre repasse en ajusté ; un volet illisible ne bloque pas l'autre ; volet retiré de la liste ; fermeture : billets rendus, images libérées |
| `MediaHubCullingTests/CompareModelTests` | 23 | **modèle réel dans la vraie fenêtre** `LibraryWindow` hors écran : `C` marque / retire / ouvre (grille **et** vue agrandie), jamais deux fois la même photo ; Échap annule la marque ; garde de `C` (fenêtre inactive, répétition, ⌘ ⌥, champ de saisie, feuille) ; marque effacée au changement de vue ; **active = sélectionnée** (C2) ; sortie par Échap, Espace, bouton : active sélectionnée, clavier à la grille, registre vide ; fermetures forcées ; **Tab / Maj + Tab** (la sélection suit), **Contrôle + Tab** et Tab hors de la zone sans effet ; **clic d'activation sans déplacement ni zoom, double-clic compris** ; Z et toute touche d'un volet inactif sans effet ; flèches (saut de l'autre photo, extrémités, **aucune autre photo : rien ne se passe, jamais de doublon**) ; **décisions sur l'active, touches enchaînées** (X, Tab, P, Tab, U) chacune sur **sa** photo ; boutons du panneau : clavier rendu au volet actif ; **option d'avance activée : aucune photo ne bouge**, valeur **inchangée**, **retrouvée** au retour à la grille ; sélection extérieure ; **échec d'écriture** : message de la grille, rien ne bouge ; libération (références faibles) ; **dossier d'images identique** (empreinte) |
| `MediaHubCullingTests/CompareLayoutTests` | 2 | deux volets côte à côte, de largeur égale, sans recouvrement, barre latérale et panneau de droite conservés : ≥ 200 points par volet à 1 020 × 640 (≈ 215 déclarés), ≥ 400 à 1 680 × 1 000 |
| `MediaHubCullingTests/CompareCharacterizationTests` | 3 | `P`, flèche, Espace dans la grille inchangés ; Échap sans marque et Tab dans la grille sans effet nouveau ; l'option d'avance avance de nouveau après un aller-retour de comparaison |

**Tests existants** : **aucun n'a été modifié**, aucune assertion affaiblie. La **seule règle** de la 002 qui change est l'avance automatique (FR-016) : une condition `!isComparing` dans `AppModel.decide`. Code de production existant **étendu** : `DecisionShortcut` (`CompareKey`), `PhotoGrid` (`C`, Échap avec marque), `ViewerCanvas` (volet actif, `C`, Tab, activation), `ViewerController` (billet du budget, `FullStatus.refusedBudget`), `ViewerImageLoader` (ressources partagées optionnelles), `DecisionPanel` (case grisée).

## 2. Garanties et ce qui les établit

| Garantie | Établie par |
|---|---|
| Décision **sur la photo active à la frappe** ; l'autre photo relue **inchangée** | `CompareModelTests` (séquences enchaînées, boutons), mutation **C01** |
| Active = sélectionnée ; Tab, clic, flèches, sélection extérieure | `CompareModelTests`, `ComparePairRulesTests` |
| **Aucune avance automatique** pendant la comparaison ; valeur de l'option conservée et rétablie | `CompareModelTests`, `CompareCharacterizationTests`, mutation **C02** |
| Un clic d'activation **ne déplace ni ne zoome** ; un volet inactif ne change pas en silence | `CompareModelTests` (clic, double-clic, touches), gardes `isActivePane` dans `ViewerCanvas` |
| **Résultats périmés** entre volets, générations et sessions rejetés | `CompareControllerTests` (publication directe, vingt remplacements, session), mutation **C04** |
| **Budget partagé** : refus chiffré **avant décodage**, aucun décodage, refus dans son volet | `ViewerMemoryBudgetTests`, `CompareLoaderTests`, `CompareControllerTests`, mutation **C03** |
| Retour à la grille : active sélectionnée, clavier rendu, registre du budget **vide**, images libérées | `CompareModelTests`, `CompareControllerTests` |
| `C`, Tab : même garde que les décisions ; Contrôle + Tab jamais pris | `CompareShortcutTests`, `CompareModelTests` |
| Aucun texte ne juge ni ne recommande | `CompareTextTests` |
| Aucune table, migration ni préférence ajoutée ; aucune écriture hors `setDecision` ; dossier d'images inchangé | revue du diff, `CompareModelTests` (empreinte) |

## 3. Mutations (T025)

Quatre mutations, sur une **copie jetable** (`/tmp`, copie sans `.build` ni `.git`, supprimée ensuite), le fichier restauré depuis le dossier de travail après chacune ; **aucune autre mutation**.

| # | Mutation | Résultat |
|---|---|---|
| C01 | la sélection ne suit pas l'activation (`activateComparisonPane` ne fixe plus la sélection) | **détectée** : 9 échecs dans `CompareModelTests` |
| C02 | l'avance automatique n'est plus supprimée pendant la comparaison | **détectée** : 4 échecs dans `CompareModelTests` |
| C03 | le budget partagé n'est pas appliqué (`reserve` accorde toujours, `refusal` répond `nil`) | **détectée** par `ViewerMemoryBudgetTests` (refus, pré-contrôle) |
| C04 | un résultat d'un autre volet ou d'une génération précédente est accepté (`publishFit` ne garde que « une photo est ouverte ») | **détectée** : 1 échec dans `CompareControllerTests`, le test de **publication directe** (comme V03 de la 009, les autres garde-fous masquent cette mutation dans les tests de bout en bout) |

Aucune mutation n'a survécu : **aucun test ajouté** à ce titre. **Intégrité** : SHA-256 de l'ensemble `Sources`, `Tests`, `Scripts`, `specs`, `Package.swift` du dossier de travail avant et après la campagne : **identique** (`885a3e6a…323c`). Le script de campagne et son journal étaient dans `/tmp` (non conservés dans le dépôt).

## 4. Mesures (T004) et comportements observés

Détail, critères et décisions dans `research.md`, section 3. Résumé : **M1** (48 Mpx résidente + décodage d'une seconde) : empreinte + tampon résident **≈ 731 à 734 Mo** (critère ≤ 1,2 Go, atteint) ; **M2** : +584 Mo d'empreinte, +670 Mo résidents (critère ≤ 1,5 Go, atteint) ; **M3** : attente d'une image ajustée derrière le limiteur ≈ 0,12 s (critère 1 s non franchi, pas de voie rapide nécessaire pour la latence) ; **M4** : mémoire résidente **+949 Mo** avec un décodage annulé encore en cours, pour un budget réservé de 96 Mpx ; **M5 / M5 bis** : douze images ajustées demandées en rafale empilent **+310 Mo** sans plafond commun et **+54 Mo** avec un plafond de 2.

**Le budget en pixels n'est pas une garantie de mémoire réelle.** Les tampons temporaires, les images ajustées, les vignettes et les décodages annulés encore en cours s'y ajoutent ; les crêtes mesurées vont de **≈ 730 à 950 Mo** pour deux images de 48 Mpx. **Machine de mesure : 64 Go.** Rien n'a été mesuré sur une machine plus modeste.

## 5. Écarts avec les documents préparés (tous consignés ailleurs)

1. **Zoom et déplacement : volet actif seulement** (décision de l'utilisateur) : la première rédaction prévoyait la molette et le glisser « sous le pointeur ». `spec.md` (FR-012), `contracts/comparaison.md` et `research.md` (D2) corrigés.
2. **Budget : classe à verrou avec billets, pas un acteur** ; réservation définitive **après** le limiteur de pleine résolution, avec un **pré-contrôle** avant (`data-model.md`, section 3 corrigée).
3. **Images ajustées : plafond global de 2 décodages, annulés compris** (mesures M5 / M5 bis), dans un budget global borné.
4. **Fixtures** : `prise-3b.jpg` est stockée 2 000 × 1 500 (portrait 1 500 × 2 000 une fois orientée) ; les voisines se distinguent par leur nombre de barres.
5. **`removedFromList`** est un état de volet (`CompareController.removedPanes`), pas un `ViewerLevel`.
6. **T002 (caractérisation)** a été écrit **après** l'ajout, purement additif, de `CompareKey` à `DecisionShortcut`, et avant toute modification de `decide`, `PhotoGrid` ou `ViewerCanvas` ; la caractérisation à l'identique est aussi portée par les suites existantes restées vertes sans changement (`ViewerCharacterizationTests`, `DecisionShortcutTests`, `ViewerModelTests`, `GridKeyboardTests`).
7. **Case de la liste de contrôle** « mémoire réelle non mesurée » : mesurée sur **cette** machine (§ 4) ; reste non vérifiée ailleurs.

## 6. Non vérifié (limites déclarées)

- **Rendu réel** d'une vraie fenêtre sur un vrai écran, couleur, **échelle non entière**, plein écran macOS, VoiceOver (textes testés, écoute non faite), vraies photos et formats réels.
- **Volets étroits** : ≈ 215 points au minimum de la fenêtre ; la disposition est testée (largeurs, aucun recouvrement), pas le rendu ni la lisibilité des en-têtes.
- **Glisser et molette d'un volet inactif** : sans effet par les gardes de `ViewerCanvasView` (`mouseDown`, `scrollWheel`, `keyDown`) ; testés : le clic, le double-clic, les touches (Z). Le glisser et la molette ne sont pas livrés par un événement synthétique dans les tests.
- **Décision sur une photo illisible ou indisponible** : `decide` ne dépend pas de l'état de l'image ; pas de test dédié à la comparaison (couvert pour la vue agrandie par la 009).
- **Mémoire réelle** sur une machine plus modeste que 64 Go.
- **Photo marquée devenue indisponible** : la marque reste tant que la photo est dans la liste, le bandeau ajoute « (indisponible) » (texte testé) ; la transition d'état en direct n'est pas testée.

## 7. Validation manuelle de l'utilisateur (2026-12-02)

**Réalisée par l'utilisateur le 2026-12-02, sur la copie isolée `.build/app-test/MediaHubCulling.app` (`com.mediahub.MediaHubCulling.test`), et rapportée comme réussie, cinq contrôles sur cinq.** Elle est **séparée des tests automatiques** et ne les remplace pas. Les contrôles, tels que l'utilisateur les a énoncés :

1. ouverture et sortie de la comparaison ;
2. zoom et activation des volets ;
3. décisions sur les bonnes photos, sans avance automatique ;
4. indépendance du volet valide ;
5. disposition à la largeur minimale.

**Aucun détail, aucune mesure ni capture** n'a été communiqué : rien n'est ajouté ici. **Ne sont pas présentés comme essayés à la main** : l'étape `disparition` (photo inactive retirée de la liste après une actualisation) et l'étape `grandes` (refus de budget avec deux images de 48 et 56 Mpx), ainsi que le renommage du dossier (photos indisponibles), qui figurent dans `quickstart.md` mais n'ont pas été rapportés. Leur couverture reste **automatique** seulement (§ 1 et § 2).

**Réserves conservées** (§ 4 et § 6) : mémoire réelle (mesurée sur une machine de 64 Go, aucun seuil promis ; le budget en pixels n'en est pas une garantie), vraies photos et formats réels, machines moins puissantes, VoiceOver, couleur, échelles non entières, plein écran macOS, rendu réel des volets étroits au-delà de ce que l'utilisateur a regardé, JPEG tronqué sans avertissement (009).
