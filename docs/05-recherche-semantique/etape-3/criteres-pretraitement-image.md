# Critères d’acceptation — prétraitement image Swift (figés avant mesure)

## Niveau A — pixels (`pixel_values`)

- **A0** : rapport explicite `pixels_identiques` (bool), `erreur_absolue_max`, `erreur_absolue_moyenne`, cosinus du tenseur aplati (si utile).
- **A1** : **pas** d’exigence d’égalité bitwise si les interpolateurs diffèrent ; en cas d’écart, documenter cause probable (resize).

## Niveau B — embeddings (encodeur image **FP16**, CPU, paquet étape 2)

Aligné sur l’étude étape 2 (`validation-32-images`, seuil **0,99** cosinus vs référence Python sur **32 images**) :

| Phase | Critère « passe » |
|-------|-------------------|
| 1 image (`000411001ff7dd4f`) | cosinus embedding ≥ **0,99**, sortie finie, dimension 768. |
| Lot 32 | **0** image sous 0,99 ; cosinus médian rapporté. |
| Fixtures synthétiques | Comparaison **documentée** vs Python sur même fichier ; écarts attendus possibles sur EXIF/ICC. |

## Niveau C — recherche (3 600 images, texte FP16 cache)

**Uniquement si** le lot 32 passe au niveau B :

- Calcul rappel@1/@5/@10 fr et en avec `evaluer.calculer_rangs` (texte = embeddings FP16 corpus, image = embeddings issus du **prétraitement Swift** + même Core ML).
- Référence rappel : vecteurs image étape 1 / cache `images_image_fp16.npy` (déjà alignés conversion).
- « Passe » pragmatique : écart rappel@10 **≤ 0,01** absolu par langue **et** recouvrement top‑10 moyen **≥ 90 %** vs référence (mêmes ordres de grandeur que `fidelite-corpus-msiglip`).

Sinon : arrêt après B avec bilan partiel.

## Performance (indicatif, pas bloquant)

- Préparation seule : temps/image médian, pic RSS processus, concurrence bornée (défaut 4).
- Pas d’index persistante ni UI.