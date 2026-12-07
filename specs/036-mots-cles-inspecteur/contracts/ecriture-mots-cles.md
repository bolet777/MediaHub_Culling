# Contrat : écriture des mots-clés dans les photos

L’association locale est enregistrée avant toute tentative d’écriture. Ce contrat ne s’applique que si `AccordMotsCles.enabled` est vrai et que le signet d’écriture de la bibliothèque se résout. Il ne crée ni ne réécrit de sidecar.

L’exception 2.10.0 autorise cette écriture. Une ligne de la matrice reste un candidat tant que les tests d’écriture et de préservation de ce format ne passent pas. Une valeur lue dans `dc:subject` n’est pas une écriture IPTC et n’est pas un sidecar.

## Matrice

Constat du 2026-12-07, après `KeywordFileWriteTests` et `KeywordWriteActivationTests` sur fixtures temporaires. L’écriture passe par `KeywordFileWrite` et `KeywordXMP`. Les écrivains de note et de décision ne reçoivent pas cette charge. Une valeur dans `dc:subject` n’est pas une écriture IPTC et n’est pas un sidecar. Un nom saisi qui contient `/`, `|` ou `›` reste un seul `dc:subject`. Un chemin de plusieurs composants n’est ajouté que dans un champ hiérarchique déjà présent. Ce cas est vérifié, y compris par ExifTool, sur JPEG, PNG, TIFF et HEIC ImageIO. Il n’est pas aplati dans `dc:subject`.

| Format | Étoiles aujourd’hui | Mots-clés | Décision |
|---|---|---|---|
| JPEG `.jpg` / `.jpeg` baseline ou progressif, sans index MPF, au plus un paquet XMP standard | oui, champs de note seulement | `dc:subject` ajouté, relu par l’application et par ExifTool 13.36. Scan compressé identique, hors décodage des pixels. `xmp:Rating`, `digiKam:PickLabel` et `xmp:Label` restent. IPTC `Keywords` absent. Sidecar préexistant inchangé. Chemin ajouté dans `lr:hierarchicalSubject`, `digiKam:TagsList` et `MicrosoftPhoto:LastKeywordXMP` déjà présents, confirmé par ExifTool, sans entrer dans `dc:subject` | admis sur fixture synthétique |
| HEIC ImageIO, une image, avec ou sans carte de gain | oui, image principale | `dc:subject` relu par l’application et par ExifTool. Pixels et octets de carte de gain identiques. Aucun sidecar. IPTC non augmenté | admis sur ces fixtures |
| HEIC fabriqué de la famille « carte de gain, XMP sans marge », avec un XMP auxiliaire | la note y est essayée ailleurs | `prepare` n’écrit que l’XMP principal et laisse l’XMP auxiliaire, les images et la note auxiliaire. `ecrire` ne confirme pas la relecture : le fichier revient à l’octet près | pas une écriture réussie. Rien n’est laissé à moitié |
| PNG et TIFF ImageIO | oui | `dc:subject` relu par ExifTool. PNG : IDAT et images auxiliaires identiques. TIFF : balises hors XMP identiques. Le TIFF d’ImageIO peut déjà porter un IPTC `Keywords` : il n’est pas augmenté. Hiérarchie déjà présente complétée, confirmée par ExifTool, sans aplatissement. Aucun sidecar créé ; un sidecar déjà là est inchangé | admis sur ces fixtures |
| JPEG à paquet XMP étendu, MPF, ou structure refusée pour la note | non | la porte de structure du JPEG de note est réutilisée | refusé par cette porte. Cas non rejoué dans `KeywordFileWriteTests` |
| HEIC refusé pour la note (`cdsc` ambigu, classe non comprise) | non | la même porte refuse avant remplacement | refusé. Cas non rejoué pour les mots-clés |
| DNG, GIF, WebP, RAW, BigTIFF | non | quelques octets nommés `.gif`, `.dng`, `.webp` et `.cr2` restent inchangés, raison « format refusé ». Ce n’est pas l’analyse d’un vrai DNG, WebP ou RAW. BigTIFF n’a pas de fixture dans cette suite | refusé par l’extension, essai vert sur ces quatre noms |
| Fichier seulement IPTC, ou IPTC à côté d’un XMP | la note ne passe pas par l’IPTC | rien n’écrit IPTC. ExifTool ne voit pas `IPTC:Keywords` après l’ajout XMP | non écrit. L’avertissement de lecture incomplète reste. L’association locale reste |
| Sidecar `.xmp` | jamais écrit | jamais créé ni modifié. Un sidecar déjà là reste octet pour octet sur le JPEG d’essai | inchangé |
| Chemin de plusieurs composants sans champ hiérarchique | — | fichier JPEG inchangé, raison « la hiérarchie n'est pas écrite ». L’association locale reste | refusé, essai vert |
| Chemin de plusieurs composants avec un champ hiérarchique déjà présent | — | ajouté sur JPEG, PNG, TIFF et HEIC ImageIO, relu par ExifTool, sans `dc:subject` nouveau pour ce chemin | admis sur ces fixtures |

