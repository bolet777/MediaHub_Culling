# Vérification : essai HEIC synthétique

**Date** : 2026-12-04. **Statut** : jalon synthétique terminé. Aucune classe acceptée. La fonction HEIC n'est pas livrée. Le chantier reste ouvert pour une reprise : l'écriture HEIC est un objectif à poursuivre. T008 à T011 restent non exécutées. Pas de copie réelle. Pas d'intégration. Une reprise bornée, voie `item-xmp`, est consignée à la fin : aucune classe acceptée, fonction toujours non livrée, chantier ouvert.

## Commande

Mesures du 2026-12-04, avant la garde : `swift test --filter HEICWriteProbeTests`. Seconde exécution, après correction du relevé : 1 test, 0 échec, 2,876 s. Pas de passe complète. Le prototype est `Tests/CullingMediaTests/HEICWriteProbeTests.swift`. Il reste hors de `Sources`.

Reproduction désormais opt-in, ignorée sans la variable :

`CULLING_HEIC_WRITE_PROBE=1 swift test --filter HEICWriteProbeTests`

Sans cette variable, la suite ordinaire ne lance pas ExifTool et n'exige pas la version 13.36. Chaque exécution opt-in crée un dossier `culling-023-heic-probe-<uuid>` sous le temporaire du système. Elle ne supprime pas un dossier déjà présent.

Le journal détaillé de l'essai mesuré est `/tmp/culling-023-heic-probe/compte-rendu.txt`. Les fichiers restants sont `simple.heic`, `profondeur.heic` et `multi.heic`. Aucun `.xmp`. `replaceItemAt` a laissé trois fichiers cachés vides, de la forme `.ecriture-….heic-…`. Ce ne sont pas des sidecars.

ExifTool 13.36, `/opt/homebrew/bin/exiftool`, déjà installé. Il n'a pas été mis à jour. Il sert de second lecteur, seulement quand la sonde est demandée.

## Garde

La première tentative sans variable est restée dans le shell : le groupe 40299, `zsh` et `cat`, tube plein, Swift non lancé, aucun verrou SwiftPM tenu. Ce groupe seul a été arrêté. La relance unique, journal `/tmp/culling-023-guard-skip.log`, délai 50 s, a fini en 5 s, statut 0 : 1 test ignoré, 0 échec. Le message est « Ignorée sans CULLING_HEIC_WRITE_PROBE=1 ». Aucune répétition opt-in. L'essai mesuré reste celui déjà consigné.

## T001

`RatingFileWrite.ecrire` sur le HEIC simple rend `failed:formatRefused`. La constitution et `Config/MediaHubCulling.entitlements` sont lus, pas écrits. Leurs empreintes SHA256 pendant l'essai : `fa55bfdce4246e36c102a4ee882da3e3e77a51942e22013d03e9df79ee20794a` et `5494725e4a539674afdede6c8eb6765dbe21881dd701011cab4b2954691cc5ca`. `git diff` sur ces fichiers et sur `Sources` est vide après l'essai.

## Voie

Une seule : `CGImageDestinationCopyImageSource`, avec `kCGImageDestinationMetadata` et `kCGImageDestinationMergeMetadata`. Pas de qualité de compression. Pas de `kCGImageSourceDecodeToSDR`. Pose de 4, puis remplacement par 2. L'effacement demande `kCFNull` sur `xmp:Rating`. `CGImageMetadataSetValueWithPath` rend faux. Aucune autre voie n'est essayée. Le fichier reste à 2, relu par les deux lecteurs.

## Classes

| Classe | Produite | Pose 4 et remplacement 2 | Effacement | Données compressées | Verdict |
| --- | --- | --- | --- | --- | --- |
| HEIC simple | Oui. Une image, 8 bits, sRGB, orientation 6. | Les deux lecteurs concordent : `stars:4`, puis `stars:2`. | Non fait. Le fichier reste `stars:2`. | L'item `hvc1` principal reste 61 octets, empreinte `88dcf2dd367cc832`. Aucun item auxiliaire. | Refusée |
| HDR ou carte de gain | Non. `AddAuxiliaryDataInfo` ne donne pas de carte. Trois essais ensuite, PQ 16, HLG 16, PQ flottant : profondeur annoncée 10, carte `notReported`. Fichiers retirés. | Non tentée : la classe n'existe pas. | Non tenté. | Non comparées. | Refusée |
| Au-delà de 8 bits | Oui, sous la forme annoncée. La demande 16 bits est écrite comme 10 bits, propriété ImageIO et `hvcC`. Ce n'est pas un fichier 16 bits. Pas de carte de gain. | Les deux lecteurs concordent : `stars:4`, puis `stars:2`. | Non fait. Le fichier reste `stars:2`. | L'item `hvc1` reste 63 octets, empreinte `fe90f3154c4fae82`. | Refusée |
| Plusieurs images | Oui. ImageIO en voit 2. Les deux bitmaps fabriqués sont le même aplat, donc les deux items ont la même empreinte entre eux. | Les deux lecteurs concordent : `stars:4`, puis `stars:2`. | Non fait. Le fichier reste `stars:2`. | Les deux items `hvc1` gardent leur empreinte. Les références `cdsc` changent. | Refusée |
| HEIF d'encodeur | Non. `CGImageDestination` ne crée pas `public.heif`. Rien n'est téléchargé. | Non tentée. | Non tenté. | Non comparées. | Refusée |

## Portée

La conservation des payloads compressés `hvc1` a été observée sur ces spécimens, pour la pose 4 puis le remplacement par 2. Cela ne valide aucune classe complète. Les pixels décodés identiques sont notés et ne suffisent pas. La taille du fichier, plus grande ou plus petite, ne dit pas que des images ont été perdues, ni qu'elles sont sûrement préservées.

L'effacement par `kCFNull` échoue dans `CGImageMetadataSetValueWithPath`, pour cette méthode. Le fichier reste à 2, relu par les deux lecteurs. Ce n'est pas une preuve qu'aucun effacement n'est possible. Aucune autre méthode n'a été essayée dans ce premier passage. La section « Poursuite bornée » reprend la question ensuite.

Un ajout de XMP peut déplacer des offsets. Ne pas déplacer `mdat` n'est pas une exigence du produit. Les observations se séparent ainsi.

**Disposition et offsets.** Le HEIC simple passe de 2 672 à 2 749 octets. `MediaDataOffset` passe de 572 à 560, `MediaDataSize` de 2 100 à 2 189. Le fichier annoncé 10 bits suit le même déplacement. Le fichier à deux images passe de 4 930 à 2 858 octets. Ces chiffres décrivent la disposition. Ils ne concluent pas sur les images.

**Marques de compatibilité.** ExifTool relève, après la pose, la disparition de `MiHB`, `MiPr` et `miaf`. `heic` et `mif1` restent sur le simple ; `heix` et `mif1` sur le fichier annoncé 10 bits. Le fichier relu confirme la marque majeure HEIC et les marques `heic, mif1`. Cette perte de marques est une limite du protocole étudié.

**Références entre images.** Avant, les `cdsc` sont `2→1`, `3→1`, `5→4`, `6→4`. Après, elles sont `2→1`, `2→4`, `3→1`, `3→4`. Le second item n'a pas de rôle nommé. La réorganisation est observée. Le rôle reste non vérifié.

**Métadonnées photographiques.** Le mot-clé `essai-mot`, la légende `legende-fixe`, `PersonInImage` Thomas et l'orientation restent dans les lectures. Aucune perte effective de ces champs n'est démontrée. Aucun champ Microsoft ni ACDSee n'apparaît dans ces lectures. La région MWG est signalée non vérifiable par le lecteur de l'application, limite déjà connue du HEIC. Ce signal ne démontre pas que la région a été effacée.

Les limites qui maintiennent le refus sont celles du protocole étudié : marques modifiées, rôle non vérifié, effacement non abouti dans cette méthode, région MWG non vérifiable. S'y ajoutent les classes non produites et la demande 16 bits écrite comme une annonce 10 bits. Aucun payload auxiliaire de carte de gain n'a été comparé.

## Inconnues laissées

L'effacement n'a pas abouti dans cette méthode, pour ce premier passage. Les trois voies suivantes sont dans « Poursuite bornée ». Les cartes de gain et le HEIF d'encodeur n'ont pas été produits. La profondeur demandée à 16 bits n'a pas été obtenue. Les payloads auxiliaires d'une carte de gain n'ont pas été comparés.

## Prochaine étape, non engagée

T007 n'accepte aucune classe. T008 demande alors de ne pas copier de HEIC pour continuer. Les copies réelles, la file de la 022 et un amendement de la constitution restent fermés.

## Poursuite bornée, trois voies

Cyril a autorisé, le 2026-12-04, une suite synthétique seulement, pour l'effacement et la conservation du conteneur. Trois voies, puis ce bilan. Pas de quatrième. Le prototype reste `Tests/CullingMediaTests/HEICWriteProbeTests.swift`, hors de `Sources`. Constitution et droits inchangés, mêmes empreintes que ci-dessus. `RatingFileWrite.ecrire` rend encore `failed:formatRefused`.

Commande : `CULLING_HEIC_WRITE_PROBE=1 swift test --filter HEICWriteProbeTests`. Journal `/tmp/culling-023-voies.log`. Lancement par un processus détaché, sortie vers ce fichier, délai maximal 150 s. Statut 0. Compilation comprise, environ 13,5 s. Le test lui-même : 10,201 s, 1 test, 0 échec. Dossier neuf : `/var/folders/wt/dqc0m76d71n8nf83b2yh2mxm0000gn/T/culling-023-heic-probe-6F3349CC-98BC-4A9B-9F70-F768B98552C2`, compte rendu `compte-rendu.txt`. L'ancien dossier `/tmp/culling-023-heic-probe` n'est pas supprimé. Pas de passe complète.

Les trois voies viennent des en-têtes ImageIO déjà présents.

- `balise-nulle` : `CGImageMetadataTagCreate` avec `kCFNull`, puis `CGImageMetadataSetTagWithPath`, puis `CGImageDestinationCopyImageSource` et `kCGImageDestinationMergeMetadata` vrai. La pose et le remplacement restent `CGImageMetadataSetValueWithPath`.
- `retrait-remplacement` : copie des métadonnées, `CGImageMetadataRemoveTagWithPath` pour l'effacement, puis `CopyImageSource` avec fusion fausse, donc remplacement du paquet EXIF, IPTC et XMP.
- `xmp-en-place` : un seul `xpacket`, édition de `xmp:Rating` en gardant la longueur par la marge d'espaces. Plusieurs paquets, absence de `xpacket`, ou longueur qui changerait : refus, sans réécrire `iloc`.

`SetValueWithPath` avec `kCFNull` n'est pas rejoué. Les chiffres du premier essai restent ceux de la section précédente.

Les images du conteneur à deux images sont distinctes (aplats 0,15 et 0,85). Les empreintes ci-dessous sont les SHA-256 complets des payloads compressés. Les liens `cdsc` sont les empreintes des images visées. Un déplacement d'offset est relevé à part. Les fragments de marques dans le diff JSON d'ExifTool restent un découpage d'affichage ; les marques citées ici viennent de la boîte `ftyp`.

La région MWG est lue dans les octets du fichier et par ExifTool. Le lecteur de l'application signale toujours `app-mwg=non-exposé`. Camille, Thomas, `essai-mot` et `legende-fixe` sont présents avant et après chaque écriture qui a eu lieu. Cette présence est vérifiée. Le signal de l'application ne dit pas que la région a disparu.

