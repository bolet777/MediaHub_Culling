# Modèle : Couples DNG+JPEG

Les photos, notes, décisions, mots-clés et collections déjà livrés ne changent pas de sens. Le couple ne les porte pas.

## Photo

Identité existante (`src_asset`).

| Champ | Contrainte |
|---|---|
| `Photo.fileExtension` | Minuscules. Ensemble actuel, plus `dng`. `jpg` et `jpeg` restent deux orthographes du même format JPEG. |
| `Photo.state` | `present`, `unreadable` ou `unavailable`, inchangé. `unreadable` reste une photo publiée. |
| Identifiant | Entier jamais réutilisé. La migration qui ajoute `dng` conserve les identifiants et `sqlite_sequence`. |

Un DNG et un JPEG sont deux photos même lorsqu’une entrée les réunit.

## FileFormat

| Valeur | Extensions | Titre |
|---|---|---|
| `FileFormat.jpeg` | `jpg`, `jpeg` | JPEG |
| `FileFormat.dng` | `dng` | DNG |
| autres | inchangés | inchangés |

`cr2` et les autres RAW ne produisent pas de format. Un filtre de formats combine toujours par OU. JPEG et DNG sont deux valeurs.

## Couple

Table `cull_capture_pair`. Une ligne par bibliothèque, dossier et nom.

| Champ | Contrainte |
|---|---|
| `Couple.libraryId` | Obligatoire, supérieur à 0, même bibliothèque que les photos liées. |
| `Couple.folderKey` | Dossier relatif NFC, sans barre initiale. Chaîne vide si le fichier est à la racine de la bibliothèque. |
| `Couple.stemKey` | Nom sans extension, NFC, casse ignorée pour la comparaison. Longueur supérieure à 0. |
| `Couple.jpegAssetId` | Nul ou identifiant d’une photo `jpg` / `jpeg` de ce dossier et de ce nom. |
| `Couple.dngAssetId` | Nul ou identifiant d’une photo `dng` de ce dossier et de ce nom. |
| `Couple.separated` | Entier obligatoire, `0` ou `1`, défaut `0`. `1` signifie « Afficher séparément ». |

Contraintes de relation :

- Une seule ligne pour (`Couple.libraryId`, `Couple.folderKey`, `Couple.stemKey`).
- Si les deux identifiants sont présents, ils sont différents.
- Effacer une photo met son identifiant à nul. Cela n’efface pas l’autre photo, ni sa note, ni sa décision, ni ses mots-clés, ni ses collections.
- Effacer la ligne de bibliothèque peut effacer la relation. Retirer la bibliothèque de la liste, aujourd’hui, la masque : la relation reste.
- La ligne ne contient pas la note, la décision ni les mots-clés.

`Couple.separated` survit à la recréation du modèle. La représentation consultée (JPEG ou DNG) ne survit pas : au relancement, un couple non séparé repart du JPEG.

### Transitions

| Situation | Entrée publiée |
|---|---|
| Exactement un JPEG et un DNG, veto passé, `separated` = 0, les deux sont dans le résultat | une entrée groupée |
| Même éligibilité, `separated` = 1 | deux entrées autonomes, « Revenir au regroupement » disponible |
| Veto ou ambiguïté (plusieurs JPEG, plusieurs DNG, dossiers différents, contradiction) | pas de couple actif ; deux photos ordinaires s’il y a deux fichiers |
| Un seul identifiant encore présent | l’entrée du survivant ; l’autre membre est indiqué manquant si la ligne existe encore |
| Les deux identifiants nuls | la ligne peut rester pour le nom, sans entrée |

Découverte et regroupement ne copient aucune valeur d’un membre vers l’autre. Si un second JPEG apparaît, le couple actif cesse : les deux valeurs déjà posées restent chacune sur leur photo.

« Revenir au regroupement » remet `Couple.separated` à 0 seulement si le candidat est de nouveau éligible. Sinon les fichiers restent séparés.

## Veto

Valeur calculée, non stockée. Lue seulement pour un candidat.

