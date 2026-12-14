# Quickstart — 058 Options du menu Présentation

## Prérequis

`./Scripts/run-app.sh` — bibliothèque avec plusieurs centaines de photos, fenêtre assez large pour l'inspecteur.

## Essai 1 — Noms sous les vignettes

1. Ouvrir la bibliothèque, mode **Vignettes**, inspecteur visible si besoin.
2. Défiler au **milieu** de la galerie ; repérer une photo au centre de la zone visible.
3. Menu **Présentation** → décocher **Afficher les noms de fichier sous les vignettes**.
4. Vérifier : les noms disparaissent ; la **même zone** de photos reste visible (pas de retour en haut) ; l'image, les étoiles et la décision ont la même taille qu'avant.
5. Passer en **Liste** : les noms restent sur chaque ligne.
6. Revenir en vignettes, recocher l'option : les noms réapparaissent.

## Essai 2 — Inspecteur

1. Sans sélection : la colonne droite (340 pt) reste visible avec le message d'attente si **Ne pas cacher l'inspecteur** est coché (défaut).
2. Sélectionner une photo : l'inspecteur se remplit ; désélectionner : la colonne reste, le message d'attente revient.
3. **Présentation** → décocher **Ne pas cacher l'inspecteur** : le volet et le séparateur disparaissent, la sélection reste.
4. Cliquer une autre photo : l'inspecteur ne revient pas.
5. Recocher **Ne pas cacher l'inspecteur** : le volet montre la photo **actuellement** sélectionnée.
6. Avec une grille défilée au milieu, masquer puis réafficher l'inspecteur : la vue ne revient pas au début du résultat.

## Essai 3 — Relance

1. Laisser les deux options **décochées**.
2. Quitter et relancer l'application, rouvrir la même bibliothèque.
3. Vérifier que les deux cases du menu **Présentation** sont encore décochées et que le comportement tient.

## Tests automatisés

```bash
swift test --filter LibraryPresentationOptionsTests
swift test --filter GridMetricsTests
```