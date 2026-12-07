# Recherche : mots-clés depuis l’inspecteur

Décisions pour [spec.md](spec.md). Aucune n’est laissée en `NEEDS CLARIFICATION`.

## 1. Où vivent les associations

**Decision**: Une table `cull_keyword` (`asset_id`, `path_key`, `display_path`, `added_at`), clé primaire `(asset_id, path_key)`, cascade quand la photo est retirée du catalogue. `storeKeywordRead` et `clearKeywordIndex` ne la touchent pas.

**Rationale**: `storeKeywordRead` efface `src_tag` et `src_keyword` de la photo puis les réécrit depuis la lecture. Un ajout rangé là disparaîtrait à la relecture. La constitution (IV) sépare une donnée lue d’une donnée choisie, et (III) interdit d’écrire les photos et les sidecars sans une décision explicite nouvelle. Cette slice refuse cette écriture. Le schéma de l’étude esquisse déjà une famille `cull_` pour un tag choisi.

**Alternatives considered**: Réécrire `src_tag` après chaque lecture pour réinjecter les ajouts (la lecture et le choix resteraient mélangés, et une reconstruction d’index les perdrait). Écrire le XMP ou un sidecar (interdit par le périmètre et par la constitution). Réutiliser l’esquisse `cull_tag (tag, origin)` avec une chaîne libre (l’identité des filtres est `path_key`, pas une chaîne plate ; `from_file` doublerait `src_tag` ; `from_ai` n’est pas demandé).

## 2. Portée du vocabulaire

**Decision**: Le sélecteur liste `keywords(inLibrary:)` de la bibliothèque affichée, étendu aux `path_key` qui n’existent que dans `cull_keyword` pour cette bibliothèque. Une autre bibliothèque ne les voit pas. Le même libellé peut exister des deux côtés.

**Rationale**: `fetchLibraryKeywords` filtre `src_asset.root_id`. Les collections sont déjà uniques par bibliothèque, pas pour tout le catalogue. Le filtre de grille et les collections intelligentes prennent le même `libraryId`.

**Alternatives considered**: Vocabulaire global du catalogue (un mot-clé créé dans une bibliothèque apparaîtrait dans une autre, contrairement aux listes et aux collections actuelles).

## 3. Identité et nom saisi

**Decision**: Réutiliser `KeywordNormalization.clean` et `KeywordNormalization.comparisonForm`. Pour un nom créé, un seul composant : `path_key` = `comparisonForm` du nom nettoyé. `display_path` = ce nom nettoyé, casse et accents conservés. Vide après nettoyage : refus, rien écrit. Si ce `path_key` existe déjà dans la bibliothèque, réutiliser le mot-clé et son libellé déjà enregistré, ne pas en créer un autre et ne pas changer l’orthographe existante.

**Rationale**: La règle existe et est testée (slice 003). Elle retire les espaces de bord, réduit les espaces internes, retire les contrôles, unifie en NFC, et compare en minuscules sans retirer les accents. « Architecture » et « Lieux › Architecture » ont des `path_key` différents. Aucune seconde règle n’est nécessaire. Le plafond de 80 caractères est celui des collections, pas des mots-clés : il n’est pas repris.

**Alternatives considered**: `CollectionName` (ne réduit pas les espaces internes, plafond 80, refus explicite des invisibles déjà couvert ici parce qu’un nom sans caractère visible est vide après `clean`). Inventer une comparaison qui absorberait un nom simple dans l’unique chemin hiérarchique de même dernier mot (c’est une règle de lecture des fichiers, pas une identité de création ; la spécification demande de ne pas inventer une hiérarchie).

## 4. Hiérarchies

**Decision**: Un chemin déjà connu est associé avec ses composants et son `path_key` actuels, sans reparcourir le libellé. Un nom saisi n’est jamais découpé sur `/`, `|` ou `›`. Ces caractères restent dans l’unique composant. U+001F est un contrôle : `clean` le retire, donc une saisie ne peut pas forger le séparateur interne.

**Rationale**: Les séparateurs de chemin existent seulement pour `lr:hierarchicalSubject`, `digiKam:TagsList` et `MicrosoftPhoto:LastKeywordXMP` au moment de la lecture. Un champ plat, et donc un nom créé ici, reste une composante même s’il contient `/`.

**Alternatives considered**: Interpréter `/` comme digiKam (fabriquerait des parents que la personne n’a pas choisis comme chemins existants). Refuser ces caractères (bloquerait un libellé légitime sans gain demandé).

## 5. Une pastille, deux faits

**Decision**: L’affichage d’une photo réunit les `src_tag` `assigned = 1` et les lignes `cull_keyword`, par `path_key`. Une seule pastille. La provenance ajoute « ajouté dans Culling » à « image », « sidecar » ou « image et sidecar » quand les deux existent, et ne garde que « ajouté dans Culling » quand le fichier ne le porte plus. Ajouter un mot-clé déjà lu écrit quand même `cull_keyword`, sans seconde pastille.