### HEIC simple

Produit. Payload `hvc1` image principale, 61 octets, `120359bc7c9d29e904e84eeafb17945fb26ccf8d7acc08560161b711f4611bfa`. Profondeur `bits(8)`, `hvcC [8]`, orientation `tag(6)` et `irot 3`, `nclx 2/2/6`, profil sRGB. Marques avant : majeure `heic`, compatibles `mif1, MiPr, miaf, MiHB, heic`.

`balise-nulle` : 4 puis 2, les deux lecteurs concordent. L'effacement est refusé avant toute écriture (`TagCreate` ou `SetTagWithPath` rend faux). Le fichier reste `stars:2`. Payload identique. Marques après : `heic` et `heic, mif1`. `MediaDataOffset` 572 → 560, `MediaDataSize` 2100 → 2189.

`retrait-remplacement` : 4, puis 2, puis absence. Les deux lecteurs concordent. Jamais 0 ni −1. Payload identique. Mêmes pertes de marques. ExifTool voit en plus `IFD0:ImageDescription=legende-fixe`, `TileWidth=32`, `TileLength=24`. La légende était déjà dans le XMP. Ces trois champs EXIF sont nouveaux. Offsets déplacés.

`xmp-en-place` : refus « aucun xpacket ». ImageIO n'a pas laissé le `xpacket` de fabrication. Le fichier reste à 2672 octets, note absente. Aucune édition.

Refusée sur les trois voies.

### Au-delà de 8 bits

Produit comme annonce à 10 bits. Demande 16 bits. Payload 63 octets, `d30693be4db41490cb6027b905fb2f4125cdadab5a29852c0562338e433128f4`. `bits(10)`, `hvcC [10]`, orientation `tag(1)`, `irot 0`, `nclx 2/2/6`. Marques avant : majeure `heix`, compatibles `mif1, MiPr, MiHA, miaf, heix`. Après les deux voies ImageIO : `heix, mif1`. Même schéma que le HEIC simple : `balise-nulle` s'arrête à `stars:2`, `retrait-remplacement` obtient l'absence et ajoute les trois champs IFD0, `xmp-en-place` ne trouve pas de `xpacket`. Refusée. Ce n'est pas une profondeur 16 bits.

### Plusieurs images

Produit. Deux payloads distincts, 61 octets chacun. Principale `b1703f2dee9c410dbe460da00fbc0d3a619cba3fbf0bb004a725416f1aa312b7`. Secondaire `77c6bfe469322d6cbb913abcbf222d5b598c5f24ea2f3e0f83e3198b069ca1e5`. ImageIO en voit 2. Les deux empreintes restent après chaque écriture ImageIO. Les cibles `cdsc` restent ces deux empreintes, chacune deux fois. `secondaires=1`. La taille passe de 4930 octets à 2858, 2908 ou 2819 selon l'étape, et `MediaDataSize` de 4200 vers 2250–2300 : le contenu des deux images est toujours là. Marques avant `mif1, miaf, MiHB, heic`, après `heic, mif1`. Effacement : `balise-nulle` reste à `stars:2` ; `retrait-remplacement` obtient l'absence des deux côtés et ajoute les trois champs IFD0 ; `xmp-en-place` ne trouve pas de `xpacket`. Refusée.

### Carte de gain et HEIF

Carte de gain non produite. Les trois essais déjà bornés (`pq-16`, `hlg-16`, `pq-float`) annoncent `bits(10)` et `gain notReported`. Aucune écriture. HEIF : `public.heif` reste refusé par `CGImageDestination`. Rien n'est téléchargé. Ces deux classes ne sont pas validées.

### Bilan

| Voie | Pose 4 et remplacement 2 | Effacement | Payloads et liens | Limite qui refuse |
| --- | --- | --- | --- | --- |
| balise-nulle | Les deux lecteurs concordent, sur les trois classes produites | Refusé par l'API avant écriture. Reste `stars:2` | Payloads identiques, liens `cdsc` identiques, profondeur, orientation et couleur identiques | Marques de compatibilité perdues. Effacement absent |
| retrait-remplacement | Les deux lecteurs concordent | Absence réelle, les deux lecteurs, jamais 0 ni −1 | Payloads identiques, y compris les deux images distinctes. Liens `cdsc` identiques. Marqueurs XMP et Camille conservés | Marques perdues. Trois champs IFD0 ajoutés. Offsets déplacés |
| xmp-en-place | Non exécutée | Non exécutée | Fichier inchangé | Le conteneur fabriqué par ImageIO n'a pas de `xpacket`. Le prototype refuse ce format |

Aucune classe n'est acceptée. L'effacement est obtenu sur les synthétiques par `retrait-remplacement` seulement. Cette voie ne remplit pas le contrat de conservation : les marques de compatibilité changent, et des champs EXIF apparaissent. `xmp-en-place` n'a pas pu être appliquée. Les cartes de gain et le HEIF restent non produits. L'annonce à 10 bits ne devient pas une classe 16 bits.

Suivi : jalon synthétique terminé, aucune classe acceptée, fonction HEIC non livrée, chantier ouvert pour une reprise. T008 à T011 restent non exécutées et ne sont pas cochées. Aucune copie réelle. Aucune intégration.

## Reprise bornée, voie item-xmp

Cyril a autorisé, le 2026-12-04, une seule voie nouvelle, sur HEIC synthétiques seulement : reconnaître l'item XMP unique du conteneur et n'éditer que lui, longueur conservée par la marge existante. Les sections précédentes restent telles quelles. Le prototype est toujours `Tests/CullingMediaTests/HEICWriteProbeTests.swift`, hors de `Sources`. Il ne contient plus que cette voie. Les trois voies du premier passage sont dans le commit 5f670ac.

**Voie.** Parcours des boîtes `meta`, `iinf`, `iloc`. L'item doit être l'unique `infe` de type `mime` et de contenu `application/rdf+xml`, sans item `xml `, avec `iloc` en méthode 0, une seule étendue, sans chevauchement avec un autre item. Le paquet doit commencer par `<x:xmpmeta`, finir par `</x:xmpmeta>` suivi d'espaces, n'avoir qu'un `rdf:Description`, et soit aucune note, soit une seule balise `<xmp:Rating>` d'un chiffre. Remplacer : un octet. Poser : la balise (et `xmlns:xmp` si absent) prises sur les espaces qui suivent `</x:xmpmeta>`. Effacer : balise retirée, mêmes octets rendus en espaces. Tout autre cas refuse le fichier, sans l'écrire. Le prototype compare ensuite les octets hors de l'item avec ceux d'avant. Pas de réécriture de `iloc`, pas de `CopyImageSource`, pas de conversion SDR, pas de réencodage, pas de sidecar. L'application n'est pas modifiée.

**Lancement.** `CULLING_HEIC_WRITE_PROBE=1 swift test --filter HEICWriteProbeTests`, une seule fois, par un processus détaché, journal `/tmp/culling-023-item-xmp.log`, délai maximal 240 s. Fini en moins de 6 s : 1 test, 0 échec, 2,557 s pour le test. Aucun arrêt n'a été nécessaire. Dossier neuf : `/var/folders/wt/dqc0m76d71n8nf83b2yh2mxm0000gn/T/culling-023-heic-probe-FC90741B-5ED7-4BF1-9EFD-70622BD8B024`, compte rendu `compte-rendu.txt`. `/tmp/culling-023-heic-probe` et les deux dossiers du passage précédent ne sont pas supprimés. Pas de passe complète. Constitution et droits inchangés (mêmes SHA-256 que plus haut). `git status` : seul le fichier de test est modifié. `RatingFileWrite.ecrire` rend toujours `failed:formatRefused`.

**Ce que les octets montrent.** L'item XMP écrit par ImageIO est un `infe` `mime` `application/rdf+xml` de 2 003 octets, sans `xpacket`. Il finit par `</x:xmpmeta>` et un seul `\n`. La marge de 512 espaces mise dans le paquet de fabrication n'est pas conservée : ImageIO reconstruit le paquet. Il n'y a aucune note et aucun octet de marge. Le conteneur à deux images porte un item XMP par image, donc deux.

| Classe | Item XMP | Résultat de la pose 4 | Fichier | Verdict |
| --- | --- | --- | --- | --- |
| HEIC simple | Un seul, reconnu | Refus : marge de 0 octet, 67 requis (balise de 26 octets, déclaration `xmlns:xmp` de 41). Pas de réécriture `iloc` | Octets identiques à l'original (`cmp`), 2 672 octets | Refusée |
| Au-delà de 8 bits (annonce 10 bits, `heix`) | Un seul, reconnu | Refus : 0 octet, 67 requis | Octets identiques, 2 676 octets | Refusée |
| Deux images distinctes | Deux items | Refus : l'item n'est pas unique | Octets identiques, 4 930 octets | Refusée |

Pour les trois, la suite de la séquence n'est pas exécutée : le remplacement par 2 et l'effacement n'ont pas eu lieu. Il n'y a donc pas de nouvelle lecture d'effacement. Les deux lecteurs, application et ExifTool 13.36, lisent « absent » avant et après, et concordent. Ce n'est pas une lecture d'une note posée.

**Ce qui est vérifié, malgré l'absence d'écriture.** SHA-256 complets des payloads, inchangés : simple `120359bc7c9d29e904e84eeafb17945fb26ccf8d7acc08560161b711f4611bfa` ; au-delà de 8 bits `d30693be4db41490cb6027b905fb2f4125cdadab5a29852c0562338e433128f4` ; deux images `b1703f2dee9c410dbe460da00fbc0d3a619cba3fbf0bb004a725416f1aa312b7` et `77c6bfe469322d6cbb913abcbf222d5b598c5f24ea2f3e0f83e3198b069ca1e5`. Liens `cdsc` identiques. Marques `ftyp` inchangées : `heic` avec `mif1, MiPr, miaf, MiHB, heic`, `heix` avec `mif1, MiPr, MiHA, miaf, heix`, et `heic` avec `mif1, miaf, MiHB, heic`. Profondeur 8, 10 et 8, orientation (6, 1, 1), couleur `nclx 2/2/6` et profil sRGB inchangées. Camille, Thomas, `essai-mot` et `legende-fixe` sont présents dans les octets et dans la lecture ExifTool. Le XMP hors note a l'empreinte `e926192650bffa905e344b3083d2dda19b2fc5784db9fca184e19be42a024a07` sur le simple et l'annonce 10 bits ; elle n'est pas calculable pour le fichier à deux items. Ces constats décrivent des fichiers laissés intacts. Ils ne valident aucune écriture.

**Ce que cette reprise ne prouve pas.** Les chemins de remplacement et d'effacement du code d'édition n'ont pas tourné sur un fichier. Ils ne sont pas validés. La voie n'a pas été essayée sur un fichier qui aurait déjà une marge ou une note.

**Bilan.** L'item XMP unique est reconnu et son édition en place est refusée, avec ces fichiers, faute de marge dans l'item pour une pose sans déplacer d'octets. Sans réécriture de `iloc`, la pose sur les spécimens d'ImageIO n'est pas possible par cette voie. Le conteneur à deux images est refusé pour deux items XMP. Aucune classe n'est acceptée. La carte de gain et le HEIF d'encodeur n'ont pas été rejoués et restent non validés. L'annonce à 10 bits ne devient pas une classe 16 bits.

