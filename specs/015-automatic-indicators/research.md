# Recherche : calcul automatique à la sélection

**Date** : 2026-12-03. Slice close le même jour : [verification.md](verification.md). Validation manuelle limitée au § 5 de ce bilan.

## 1. Ce qui existe

- L'aperçu lit déjà la photo principale : `SelectionState.primary` est le dernier identifiant de `order`.
- Le panneau n'affiche que la présentation de la photo demandée. Une attente masque les nombres précédents de cette photo. Il ne copie pas la ligne d'une autre.
- Une lecture explicite fige une à douze photos, avance en arrière-plan, peut être annulée, et n'écrit pas la photo abandonnée.
- Une ligne valide dont la taille ou la date ne correspond plus est masquée. Le fichier inchangé réaffiche la ligne sans recalcul.
- La préférence « passer à la photo suivante » est un booléen `UserDefaults`, pas une donnée de tri. L'interrupteur de cette slice suit le même modèle. Clé proposée : `automaticTechnicalReading`. Défaut : vrai.
- La vue agrandie et la comparaison portent déjà sur des photos précises. Le volet actif de la comparaison est la photo sélectionnée.

## 2. Règles retenues

| Situation | Affichage | Calcul | Écriture |
|---|---|---|---|
| Ligne valide, fichier et conditions identiques | immédiat | aucun | aucune |
| Absente, ou périmée (fichier ou identifiant de paramètres) | pas les anciens nombres | après 400 ms sur la photo principale, si l'interrupteur est actif et qu'aucune lecture explicite ne tourne | seulement si, à la fin, cette photo est encore la principale et le fichier n'a pas bougé |
| Échec déjà enregistré, fichier inchangé | le message | aucun automatique | aucune |
| Défilement plus rapide que 400 ms | chaque photo montre son propre état | les photos traversées sont oubliées | aucune pour elles |
| Lecture explicite en cours | la progression du groupe | l'automatique ne démarre pas | celles du groupe, comme aujourd'hui |
| Automatique en cours, puis bouton explicite | le groupe prend la place | l'automatique est annulé | pas la photo automatique abandonnée |
| Photo quittée avant la fin | la nouvelle photo ne montre pas ces nombres | la demande est annulée ou remplacée | pas la photo quittée ; une ligne plus ancienne reste |
| Interrupteur coupé | les lignes valides restent | aucun | aucune nouvelle |
| Relance de l'application | les lignes du catalogue | pas de reprise du travail en mémoire | aucune tant qu'une photo principale stable n'en a besoin |

File : une analyse automatique active, une identité en attente (la dernière stabilisée). Pas de liste qui grandit avec le défilement.

Ressources : la vignette déjà utilisée (grand côté 1 600, plafond de poids déjà en place). Pas un décodage pleine taille. Si la vue agrandie décode déjà une image, l'automatique attend la fin de ce décodage ou est abandonné si la photo principale change. Un seul décodage de ce genre à la fois.

Priorité : explicite au-dessus d'automatique. L'automatique n'annule jamais un groupe. Le groupe annule l'automatique.

Après une lecture de groupe, l'automatique ne recalcule pas les photos du groupe qui viennent d'être écrites. Il ne reprend qu'après un nouveau délai, et seulement si la photo principale n'a toujours pas de lecture valide.

## 3. Vues

- Grille et aperçu : la photo principale.
- Vue agrandie : la même photo. Changer de photo dans la vue est un changement de principale, donc le même délai. Pas d'analyse de la voisine.
- Comparaison : chaque volet affiche sa propre lecture ou son absence. Le calcul automatique ne vise que le volet actif. Changer de volet actif relance le délai. Le bouton explicite continue de viser la sélection figée, pas « les deux volets en plus ».

## 4. Formats

JPEG, PNG, et HEIC ou HEIF fixe admis par la slice 014. `deepColor`, `undetermined` et `unsupported` sont des échecs : pas de boucle pour le même instantané. Le bouton explicite peut encore recalculer.

## 5. Tests

Écrits le 2026-12-03. Bilan dans [verification.md](verification.md). Pas de campagne de mutations.