**Rationale**: Sans ligne `cull_`, une relecture qui retire le mot-clé du fichier effacerait un ajout explicite. La spécification demande qu’un ajout survive. Les ancêtres `assigned = 0` ne deviennent pas des pastilles, comme aujourd’hui, sauf si la personne associe cet ancêtre lui-même.

**Alternatives considered**: Ne pas écrire `cull_keyword` quand le fichier a déjà le mot-clé (l’ajout serait un succès apparent, puis disparaîtrait à la relecture). Montrer deux pastilles (contredit « aucun doublon »).

## 6. Filtre et liste

**Decision**: Une photo correspond à un mot-clé si `src_tag.path_key` est égal à cette clé (les ancêtres de fichier sont déjà des lignes), ou si `cull_keyword.path_key` est égal à cette clé ou commence par cette clé suivie du séparateur U+001F. Les identifiants sont distincts, l’ordre de grille inchangé. Les comptes de la liste utilisent la même réunion, sans compter deux fois une photo présente des deux côtés. `photoIDs(inLibrary:withKeyword:)` reste le seul accès des filtres et des collections intelligentes.

**Rationale**: Le filtre actuel est une égalité sur `src_tag`, et les descendants sont trouvés parce que la lecture écrit les ancêtres. Une association locale d’un chemin profond n’écrit pas ces ancêtres dans `src_tag` (ils seraient effacés, et ce ne sont pas des choix). Le préfixe sur `cull_keyword` seul rend « Lieux » vrai pour une association « Lieux › Architecture », sans changer le résultat des photos qui n’ont que des mots-clés de fichier.

**Alternatives considered**: Copier les ancêtres dans `cull_keyword` (des lignes qui ressembleraient à des associations non demandées). Changer aussi `src_tag` en préfixe (inutile tant que les ancêtres de fichier sont écrits, et plus large que le besoin).

## 7. Cible capturée

**Decision**: À l’activation de « + », copier `SelectionRules.target(selection, displayed:)`. Le sélecteur garde cette liste et l’identifiant de bibliothèque. Les ajouts suivants l’utilisent. Changer la sélection, le filtre ou la photo principale ne la remplace pas. Fermer le sélecteur l’oublie. Rouvrir « + » recapture. Une photo absente du catalogue au moment de l’écriture est comptée manquante ; les autres de la même opération sont écrites dans la même transaction. Si la transaction échoue, aucune ligne de cette opération n’est gardée, et l’interface ne dit pas que l’ajout a réussi.

**Rationale**: C’est déjà la cible des décisions et des collections groupées. La spécification demande que le changement de sélection ne déplace pas l’ajout en silence.

**Alternatives considered**: Recapturer à chaque ligne choisie (un clic dans la grille entre deux ajouts changerait la cible). Fermer le sélecteur dès que la sélection change (interdit le parcours demandé, et un clic accidentel annulerait le contexte). Menu SwiftUI des collections, qui se ferme à chaque choix (empêche d’ajouter plusieurs mots-clés sans rouvrir).

## 8. Création seulement sans résultat

**Decision**: « Créer “…” » apparaît quand `KeywordListSearch.filter` retourne une liste vide et que `KeywordListSearch.isSearching` est vrai. Le libellé entre guillemets est `KeywordNormalization.clean` de la saisie. Si, au moment d’écrire, le `path_key` existe déjà, l’opération associe l’existant et ne crée pas un second nom.

**Rationale**: La spécification dit « si aucun résultat ne correspond ». « Arch » qui trouve « Architecture » ne propose donc pas « Créer “Arch” ». La course entre deux créations est couverte par la clé d’identité, pas par un message de succès faux.

**Alternatives considered**: Proposer la création même quand un résultat existe (contredit la spécification et produirait des préfixes accidentels).

## 9. Sélection multiple dans l’inspecteur

**Decision**: La section Mots-clés, à partir d’une photo, lit la présence sur toute la sélection affichée. Commun : présent sur chaque photo ciblée. Partiel : présent sur une partie, avec un contour distinct du fond plein actuel et un libellé accessible qui le dit. Si une photo de la sélection n’a pas une lecture terminée, aucun mot-clé n’est affiché comme commun à toute la sélection ; les mots-clés déjà connus restent partiels et la phrase de lecture reste. `selectedKeywordInfo` continue de décrire la photo principale pour les tests et les écrans qui ne sont pas cette section. Personnes, détails techniques, ligne Collections et menu groupé des collections ne changent pas.

**Rationale**: La slice 035 limite la section à la photo principale. La spécification demande le commun et le partiel. L’écart est explicite. Garder `selectedKeywordInfo` évite de réécrire toutes les assertions de lecture d’une photo.

**Alternatives considered**: Laisser la section sur la photo principale et n’afficher le commun que dans le sélecteur (la personne ne verrait pas le partiel sans ouvrir « + »).

## 10. Migration et tri des identifiants