Statut : fonction HEIC toujours non livrée, chantier ouvert. T008 à T011 ne sont pas cochées. Aucune copie réelle. Aucune intégration. Arrêt ici : aucune copie réelle sans nouvelle instruction de Cyril.

## Reprise sur spécimens portant déjà une note

Cyril a autorisé, le 2026-12-04, une suite sur HEIC synthétiques portant déjà une note : remplacement puis effacement, avec les deux lecteurs et les contrôles de préservation, plus un cas particulier à marge connue, présenté comme tel. Aucun original, aucune intégration, aucun commit. Les sections précédentes sont conservées. Même prototype, même voie `item-xmp`, hors de `Sources`. Constitution et droits inchangés (mêmes SHA-256). `RatingFileWrite.ecrire` rend toujours `failed:formatRefused`. Seul le fichier de test et les documents sont modifiés.

**Spécimens.** Les trois classes précédentes, fabriquées par ImageIO avec `<xmp:Rating>3</xmp:Rating>` dans le XMP de fabrication. ImageIO le réécrit sous la même forme (élément, `xmlns:xmp` déclaré), sans `xpacket` ni marge. Un essai préalable jetable, hors du dépôt, l'a vérifié. Départ lu à 3 par les deux lecteurs, pour les trois.

**Lancement.** `CULLING_HEIC_WRITE_PROBE=1 swift test --filter HEICWriteProbeTests`, une fois, processus détaché, journal `/tmp/culling-023-note-depart.log`, délai maximal 240 s, statut 0, 1 test, 0 échec, 3,163 s. Dossier neuf : `/var/folders/wt/dqc0m76d71n8nf83b2yh2mxm0000gn/T/culling-023-heic-probe-F6FCD24F-012D-4F92-87D7-2C0545AF8CCE`. Les anciens dossiers ne sont pas supprimés. Pas de passe complète. Aucun sidecar.

| Classe | Départ | Remplacement 2 | Effacement | Cas particulier : pose 4 | Verdict du spécimen |
| --- | --- | --- | --- | --- | --- |
| HEIC simple, 2 761 octets | 3, deux lecteurs | 2, deux lecteurs concordent | absence, deux lecteurs concordent, jamais 0 ni −1 | 4, deux lecteurs concordent | remplacement et effacement conformes |
| Au-delà de 8 bits (10 bits annoncé, `heix`), 2 765 octets | 3 | 2 | absence | 4 | remplacement et effacement conformes |
| Deux images distinctes | 3, 3 | refus : deux items XMP | non atteint | non atteint | non conforme, fichier identique, relu à 3 |

**Contrôles pour le simple et l'annonce 10 bits, après chaque étape.** Longueur du fichier conservée. Octets hors de l'item XMP identiques à l'original (669 et 673 octets, comparés par le prototype). Payloads `hvc1` identiques, mêmes SHA-256 complets que plus haut (`120359bc…1bfa`, `d30693be…28f4`). Liens `cdsc`, marques `ftyp` (`heic` avec `mif1, MiPr, miaf, MiHB, heic` ; `heix` avec `mif1, MiPr, MiHA, miaf, heix`), profondeur (8 ; 10), orientation (6 ; 1), couleur (`nclx 2/2/6`, sRGB), mots-clés et personnes inchangés. Camille, Thomas, `essai-mot` et `legende-fixe` présents dans les octets et dans la lecture ExifTool à chaque étape. Empreinte du XMP hors note identique (`e926192650bffa90…4a07`, mise en forme et déclaration `xmlns:xmp` neutralisées). Aucun champ IFD0 ajouté, ce qui distingue cette voie de `retrait-remplacement`. Recoupement hors test : ExifTool lit `Rating 4` sur les copies finales, et les octets qui diffèrent de l'original sont tous dans l'item.

**Limite à lire avec le cas particulier.** L'effacement retire la balise et rend ses 26 octets en espaces après `</x:xmpmeta>`. La pose 4 qui suit tient exactement dans cette marge. Elle replace la note en fin de description : l'ordre des éléments XMP change et 1 295 octets de l'item diffèrent de l'original, tous dans l'item, sans effet sur l'empreinte du XMP hors note. Ce cas n'existe que parce qu'un effacement vient d'avoir lieu sur ce fichier. Il ne dit rien d'un fichier sans note et sans marge, refusé au passage précédent.

**Ce que ces résultats ne prouvent pas.** Un seul fichier par classe, fabriqué par ImageIO, avec un XMP indenté et une seule description. Aucun fichier d'appareil, aucune carte de gain, aucun HEIF d'encodeur. Les deux lecteurs concordent, mais l'application n'a lu qu'avec son lecteur actuel et ExifTool n'est pas livré. Aucun autre lecteur (digiKam, Photos, `libheif`) n'a été essayé. Une écriture dont la longueur reste fixe est permise ici seulement parce que la note existe déjà, ou vient d'être effacée. Aucune classe n'est acceptée : le contrat exige la pose, et la pose sans marge reste refusée.

### Ce qu'exigerait une écriture sans marge (non implémenté, non essayé)

Poser une note dans un fichier sans note et sans marge change la longueur de l'item XMP, ou crée l'item. Dans ces spécimens, `iloc` donne le décalage absolu et la longueur de chaque item. La disposition observée dans `mdat` est Exif, puis XMP, puis `hvc1`.

1. **Agrandir l'item en place.** Il faut décaler tout ce qui le suit de Δ octets. Chaque `iloc` d'item situé après lui change de décalage, et la taille de `mdat` augmente de Δ. Si une valeur ne tient plus dans sa largeur de champ, `iloc` change de taille, donc `meta` aussi, et tous les décalages absolus bougent encore, ce qui se résout par itération. Il faut aussi mettre à jour tout autre pointeur absolu : tables d'échantillons d'une séquence d'images, extensions `idat` (méthode 1), étendues de longueur 0 (« jusqu'à la fin »).
2. **Déplacer l'item en fin de `mdat`.** Si `mdat` est le dernier cadre, il suffit de lui ajouter le nouveau paquet, de changer la taille de `mdat`, le décalage et la longueur de l'item XMP dans `iloc`, et d'écraser l'ancien paquet. Ce sont des champs de largeur fixe : rien d'autre ne bouge. Cela dépend de la disposition (`mdat` en dernier, un seul `mdat`, étendue unique, méthode 0, champs assez larges) et refuse tout le reste. C'est le moins cher des deux, mais aucun de ces fichiers ne le garantit. Rien n'établit non plus que les lecteurs tolèrent des octets orphelins ou une étendue éloignée.
3. **Fichier sans item XMP.** Il faut créer l'`infe`, incrémenter `iinf`, ajouter l'entrée `iloc` et une référence `cdsc` vers l'image principale dans `iref`. Ces boîtes grandissent, donc `meta` aussi, et on retombe sur le cas 1. C'est la voie la plus chère. Je n'ai inspecté aucun fichier d'appareil et ne sais pas combien en ont déjà un item XMP.
4. **Retrouver les marques perdues.** Si l'on revenait à `CopyImageSource` pour l'écriture, restaurer `MiHB`, `MiPr` et `miaf` change `ftyp` de taille et décale encore tous les décalages. Il faudrait aussi supprimer les trois champs IFD0 ajoutés.

**Coût.** Une écriture d'octets de conteneur à ses propres tests (lecture et réécriture de `meta`, décalages, vérification de chaque payload par empreinte avant et après, refus à la moindre forme inconnue). Le prototype lit déjà `iinf`, `iloc` et `iref`, et compare déjà les empreintes : le contrôle d'intégrité existe. Le plus lourd est la diversité de fichiers : sans copies de fichiers d'appareil (grilles de tuiles, cartes de gain, groupes d'entités, séquences), la preuve reste limitée à ce qu'ImageIO fabrique. Cela passe par T008 à T011, donc par une autorisation explicite de copies. Estimation, sans mesure : une petite slice de quelques tâches pour la variante 2 sur spécimens synthétiques, nettement plus pour la variante 1 ou 3 avec des fichiers réels. Une erreur de décalage corrompt l'image sans message. Le contrôle des empreintes doit donc être obligatoire à chaque écriture, pas seulement en test.

### Bilan de la reprise

Pour des HEIC synthétiques qui portent déjà une note, la voie `item-xmp` remplace et efface la note en laissant les payloads, les marques `ftyp`, les liens, la profondeur, l'orientation, la couleur et le XMP hors note identiques, avec concordance des deux lecteurs. La pose reste impossible sans marge, et refusée. Le conteneur à deux images reste refusé. Aucune classe n'est acceptée. Fonction HEIC toujours non livrée, chantier ouvert. T008 à T011 ne sont pas cochées. Aucune copie réelle sans nouvelle instruction de Cyril.

## Inspection de copies réelles, lecture structurelle

**Autorisation et écart.** Cyril a désigné, le 2026-12-04, trois dossiers de sa photothèque et autorisé la copie d'images, en précisant de ne rien modifier dans ces dossiers. Choix retenus : copies faites par l'assistant dans un dossier temporaire neuf, 3 à 5 fichiers, lecture structurelle seule, constats sans nom, chemin, mot-clé, personne ni lieu, suppression à la fin. C'est un écart avec T008 (« ne pas copier de HEIC pour continuer »). Il est décidé par Cyril. T008 à T011 ne sont pas cochées : aucune classe n'est acceptée, ces copies n'ont servi qu'à regarder.

**Procédure.** Un des trois dossiers ne contenait aucun HEIC. Dans les deux autres, 175 et 1 060 fichiers `.heic`. Cinq fichiers ont été choisis par rang de taille (le plus petit, le médian et le plus grand du premier, le médian et le plus grand du second). Ce n'est pas un tirage au hasard. Copie par `cp`, SHA-256 de chaque copie égal à celui de l'original. Date de modification et taille des originaux comparées avant, puis à la fin : inchangées, pour les cinq. Aucune écriture dans les copies. ExifTool 13.36 n'a servi qu'en lecture. Aucune écriture, aucun `swift test`, aucune application. Les cinq copies, le dossier temporaire et la table des chemins sont supprimés. Aucun nom ni chemin n'est consigné. Les originaux n'ont pas été ouverts autrement que pour la copie et les contrôles.

**Constats communs à A, B, C et D.** `ftyp` suivi de `meta` puis d'un seul `mdat`, dernier cadre du fichier, avec en-tête de 16 octets (taille sur 64 bits). Pas de `moov`. `iloc` en version 1, décalages et longueurs sur 4 octets, base 0, une seule étendue par item, méthode 0 pour les images et méthode 1 (`idat`) pour les descripteurs de grille. Les items Exif et XMP sont placés avant les images `hvc1` dans `mdat`.

| Fichier | Nature | Items XMP | Forme du XMP | Note présente |
| --- | --- | --- | --- | --- |
| A | `heic`, `mif1`. Grille de 42 tuiles `hvc1`, 45 items | un seul | `xpacket`, environ 2 425 octets de blanc avant `xpacket end`, 7 `rdf:Description` | oui : `xmp:Rating`, champ Microsoft et champ ACDSee |
| B | `mif1, MiPr, miaf, MiHB, heic`. 2 grilles, 86 `hvc1`, 92 items, vignettes (`thmb`) | deux | `xpacket`, environ 2 049 octets de blanc chacun | non |
| C | `mif1, MiHB, MiHE, MiPr, miaf, heic, tmap`. Carte de gain (`tmap`, `auxl`, groupe `altr`), 66 items | un seul, 445 octets | ni `xpacket`, ni marge, `xmlns:xmp` absent, espace de noms de carte de gain seulement | non |
| D | mêmes marques que C, 67 items | deux : 445 octets et environ 7 000 octets | ni `xpacket`, ni marge | non |
| E | JPEG sous extension `.heic` (octets `FF D8 FF E0`, `JFIF`) | sans objet | sans objet | sans objet |

