# Contrat : lecture des personnes dans les métadonnées

**Statut** : implémenté et clôturé le 2026-12-02 (validation manuelle de l'utilisateur, `verification.md`, section 3 bis). Les URI d'espaces de noms
sont vérifiés **par niveaux** (`research.md`, 2 bis) : l'IPTC Extension est **normatif** ; Microsoft (préfixes
seulement) et MWG sont **confirmés par ExifTool et Exiv2**, la spécification MWG elle-même n'ayant pas pu être
obtenue. Les constats de lecture viennent de fichiers **synthétiques**, jamais d'un fichier d'outil réel : la
compatibilité avec les fichiers réels de digiKam **n'est pas acquise**.

Prolonge `specs/003-photo-keywords/contracts/lecture-mots-cles.md` (rattachement des sidecars, provenance,
états, relecture) : **tout ce que ce contrat ne redit pas est inchangé**.

## 1. Garanties

1. **Lecture seule** : aucun fichier créé, modifié, supprimé ou renommé ; aucun sidecar créé.
2. **Aucune reconnaissance** : seuls des noms **inscrits** sont lus. Aucune détection, aucun modèle.
3. **Mêmes fichiers, même passage** que les mots-clés : un fichier n'est pas ouvert deux fois.
4. **Rien d'inventé** : un paquet incompréhensible ne produit **aucun nom** et le dit (lecture « potentiellement
   incomplète » : `regions_not_interpreted`, `mwg_names_unsupported`), jamais « aucune personne » ni « visages
   sans nom ». Les noms correctement lus dans les autres structures ou le sidecar sont **conservés**.
6. **Aucune géométrie persistée** : la zone est lue pour être jugée valide ou non, puis oubliée.
5. **Un nom n'est pas un mot-clé** : aucune valeur de `dc:subject`, `lr:hierarchicalSubject`,
   `digiKam:TagsList` ni `MicrosoftPhoto:LastKeywordXMP` n'est lue comme personne.

## 2. Formats lus (périmètre confirmé le 2026-12-02)

Lecture **par URI d'espace de noms**, jamais par préfixe (H4). URI figés à T001 ; niveau de preuve de chacun :
`research.md`, 2 bis (**N** normatif, **C** confirmé par outil, **O** observé) :

| Espace | URI |
|---|---|
| MWG régions | `http://www.metadataworkinggroup.com/schemas/regions/` (**C**) |
| `stArea` (zone) | `http://ns.adobe.com/xmp/sType/Area#` (**C**) |
| `stDim` (dimensions) | `http://ns.adobe.com/xap/1.0/sType/Dimensions#` (**C**, non lu : sans effet sur un nom) |
| Microsoft `RegionInfo` | `http://ns.microsoft.com/photo/1.2/` (**C**) |
| Microsoft liste `Regions` | `http://ns.microsoft.com/photo/1.2/t/RegionInfo#` (**C**) |
| Microsoft région | `http://ns.microsoft.com/photo/1.2/t/Region#` (**C**) |
| IPTC Extension | `http://iptc.org/std/Iptc4xmpExt/2008-02-29/` (**N**) |

**Limite d'`XMLParser`** (essai, `research.md`, 3.2) : l'URI d'un attribut n'est pas fourni ; l'extracteur
analyse **sans** traitement d'espaces de noms (`shouldProcessNamespaces = false`), résout lui-même les
préfixes à partir des `xmlns`, **dans une portée qui suit l'imbrication** (une redéclaration dans un élément
imbriqué vaut pour cet élément et ses descendants, puis le préfixe retrouve sa valeur précédente) ; les
**entités externes ne sont jamais résolues** (`shouldResolveExternalEntities = false`).

| Schéma | Élément | Nom | Zone | Repère |
|---|---|---|---|---|
| `mwg` | `Regions` > `RegionList` (suite de structures) de l'espace MWG `…/schemas/regions/` | `Name` | `Area` (structure `stArea`) : `x`, `y`, `w`, `h`, `unit` — **lue pour valider, jamais conservée** | `x`, `y` = **centre** ; unité autre que `normalized` : zone invalide. `AppliedToDimensions` **n'est pas lu** |
| `mp` | `RegionInfo` > `Regions` (liste de structures) de l'espace Microsoft `…/photo/1.2/` | `PersonDisplayName` | `Rectangle` : chaîne « x, y, w, h » — **lue pour valider, jamais conservée** | coin **supérieur gauche** (rapporté, non confirmé) |
| `iptc` | `PersonInImage` (liste de chaînes) de l'IPTC Extension | chaque chaîne | aucune | sans objet |

