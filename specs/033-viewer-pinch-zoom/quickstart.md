# Quickstart : essais manuels zoom par pincement

Prérequis : `./Scripts/run-app.sh` (inchangé par cette slice). Dossier de démonstration ou bibliothèque de test. **Ne pas** installer dans `/Applications` pour cette checklist.

Matériel : cocher ce qui est disponible ; les items impossibles restent « non exécuté (matériel absent) » dans `verification.md`.

## 1. Trackpad (pincement)

1. Ouvrir une photo **plus grande** que la fenêtre en vue agrandie (niveau ajusté).
2. Placer un détail reconnaissable sous deux doigts ; pincer vers l’extérieur : le détail reste sous les doigts, le pourcentage augmente, sans dépasser 100 %.
3. Pincer vers l’intérieur jusqu’au minimum : l’image ne devient pas plus petite que l’ajusté d’origine.
4. Atteindre 100 % par pincement seul : même qualité / même refus qu’en appuyant sur Z (grande image si applicable).

## 2. Souris / Magic Mouse (⌘ + défilement)

1. À 100 % avec image déplaçable : défiler **sans** ⌘ → l’image bouge, le pourcentage **ne change pas**.
2. Maintenir ⌘, défiler sur la photo → zoom avant / arrière ; le point sous le curseur reste stable.
3. Si Magic Mouse disponible : confirmer qu’**aucun** pincement n’est nécessaire ni disponible ; ⌘ + défilement suffit.

## 3. Raccourcis et navigation (non-régression)

1. Z et double-clic : bascule ajusté ↔ 100 % toujours correcte.
2. ← / → : photo suivante en **ajusté** ; le zoom pincé précédent n’est pas conservé.
3. Maj + flèches à 100 % : déplacement par pas de 64 points.
4. Photo illisible du jeu de démo : pincement et ⌘ + défilement sans effet ; message Z cohérent.

## 4. Grille

1. Revenir à la grille : taille des vignettes **identique** à avant l’essai.

## Matériel souvent indisponible en CI

| Item | Si absent |
|---|---|
| Magic Mouse | Noter « non exécuté » pour la ligne pincement Magic Mouse ; ⌘ + défilement testé avec souris classique |
| Écran Retina externe seul | Exactitude pixel à pixel non mesurée (réserve 009 maintenue) |
| Trackpad externe tiers | Optionnel |