# Feature Specification: Pastilles retirables et menu d'ajout des mots-clés

**Feature Branch**: `098-retrait-mots-cles-inspecteur` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-20

**Status**: Implémentée le 2026-12-20 ; validée manuellement par l'auteur le 2026-12-20. [Vérification](verification.md).

**Input**: demande de l'auteur du 2026-12-20, avec une maquette agrandie (pastilles « Architecture × », « People › Sarah × », menu à recherche fixe, nom en texte principal, chemin parent en texte secondaire, « + » ou coche en fin de ligne). Refaire la section « Mots-clés » de l'inspecteur et son menu d'ajout ; retirer une association par la croix d'une pastille ; annuler et rétablir par ⌘Z et ⇧⌘Z.

**Décision de l'auteur** (2026-12-20) :

- **Q1** : la croix retire **l'association enregistrée dans Culling seulement**. Un mot-clé inscrit dans le fichier image (lu dans la photo, ou ajouté par Culling puis écrit et vérifié) garde une croix visible mais inactive, avec une infobulle qui l'explique. Aucun fichier n'est modifié ; pas d'amendement de la constitution. Ceci lève, pour les seules associations Culling, la ligne « Suppression d'une association : hors périmètre » de la [036](../036-mots-cles-inspecteur/spec.md).

## Constat avant (2026-12-20, lu dans le code)

- Une pastille réunit deux sources : `src_tag` (lu dans le fichier, `assigned = 1`) et `cull_keyword` (posé dans Culling). `Catalog.fetchKeywordInfo` les fusionne en `PhotoKeyword(sources:addedInCulling:)`.
- Les mots-clés de la bibliothèque sont **dérivés** des associations (`fetchLibraryKeywords`) : retirer la dernière association d'un mot-clé créé dans Culling le ferait disparaître du menu.
- Aucun retrait n'existait. L'ajout passait par `KeywordPickerModel` (cibles figées à l'ouverture, `INSERT OR IGNORE`).
- ⌘Z : `GroupActionModel.undoManager`, un niveau, servi par `GridCollectionView.undoManager` au menu Édition.
- `AppModel.swift` : 3 964 lignes (plafond dépassé, hotspot connu).

## Comportement

### Pastilles (section ouverte)

- Une pastille par mot-clé ; le nom filtre la grille (inchangé) ; une croix « × » à droite. Survol de la croix : cercle et croix terracotta.
- Sélection multiple : une pastille présente sur une partie seulement a un fond vide et un contour cuivre (inchangé) ; son infobulle donne « sur N des M photos sélectionnées ».
- La croix retire l'association Culling des photos ciblées **qui l'ont et dont le fichier ne porte pas ce mot-clé**. Les autres photos ne sont pas touchées. Si aucune photo ciblée n'est concernée, la croix est inactive (infobulle « Inscrit dans le fichier de l'image… »).
- Un retrait qui laisse le mot-clé sur des photos (fichier) affiche un avis sous les pastilles ; il s'efface au changement de sélection ou au geste suivant.
- Le mot-clé reste dans la bibliothèque : registre `cull_keyword_known` (famille `cull_`, migration v27, rempli depuis `cull_keyword` existant). Il reste proposé dans le menu avec un compte nul ; la liste au-dessus de la grille ne montre toujours que les mots-clés portés.
- Pastilles du résumé (section fermée) : inchangées, sans croix (une ligne, « +N »).

### Menu d'ajout

- Plus de paragraphe « L'ajout est enregistré dans Culling… ».
- Recherche en tête, fixe pendant le défilement : loupe, fond contrasté, coins arrondis, contour terracotta au focus. Elle prend le clavier à l'ouverture.
- Filet discret sous la recherche ; liste de hauteur bornée (228 pt), défilante.
- Ligne : nom (dernier élément du chemin) en texte principal, chemin parent (« auto › fr-FR ») en texte secondaire. Libellés des données, non modifiés.
- Fin de ligne : « + » absent, tiret cerclé partiel, coche sur toute la sélection.
- Clic ou Entrée sur une ligne absente ou partielle : ajout aux photos ciblées qui ne l'ont pas, sans doublon. Une coche ne fait rien ; le retrait passe par la croix de la pastille.
- Le menu reste ouvert et garde sa recherche ; pastilles et résultats se relisent aussitôt.
- Clavier : ↑ ↓ (sans boucle), Entrée ajoute la ligne surlignée, Échap ferme et rend le clavier à la grille. Survol et ligne surlignée partagent le même fond (`Theme.selectedRow`).
- « Créer “…” » : inchangé (seulement sans résultat).

### Annuler / rétablir

- Chaque ajout et chaque retrait entre dans un historique propre aux mots-clés (`KeywordEditModel`, 50 niveaux). « Annuler » un ajout ne retire que ce qu'il a ajouté ; « Annuler » un retrait remet les lignes à l'identique (date d'ajout, état d'écriture, raison d'échec).
- ⌘Z / ⇧⌘Z : sur la grille, par le menu Édition (`AppModel.activeUndoManager`) ; dans la recherche du menu, le champ les passe à l'historique quand il a une entrée, sinon à l'édition du texte.
- Une seule main sur ⌘Z : un geste sur les mots-clés fait expirer l'annulation groupée des décisions ; une nouvelle annulation groupée efface l'historique des mots-clés. Changer de bibliothèque l'efface aussi.
- Rétablir un ajout repropose l'écriture dans les fichiers comme un ajout (accord de la 036 / 091 inchangé). Annuler un ajout déjà écrit dans un fichier ne le retire pas du fichier : avis « reste sur N photos ».

## Exigences

- **FR-001** : la croix MUST retirer seulement des lignes `cull_keyword`, jamais une donnée `src_` ni un fichier.
- **FR-002** : une photo dont le fichier porte le mot-clé (`src_tag.assigned = 1`) MUST garder son association.
- **FR-003** : un ajout MUST n'insérer que pour les photos ciblées qui ne l'ont pas (`inserted`), sans doublon.
- **FR-004** : annuler puis rétablir MUST rendre le catalogue identique ligne pour ligne.
- **FR-005** : tous les textes, infobulles et libellés d'accessibilité passent par `Localizable.xcstrings` (fr + en, pluriels par variantes).
- **FR-006** : la logique (catalogue, règles, lignes du menu, historique) est hors des vues : `CatalogKeywordRemoval`, `KeywordSelectionRules.removableCounts`, `KeywordPickerList`, `KeywordEditModel`.

## Cas limites

- Écriture de fichier en cours sur une photo dont on retire l'association : un remplacement déjà engagé se termine ; à la relecture, le mot-clé vient du fichier et la croix devient inactive. Une écriture non engagée ne part pas (le plan relit les associations).
- Un mot-clé vérifié puis retiré ailleurs (conflit) n'est plus dans le fichier : la croix le retire. L'accord de fichier (`cull_keyword_file`) n'est pas modifié : une réintroduction silencieuse reste impossible (036, FR-023).
- Photo sortie du catalogue entre le geste et « Rétablir » : ignorée.
- Menu ouvert : les cibles restent celles figées à l'ouverture (036), pour l'ajout comme pour la croix. Un changement de sélection ferme le menu (correctif du 2026-12-20) : il ne montre jamais les coches d'une photo qui n'est plus sélectionnée ; « + » le rouvre sur la nouvelle sélection.

## Hors périmètre

- Retirer un mot-clé d'un fichier image (exigerait un amendement de la constitution).
- Supprimer, renommer ou fusionner un mot-clé pour toute la bibliothèque.
- Croix sur les pastilles du résumé de la section fermée.
