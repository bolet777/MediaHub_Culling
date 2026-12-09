# Emprunt algorithmique — Pillow (PIL)

## Fichier de référence

- Source : [python-pillow/Pillow `src/libImaging/Resample.c`](https://github.com/python-pillow/Pillow/blob/main/src/libImaging/Resample.c)
- Copie locale : `Pillow-Resample.c.reference`

## Portage Swift

- `RedimensionnementPillowBicubique.swift` — filtre `bicubic_filter` (convolution `a = -0.5`), `precompute_coeffs`, passes horizontale/verticale UINT8, `PRECISION_BITS = 22`, normalisation et `clip8` comme Pillow.

## Licence

Pillow est distribué sous la **MIT-CMU License (HPND)**. Le texte complet est dans `Resources/Pillow-LICENSE.txt` (copie du dépôt python-pillow/Pillow ; POC : Pillow 13.0.0). Le portage est une réécriture minimale pour aligner le prototype natif sur le comportement observé de `Image.Resampling.BICUBIC` ; aucune liaison dynamique à Pillow ni embarquement de l’interpréteur Python.