| Champ | Contrainte |
|---|---|
| `CaptureFacts.instant` | `DateTimeOriginal`, sinon `DateTimeDigitized`. Absent si aucun des deux n’est lisible. Pas de fuseau inventé. |
| `CaptureFacts.serial` | `BodySerialNumber` s’il est présent. |
| `CaptureFacts.uniqueID` | `ImageUniqueID` s’il est présent. |
| `CaptureFacts.tolerance` | 2 secondes. Contradiction seulement si les deux instants existent et que l’écart absolu est strictement supérieur à 2 secondes. |

Une série ou un identifiant ne contredit que si les deux côtés l’ont et qu’ils diffèrent. L’heure de modification du fichier n’est pas un champ de ce veto.

## Entrée publiée

Construite en mémoire. Ce n’est pas une table.

| Champ | Contrainte |
|---|---|
| `BrowseEntry.kind` | `single` ou `couple`. `couple` seulement si les deux membres sont dans le résultat et `Couple.separated` = 0. |
| `BrowseEntry.consulted` | Pour `single`, le fichier lui-même. Pour `couple`, le JPEG tant que la personne n’a pas choisi « Voir le DNG » dans cette session. |
| `BrowseEntry.identity` | Pour un couple groupé, l’identité de la photo JPEG. Elle ne change pas quand on consulte le DNG. En affichage séparé, chaque fichier a sa propre identité. Distincte de l’identité de l’autre entrée. |

L’ordre croissant suit le chemin du JPEG pour un couple, sinon le chemin du fichier. Le décroissant inverse cette liste, sans re-trier les membres cachés.

## Transitions de sélection

La sélection stocke des identités d’entrées, pas un second membre caché. Elle est recalculée à chaque publication. Un fichier absent du résultat sort de la sélection et de `ActionTarget.photoIDs`. Il ne reste pas lié en silence à l’entrée qui reste. Si la sélection devient vide, aucune autre photo n’est choisie.

| Passage | Sélection |
|---|---|
| Regroupement, y compris « Revenir au regroupement » | Si l’un ou l’autre membre était sélectionné, l’entrée groupée (identité JPEG) l’est, et sa cible est les deux membres tant que les deux sont dans le résultat. Le DNG n’est pas une seconde entrée. Si aucun ne l’était, le couple n’est pas sélectionné. |
| « Afficher séparément » | Si le couple était sélectionné, les deux nouvelles entrées le sont. La principale reste le JPEG. Sinon aucune n’est ajoutée. |
| Filtre, recherche, période, personne ou collection qui ne garde qu’un membre | Si le couple était sélectionné, l’entrée restante l’est. L’identifiant exclu quitte la sélection et la cible. Si le membre restant est le DNG, la sélection prend son identité. Si les deux sortent, la sélection de ce couple est vidée. |
| « Voir le JPEG » ou « Voir le DNG » | Ni l’entrée sélectionnée ni la cible ne changent. |

Sans changement de couple, ce recalcul est l’intersection déjà livrée par l’actualisation de la grille. Un changement de vue (bibliothèque ou portée) garde ensuite seulement la principale si elle est encore affichée. La cible d’un geste est copiée au déclenchement. Un filtre plus tardif n’y ajoute pas un membre exclu.

## Cible

| Champ | Contrainte |
|---|---|
| `ActionTarget.photoIDs` | Ensemble d’identités de photos, sans doublon, inclus dans le résultat publié au moment du geste. Une entrée `couple` apporte ses deux identités. Une entrée `single` en apporte une. |

⌘A développe les entrées affichées puis applique la même unicité.

## Bilan d’écriture

| Champ | Contrainte |
|---|---|
| `WriteOutcome.members` | Un résultat par fichier visé : écrit, ou dans Culling seulement, avec la raison déjà livrée si le JPEG est refusé. |

Le DNG n’a pas de résultat « écrit ». Le texte canonique, lorsque le JPEG l’est et le DNG non, est « JPEG écrit · DNG : dans Culling uniquement ».

## Ce qui ne change pas

Notes, décisions, effacements de note, mots-clés, collections manuelles et intelligentes, personnes, périodes de dossiers, rapprochement de fichiers déplacés, budgets de vignettes. Leurs clés restent l’identité de photo.