**Seules les régions MWG de `Type = Face` sont des personnes** (FR-004). `Pet`, `Focus`, `BarCode`, type
absent ou inconnu : **ignorés** (ni comptés, ni signalés). Les régions Microsoft n'ont pas de type : toute
entrée avec un `PersonDisplayName` est un nom ; une entrée sans nom est un **visage sans nom**.

Formats d'image (**confirmés par l'utilisateur le 2026-12-02**, `research.md`, 3.3) :

| Format | MWG | Microsoft | `PersonInImage` |
|---|---|---|---|
| JPEG, TIFF, PNG | lu | lu | lu |
| HEIC | noms **non pris en charge**, signalé | lu | lu |
| HEIF | comme HEIC, **sous réserve** : fixture adaptée seulement, non présenté comme vérifié | lu | lu |
| GIF, WebP | XMP embarqué non lu | — | — |

**Sidecar** `.xmp` : tout rattaché et retenu (règles de la 003), **quel que soit le format de l'image** ; pour
GIF et WebP, c'est la **seule** source de personnes. Lorsqu'une limitation MWG est détectée, les noms lus
dans les autres structures ou dans le sidecar sont conservés ; la photo porte « Lecture des noms de personnes
potentiellement incomplète ». Aucune fiche ni aucun texte de l'application ne promet davantage.

### 2.1. Sérialisations RDF acceptées (H3, T003)

Une structure XMP peut être écrite de quatre façons ; l'extracteur DOIT lire **les quatre** et **ne rien
déduire du préfixe** :

1. éléments simples dans un `rdf:li` > `rdf:Description` imbriqué ;
2. `rdf:parseType="Resource"` sur l'`rdf:li` ;
3. propriétés **en attributs** de l'`rdf:Description` ou du `rdf:li` ;
4. mélange d'éléments et d'attributs.

Chaque forme a une fixture (T001, T003). **Ces formes sont celles auxquelles on a pensé** : elles ne
prouvent pas qu'un logiciel donné n'en écrit pas une cinquième.

## 3. Extracteur pur

```text
PeopleXMPExtractor.extract(from packet: Data, container: KeywordContainer, mwgNamesReliable: Bool = true) -> PeopleExtraction?

PeopleExtraction {
  people:                 [RawPerson]   // dans l'ordre du fichier, schéma par schéma
  regionsNotInterpreted:  Bool          // l'élément des régions a du contenu, aucune région exploitable
  mwgNamesUnsupported:    Bool          // régions MWG d'une image HEIC/HEIF : le nom n'est pas rendu par ImageIO
}
RawPerson { container, schema, ord, value: String, isRegion: Bool, region: RawRegion? }
RawRegion { anchor: center|corner, x, y, w, h: Double? }   // transitoire : sert à valider, n'est jamais stocké
```

Les visages sans nom ne sont pas comptés par l'extracteur : une région `Face` sans nom donne un `RawPerson` à
valeur vide, que la consolidation compte (`unnamedFaces`). `nil` : paquet trop gros, trop profond ou mal formé.

Règles :