Un refus laisse `SuiviMotCle.relation` à `failed` avec une raison précise, et laisse `AssociationCulling`.

## Champs

- Nom d’un seul composant : une valeur ajoutée à `dc:subject`, sans créer d’autre champ. Si `dc:subject` existe et n’est pas une liste comprise, le fichier est refusé plutôt que la liste remplacée.
- Doublon : `KeywordNormalization.comparisonForm` de chaque valeur déjà dans le champ cible. Si l’identité existe, ne pas ajouter une seconde valeur et ne pas changer le libellé déjà écrit.
- Chemin de plusieurs composants : l’ajouter seulement dans un champ hiérarchique déjà présent sur ce fichier et déjà compris à la lecture : `lr:hierarchicalSubject` séparé par `|`, `digiKam:TagsList` ou `MicrosoftPhoto:LastKeywordXMP` séparés par `/`. Ne pas créer ces champs s’ils sont absents. Ne pas copier le chemin dans `dc:subject`. S’il n’y a aucun de ces champs, `failureReason` dit que la hiérarchie n’est pas écrite.
- Un nom saisi qui contient `/`, `|` ou `›` reste un seul composant de `dc:subject`. Il n’est pas découpé.
- Absorption : si le fichier a exactement un chemin hiérarchique qui se termine par le nom simple, ne pas écrire ce nom dans `dc:subject`. La lecture actuelle l’absorberait dans ce chemin. L’association du nom simple reste dans Culling, distincte, et le message le dit.
- IPTC Keywords : non écrit.
- Ancêtres : non écrits, sauf si la personne a associé cet ancêtre lui-même.

## HEIC

Même porte que la note : item XMP qui décrit l’image principale (`pitm`, et au plus le groupe `altr` déjà admis). Les items d’une image auxiliaire, leurs mots-clés et le reste de leurs métadonnées ne changent pas. Un `cdsc` ambigu refuse avant écriture.

## Préservation

Le remplacement ne modifie pas les pixels, le contenu compressé, les profils, l’orientation, `xmp:Rating` et les autres champs de note, `digiKam:PickLabel`, ni une propriété non comprise. La vérification compare ces zones avant d’annoncer un succès. Si elle échoue, l’original est remis lorsque la sauvegarde correspond encore au fichier. La sauvegarde reste hors du dossier de photos, comme pour les notes.

## Sidecar

S’il existe, il n’est pas ouvert en écriture. La lecture continue de réunir l’image et le sidecar retenu, et d’écarter un sidecar ambigu, illisible ou remplacé par un plus récent. Un mot-clé écrit seulement dans l’image apparaît comme provenant de l’image. Un mot-clé qui n’est que dans le sidecar reste de cette provenance. L’interface le dit quand un sidecar retenu existe, pour ne pas laisser croire que l’image seule porte tout.

## Rapprochement

`AccordFichier.pathKeys` est l’ensemble lu dans le fichier au dernier succès. `AccordFichier.writtenKeys` est la part que Culling y a fait écrire.

Avant le remplacement, relire le fichier :

| Observation | Effet |
|---|---|
| `path_key` absent du dernier accord et présent maintenant | mot-clé externe nouveau : le garder dans le fichier écrit |
| `path_key` dans `writtenKeys` et absent maintenant | retiré ailleurs après synchronisation : ne pas le réécrire. `SuiviMotCle.relation` = `conflict` si l’association locale existe encore. Les deux restent visibles |
| `path_key` dans `pathKeys` mais pas dans `writtenKeys`, et absent maintenant | préexistant retiré ailleurs : ne pas le réintroduire. Pas un conflit d’association si Culling ne l’a pas ajouté |
| association locale absente du fichier, jamais vérifiée | `pending`, elle peut être écrite |
| association déjà `verified` et toujours dans le fichier | ne pas réécrire |

Aucun des deux côtés n’est choisi à la place de la personne en cas de conflit. La suppression d’association n’est pas proposée.

## Ordre et bilan

`FileActivitySerializer` est le même verrou que les notes, les décisions, la découverte et l’indexation. Une photo n’a qu’un remplacement à la fois. L’édition des mots-clés part des octets courants et ne retire pas la note ni `PickLabel`. L’inverse vaut pour les écrivains de note et de décision : ils ne retirent pas `dc:subject` ni un champ hiérarchique qu’ils ne sont pas chargés de modifier.

Une demande identique déjà `pending` ou en cours pour le même couple photo et `path_key` n’est pas relancée.

La cible du bilan est `CibleAjout.photoIDs`. Le résultat sépare vérifiés, en attente et échecs. Il ne dit pas qu’une photo manquante ou refusée a été écrite.

## Relecture

La relecture de succès est d’abord celle de l’application. Si `exiftool` est disponible, une seconde lecture indépendante confirme les mêmes ajouts et la présence des mots-clés préexistants conservés. S’il est absent, le test est sauté et le compte rendu le dit. Il n’est pas simulé.

Les essais utilisent des copies et un catalogue temporaires. Aucune photothèque personnelle.
