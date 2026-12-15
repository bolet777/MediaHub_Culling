# Research: Pas de XMP

## Mesure avant (2026-12-15)

Catalogue de l'application de l'auteur, ouvert en lecture seule (`sqlite3 -readonly`) :

| Mesure | Valeur |
|---|---|
| Photos | 96 803 |
| `.xmp` rattachés (`src_sidecar`) | 73 : 69 lus, 2 ambigus, 1 écarté, 1 illisible |
| Nommage | 63 `photo.xmp`, 10 `photo.jpg.xmp` |
| Photos avec un `.xmp` | 68 JPEG, 2 DNG, 1 HEIC, 1 GIF |
| Photos dont des mots-clés viennent seulement d'un `.xmp` | **67** (1 240 lignes `src_tag`) |
| Mots-clés fréquents | Monochrome, Mur, Plante, Trottoir, Discret, Bâtiment |
| Personnes venant d'un `.xmp` | 0 |

## Décisions

- **Ne rien lire** : ni mots-clés, ni personnes, ni note, quel que soit l'état du `.xmp`. Décision de l'auteur.
- **Relecture unique** : une ligne `src_sidecar` rend la photo « à relire » ; la relecture réécrit la photo sans `.xmp` et la ligne disparaît. Pas de migration : une migration qui efface `src_sidecar` laisserait les mots-clés `.xmp` en place sans relecture.
- **Stockage gardé** : `src_sidecar`, `in_sidecar`, les avis « sidecar » et `src_file_rating.sidecar_*` restent, vides après relecture. Leur retrait demande une migration et touche l'affichage : slice à part.
- **Écriture de mot-clé** : la comparaison du `.xmp` avant et après le remplacement est retirée. L'écriture ne touche que l'image, et la relecture de l'image vérifie le résultat. Le motif `sidecarChanged` reste pour lire les échecs déjà enregistrés.
- **Fixtures** : déplacer les valeurs attendues des `.xmp` vers les images plutôt que réécrire les comptes de dizaines de tests du modèle (« Lieux › Architecture » sur 8 photos, actualisation 8 → 7). Seul le GIF (P29) perd « Éloïse » : un GIF ne porte pas de XMP lu.
- **GIF et WebP** : leur XMP intégré n'est pas lu (décision plus ancienne, gardée) ; ils n'ont donc plus de mots-clés.