**Ce que cela apprend, avec la prudence due à cinq fichiers.**
1. L'absence de marge n'est pas propre à ImageIO. C et D, qui ont les marques et la carte de gain d'un fichier d'appareil, n'en ont pas, et leur XMP ne déclare même pas `xmp`. La première note y demande 67 octets à créer (balise de 26 octets et déclaration de 41).
2. A et B ont une marge large dans un `xpacket`. Une voie en place qui lit le `xpacket` y poserait une note sans déplacer d'octet. C'est la voie `xmp-en-place` du premier passage, qui ne s'appliquait pas aux spécimens d'ImageIO parce qu'ils n'ont pas de `xpacket`. Non essayée en écriture sur ces fichiers.
3. La voie `item-xmp` actuelle les refuserait tous : A (paquet dans un `xpacket`, 7 descriptions, trois champs de note à tenir concordants), B et D (deux items XMP), C (pas de marge).
4. Deux fichiers sur quatre ont deux items XMP. La règle « item unique » en écarterait la moitié. À quelle image chacun est rattaché n'est pas établi ici. Aucune conclusion sur la règle.
5. La disposition de C et de D (`mdat` dernier cadre, un seul `mdat`, décalages sur 4 octets, étendue unique, méthode 0) est compatible avec la variante qui déplace l'item en fin de `mdat`. Cette variante ne déplace aucun autre item, donc ni la carte de gain, ni les 60 tuiles. Elle n'a pas été essayée. Rien n'établit que les lecteurs tolèrent les octets orphelins. Pour A et B, elle ne serait pas nécessaire.
6. Une vraie carte de gain existe dans C et D. ImageIO n'en produisait pas. La classe « HDR ou carte de gain » est donc à contrôler sur des copies, pas sur des spécimens.
7. E rappelle que l'extension ne garantit pas le contenu. Comment l'application distingue un JPEG nommé `.heic` n'a pas été examiné.

**Limites.** Cinq fichiers choisis par rang de taille, dans deux dossiers. Aucun tirage au hasard, aucune statistique sur la photothèque. Aucune écriture n'a été essayée sur du réel. Aucune carte de gain réelle n'a été comparée. Aucun HEIF d'encodeur. Aucune des quatre classes n'est acceptée. Fonction HEIC toujours non livrée, chantier ouvert.


## Écriture sur copies réelles temporaires, A et B

**Autorisation.** Cyril a autorisé, le 2026-12-04, de recréer des copies temporaires de A et de B et d'écrire uniquement sur elles. Les originaux restent strictement intacts. C et D restent hors écriture. Aucun nom, chemin, mot-clé, personne ou lieu n'est consigné ici : seulement des structures, des comptes et des empreintes.

**Procédure.** Copies faites par l'assistant dans un dossier temporaire neuf, avec un témoin intact de chaque copie. Le test `HEICRealCopyProbeTests` (opt-in `CULLING_HEIC_REAL_COPIES=<dossier>`, refusé hors d'un dossier temporaire `culling-023-real-copies-*`) lit le conteneur, établit le rattachement des items XMP, édite uniquement l'item XMP choisi et réécrit la copie. Après chaque opération : lecteur de l'application et ExifTool 13.36 (lecture seule), tous les octets hors de l'item édité comparés au témoin, empreinte de chaque item hors XMP et de `idat`, relevé ExifTool hors note, mots-clés et personnes du lecteur de l'application, sémantique du XMP hors note. Un processus détaché, délai maximal 240 s. Après les essais : SHA-256 des deux originaux et des deux témoins égaux au SHA-256 relevé avant les copies, taille et date des originaux inchangées, aucun fichier `.xmp` annexe, rien de modifié dans `Sources`, `.specify`, `Config` ni `specs/012-large-library-performance`.

**Voie.** Un éditeur de paquet `xpacket` qui lit le XML au niveau des octets : espaces de noms résolus par l'URI (préfixe quelconque, espace par défaut, barre finale tolérée), rôle de chaque champ (`xmp:Rating`, champ Microsoft en pourcentage, champ ACDSee), longueur du paquet conservée par la marge qui précède la balise `xpacket end`. Il refuse les champs divergents, la note en attribut, un espace de noms inconnu, un champ en double et `RatingPercent`. Trois formes réelles ont dû être acceptées : balise de fin entre apostrophes, saut de ligne entre la marge et la balise, un octet nul après la balise. L'effacement retire tous les champs. L'attribution ne recrée pas les champs Microsoft et ACDSee absents. Autocontrôle de chaque sortie : XML bien formé, mêmes champs attendus, même sémantique hors note.

### A

Un seul item XMP (4 315 octets, 7 `rdf:Description`), rattaché par `cdsc` à la grille principale. Départ : lecteur de l'application et ExifTool lisent 3 étoiles, avec les trois champs présents et concordants (xmp 3, Microsoft 50, ACDSee 3).

Variantes fabriquées en mémoire à partir du XMP de A, rien d'écrit. Trois acceptées, cinq refusées, toutes conformes à l'attendu :
- préfixe `xmp` renommé, URI Microsoft avec barre finale, `xmp` en espace par défaut : succès pour 5, effacement, 4, effacement ;
- champs divergents, note en attribut, espace ACDSee inconnu, champ `xmp` en double, `RatingPercent` à la place du champ Microsoft : refus avec la raison.

Séquence écrite sur la copie, six opérations : remplacement 1, remplacement 5, effacement, attribution 4, remplacement 2, effacement final.
- Remplacements : les trois champs passent ensemble à 1 / 1 / 1 puis 5 / 99 / 5 puis 2 / 25 / 2 (xmp / Microsoft / ACDSee), lus à l'identique par les deux lecteurs.
- Effacements : absence lue par les deux lecteurs, jamais 0 ni −1, trois champs retirés.
- Attribution après effacement : seul `xmp:Rating` est recréé (4). Microsoft et ACDSee restent absents, la règle de la voie JPEG.
- Pour les six opérations : longueur du fichier conservée, les 405 306 octets hors de l'item XMP identiques au témoin, les 45 items hors XMP et `idat` identiques (empreinte globale constante, aucun item non résolu), relevé ExifTool hors note identique (184 champs, même empreinte), sémantique XMP hors note identique (16 propriétés). Au final, 1 585 octets diffèrent du témoin, tous dans l'item XMP. 58 contrôles « oui », 0 « NON ».

**Classement de A, rectifié le 2026-12-04 : NON CONFORME pour la synchronisation des notes.** A porte aussi dans son Exif les champs `Rating` et `RatingPercent` de l'IFD0, à 3 et 50. La voie n'écrit que le XMP. Ils sont restés à 3 et 50 pendant toute la séquence, donc après chaque remplacement et chaque effacement l'Exif contredit le XMP : à la fin de la séquence le XMP est absent et l'Exif dit encore 3 étoiles. Les deux lecteurs retenus lisent le XMP, ce qui masque l'écart. Un lecteur qui préfère l'Exif lirait l'ancienne note. Ce constat est distinct des contrôles de conservation, qui eux ont réussi : longueur du fichier, octets hors de l'item XMP, items compressés, métadonnées ExifTool hors note, sémantique du XMP hors note. Ces contrôles prouvent que rien d'autre n'a bougé. Ils ne prouvent pas que les notes sont synchronisées. La phrase « conformes » du verdict de A ne vaut donc que pour le XMP et pour la conservation, et pas pour la synchronisation. Les écrire n'a pas été essayé sur A : cela demandait de modifier un autre item, hors du périmètre autorisé alors. L'étude de cette synchronisation est faite sur des spécimens synthétiques, voir la section suivante.

### B

Rattachement établi par les références `cdsc` : item XMP de 4 704 octets → grille principale (`pitm`) ; item XMP de 2 802 octets → seconde grille. Chaque XMP vise une seule image, aucune image n'a deux XMP, une seule vise l'image principale : sans ambiguïté de graphe. La seconde image est visible, mais aucun rôle ne la nomme (ni vue alternative, ni carte de gain, ni vignette). **C'est une question ouverte, pas une réponse :** le graphe ne dit pas si sa note doit suivre celle de l'image principale. La note n'y est pas écrite et son item est laissé intact.

Départ : aucune note. Trois opérations sur l'item XMP de l'image principale : attribution 4, remplacement 2, effacement. Les deux lecteurs lisent 4, puis 2, puis l'absence. L'autre item XMP, les 91 items hors XMP et `idat`, et tous les octets hors de l'item édité sont identiques au témoin. 32 contrôles « oui », 0 « NON ».

Une première tentative sur B a été refusée avant tout octet écrit : l'item XMP finit par un octet nul après `xpacket end`, forme que l'éditeur ne connaissait pas. Elle a été ajoutée à l'éditeur, puis B a été rejouée.

### Vérifications impossibles ou non faites

- **Seconde image de B** : le lecteur de l'application ne lit que l'image d'indice 0, et ExifTool n'a ouvert aucun champ de note pour la seconde image, puisqu'aucune n'a été écrite. Que ces lecteurs rendent la note de la seconde image n'a pas pu être vérifié. L'ordre « première image = image principale » n'est pas garanti par le conteneur : ici, `pitm` le confirme.
- **Pixels** : aucune image décodée avant ni après. L'identité des octets compressés (tous les octets hors de l'item XMP, plus l'empreinte de chaque item) tient lieu de preuve, et ne dit rien d'un décodage.
- **Mots-clés et personnes** : A et B n'en portent aucun au regard du lecteur de l'application (0 mot-clé, ensemble vide de personnes). Leur préservation n'est donc vérifiée qu'à vide ici, et par l'identité du XMP hors note (16 propriétés pour A ; 13 et 6 pour B).
- **Autres lecteurs** : aucun test sous Photos, digiKam ou un autre logiciel. Deux lecteurs seulement, comme dans le contrat.
- **Exif IFD0 de A** : voir l'écart ci-dessus.
- **Durcissement** : la séquence n'a été jouée qu'une fois par fichier, sur une copie. Un premier passage de A, dont le relevé des items hors XMP était vide faute de recherche de `idat` dans `meta`, a été rejeté. A a été restituée depuis son témoin, puis rejouée avec le relevé corrigé. Seul le second passage est retenu, et le premier n'a pas d'autre rôle que celui d'avoir révélé le défaut.

### Bilan

Sur une copie de A (un `xpacket`, un item XMP, trois champs de note), l'attribution, le remplacement et l'effacement se font sans déplacer un octet hors de l'item XMP, avec les trois champs concordants et deux lecteurs d'accord. Sur une copie de B, l'attachement de chaque item XMP est établi sans ambiguïté de graphe, l'item de l'image principale s'édite de la même façon, et le second est laissé intact, avec une question de rôle ouverte pour la seconde image. Ce ne sont que deux fichiers. Aucune classe n'est acceptée : A est contredit par l'Exif de son IFD0, B garde une image sans rôle nommé, C et D (pas de marge, deux items pour D) ne sont pas écrits, la classe 10 bits et la classe carte de gain ne sont pas essayées sur réel. La fonction HEIC n'est pas livrée. T008 à T011 restent non cochées. Le chantier reste ouvert.

