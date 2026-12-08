# Référence « avant » — slice 040

Mesures prises le 7 décembre 2026 sur le code **d'origine** (copie propre du dépôt, aucune modification de `Sources/`), avant toute tâche de code (T002, T003). Reprises avec la méthode définitive ci-dessous (la première série, fondée sur `fittingSize`, était faussée par le pied fixé de l'inspecteur : elle a été remplacée).

## Méthode

- Banc : `Tests/MediaHubCullingTests/InspectorComparisonBench.swift`, scènes et mesures : `InspectorComparisonSnapshotTests.swift`. Le même banc est relancé après la slice, sans modification de ses scènes.
- Montage hors écran de `PhotoPreview` seul, dans une `NSWindow` en apparence sombre, à largeur imposée, fond `Theme.panel`. Dossier, catalogue, préférences et sauvegardes sont temporaires ; aucune boîte de dialogue, aucune écriture dans un fichier de photo (les sélecteurs de dossier et d'activation répondent « non »).
- Mêmes fichiers pour l'avant et l'après : `portrait.jpg` (480 × 720), `paysage.jpg` (720 × 480), un JPEG au nom de 126 caractères, couple `IMG_2001.jpg` + `IMG_2001.dng`, `conflit.jpg` (note locale 2, note du fichier 5).
- **Hauteur idéale** : fenêtre de 3 000 pt (aucun défilement) ; hauteur du repère `preview-effective-state` (tout le contenu, marges comprises) plus celle du repère `inspector-footer` (pied, s'il existe) plus 1 pt de filet. Contrôle indépendant : ligne de pixels la plus basse qui diffère du fond, mesurée sur la capture. Les deux valeurs diffèrent d'environ 20 pt de marge basse, constante avant et après. La même méthode sert avant et après.
- États de dépliage identiques : sections fermées (état initial), aucune décision, note vide, sauf mention.
- Résultats bruts : [mesures-avant.txt](mesures-avant.txt). Captures : [captures/avant/](captures/avant/).

## Hauteurs (largeur du panneau 340 pt, sauf mention)

| Scène | Hauteur idéale | Dernier pixel |
|---|---:|---:|
| Photo seule (portrait), sections fermées | **749,0 pt** | 729,0 pt |
| Photo seule (paysage) | 749,0 pt | 729,0 pt |
| Couple JPEG + DNG, consulté : JPEG | 900,0 pt | 880,0 pt |
| Sélection de trois photos | 932,0 pt | 912,0 pt |
| Notes en conflit (locale 2, fichier 5) | 749,0 pt | 729,0 pt |
| Panneau étroit 280 pt, photo seule, nom de 126 caractères | 780,0 pt | 760,0 pt |
| Panneau étroit 280 pt, couple | 929,0 pt | 909,0 pt |

## Budget qui en découle (SC-001)

Photo seule, 340 pt, sections fermées, même sélection, même contenu : au plus **524 pt** de hauteur idéale (749 × 0,70 = 524,3), sans passer sous les tailles minimales de cibles ni masquer d'alerte. Si la mesure « après » dépasse 524 pt, le résultat est consigné tel quel dans `verification.md` : le seuil n'est pas atteint par des moyens qui dégradent la lisibilité ou la cohérence.

## Cibles interactives actuelles (photo seule, 340 pt)

| Élément | Taille (pt) |
|---|---:|
| Carte Conserver / À revoir / Rejeter | 95 × 76 |
| « Sans décision » (effacer) | 102 × 23 |
| Étoile (1 à 5) | 21 × 23 |
| Menu « … » de la note | 32 × 32 |
| Pastille ⓘ d'état de note | absente dans cette scène (statut sans pastille) |
| Case « Passer à la photo suivante » | 279 × 16 |
| Case de lecture technique automatique | 146 × 16 |
| En-tête de section Détails techniques | 168 × 32 |
| En-tête de section Mots-clés | 204 × 32 |
| En-tête de section Collections / Personnes | 300 × 32 |
| « + » (Mots-clés, Collections) | 28 × 28 |

Les étoiles (21 × 23) et « Sans décision » (23 pt de haut) sont sous le seuil de 28 pt de SC-008 : ces cibles doivent grandir. Les cases (16 pt de haut) disparaissent au profit d'un interrupteur et d'un bouton Réglages ≥ 28 pt.

## Statut et alertes visibles avant la slice

- Conflit : ligne « Notes en conflit » et pastille ⓘ (capture `conflit.png`).
- Couple : « Notes variées : sans note : 1 · à vérifier : 1 » affiché deux fois (bilan du groupe et de la note).
- Cette ligne et ces alertes doivent rester visibles après la slice (FR-007, FR-013).

## Réserves

- Le banc a signalé, sur le code d'origine, une attente d'aperçu dépassant 20 s pour la toute première photo de chaque test (chargement à froid) ; les mesures de hauteur n'en dépendent pas et les captures montrent l'aperçu chargé.

- Mesures hors écran : pas de fenêtre réelle, pas de défilement réel, pas de VoiceOver.
- Les captures des états « indisponible » et « décision active » ne font pas partie du banc commun ; ils sont couverts par les tests de présentation.
