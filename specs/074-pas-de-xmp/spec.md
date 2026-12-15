# Feature Specification: Pas de XMP

**Feature Branch**: `074-pas-de-xmp` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15 (contrôle manuel réussi)

**Input**: décision de l'auteur du 2026-12-15 : « on ne lit pas les mots-clés et les personnes dans les fichiers .xmp. PAS DE XMP. » Suite de [072](../072-regle-unique-relecture/spec.md), où la note d'une photo a cessé de venir d'un fichier annexe. Après 072, Culling lisait encore, dans les `.xmp` voisins, les mots-clés et les personnes.

**Mesure avant** (2026-12-15, catalogue de l'auteur, lecture seule) : 96 803 photos. 73 `.xmp` rattachés : 69 lus, 2 ambigus, 1 écarté, 1 illisible. **67 photos** ont des mots-clés qui ne viennent que d'un `.xmp` (1 240 lignes, par exemple « Monochrome », « Mur », « Plante »). Aucune personne ne vient d'un `.xmp`.

**Constitution** : amendement 3.1.0 (principe IV) : les mots-clés et les personnes d'une photo sont ceux de l'image ; Culling ne lit aucun fichier `.xmp`.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Les mots-clés et les personnes viennent de l'image (Priority: P1)

Une photo accompagnée d'un `.xmp` voisin montre les mots-clés et les personnes de l'image, et rien du `.xmp`. Le `.xmp` n'est ni ouvert ni lu, quel que soit son contenu (valide, vide, mal formé, ambigu).

**Independent Test**: `KeywordIndexingTests`, `PeopleIndexerTests`.

**Acceptance Scenarios**:

1. **Given** un JPEG avec le mot-clé « Image » et un `.xmp` voisin avec « Annexe », **When** la bibliothèque est lue, **Then** la photo porte « Image » seulement.
2. **Given** un `.xmp` voisin qui nomme une personne, **When** la bibliothèque est lue, **Then** cette personne n'est pas associée à la photo.
3. **Given** un `.xmp` mal formé ou qui pourrait concerner plusieurs photos, **When** la bibliothèque est lue, **Then** aucun avertissement ne le mentionne et la photo n'est pas « non lue » à cause de lui.

---

### User Story 2 - Ce qui venait d'un `.xmp` disparaît à la relecture suivante (Priority: P1)

Une photo lue avant 074 avec des mots-clés ou des personnes tirés d'un `.xmp` est relue une fois à la lecture suivante de sa bibliothèque, même si l'image n'a pas changé. Ensuite, elle ne porte plus que ce que dit l'image.

**Acceptance Scenarios**:

1. **Given** une photo dont le catalogue garde un `.xmp` rattaché et ses mots-clés, **When** la bibliothèque est relue, **Then** la photo est relue, les mots-clés du `.xmp` disparaissent et plus aucun `.xmp` n'est rattaché.
2. **Given** cette relecture faite, **When** la bibliothèque est relue encore, **Then** la photo n'est pas relue.
3. **Given** une association de mot-clé posée dans Culling, **When** la photo est relue, **Then** elle reste (famille `cull_`).

---

### User Story 3 - L'écriture d'un mot-clé ignore le `.xmp` (Priority: P2)

L'écriture d'un mot-clé dans l'image ne lit plus le `.xmp` voisin, ni avant ni après le remplacement.

### Edge Cases

- GIF et WebP : leur XMP intégré n'était déjà pas lu ; leurs mots-clés venaient seulement d'un `.xmp`. Ils n'en ont plus.
- DNG avec `.xmp` : ses mots-clés intégrés restent lus ; ceux du `.xmp` ne le sont plus.
- Un `.xmp` n'a jamais été une photo : la découverte ne le compte toujours pas.
- Un ancien motif d'échec d'écriture de mot-clé « sidecar » déjà enregistré reste lisible.
- Les tables `src_sidecar`, les avis « sidecar » et les colonnes de note du fichier annexe restent dans le catalogue ; elles se vident à la relecture et sont retirées plus tard (hors périmètre).

## Requirements *(mandatory)*

- **FR-001** : la découverte ne relève plus les fichiers `.xmp`.
- **FR-002** : la lecture des mots-clés et des personnes ne lit que l'image ; le rattachement des `.xmp` aux photos est retiré.
- **FR-003** : le lecteur de métadonnées n'a plus de lecture de `.xmp` (mots-clés, personnes, note).
- **FR-004** : une photo dont le catalogue garde un `.xmp` rattaché est à relire ; une fois relue, elle n'en garde aucun.
- **FR-005** : l'écriture d'un mot-clé ne lit plus le `.xmp` voisin.
- **FR-006** : les associations posées dans Culling ne changent pas.
- **FR-007** : constitution 3.1.0, principe IV.

## Success Criteria *(mandatory)*

- **SC-001** : aucune lecture de `.xmp` dans `Sources` (recherche de `readSidecar`, `SidecarMatcher`, `SidecarFile`, `"xmp"` dans la découverte).
- **SC-002** : un `.xmp` voisin, valide ou non, ne change ni les mots-clés, ni les personnes, ni l'état « lue » d'une photo.
- **SC-003** : une photo déjà lue avec un `.xmp` est relue une seule fois et perd ses valeurs `.xmp`.
- **SC-004** : passe complète verte.

## Hors périmètre

- Retrait du stockage resté vide (`src_sidecar`, `src_file_rating.sidecar_*`, `KeywordSources.sidecar`, avis et textes « sidecar ») : migration à part.
- Les `.xmp` sur le disque ne sont ni modifiés, ni déplacés, ni effacés.
