# Research: Écriture de note allégée

## Mesure avant

`NoteWriteMeasureTests` (JPEG fabriqué 6 000 × 4 000, bruit, 28,5 Mo ; build debug ; clic → `verified`, 7 écritures, la première écartée) : médiane **3 349 ms**, min 3 275, max 3 357. Sept sauvegardes restent après la mesure.

Profil des étapes (même fichier, debug) :

| Étape | Durée |
|---|---|
| Lecture complète | 3 ms |
| SHA-256 | 10 ms |
| Lecture de la note (ImageIO) | 7 ms |
| Empreinte (`observer`) | 14 ms |
| `JPEGNoteCodec.preparer` | 420 ms |
| Analyse des segments seule | 418 ms |
| `NotePreservationCheck.constater` | 2 758 ms |
| Décodage complet des pixels (un côté) | 128 ms |
| `RatingFileWrite.ecrire` | 3 172 ms |

## Décisions

- **Analyse des segments** : la boucle du scan lisait `Data` octet par octet. Elle cherche désormais `FF` avec `memchr` dans le tampon brut. Règle inchangée (`FF 00` et `FF D0`–`D7` restent dans le scan). Après : 2 ms.
- **Pixels** : rien n'est réencodé. Si les données compressées, les images auxiliaires et les métadonnées hors note (dont les tables de quantification et de Huffman, l'en-tête de trame, l'Exif et l'orientation, qui sont hors du XMP) sont identiques octet par octet, le décodage donne les mêmes pixels. La vérification exigeait déjà les quatre constats ; le décodage n'ajoutait donc aucun refus. Le champ `pixels` est déduit : identique si les trois le sont, modifié si l'un l'est, non vérifié sinon.
- **Empreinte** : l'empreinte complète servait à vérifier, dans `ecrire`, que le fichier n'avait pas bougé. L'application vérifie déjà l'identité légère (taille, date, inode) juste avant, et la transaction relit les octets avant le remplacement. `ecrire` compare désormais l'empreinte aux octets qu'il vient de lire ; l'application passe une empreinte sans condensat.
- **Conclusion** : le bilan porte les octets confirmés ; la conclusion d'une écriture vérifiée ne relit ni le fichier ni la sauvegarde.
- **Sauvegarde** : effacée une fois l'issue enregistrée (vérifiée, ou original remis). Le journal `pending` la référence jusque-là : une reprise après coupure la trouve. Gardée si l'original n'a pas pu être remis.
- **Restauration manuelle** : retirée de l'interface en 071 ; elle exige une sauvegarde gardée. Retirée. La reprise d'un journal de restauration antérieur reste.
- **Mesure** : de bout en bout par le modèle, pour rester valable quand les fonctions internes changent. Hors passe complète (`CULLING_MEASURE_TESTS=1` seulement).

## Écartés

- Garder un décodage des pixels « par prudence » : ne refusait rien de plus que les comparaisons d'octets.
- Effacer les sauvegardes déjà présentes : irréversible, à décider par l'auteur.
