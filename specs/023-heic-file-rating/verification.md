# Vérification : essai HEIC synthétique

**Date** : 2026-12-04. **Statut** : jalon synthétique terminé. Aucune classe acceptée. La fonction HEIC n'est pas livrée. Le chantier reste ouvert pour une reprise : l'écriture HEIC est un objectif à poursuivre. T008 à T011 restent non exécutées. Pas de copie réelle. Pas d'intégration.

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
