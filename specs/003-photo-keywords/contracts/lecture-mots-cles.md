# Contrat : lecture et consolidation des mots-clés

Ce contrat dit **ce qui est lu, comment, et ce qui en résulte**. Il ne dit pas
comment le code est découpé. Les tests de `plan.md` le vérifient sur des
fixtures temporaires. Aucune écriture dans un dossier de photos n'est permise,
quelle qu'en soit la raison (FR-006, FR-028).

## 1. Sources et champs pris en charge

| Source | Rattachement | Champs lus | Séparateur d'un chemin |
|---|---|---|---|
| **Image** : JPEG, HEIC/HEIF, TIFF, PNG (extensions `jpg`, `jpeg`, `heic`, `heif`, `tif`, `tiff`, `png`) | la photo elle-même | XMP intégré : `dc:subject` (à plat), `lr:hierarchicalSubject`, `digiKam:TagsList`, `MicrosoftPhoto:LastKeywordXMP` | `\|` pour `lr:hierarchicalSubject` ; `/` pour `digiKam:TagsList` et `MicrosoftPhoto:LastKeywordXMP` |
| **Image**, IPTC | idem | les mots-clés IPTC **que ImageIO expose** (`iptc:Keywords`) : ImageIO ne les rend que si le XMP n'a pas de `dc:subject` ; ils sont alors rendus **dans** `dc:subject`. **Décidé le 2026-12-01** : un bloc IPTC différent du XMP n'est pas lisible par ImageIO ; quand XMP et IPTC existent, l'IPTC est **déclaré non lu** et la lecture **potentiellement incomplète** (section 8 bis, `research.md`, 1 ter). Lecture directe de l'IPTC : différée | à plat |
| **Sidecar XMP** | voir section 2 | les quatre champs XMP ci-dessus (pas d'IPTC) | idem |
| GIF, WebP | — | **aucun champ intégré lu** (`image_status = unsupported`) ; leur sidecar est lu | — |

**Non lus, par choix** : `mediapro:CatalogSets`, `acdsee:categories`, `Exif XPKeywords`, `xmp:Rating`, personnes, régions, `facet:KeywordState`. Un mot-clé écrit par Facet dans `dc:subject` est lu comme un mot-clé de fichier.

Le détail de ce qu'ImageIO expose, et de ce qu'il n'expose pas, est dans
`research.md`, sections 1 et 1 bis.

## 2. Rattachement d'un sidecar

Un sidecar est un fichier `.xmp` (extension insensible à la casse) **du même
dossier** que la photo ; aucun autre dossier n'est cherché.

| Nom du sidecar | Rattaché à | Si plusieurs candidats |
|---|---|---|
| `nom.ext.xmp` (`photo.jpg.xmp`) | la photo **exacte** `nom.ext` | — |
| `nom.xmp` (`photo.xmp`) | la photo du dossier dont le **nom de base** est `nom`, **s'il n'y en a qu'une** | `nom.jpg` et `nom.heic` : le sidecar n'est rattaché à aucune ; chaque candidate reçoit une ligne `ambiguous` |
| `nom.ext.xmp` **et** `nom.xmp` pour la même photo | les deux candidats | le plus récemment modifié est retenu (`ok`), l'autre est `superseded`. À égalité de date : `nom.ext.xmp` |

Le nom de fichier est comparé en forme NFC, insensible à la casse. Un sidecar
sans photo est ignoré, sans anomalie. Un fichier caché (nom commençant par `.`)
est ignoré, comme les photos.

## 3. Lecture d'un sidecar

1. Lire le fichier. Échec de lecture, taille nulle : `unreadable`.
2. Valider que le contenu est du **XML bien formé en entier**. Sinon : `unreadable`. Un sidecar mal formé n'est **jamais** passé à l'analyseur de métadonnées : ImageIO en tire sinon un résultat partiel (`research.md`, section 1).
3. Analyser le paquet XMP. Échec : `unreadable`.
4. Extraire les quatre champs. Un sidecar valide sans aucun mot-clé est `ok` avec zéro valeur.

Un sidecar `unreadable` n'a **aucun** mot-clé retenu et ne masque rien de l'image.

## 4. Lecture de l'image

1. Format `gif` ou `webp` : `image_status = unsupported`, aucun champ intégré lu (décision conservée, `research.md`, 1 bis (c)).
2. Ouvrir l'image. Si l'image ne s'ouvre pas, ou si la photo est déjà « illisible » pour la découverte : `image_status = unreadable`. Un JPEG tronqué **avant** ses données de pixels est illisible ; tronqué **après**, il reste lisible et ses mots-clés, intacts, sont lus (`research.md`, 1 bis (b)).
3. Lire les métadonnées. Extraire les quatre champs XMP, par l'espace de noms de chaque champ (le préfixe écrit dans le fichier peut varier).
4. Les valeurs qu'ImageIO rend dans `dc:subject` sont consignées dans le champ `dc:subject`, sauf si `iio:hasXMP` est absent : elles sont alors consignées sous `iptc:Keywords`. Quand ImageIO rend l'IPTC dans `dc:subject` d'un XMP qui n'a pas ce champ, le champ consigné est `dc:subject` (imprécision connue de provenance de champ, pas de source : la source reste « image »).
5. Le lecteur rend aussi, **en clair**, `hasXMP` et `hasIIM` : s'ils sont tous deux vrais, un bloc IPTC existe qu'ImageIO a pu masquer. Si les deux sont vrais pour une image lue, `iptc_unread = 1` : voir la section 8 bis.
6. `image_status = read`.

Une métadonnée XMP abîmée dans une image lisible peut ne pas être détectée
(`research.md`, section 1) ; le résultat est alors « lue » avec ce que le
système a pu extraire. C'est une limite, pas une promesse.

## 5. Normalisation et chemins

Pour chaque valeur brute :

1. Retirer les caractères de contrôle (dont U+001F) ; la tabulation et les retours à la ligne deviennent des espaces.
2. Découper selon le séparateur du champ (`|` ou `/`) ; pas de découpage pour un champ à plat.
3. Pour chaque composante : retirer les espaces et retours extérieurs, réduire les espaces internes à un seul, convertir en NFC.
4. Une composante vide rend **tout le chemin** invalide : il est ignoré et compté dans `anomalies`. Une valeur vide ou faite d'espaces l'est aussi.
5. `path_key` : les composantes en minuscules (`lowercased()`), jointes par U+001F. `display_path` : les composantes telles qu'écrites (NFC), jointes par U+001F.

Conséquences : « Architecture » et « architecture » ont la même clé ;
« Église » composée ou décomposée aussi ; « Eglise » en a une autre ; `Lieux/Architecture`
(hiérarchique) et `Lieux/Architecture` (à plat) n'ont **pas** la même clé, le second est une
composante unique dont le nom contient `/` ; `Lieux/Architecture` et
`Styles/Architecture` sont deux mots-clés.

## 6. Consolidation de la photo (réunion des sources)

Entrée : les valeurs brutes des sources **utilisables** de la photo : l'image
(si `image_status = read`) et le sidecar retenu `ok`. Un sidecar `unreadable`,
`ambiguous` ou `superseded` n'apporte **aucune** valeur. Chaque valeur garde sa
source (`image` ou `sidecar`) et son champ.

1. Normaliser chaque valeur (section 5). Une valeur invalide est comptée dans `anomalies`.
2. **Réunir** : deux chemins de même `path_key`, quels que soient leur source et leur champ, n'en font qu'un. Ce chemin porte l'**ensemble** de ses sources (`image`, `sidecar` ou les deux). Les doublons d'un même champ se réduisent à un.
3. **Absorption d'un mot-clé plat** : un mot-clé plat (champ à plat, ou IPTC) qui n'est identique à aucun chemin d'une composante issu d'un champ hiérarchique est candidat. Soit *C* l'ensemble des chemins **d'au moins deux composantes** de la photo, **toutes sources réunies**, dont la **dernière composante** a la même clé que lui.
   - *C* compte **un seul** chemin : le mot-clé plat est absorbé par ce chemin, qui reçoit sa source.
   - *C* compte **deux chemins ou plus** : il n'y a pas de correspondance non ambiguë ; le mot-clé plat reste un mot-clé de premier niveau et les chemins restent distincts.
   - *C* est vide : il reste un mot-clé de premier niveau. Un mot-clé qui ne correspond qu'à une composante **intermédiaire** n'est pas absorbé non plus.
   - Un mot-clé plat dont le **nom contient** `/` ou `|` reste une seule composante ; son contenu ne sert jamais à le rattacher à un chemin.
4. **Orthographe de la photo** : pour chaque chemin, la forme la plus fréquente parmi celles lues dans la photo ; à égalité, la comparaison binaire des octets UTF-8 (la majuscule initiale d'abord). L'orthographe de la liste de la bibliothèque est choisie de la même manière, entre les photos (FR-013).
5. **Ancêtres** : chaque préfixe strict d'un chemin retenu est ajouté (`assigned = 0`), avec l'union des sources de ses descendants. Si le préfixe est aussi un chemin lu, il reste `assigned = 1`.

Les mots-clés IPTC suivent la section 1 et se consolident comme des mots-clés à plat.

## 7. Provenance et réunion des sources

| Image | Sidecar retenu (`ok`) | Mots-clés de la photo | Provenance |
|---|---|---|---|
| avec mots-clés | avec mots-clés | **les deux ensembles réunis** | chaque mot-clé : `image`, `sidecar` ou `image et sidecar` |
| avec mots-clés | sans mot-clé, illisible, ambigu, écarté ou absent | ceux de l'image | `image` |
| sans mot-clé, lue | avec mots-clés | ceux du sidecar | `sidecar` |
| illisible ou non prise en charge | avec mots-clés | ceux du sidecar | `sidecar`, et une ligne dit que l'image n'a pas pu être lue (ou que son format n'est pas pris en charge) |
| sans mot-clé, lue | sans mot-clé ou absent | aucun | « Aucun mot-clé » (sauf sidecar illisible) |
| illisible ou non prise en charge | sans mot-clé, illisible ou absent | aucun | « Mots-clés non lus » avec la cause |

**Aucune priorité entre sources.** Le sidecar ne masque pas l'image, et l'image
ne masque pas le sidecar. **Conséquence** : un mot-clé retiré d'une source mais
encore présent dans l'autre reste visible, avec la provenance de la source qui
le porte. La slice ne résout pas la synchronisation entre sources.

La réunion alimente `src_tag`, le filtre et la liste. Une photo est dans le
filtre d'un mot-clé si **l'une ou l'autre** de ses sources le porte.

## 8 bis. Lecture potentiellement incomplète (IPTC non lu)

- **Condition** : image `read` ET `iio:hasXMP` ET `iio:hasIIM`. Stockée dans `src_meta.iptc_unread`, recalculée à chaque lecture de l'image. Jamais pour une image `unreadable` ou `unsupported`.
- **Effets** : aucun sur les mots-clés lus, leur provenance, `src_tag`, la liste et le filtre. Une ligne d'avertissement s'ajoute au bloc de la photo : « Lecture potentiellement incomplète : les mots-clés IPTC de cette image ne sont pas lus. »
- **Ce n'est pas une provenance.** `image`, `sidecar` et `image et sidecar` ne changent pas ; l'avertissement n'est jamais porté par une ligne de mot-clé.
- **Sans mot-clé lu** : l'état reste « lue sans mot-clé » (distinct de « non lus »), mais le texte est « Aucun mot-clé lu », pas « Aucun mot-clé ».
- **Prudence** : levé sans savoir si l'IPTC porte autre chose que le XMP ; peut être en trop, jamais en moins pour les cas observés (`research.md`, 1 ter).
- **Bibliothèque** : le nombre de photos concernées est disponible (`keywordReadLimits`). Le filtre s'en sert pour signaler des résultats potentiellement incomplets (`filtre-mots-cles.md`, section 3).
- **Limite distincte** : un XMP intégré corrompu n'est pas détecté ; cet avertissement ne le couvre pas.

## 8. États de lecture présentés

| État | Condition | Texte du bloc (voir [filtre-mots-cles.md](filtre-mots-cles.md)) |
|---|---|---|
| Lecture à venir | pas de ligne `src_meta` | « Lecture des mots-clés en cours… » ou « à venir » |
| Lue avec mots-clés | `source` ≠ `none` | la liste, chaque mot-clé avec sa provenance ; les avis (sidecar illisible, ambigu, écarté, image non lue ou format non pris en charge) en dessous |
| Lue sans mot-clé | `image_status = read`, `source = none`, aucun sidecar `unreadable` (un sidecar ambigu ou écarté s'ajoute en avis) | « Aucun mot-clé » ; **« Aucun mot-clé lu »** et l'avertissement de la section 8 bis si `iptc_unread = 1` |
| Non lue | `source = none` et (`image_status` ≠ `read` ou un sidecar rattaché `unreadable`) | « Mots-clés non lus » et la cause : image illisible, format non pris en charge pour les mots-clés intégrés, sidecar illisible |
| Sidecar illisible | un sidecar rattaché est `unreadable` | message ajouté à l'état ci-dessus ; si aucune source ne donne de mot-clé, « non lus » |

Une photo `read` **avec** un sidecar `unreadable` et sans mot-clé n'est
**pas** « Aucun mot-clé » : le sidecar peut contenir ce qu'on ne sait pas lire.

## 9. Garanties

- **Lecture seule** : les seuls appels sur un dossier de photos sont des lectures (énumération, ouverture, lecture). Rien n'est créé, modifié, déplacé, renommé ni supprimé.
- **Idempotence** : relire un fichier inchangé donne des lignes identiques.
- **Incrémental** : une photo n'est relue que si sa taille ou sa date, ou son sidecar (présence, nom, taille, date, rôle), diffèrent de `src_meta` et `src_sidecar`. La taille et la date sont relevées **avant** la lecture. Un fichier non lu mais inchangé n'est relu que par « Actualiser ».
- **Atomicité** : l'écriture d'une photo est une transaction (`data-model.md`, V5).
- **Isolation** : aucune écriture dans `src_asset` ni `cull_decision`.
- **Panne** : une photo dont la lecture échoue est marquée `unreadable` (image) ou son sidecar `unreadable`, et la lecture continue.
- **Annulation** : à l'annulation, la photo en cours n'est pas écrite à moitié ; les photos déjà écrites restent.
- **Reprise** : une lecture interrompue reprend aux photos sans ligne ou périmées.
- **Ordre** (story 3) : `read_at` est l'instant où la lecture de la photo commence ; le catalogue refuse d'écrire une lecture dont `read_at` est antérieur à celui qu'il détient (`KeywordWriteResult.stale`). Une photo dont le fichier a disparu entre la découverte et la lecture n'est pas écrite (comptée « non relue »).