## Synchronisation des notes Exif et XMP, spécimens synthétiques

**Cadre.** Le 2026-12-04, à la suite du classement de A. Spécimens synthétiques seulement, dossier temporaire neuf supprimé à la fin. Aucune copie réelle, aucun original, aucune écriture sur du réel, aucune intégration, aucun commit ni push. Essai : `HEICExifSyncProbeTests`, opt-in `CULLING_HEIC_EXIF_SYNC=1`, un processus détaché, journal `/tmp/culling-023-exif-sync.log`, 1 test, 0 échec. Reproduction : `CULLING_HEIC_EXIF_SYNC=1 swift test --filter HEICExifSyncProbeTests`.

**Fabrication des spécimens.** Un HEIC d'ImageIO (une image 32 × 24, orientation 6), puis, hors de la voie d'écriture, une reconstruction du conteneur qui remplace deux items : l'item Exif (IFD0 : Make, Model, Orientation, Software, Copyright, pointeur Exif, plus `Rating` 0x4746 et `RatingPercent` 0x4749 en SHORT inline, valeurs 3 et 50 ; sous-IFD Exif : date et dimensions ; gros-boutiste ou petit-boutiste) et l'item XMP (`xpacket`, 300 espaces de marge, trois descriptions : xmp 3, Microsoft 50, ACDSee 3). Le XMP porte des mots-clés (2), une personne dans l'image (1), une région MWG (1) et une description. L'Exif est écrit à la main : ce n'est pas la forme d'un fichier réel, c'est une forme plausible. La reconstruction déplace les items pour la fabrication seulement. La voie d'écriture, elle, ne change la longueur d'aucun item.

**Voie étudiée.** Deux éditeurs et un contrôleur « tout ou rien » :
- XMP : l'éditeur `xpacket` déjà essayé sur A et B ;
- Exif : seuls les deux octets de valeur changent pour un remplacement. Pour un effacement, les entrées `Rating` et `RatingPercent` sont retirées de la table de l'IFD0, les suivantes remontent, la place libérée est mise à zéro. Les valeurs hors table sont adressées en absolu, donc rien ne bouge. Les champs Exif ne sont jamais créés, comme les champs Microsoft et ACDSee ;
- le contrôleur calcule les deux sorties en mémoire et n'écrit que si elles réussissent toutes les deux. Il refuse au départ un Exif et un XMP qui ne disent pas la même chose.

**Résultats, 551 contrôles « oui », 0 « NON ».** Pour chaque opération (remplacement 1, 5, 2, effacement, attribution 4, remplacement 3, effacement final) : 15 à 17 contrôles.
- Exif `Rating` + `RatingPercent`, gros-boutiste : les trois champs XMP et les deux champs Exif passent ensemble à 1 / 1 / 1 / 1 / 1, puis 5 / 99 / 5 / 5 / 99, puis 2 / 25 / 2 / 2 / 25. L'effacement les retire tous les cinq. L'attribution 4 recrée seulement `xmp:Rating` : les champs Microsoft, ACDSee et Exif ne sont pas recréés.
- Le même parcours en petit-boutiste, avec `Rating` seul, et avec un Exif sans champ de note (l'Exif reste identique à l'octet près) : mêmes résultats.
- Octets : tous ceux hors des items XMP et Exif identiques à l'état précédent. Dans l'item Exif, un remplacement ne change que les valeurs des champs de note, un effacement ne touche que la table de l'IFD0. À la fin de chaque séquence, 329 à 351 octets du fichier diffèrent de l'état initial, tous dans les deux items. Les autres entrées de l'IFD0 sont identiques, les autres items et les données compressées gardent les mêmes empreintes, la longueur du fichier ne change jamais.
- Lecteurs : application et ExifTool d'accord à chaque étape sur le XMP. Pour l'Exif : ExifTool, et un second analyseur, Pillow, sur les octets de l'item Exif (voir plus bas).
- Conservation avec mots-clés et personnes non vides : mots-clés (2) et personne dans l'image lus par l'application, identiques avant et après chaque opération. ExifTool lit les mots-clés, la personne dans l'image et la région MWG, identiques. La sémantique du XMP hors note est identique. L'application déclare ne pas lire les noms des régions MWG pour ce fichier : ce nom n'est donc vérifié que par ExifTool et par la sémantique du XMP.
- Ce qui reste constant et n'a pas été causé par l'écriture : ExifTool émet un avertissement mineur sur l'URI Microsoft du XMP du spécimen, avant toute écriture, identique après chaque opération.

**Formes refusées, en mémoire, sans écriture : huit sur huit.** Exif 4 / 75 contre XMP 3 ; `Rating` 3 et `RatingPercent` 99 ; `Rating` = 0 ; `Rating` de type LONG ; `Rating` dans le sous-IFD Exif ; Exif 3 / 50 sans note XMP ; item Exif tronqué ; en-tête d'item Exif altéré. Chaque refus vaut pour un remplacement et pour un effacement, et précède tout octet écrit.

**Contrôle négatif.** Sur un spécimen portant l'Exif, l'ancienne voie « XMP seul » donne 2 étoiles dans le XMP et laisse 3 / 50 dans l'Exif. Le harnais le voit : deux contrôles échouent, dont Pillow, et ces échecs sont exclus du total. C'est la contradiction constatée sur A, reproduite sur un spécimen.

**Politique de refus explicite, prévue et essayée.** Si l'item Exif porte `Rating` ou `RatingPercent` (ensemble ou seul), le fichier est refusé, remplacement et effacement, avant tout octet écrit (fichier identique à l'original). Un item Exif que l'éditeur ne comprend pas est aussi refusé : sans l'analyser, on ne peut pas affirmer l'absence de ces champs. Un fichier dont l'Exif ne porte pas ces champs passe la séquence complète (remplacement, effacement, attribution, effacement) avec XMP concordant. Le coût de la politique : elle écarte exactement les fichiers qui portent déjà une note Exif, dont A.

**Vérifications impossibles ou limites.**
- **Lecteur de l'application et Exif.** Le lecteur de l'application ne voit aucun champ de note Exif : il liste seulement `xmp:Rating`, `MicrosoftPhoto:Rating` et `acdsee:rating`. Pour les champs Exif, un seul lecteur lit le conteneur : ExifTool. Pillow est un second analyseur d'octets, indépendant de mon code, mais il lit l'item Exif isolé et ne dit rien du rattachement au conteneur. La règle « deux lecteurs » est donc satisfaite au niveau des octets de l'item, pas au niveau du fichier.
- **Forme réelle.** La structure de l'Exif de A (valeurs inline ou hors table, ordre des entrées, autres IFD) n'a pas été revue ici : aucune copie réelle. L'éditeur n'a été essayé que sur la forme que j'ai fabriquée. Les entrées hors IFD0 sont parcourues, le `MakerNote` ne l'est pas.
- **Lecteurs tiers.** L'effacement laisse 24 octets de zéros après la table de l'IFD0 (12 pour `Rating` seul). ExifTool et Pillow l'acceptent sans avertissement nouveau. Photos, digiKam et les autres lecteurs n'ont pas été essayés.
- **Une image.** Un seul item Exif, rattaché à la seule image principale. Plusieurs items Exif, comme dans un conteneur à deux images, sont refusés. Rien n'est généralisé au cas B.
- **Pas de risque levé sur le conteneur.** L'exactitude de l'Exif synchronisé ne dit rien des marges : le XMP sans marge suffisante est refusé comme avant, les fichiers sans `xpacket` (C, D) aussi.

**Bilan.** Sur des spécimens synthétiques, la mise à jour et l'effacement concordants des champs Exif et XMP fonctionnent en place, avec conservation des autres données, mots-clés et personnes compris. Ce n'est pas une acceptation : la forme réelle de l'Exif n'est pas vue, un seul lecteur lit l'Exif dans le conteneur, rien n'est intégré. La synchronisation est donc faisable mais non prouvée sur du réel. En attendant, le refus explicite des fichiers portant ces champs Exif est prévu, essayé et sûr. A reste classé non conforme pour la synchronisation. B reste limité à l'item XMP de l'image principale. La fonction HEIC n'est pas livrée, T008 à T011 restent non cochées, le chantier reste ouvert.

### Recommandation de périmètre minimal livrable

Livrer d'abord le sous-ensemble que les essais couvrent sans réserve, et refuser tout le reste avec une raison lisible :
1. HEIC 8 bits à **une seule image**, `ftyp` et `iloc` de la forme essayée (méthode 0, une étendue par item, base 0).
2. **Un seul item XMP**, rattaché à l'image principale par `cdsc`, dans un `xpacket`. Remplacer et effacer ne demandent aucune marge. La première note exige une marge suffisante (26 octets de balise, et 41 de déclaration si `xmp` n'est pas déjà déclaré) et sinon refuse.
3. **Aucun champ Exif de note** (`Rating`, `RatingPercent`) : sinon refus explicite, selon la politique essayée. L'Exif doit être compris, sinon refus.
4. Champs XMP concordants au départ ; Microsoft et ACDSee mis à jour s'ils existent, jamais créés.
5. Refus explicite de : plusieurs items XMP ou plusieurs images (B inclus), carte de gain, plus de 8 bits, HEIF d'encodeur, `iloc` ou `xpacket` non compris, fichier sans marge pour une première note.

Ce périmètre n'écrit que dans l'item XMP, sans déplacer un octet, et ne laisse jamais deux notes contradictoires. Il écarte les fichiers qui portent déjà une note Exif, et donc A. Une seconde tranche (synchronisation Exif) ne devrait venir qu'après une validation sur une copie réelle de A et une décision sur le second lecteur.

### Obstacles restants

1. **Rien n'est intégré** : aucun code dans `Sources`, pas de détection ni de refus visible dans l'application, la file JPEG de la 022 est inchangée, T008 à T011 non faites.
2. **Forme réelle de l'Exif** : non vue pour la synchronisation. Une copie réelle de A, avec une nouvelle autorisation, serait nécessaire avant toute écriture Exif.
3. **Second lecteur Exif** : l'application ne lit pas les champs Exif de note. ExifTool reste hors du bundle (licence à conditions Perl, décision non prise). Pillow n'est qu'un analyseur d'octets, présent sur cette machine.
4. **Fichiers sans marge ou sans `xpacket`** (C, D, ImageIO) : la première note exige de réécrire `iloc` ou de déplacer l'item, coût déjà décrit, non fait.
5. **Plusieurs images** (B, D) : le rôle de la seconde image n'est pas nommé dans le conteneur. Le résultat de B reste limité à l'item XMP de l'image principale.
6. **Classes non validées** : plus de 8 bits, carte de gain réelle, HEIF d'encodeur. Il faudrait aussi les détecter pour les refuser.
7. **Ampleur du refus** : le refus d'un Exif non compris peut écarter beaucoup de fichiers réels. On n'a vu que cinq fichiers : aucune statistique.
8. **Hors fichier** : écriture atomique dans l'application, coordination avec le catalogue digiKam (qui lit et réécrit le XMP), mtime, quarantaine et cas du fichier verrouillé : rien n'a été étudié ici.

## Synchronisation Exif et XMP sur une copie temporaire de A

