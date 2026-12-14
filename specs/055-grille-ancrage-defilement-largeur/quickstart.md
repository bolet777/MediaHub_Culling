# Quickstart : slice 055 — ancrage défilement grille

## Prérequis

- macOS 14+, dépôt MediaHubCulling.
- Données synthétiques uniquement (tests).

## Tests automatisés (développement)

```bash
# Après implémentation — tests ciblés ancrage
swift test --filter GridAnchorTests

# Clôture slice
./Scripts/test.sh fast
```

## Essais manuels (Cyril)

1. **Inspecteur** : aucune sélection, grande bibliothèque, grille au milieu → clic vignette → la vignette reste visible sans flèches.
2. **Barre latérale** : tirer la largeur avec une photo sélectionnée visible → pas de saut de contenu.
3. **Fenêtre** : redimensionner (colonnes qui changent) → repère visuel conservé.
4. **Désélection** : retirer la sélection (inspecteur disparaît) → pas de saut.
5. **Défilement manuel** : faire défiler sans changer la largeur → pas de correction automatique.
6. **Liste** : mode Affichage → Liste, répéter rétrécissement (1 col).

## Références

- [spec.md](spec.md), [contracts/scroll-anchor.md](contracts/scroll-anchor.md), [verification.md](verification.md) (après implémentation).