- **Entrée** : un paquet XMP (octets). **Pas d'ImageIO**, pas de fichier. XML mal formé → aucune personne,
  `nil` (un sidecar mal formé est traité **en amont** : sidecar illisible ; pour une image, un paquet que
  l'extracteur refuse rend la lecture « potentiellement incomplète », jamais « aucune personne »).
- `XMLParser` avec `shouldProcessNamespaces = false` (préfixes résolus par l'extracteur, portée imbriquée),
  `shouldResolveExternalEntities = false` ; bornes : 32 Mio et profondeur 64 ; aucun accès réseau ni fichier.
  Vérifié par `PeopleXMPExtractorTests` (préfixe redéfini dans un élément imbriqué, entité externe non résolue).
- Les nombres sont lus **sans locale** (`.` décimal), les chaînes Microsoft « x, y, w, h » découpées sur `,`.
  Une valeur non numérique donne `nil` (zone invalide, pas d'échec).
- `regionsNotInterpreted` : l'élément `Regions` (MWG) ou `RegionInfo` (MP) existe **et** aucune région n'en a
  été extraite alors qu'il n'est pas vide. Un `RegionList` **vide** n'est pas « non interprété ».
- `PersonInImage` : chaque `rdf:li` non vide est un nom ; la liste vide donne aucun nom, sans réserve.

## 4. Consolidation (module `CullingCore`, pure)

À partir des `RawPerson` de toutes les sources retenues d'une photo :

1. **Nettoyer** la valeur comme un mot-clé (`KeywordNormalization.clean` : contrôles, espaces, NFC) ;
   **ignorer** un nom vide ou de plus de 200 caractères (visage compté sans nom si c'était une région).
2. **Forme de comparaison** `name_key` = `KeywordNormalization.comparisonForm` ; **jamais** de découpage
   sur `/` ou `|`.
3. **Valider la géométrie** (FR-006) : quatre nombres finis ; `w > 0`, `h > 0` ; pour `center` :
   `x − w/2 ≥ −ε`, `x + w/2 ≤ 1 + ε`, idem `y`/`h` ; pour `corner` : `x ≥ −ε`, `x + w ≤ 1 + ε`, idem `y`/`h` ;
   `ε = 0,001` ; unité MWG autre que `normalized` : invalide. Valide → `region = valid` ; non valide ou
   incomplet → `region = invalid`, nom **conservé** ; absente → `none`. **Dans tous les cas la géométrie n'est
   pas stockée.**
4. **Ne dédoublonner aucune ligne de `src_person`** (une ligne par `(container, schema, ord)`) : la
   provenance reste complète. Le **dédoublonnage se fait à la lecture** (`COUNT(DISTINCT asset_id)`, liste de
   la photo regroupée par `name_key`).
5. Sorties : lignes `src_person`, `unnamed_faces` (**forcé à 0 si la lecture est limitée**), `invalid_regions`,
   `regions_not_interpreted`, `mwg_names_unsupported`.

## 5. États, avertissements et textes

`PhotoPeopleInfo.resolve(imageStatus, sidecars, rows, unnamedFaces, invalidRegions, regionsNotInterpreted,
mwgNamesUnsupported)` (**pure**, comme `PhotoKeywordInfo.resolve`) :

| Cas (dans cet ordre) | État |
|---|---|
| pas de ligne `src_person_read` | `pending` |
| au moins un nom retenu | `withPeople` |
| `imageStatus = read` et aucun sidecar illisible | `noPerson` ; **avec limitation** (« Aucune personne lue » + avertissement) si `regionsNotInterpreted` ou `mwgNamesUnsupported` |
| sinon (image illisible, GIF ou WebP sans nom de sidecar, sidecar illisible) | `unread` |

Avertissements (jamais des provenances) : `sidecarUnreadable(nom)`, `imageUnreadable`,
`imageFormatUnsupported`, `namesPotentiallyIncomplete(regionsNotInterpreted | mwgNamesUnsupported)`.
`unnamedFaces` et `invalidRegions` sont des compteurs de la photo. Les avertissements de rattachement de la
003 (`ambiguous`, `superseded`) restent **dans le bloc des mots-clés** : ils ne changent rien aux personnes.

Texte de la limitation, **exact** : « Lecture des noms de personnes potentiellement incomplète ». Elle ne conclut
jamais « aucune personne inscrite » ni « visages sans nom ».

## 6. Écriture

Dans **la transaction de `writeKeywordRead`** (une par photo) : supprimer `src_person` et `src_person_read`
de la photo, puis insérer. `PhotoKeywordRead.people == nil` (appelant sans personnes) : **rien** n'est écrit
pour les personnes, la photo reste « à lire ». Une lecture `stale` ou une photo disparue n'écrit rien.

Refus (`KeywordCatalogError.invalidRead`) : un nom d'`image` alors que l'image n'est pas `read` ; un nom de
`sidecar` alors qu'aucun sidecar n'est `ok` ; `iptc` avec une zone.

## 7. Relecture

`photosNeedingKeywordRead` : une condition **ajoutée** : la photo n'a pas de ligne `src_person_read`.
Toutes les autres conditions (taille, date, sidecar, `retryUnreadable` avec « Actualiser ») valent
**inchangées** et déclenchent une relecture **complète** (mots-clés et personnes).

## 8. Ce que ce contrat ne promet pas

Les noms de personnes d'un XMP **embarqué corrompu** (V3) ni d'un **XMP étendu** (H5) ; les noms MWG d'un HEIC
ou HEIF ; un vrai fichier HEIF (non essayé) ; la même personne sous deux orthographes ; la géométrie des
zones ; ce que contiennent les vrais fichiers de vrais outils, **digiKam compris** : les fixtures prouvent
uniquement les cas testés.