**Autorisation et cadre.** Cyril a autorisé, le 2026-12-04, une seule copie temporaire de A, écrite uniquement sur cette copie, originaux strictement intacts. Le périmètre minimal n'est pas intégré : il excluait tous les HEIC réels examinés. Prototype réutilisé sans l'élargir à d'autres classes. Aucune intégration, aucun commit ni push. Aucun nom, chemin, mot-clé, personne ni lieu n'est consigné : seulement des structures, des comptes, des identifiants de balises et des valeurs de note.

**Procédure.** Copie de A (409 621 octets) dans un dossier temporaire neuf, avec un témoin intact. Essai `HEICExifSyncProbeTests/testRealCopyOfA`, opt-in `CULLING_HEIC_REAL_A=<dossier>`, refusé hors d'un dossier `culling-023-real-a-*`, un processus détaché, journal `/tmp/culling-023-real-a-sync.log`, 1 test, 0 échec. Reproduction : `CULLING_HEIC_REAL_A=<dossier de la copie> swift test --filter HEICExifSyncProbeTests/testRealCopyOfA`. Six opérations sur la copie : remplacement 5, remplacement 2, effacement, attribution 4, remplacement 3, effacement final. Après chaque opération, les contrôles sont ceux du prototype synthétique, complétés : lecture champ par champ par le lecteur de l'application (valeur de chaque tag de note), liens et boîtes du conteneur, liste des balises ExifTool qui diffèrent. Un premier passage avait échoué sur 6 contrôles par un faux positif du harnais : il prenait `exif:ISOSpeedRatings` (sensibilité ISO) pour un champ de note. Toutes les vérifications de note y avaient passé. Le filtre a été corrigé, la copie restituée depuis son témoin, et le second passage est le seul retenu.

**Forme réelle constatée.** L'Exif de A tient dans un item de 3 038 octets, gros-boutiste. L'IFD0 compte 15 entrées (balises 010E, 010F, 0110, 0112, 011A, 011B, 0128, 0131, 0132, 013C, 0213, 4746, 4749, 8769, 8825). `Rating` et `RatingPercent` sont de type SHORT, nombre 1, valeur inline, comme dans les spécimens. Deux entrées (pointeurs Exif et GPS) les suivent dans la table, qui occupe 186 octets. Les sous-IFD sont parcourus et ne portent aucune balise de note. Le conteneur compte 46 items au sens de l'inventaire : 42 tuiles `hvc1`, une grille, un item Exif, un item XMP, plus `idat`. Les items Exif et XMP sont tous deux rattachés à l'image principale par `cdsc`. Le prototype a donc compris la forme réelle sans modification.

**Résultats : 111 contrôles « oui », 0 « NON ».** Départ : XMP (xmp 3, Microsoft 50, ACDSee 3) et Exif (`Rating` 3, `RatingPercent` 50) concordants, lus à 3 étoiles par le lecteur de l'application et par ExifTool.
- Remplacements : les cinq champs passent ensemble à 5 / 99 / 5 / 5 / 99 (xmp, Microsoft, ACDSee, Exif `Rating`, Exif `RatingPercent`), puis à 2 / 25 / 2 / 2 / 25. Chaque champ est relu séparément par ExifTool et, pour le XMP, par le lecteur de l'application tag par tag. Les champs Exif sont relus par ExifTool et par Pillow sur les octets de l'item.
- Effacement : les cinq champs disparaissent, relus à vide par chaque lecteur, jamais 0 ni −1. L'effacement final donne le même état.
- Attribution 4 puis remplacement 3 après effacement : seul `xmp:Rating` est recréé. Microsoft, ACDSee et les deux champs Exif ne le sont pas. L'état est cohérent (XMP 4, puis 3 ; Exif absent), pas contradictoire. Mais A ne retrouve pas ses cinq champs. Le prototype ne recrée aucun champ absent, même si la place de 24 octets libérée dans la table de l'IFD0 le permettrait. Ce n'est ni fait ni essayé.
- Longueur du fichier conservée à chaque opération. Octets : tous ceux hors des items XMP et Exif identiques à l'état précédent.
- Données compressées : les 42 tuiles `hvc1`, la grille, l'item `idat` et les autres items ont les mêmes empreintes SHA-256 à chaque opération.
- Liens du conteneur : les 11 boîtes de premier niveau et de `meta` (dont `iref`, `iloc`, `iinf`, `pitm`, `iprp`) identiques par empreinte, rattachements XMP et Exif et leurs étendues identiques à chaque opération.
- Métadonnées hors note : 181 balises ExifTool hors note identiques à chaque opération, aucun avertissement. Sémantique du XMP hors note identique (16 propriétés). Autres entrées de l'IFD0 identiques, et autres balises des IFD Exif vues par Pillow identiques.
- Bilan octet par octet de la séquence : 1 610 octets diffèrent du témoin, dont 1 585 dans l'item XMP et 25 dans l'item Exif, et aucun ailleurs.
- Contrôle indépendant fait en dehors du test : ExifTool relu sur le témoin et sur la copie finale. 187 balises avant, 182 après. Exactement cinq balises diffèrent : `IFD0:Rating`, `IFD0:RatingPercent`, `XMP-xmp:Rating`, `XMP-microsoft:RatingPercent`, `XMP-acdsee:Rating`, toutes absentes à la fin.
- Originaux : date, taille et SHA-256 de l'original inchangés, témoin égal à l'original. Aucun fichier annexe. Rien de modifié dans `Sources`, `.specify`, `Config` ni `specs/012-large-library-performance`. La copie et ses fichiers auxiliaires sont supprimés.

### Vérifications impossibles ou non faites

- **Lecteur de l'application et Exif.** Il ne lit aucun champ de note Exif (il voit `xmp:Rating`, `MicrosoftPhoto:Rating`, `acdsee:rating`). Au niveau du fichier, un seul lecteur lit l'Exif : ExifTool. Pillow est un second analyseur d'octets sur l'item Exif isolé. Il ne vérifie pas le rattachement. La règle « deux lecteurs » n'est donc tenue qu'au niveau des octets de l'item pour l'Exif.
- **Mots-clés et personnes.** A n'en porte aucun, ni pour le lecteur de l'application ni pour ExifTool. Leur conservation n'est donc vérifiée ici qu'à vide, et par l'identité du XMP hors note. Le cas non vide reste celui du spécimen synthétique.
- **Pixels.** Aucune image décodée avant ni après. L'identité des octets compressés tient lieu de preuve.
- **MakerNote et autres IFD.** Les IFD0, Exif et GPS sont parcourus. Le contenu opaque d'un MakerNote ne l'est pas, une note qui s'y trouverait ne serait pas vue.
- **Lecteurs tiers.** Aucun essai sous Photos, digiKam ou autre. Les 24 octets de zéros laissés après la table par l'effacement sont acceptés par ExifTool et Pillow seulement.
- **Un fichier, une copie, une séquence.** Aucune statistique, aucune autre classe.

### Bilan

Sur cette copie de A, la synchronisation concordante du XMP (trois champs) et de l'Exif (deux champs) fonctionne pour le remplacement, l'effacement et une nouvelle attribution, avec conservation des données compressées, des liens du conteneur et de toutes les autres métadonnées. Le classement « non conforme » de A reste vrai pour la voie XMP seul. Avec le prototype Exif et XMP, A est conforme sur cette copie, avec les limites ci-dessus. Ce n'est pas une acceptation de classe, rien n'est intégré, la fonction HEIC n'est pas livrée, T008 à T011 restent non cochées et le chantier reste ouvert.

**Périmètre.** Le périmètre minimal décrit plus haut exclut A, donc ne doit pas être intégré tel quel. Si l'on veut couvrir un fichier comme A, il faut ajouter une tranche à ce périmètre : Exif IFD0 compris et synchronisé, SHORT inline, aux conditions que le prototype vérifie déjà (valeurs concordantes avec le XMP au départ, un seul item Exif rattaché à l'image principale, refus sinon). Elle ne couvre toujours ni B (deux images), ni C et D (pas de marge), ni les classes plus de 8 bits, carte de gain et HEIF d'encodeur.

**Obstacles restants** (ceux de la liste précédente tiennent, sauf le deuxième, levé pour A seulement) : intégration à faire ; second lecteur Exif au niveau du fichier ; fichiers sans marge ou sans `xpacket` ; plusieurs images ; classes non validées ; ampleur du refus d'un Exif non compris sur un échantillon de cinq fichiers ; hors fichier (écriture atomique, digiKam, verrouillage). S'y ajoute : la nouvelle attribution ne rétablit pas les champs Exif, Microsoft et ACDSee absents.

## Portée de la preuve sur A

Consigné le 2026-12-04, à la demande de Cyril. Le résultat de la section « Synchronisation Exif et XMP sur une copie temporaire de A » est **une preuve limitée à ce fichier**.

- **Ce qui est établi.** Une copie de A, une séquence (remplacement vers 5 puis 2, effacement, attribution 4, remplacement 3, effacement final), 111 contrôles « oui », 0 « NON ». Sur cette copie, les cinq champs de note ont suivi, les 42 tuiles, la grille, l'item `idat`, les 11 boîtes du conteneur, les 181 balises ExifTool hors note et les autres entrées de l'IFD0 sont restés identiques. Aucun octet n'a changé hors des items XMP et Exif.
- **Ce qui n'est pas établi.** Rien sur un autre fichier, même de forme voisine : autre appareil, autre logiciel, autre marge de `xpacket`, autre ordre ou autre tailles des items, Exif petit-boutiste, `RatingPercent` hors des cinq valeurs, mots-clés ou personnes non vides dans un fichier réel. Aucune statistique : on ne sait pas combien de fichiers réels ont la forme de A.
- **Ce que A ne prouve pas non plus.** Les lecteurs tiers (Photos, digiKam), les pixels décodés, le contenu d'un MakerNote, la reprise après interruption sur un HEIC.
- **Conséquence pour les termes du contrat.** A est une instance de la forme décrite par les conditions d'admission du plan d'intégration. Ces conditions sont structurelles. Elles ne disent pas « tout fichier qui les remplit est prouvé ». Elles disent « tout fichier qui ne les remplit pas est refusé », et la vérification en cours d'écriture, avec restauration automatique, couvre l'écart entre les deux. Voir [integration-plan.md](integration-plan.md).
- **Statut.** Aucune classe n'est acceptée au sens de `contracts/preservation.md`. Fonction non livrée, chantier ouvert.

## Plan d'une tranche d'intégration

Préparé le 2026-12-04, documents seulement : voir [integration-plan.md](integration-plan.md). Rien n'est écrit dans `Sources`, la constitution, les droits ni la file de la 022. Aucune nouvelle écriture réelle. Aucun test relancé : le plan ne repose sur aucune sonde nouvelle.

## Relevé d'admission D2, 50 copies temporaires, lecture seule

Fait le 2026-12-04, sur instruction de Cyril : jusqu'à 50 HEIC répartis dans les dossiers déjà désignés, sur des copies temporaires, en lecture seule, sans conserver de nom ni de chemin personnel. **Les comptes ci-dessous décrivent uniquement cet échantillon.** Ils ne sont pas une statistique de la bibliothèque.

### Cadre et choix de l'échantillon