**Decision**: Migration `v18-cull-keyword`. Comme `v10` à `v17`, ce nom se trie avant `v9-src-root-hidden`. Les tests qui lisent le dernier identifiant au tri alphabétique continuent de voir `v9`.

**Rationale**: Commentaire déjà présent dans `Catalog.swift` pour `v10` et suivantes. Une migration nommée `v9-…` prendrait la place de dernier identifiant.

**Alternatives considered**: `v9-cull-keyword` (casserait le dernier identifiant attendu). Pas de migration et une table créée à la volée (contredit les migrations déjà versionnées).

## 11. Autorisations d’écriture

**Decision**: L’association ne lit pas `notes_write_enabled` ni `decisions_write_enabled`, et ne les modifie pas. Elle n’appelle pas les écrivains de note ni de `digiKam:PickLabel`. Depuis l’exception 2.10.0, l’écriture des mots-clés est une étape séparée, décrite aux sections 13 et 14 : elle a son propre accord et le même signet. Les tests comparent ces deux colonnes avant et après, l’empreinte du dossier quand l’accord est absent, et l’absence de sidecar dans tous les cas.

**Rationale**: La constitution limite ces exceptions à la note et à la décision. La spécification interdit de les étendre en silence.

**Alternatives considered**: Réutiliser le signet « au cas où » une écriture de fichier serait ajoutée plus tard (ce serait déjà une capacité non demandée).

## 13. Écriture dans les fichiers, après coup

**Decision**: L’association `cull_keyword` reste le fait durable. Une écriture de fichier n’a lieu que si un accord propre aux mots-clés est vrai et que le signet d’écriture se résout. Le succès exige une relecture. Aucun sidecar. Les moteurs de note et de décision ne sont pas réutilisés tels quels : ils n’éditent pas les mots-clés. Un éditeur nouveau, sur les mêmes portes de structure, ajoute `dc:subject` ou un champ hiérarchique déjà présent. La matrice et le rapprochement sont dans `contracts/ecriture-mots-cles.md`.

**Rationale**: La demande du 2026-12-07 aligne les mots-clés sur les étoiles et les décisions, sans en reprendre les accords. L’inspection des écrivains montre qu’ils insèrent seulement la note ou `digiKam:PickLabel`, et que la constitution leur interdit de modifier les mots-clés. IPTC n’est pas écrit : le lecteur ne le réunit pas au XMP quand les deux existent, et aucun écrivain IPTC n’existe. Un nom simple qui serait absorbé par l’unique chemin hiérarchique du fichier n’est pas écrit dans `dc:subject`, pour ne pas fusionner deux identités à la lecture suivante.

**Alternatives considered**: Réutiliser l’accord des notes (interdit par la demande). Écrire aussi le sidecar s’il existe (la constitution et la demande l’interdisent). Aplatir un chemin dans `dc:subject` (la demande l’interdit). Créer `lr:hierarchicalSubject` vide pour y poser un chemin (inventerait une hiérarchie). Amender la constitution dans cette révision (la demande interdit de le faire en silence).

## 14. Exception 2.10.0

**Decision**: L’exception est écrite dans la constitution le 2026-12-07. Elle autorise l’ajout des champs de mots-clés de cette slice, après un accord distinct et un signet utilisable. Les notes et les décisions ne gagnent pas ce droit. JPEG, PNG, TIFF et HEIC ImageIO ont un essai vert pour un nom plat dans `dc:subject` et pour un chemin ajouté à un champ hiérarchique déjà présent. ExifTool 13.36 relit ces deux cas. Le HEIC fabriqué de la famille « XMP sans marge » n’est pas une écriture réussie : la relecture échoue et l’original est remis. `dc:subject` n’est pas une écriture IPTC ni un sidecar.

**Rationale**: La personne a autorisé l’amendement dans ce périmètre. Le texte proposé a été complété par l’interdiction de retirer un mot-clé en silence, la détection d’un changement externe avant remplacement, et la conservation de l’association en cas de refus, d’échec ou de conflit. Il n’autorise pas la suppression, le renommage, ni un format hors de la slice.

**Alternatives considered**: Laisser le texte proposé tel quel (il ne disait pas explicitement l’ajout sans retrait, ni le refus). Élargir l’exception à IPTC ou au sidecar (hors périmètre).

## 12. Assertions de la slice 035 à faire évoluer

**Decision**: Les tests qui exigent l’absence du libellé « Ajouter un mot-clé », et ceux qui exigent que la section Mots-clés d’une sélection multiple ne décrive que la photo principale, sont mis à jour vers la nouvelle règle. Les assertions de hauteur de ligne, de « +N », de pastille qui filtre, de « + » des collections, de personnes et de détails techniques restent.

**Rationale**: La constitution (VI) permet de changer une assertion quand la règle change, et demande de le consigner. Ce n’est pas un affaiblissement.

**Alternatives considered**: Laisser les tests de la 035 interdire le bouton (l’implémentation ne pourrait pas exister). Dupliquer une seconde section (casserait la ligne compacte).
