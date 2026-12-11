# Checklist exigences — détection faible & interface

**Feature** : [spec.md](../spec.md)  
**Created** : 2026-12-10

## Détection et mesure

- [ ] Chaque variante C-A1…C-H2 est définie avec risques FPR/FNR dans [research.md](../research.md)
- [ ] Le protocole opt-in documente variables `MEDIAHUB_*` et deux bibliothèques
- [ ] measures.md contient colonnes s₁, s₁₀, s₅₀, s₂₀₀, médiane, σ par requête
- [ ] La PORTE interdit τ_abs/τ_gap en prod sans signature Cyril sur étiquettes
- [ ] Le repli E < 10 pour règles relatives est spécifié dans [contracts/detection.md](../contracts/detection.md)

## Interface et textes

- [ ] Hiérarchie P0–P3 (couverture < 20 % vs bandeau) est dans [contracts/interface.md](../contracts/interface.md)
- [ ] Libellé bandeau proposé sans mots interdits 042
- [ ] « Afficher quand même » a règle UX et accessibilité
- [ ] « Afficher 200 de plus » ne réordonne pas le classement
- [ ] Aucun score affiché (héritage 042 explicite)

## Couverture et 044

- [ ] Message « seulement X % analysées » prime quand E/T < 20 %
- [ ] Résultat figé / Actualiser 042 compatible avec recalcul matchStrength

## Requêtes

- [ ] Vide / espaces : pas de recherche (référence 042)
- [ ] Troncature tokenizer : détection sur vecteur effectivement encodé
- [ ] Requêtes courtes FR : comportement documenté sans promesse de certitude

## Tests (exigences, pas implémentation)

- [ ] Matrice V-46-01…10 couvre policy, UI, opt-in, non-écriture
- [ ] Doubles par défaut ; opt-in seulement pour M2–M4