- **Périmètre.** Les trois dossiers désignés au tour 4 (appelés ici dossier 1, 2 et 3). Listage récursif de ces trois dossiers seulement, fichiers `.heic` et `.heif`, fichiers cachés exclus.
- **Population trouvée.** Dossier 1 : 175. Dossier 2 : 1 060. Dossier 3 : 0 (il ne contient que des JPEG, DNG, un PNG et des fichiers annexes). Total 1 235.
- **Choix.** Répartition égale entre les dossiers qui en ont, donc 25 + 25 + 0 = 50. Dans chaque dossier, échantillon systématique sur la liste triée par chemin relatif : indices `⌊(j + 0,5) × m / k⌋`. Pas de tirage aléatoire, pas de choix à la main, pas de sélection sur le contenu. Le choix est reproductible tant que les dossiers ne changent pas. Un recoupement avec les cinq fichiers déjà vus (A à E) n'est ni exclu ni connu : les noms n'ont pas été gardés.
- **Copies.** Dans un dossier temporaire neuf `culling-023-survey-*`, nommées `s001` à `s050`, droits 0444. Le relevé n'ouvre que ces copies. Leur SHA-256 est le même avant et après le relevé pour 50 fichiers sur 50.
- **Originaux.** Taille et date de modification relevées avant et après : identiques pour 50 fichiers sur 50. Aucun fichier créé dans les dossiers de photos, aucun sidecar.
- **Outils.** Prototype du dépôt, essai opt-in `HEICAdmissionSurveyTests` (`CULLING_HEIC_SURVEY=<dossier>`), qui ajoute un relevé anonyme de structure et appelle `xmpMap`, `exifItem`, `XPacketEdit`, `ExifRatingEdit` et `NoteSync.apply` tels qu'ils sont. Le lecteur d'ImageIO de l'application donne la note affichée. ExifTool 13.36 est le lecteur de test. Trois passages du relevé sur les mêmes copies : le deuxième et le troisième ajoutent des champs, rien d'autre. Aucune sortie ne contient de nom ni de chemin.
- **Nettoyage.** Copies, table de correspondance (chemins) et fichiers de travail supprimés. Aucun compte rendu ne garde de chemin.

### Écart au périmètre, à signaler

En fin de relevé, une commande de vérification (`find … -newer`) a **parcouru tout `/Volumes/Photos/Photos`**, hors des trois dossiers désignés, pour chercher d'éventuels fichiers annexes récents. Elle n'a lu aucun contenu, n'a rien modifié et n'a rien renvoyé. C'était un parcours de listage au-delà de ce qui était permis. Il est consigné ici. Il n'a servi à aucun compte.

### Comptes

**Nature.** 49 HEIC réels (`ftyp`, `meta`, `mdat`, dans cet ordre, `mdat` en dernier) et **1 JPEG sous extension `.heic`** (octets `FF D8 FF E0`). Le JPEG est refusé par la condition C0, comme E.

**Taille.** 2 fichiers sous 1 Mio, 41 de 1 à 4 Mio, 7 de 4 à 16 Mio. Maximum 6 933 578 octets. La limite de 64 Mio de C1 ne s'est déclenchée pour aucun fichier.

**Marques `ftyp`** (majeure `heic` pour les 49) :

| Marques compatibles | Fichiers |
| --- | --- |
| `mif1, MiHB, MiHE, MiPr, miaf, heic, tmap` | 35 |
| `mif1, MiPr, miaf, MiHB, heic` | 12 |
| `mif1, MiHE, miaf, MiHB, heic` | 1 |
| `mif1, tmap, MiHE, miaf, MiHB, heic` | 1 |
| `heic` et `mif1` seulement (la forme de A) | **0** |

Tous les 49 portent `MiHB`. 36 portent `tmap` (carte de gain).

**Conteneur.** `iloc` version 1 pour 49 sur 49, une étendue par item, méthodes 0 et 1 seulement. Image principale de type `grid` pour 49 sur 49. Enfants de `meta` : 36 fichiers avec `grpl` (groupe `altr`), 13 sans. `idat` et `ipma` présents partout. Types d'items : 36 avec `tmap`, 13 sans ; le seul type `mime` est `application/rdf+xml`. Références : `auxl` dans 37 fichiers, `thmb` (vignette) dans 47.

**Profondeur (C9).** `hvcC` 8 bits pour 49 sur 49. Aucun fichier au-delà de 8 bits dans l'échantillon. La condition C9 n'a donc aucun refus observé ici.

**Propriétés `ipco` (C10).** `ispe`, `pixi`, `hvcC`, `colr`, `irot` : 49 sur 49. S'y ajoutent `auxC` (37 fichiers) et `clli` (14 fichiers). Aucune autre propriété (ni `clap`, `imir`, `pasp`). `colr` : `nclx` 2/2/2, 2/2/6 ou 1/16/1 et des profils `prof` (jusqu'à 5 par fichier). Deux fichiers ont une transmission `nclx` 16 (PQ). Liste blanche proposée pour la forme de A : `ispe`, `pixi`, `hvcC`, `colr`, `irot`. `auxC` (image auxiliaire) et `clli` (niveau de lumière, HDR) refusent. Aucun fichier de A n'a été relu pour confirmer cette liste : elle vient de ce relevé et des conditions du plan, pas de A.

**Items XMP et Exif.**

| | Fichiers |
| --- | --- |
| Un seul item XMP | 16 |
| Deux items XMP | 19 |
| Trois items XMP | 5 |
| Huit items XMP | 9 |
| Un seul item Exif | 37 |
| Deux items Exif | 12 |
| Un item XMP et un item Exif visant chacun la seule image principale | **0** (le seul Exif unique visant une seule image est dans un fichier à deux XMP) |

Forme des 141 items XMP : 25 ont un `xpacket` et la déclaration `xmlns:xmp`, 116 n'ont pas de `xpacket`. 96 ne déclarent pas `xmlns:xmp`. Les 25 items à `xpacket` sont dans 12 fichiers de la famille « deux images » ci-dessous.

**Familles de structure (cinq critères croisés).**

| Famille | Fichiers | Ce qui la sort du périmètre |
| --- | --- | --- |
| Carte de gain : `tmap`, `auxl`, `grpl`, 1 à 8 items XMP, un seul Exif visant deux images, XMP sans `xpacket` | 36 | C2, C4, C6, C7, C8, C10, C11 |
| Deux images distinctes, deux XMP, deux Exif, vignettes, `xpacket` avec marge | 12 | C2 (marques), C6, C8 (deux items) ; c'est la forme de B |
| Deux images, deux XMP, un Exif, `auxl`, XMP sans `xpacket` | 1 | C2, C7, C8, C11 |
| JPEG sous extension `.heic` | 1 | C0 |

**Admission par le prototype** (`NoteSync.apply`, synchronisation, pose et effacement) : **0 fichier admis sur 50.** Motifs, identiques pour la pose et l'effacement : rattachement XMP ambigu 36, rattachement Exif non établi (deux items Exif) 12, paquet XMP sans `xpacket` 1, boîte `meta` absente (le JPEG) 1.

**Conditions évaluées seules** (sur les 49 HEIC) : C2 0, C3 49, C4 13, C6 13, C7 12, item XMP unique 16, item Exif unique 37, XMP et Exif visant chacun une seule image 16 et 1, C9 49, C10 avec la liste blanche ci-dessus 0, `xpacket` reconnu 12. Aucun fichier ne remplit toutes les conditions. **Aucun fichier n'échoue à une seule condition** : le nombre de conditions échouées va de 7 à 10 par fichier. Aucun n'est « presque admis ».

### Notes présentes, lecteurs et conflit Exif masqué

- **Aucune note dans l'échantillon.** ExifTool 13.36, tous groupes confondus, ne relève aucune balise `Rating` ni `RatingPercent` dans les 50 fichiers (JPEG compris), et aucun avertissement. Le lecteur de l'application affiche « absent » pour 50 sur 50. Le prototype lit « absent » dans les 12 XMP qu'il analyse. 15 fichiers portent une étiquette de couleur digiKam (`ColorLabel`, `Label`), qui n'est pas une note.
- **Conséquence.** Le remplacement et l'effacement ne sont rencontrés par aucun fichier. Seule la pose le serait, et aucun fichier n'est admis.
- **Lecteur natif contre ExifTool : pouvoir de discrimination quasi nul ici.** Le lecteur natif de l'Exif n'a été exercé que sur **un** item Exif réel (absence de note, concordant avec ExifTool). Pour les 49 autres, `exifItem` refuse avant l'analyse (rattachement), donc l'analyseur n'a pas vu ces octets. Côté XMP, 12 lectures « absent » concordent avec ExifTool. **Aucune valeur de note n'a pu être comparée.** Ce relevé ne valide donc pas le lecteur natif. Les copies ont été supprimées avant de pouvoir lancer l'analyseur Exif directement sur ces 49 items. C'est un manque, pas un résultat.
- **Mots-clés et personnes.** Non évalués de façon fiable : seuls 13 XMP ont été analysés, aucun mot-clé, et deux portent un marqueur de personne.
- **L'affichage XMP seul masquerait-il un conflit Exif ?** Oui par construction, non dans cet échantillon.
  - Par construction : le lecteur d'affichage (`MetadataReader`, ImageIO) ne voit que `xmp:Rating`, `MicrosoftPhoto:Rating` et `acdsee:rating`. Il ne lit aucun champ de note Exif. Un fichier dont l'Exif porte `Rating` ou `RatingPercent` avec un XMP absent ou différent s'affiche sans conflit. L'application ne donne aucun signe.
  - Dans l'échantillon : 0 fichier porte une note Exif, donc 0 conflit, masqué ou non. Ce zéro ne dit rien de la fréquence ailleurs.
  - Pour le JPEG, la 022 refuse déjà tout fichier portant un `Rating` Exif. Pour le HEIC, le refus R14 de l'admission signalerait le conflit **au geste d'écriture seulement**, jamais à l'affichage.

### D3, principe retenu par Cyril

Lecteur natif retenu en principe, avec : vérification des valeurs attendues après écriture, contrôle des octets hors zones modifiées, tests contre ExifTool, injections d'erreurs. **Ces contrôles ne font pas une indépendance parfaite.**

- Le lecteur natif et le rédacteur partagent le même analyseur. Une erreur de lecture du format peut se répéter à l'écriture et à la vérification.
- Le contrôle des octets hors zones borne le dégât (aucun octet modifié ailleurs que dans les zones prévues), il ne prouve pas que l'octet modifié dans la zone soit le bon.
- ExifTool et Pillow sont des lecteurs de test. Ils ne tournent pas dans l'application, et ExifTool ne voit pas tout ce que voit un autre lecteur (Photos, digiKam).
- Les injections d'erreurs vérifient que la vérification détecte les fautes prévues, pas celles qu'on n'a pas prévues.
- Sur le relevé D2, le lecteur natif n'a pas été éprouvé sur des Exif réels (voir ci-dessus).

### Texte exact de l'amendement D1, version 2.4.0 (non appliqué)

À ajouter à l'exception de l'article III de `.specify/memory/constitution.md`, après le texte de la version 2.3.0, **non appliqué, non intégré** :

> Pour un HEIC dont la structure est prise en charge, ce qui suit remplace, pour ce seul format, la phrase sur les champs EXIF. L'application peut modifier la note dans l'item XMP, et les champs `Rating` et `RatingPercent` de l'IFD0 de l'item Exif lorsqu'ils sont déjà présents et concordants. Un champ absent n'est pas créé. Un fichier dont les notes se contredisent, dont la structure n'est pas comprise, ou qui n'a pas de place dans le XMP, est refusé avant toute écriture. Pour un JPEG, la règle actuelle reste.

