# Contrat : paquet embarqué dans le bundle

Étend [042 modele-texte.md](../../042-recherche-par-contenu/contracts/modele-texte.md) et [043 espace-vectoriel-v2.md](../../043-recette-image-v2/contracts/espace-vectoriel-v2.md).

## Chemin dans l'application

`Contents/Resources/SemanticModelBundle/` — même arborescence qu'un paquet importable 042.

## Invariants

| Règle | Détail |
|---|---|
| Manifeste image | Octets **inchangés** par rapport au manifeste 041 / paquet de référence (empreinte `e1550aac…` sur le fichier JSON manifeste image pour le jeu de poids actuel). |
| Manifeste texte | `pairedImageVectorSpaceID` = `msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768` |
| Poids | Image FP16 + texte FP16 ; `.mlmodelc` complets listés dans manifestes |
| Tokenizer | Uniquement sous `tokenizer/` ; chemins confinés |
| Réseau | Aucun chargement Hub ; aucun téléchargement |

## Marqueur d'intégrité

Fichier obligatoire : `SemanticModelBundle.integrity.json` (schéma [data-model.md](../data-model.md)).

Le build MUST échouer si le marqueur ne peut pas être produit ou ne correspond pas aux manifestes après copie.

## Taille attendue (ordre de grandeur)

| Composant | ~Mo |
|---|---|
| Image | 176 |
| Texte | 530 |
| Tokenizer | 16 |
| **Total** | **~720** |

Les chiffres exacts sont ceux des manifestes (somme des tailles artefacts) ; [measures.md](../measures.md) M1 les consigne après build Release.