Ce texte est celui de [integration-plan.md](integration-plan.md), D1, sans changement. La liste des HEIC refusés par l'exception 2.3.0 (« PNG, HEIC, DNG, GIF, WebP et tout JPEG dont la structure n'est pas prise en charge sont refusés ») resterait vraie pour tous les HEIC dont la structure n'est pas prise en charge. Aucune version, aucune date de la constitution n'est modifiée.

### Bilan et recommandation

Ce périmètre **n'apporte pas assez pour être implémenté tel qu'il est défini**.

- 0 fichier sur 50 est admis, et aucun n'est proche de l'être (7 à 10 conditions échouées chacun). Aucun n'a les marques `heic` et `mif1` seules de A.
- Les deux familles dominantes de l'échantillon sont celles que le périmètre exclut déjà : carte de gain (36) et deux images (13). Les inclure serait une autre tranche, avec d'autres risques (un item Exif lié à deux images, 8 items XMP, XMP sans `xpacket` donc sans marge).
- Aucune note n'existe dans l'échantillon : le remplacement et l'effacement n'auraient servi à rien ici. Seule la pose compterait, et elle est refusée dès l'admission.
- A reste l'unique preuve réelle, et le relevé ne retrouve pas sa forme. L'échantillon n'autorise pas à dire qu'elle est rare partout (50 fichiers, un échantillon systématique, deux dossiers sur trois), mais rien ici ne soutient qu'elle soit courante.
- Le lecteur natif n'a pas été éprouvé sur des octets Exif réels : le relevé ne répond pas encore à D3.

Décisions possibles, sans en prendre aucune :

1. **Ne pas implémenter cette tranche.** Garder le refus actuel de tout HEIC. L'état du chantier et les preuves restent consignés.
2. **Quantifier sur toute la population avant de décider**, par un relevé d'en-têtes en lecture seule (marques, nombre d'items XMP et Exif, rattachements), limité aux deux dossiers qui contiennent des HEIC. Il demande l'autorisation de lire 1 235 fichiers, ce qui dépasse les 50 permis ici.
3. **Rouvrir le périmètre** sur la famille dominante (carte de gain, un Exif lié à deux images, XMP sans marge). Ce serait une nouvelle étude, pas une extension de celle-ci.

Recommandation : option 1 tant que l'option 2 n'a pas dit combien de fichiers la tranche couvrirait réellement. Nulle part, dans cette tranche, il n'y a eu d'écriture sur les photos, d'intégration, de commit ni de push.

## Chaîne complète sur spécimens synthétiques, famille « carte de gain, XMP sans marge »

Cadrage : [gain-map-slice.md](gain-map-slice.md). Code non branché : `Sources/CullingMedia/HEICNoteContainer.swift`, `HEICNoteXMP.swift`, `HEICNoteWriter.swift`. Essais : `Tests/CullingMediaTests/HEICGainMapFamilyTests.swift`. Aucun fichier réel, aucune copie réelle, aucun original, aucune écriture hors dossier temporaire.

### Résultats

- **Essais ordinaires** : 10 tests, 8 exécutés, 2 ignorés (opt-in), 0 échec.
- **Avec `CULLING_HEIC_FAMILY=1`** (ExifTool 13.36, ImageIO) : 10 tests, 0 échec.
- Spécimens fabriqués octet par octet : XMP nu partagé (sans `xmlns:xmp`, sans marge), `xpacket` avec marge (trois champs concordants), `xpacket` sans marge, aucun XMP pour l'image principale, XMP de carte de gain à part, Exif lié à deux images, groupe `altr`.
- Séquence de chaque spécimen : pose, remplacement, effacement, nouvelle pose, effacement. Chemins observés : première pose sur XMP nu `relocated`, ensuite `inPlace` (même longueur ou retour à la forme existante) ; sans XMP : `created` puis `inPlace` ; `xpacket` avec marge : toujours `inPlace`, trois champs concordants, secondaires retirés à l'effacement et non recréés à la pose suivante (seul `xmp:Rating` est créé).
- Après chaque étape : vérification en mémoire sans échec ; ExifTool lit la même note (`XMP-xmp:Rating`, et Microsoft/ACDSee tant qu'ils existent), 46 à 47 balises hors note identiques à chaque étape, aucun avertissement, aucun champ Exif de note créé.
- **Spécimens ImageIO** (encodeur du système, décodables) : HEIC simple sans `iref` refusé proprement (`iref absente`) et l'écriture refusée aussi ; HEIC avec XMP, avec carte de gain, avec les deux : admis, 5 étapes, chemins `relocated` ou `created` puis `inPlace`, pixels décodés de l'image identiques à chaque étape, carte de gain décodée (9 600 octets) identique, lecteur de l'application et ExifTool d'accord. Cela a demandé d'accepter `iloc` v0 dans l'admission et dans la création d'item.
- **Injections** : fautes prévues (octet modifié hors zone, offset non décalé, taille de `mdat` non corrigée, ancienne étendue non remise à zéro, etc.) toutes détectées par la vérification.
- **Mutations et troncatures** : 433 mutations d'un octet admises, 334 refusées, aucune plantée ; toutes les troncatures refusées ou admises sans plantage.
- Correctifs de fixtures faits en route : URI ACDSee avec `/` final (ExifTool avertit sinon) ; attendu après effacement corrigé (les champs secondaires ne sont pas recréés). Le code d'écriture n'a eu à changer que pour `iloc` v0.

### Ce que ces résultats ne prouvent pas

- Aucun fichier réel d'appareil n'a été écrit. L'admission peut en refuser une part inconnue (propriétés hors liste, profondeur, rattachements, `altr`).
- Les rôles réels des rattachements `cdsc` et du groupe `altr` ne sont pas relevés.
- L'analyse et l'écriture partagent un analyseur. ExifTool et ImageIO sont des lecteurs de test.
- Le lecteur Exif natif n'a pas été éprouvé sur beaucoup d'Exif réels ; un Exif portant une note bloque le fichier.
- Rien n'est intégré à la 022 (sauvegarde, journal, reprise, restauration sont réutilisables au niveau des octets, mais non branchés au HEIC).

## Version livrée : copies réelles, amendement 2.4.0, protections de la 022

Date : 2026-12-04. Cadrage : [gain-map-slice.md](gain-map-slice.md). Aucun original écrit (empreintes SHA-256 des trois originaux identiques avant et après), aucun catalogue personnel, aucun commit, aucun push. `./Scripts/run-app.sh` est inchangé.

### Trois copies temporaires de HEIC réels

Trois fichiers copiés (un du dossier 2025/04, deux du dossier 2026), écrits uniquement sur les copies, noms et chemins non conservés. Essai opt-in `HEICRealCopyValidationTests`, ignoré sans `CULLING_HEIC_REAL=/tmp/culling-023-real-…`.

| Copie | Forme | Chemins observés |
|---|---|---|
| 1 | sans carte de gain, deux XMP et deux Exif (image principale et seconde grille) | `inPlace` sur les 5 étapes |
| 2 | carte de gain décodée (3 096 576 octets), XMP de l'image principale attaché aussi à sa vue alternative | `relocated`, puis `inPlace` ; fichier +2 794 octets |
| 3 | carte de gain décodée (6 854 400 octets), pas d'XMP pour l'image principale | `created`, puis `inPlace` ; fichier +309 octets |

Pour chacune : 5 étapes (3, 5, effacement, 2, effacement), 0 écart à la vérification en mémoire, pixels et carte de gain décodés identiques, ExifTool 13.36 lit la même note et 232 à 275 balises hors note identiques, aucun avertissement, lecteur de l'application d'accord. Voie de production (`RatingFileWrite.ecrire`, quatre écritures 3, 5, effacement, 4) : toutes vérifiées avec `PreuveFormat(heic, acceptée)` ; une écriture unique puis restauration rend **les octets d'origine à l'identique** ; restauration de la dernière écriture rend l'état d'avant.

### Amendement et intégration

- Constitution passée en **2.4.0** : extension HEIC à l'exception de l'article III (texte de `gain-map-slice.md`). Droits (`Config/MediaHubCulling.entitlements`) et file de la 022 non modifiés dans leur structure.
- `RatingFileWrite` : format détecté par les octets (`ftyp`), voie HEIC dans `ecrire`, constats HEIC (`HEICNotePreservation` : contenu compressé = items `hvc1`/`grid`/`tmap` et `idat` ; images auxiliaires = références non `cdsc`, groupes `altr`, carte de gain décodée ; métadonnées étrangères = marques, `hdlr`, `dinf`, `pitm`, `iprp`, `grpl`, Exif, autres XMP, XMP principal hors note), reprise et restauration par les mêmes octets. Raisons d'échec persistées inchangées (six) : structure non comprise → `formatRefused` ; note Exif, discordance, forme de note non prise en charge, dépassement, autocontrôle → `preservation`.
- Filtre d'extensions : `RatingFileWrite.extensionEcrivable` (`jpg`, `jpeg`, `heic`) ; textes d'aide complétés ; `heif`, PNG et autres restent locaux.

### Tests

- `HEICFileWriteProtectionTests` (20 tests) : écriture, remplacement, effacement avec pixels, carte de gain et lecteur ; sauvegarde hors dossier, temporaires étrangers conservés ; refus (sans `iref`, tronqué, marque inconnue, non conteneur, note Exif, deux XMP) sans écriture ni sauvegarde ; conflit (changement pendant préparation, pendant relecture, remplacement externe, fichier disparu, empreinte périmée) ; interruption (avant, après remplacement avec restauration par octets) ; reprise (vérifiée par les octets, pas sur le condensat) ; restauration (octets exacts, modification externe conservée, restauration interrompue reprise) ; filtre d'extension ; HEIC nommé `.jpg` écrit comme HEIC.
- `FileWriteModelTests` : un HEIC pris en charge est écrit puis effacé par le modèle, un HEIC non pris en charge reste local avec « format refusé ».
- Passe complète du jour, par cible : `CullingCoreTests` 342, `CullingMediaTests` 522 (44 ignorés), `MediaHubCullingTests` 608 (8 ignorés), soit **1 472 tests, 52 ignorés, 0 échec**.

### Ce qui reste hors preuve

- Trois fichiers réels, pas la population. Un fichier d'une autre structure est refusé, non écrit.
- **Livraison acceptée par l'utilisateur ; checklist manuelle sur copies non rapportée/non exécutée.** Aucune validation manuelle dans l'application n'est consignée, ni de l'utilisateur ni de l'agent.
- Lecture Exif : une note Exif bloque le fichier, la valeur Exif n'est jamais lue pour l'affichage ni écrite ; le lecteur Exif natif n'a été éprouvé que sur peu d'Exif réels. Structure : seules les formes décrites dans `gain-map-slice.md` sont admises. HDR : carte de gain décodée et pixels comparés, rendu HDR non validé.
- Les tâches T008 à T011 de `tasks.md` ne sont pas réalisées et ne sont pas cochées.
- L'analyseur d'écriture et celui des vérifications sont les mêmes ; la carte de gain décodée et les pixels sont comparés par ImageIO (autre lecteur), la note par ExifTool.
- Pas d'essai de Photos, de digiKam ni d'un autre logiciel de lecture.
