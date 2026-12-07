# Feature Specification: Gestion des mots-clés depuis l’inspecteur

**Feature Branch**: `036-mots-cles-inspecteur` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created**: 2026-12-07

**Status**: Implemented (close avec réserves — voir [verification.md](verification.md))

**Input**: User description: "Depuis la section Mots-clés de l’inspecteur, voir, ajouter et créer des mots-clés pour la sélection, les enregistrer dans Culling, puis les écrire dans les fichiers photo compatibles lorsque l’écriture des mots-clés est activée. Aucun sidecar. L’association locale survit à un refus d’écriture. L’exception constitutionnelle 2.10.0 autorise cette écriture dans le périmètre de cette slice."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Consulter les mots-clés de la sélection (Priority: P1)

La personne regarde la section « Mots-clés » de l’inspecteur et voit les mots-clés réellement associés aux photos sélectionnées dans le résultat affiché. La ligne fermée reste le résumé compact déjà livré. La section ouverte montre la liste entière. Une absence, une lecture encore en cours et une lecture échouée ne se ressemblent pas. Quand plusieurs photos sont sélectionnées, un mot-clé commun ne ressemble pas à un mot-clé présent seulement sur une partie de la sélection.

**Why this priority**: Sans cette lecture fidèle, ajouter un mot-clé ferait croire qu’une photo en porte un qu’elle n’a pas, ou cacherait une lecture inachevée. Le résumé compact de la slice 035 reste le point de départ.

**Independent Test**: Avec des associations déjà enregistrées et sans ouvrir le sélecteur, une photo à six mots-clés montre des pastilles et « +N » fermée, puis les six une fois ouverte. Une lecture terminée sans mot-clé ne montre pas la phrase d’attente. Deux photos qui ne partagent qu’un mot-clé sur deux montrent l’un comme commun et l’autre comme partiel.

**Acceptance Scenarios**:

1. **Given** une photo dont la lecture est terminée et qui porte plusieurs mots-clés, **When** la section est fermée, **Then** les premiers apparaissent en pastilles sur une seule ligne, dans l’ordre déjà utilisé, et le reste est une pastille « +N ». Le nombre visible dépend de la largeur. Une pastille trop longue est tronquée. « +N » reste visible dès qu’au moins un mot-clé est masqué. S’ils tiennent tous, « +N » est absent.
2. **Given** la même photo, **When** la section est ouverte, **Then** tous les mots-clés associés sont listés, une fois chacun. Les pastilles et « +N » quittent l’en-tête. Les provenances déjà affichées (image, sidecar, les deux) restent. Un mot-clé ajouté dans l’application et aussi lu dans le fichier forme une seule pastille, dont l’aide dit les deux origines.
3. **Given** une lecture terminée, sans mot-clé et sans réserve d’incomplétude, **When** la section est fermée puis ouverte, **Then** la ligne fermée n’a ni pastille, ni « +N », ni « Aucun mot-clé ». Le contenu ouvert dit « Aucun mot-clé ».
4. **Given** des mots-clés pas encore lus, une lecture en cours, une lecture à venir, ou une lecture impossible, **When** la personne regarde la section, **Then** elle voit la phrase courte déjà utilisée pour cet état, fermée et ouverte. Elle ne voit ni « Aucun mot-clé », ni un 0, ni les mots-clés de la photo précédente.
5. **Given** des mots-clés affichés et un avertissement de lecture déjà existant, **When** la section est fermée, **Then** les pastilles restent, avec la marque discrète déjà livrée. Le texte complet de l’avertissement est dans la section ouverte.
6. **Given** plusieurs photos sélectionnées dans le résultat affiché, **When** la personne lit la section, **Then** un mot-clé présent sur chacune est présenté comme commun, et un mot-clé présent sur une partie seulement est présenté comme partiel. La différence reste lisible sans s’appuyer sur la seule couleur. Le libellé accessible du partiel dit qu’il ne couvre pas toute la sélection. Les autres sections continuent de décrire la photo principale, comme aujourd’hui. La ligne Collections d’une seule photo reste absente, et le bloc de groupe garde son ajout aux collections.
7. **Given** plusieurs photos dont la lecture n’est pas terminée pour toutes, **When** certaines ont déjà des mots-clés connus, **Then** ces mots-clés sont montrés comme partiels, et une phrase dit que la lecture n’est pas finie pour toute la sélection. La section ne dit pas « Aucun mot-clé ».
8. **Given** une pastille de mot-clé ou « +N », **When** la personne l’active, **Then** la pastille filtre la grille comme aujourd’hui sans changer le dépliage, et « +N » ouvre la section sans filtrer et sans ouvrir d’ajout.

---

### User Story 2 - Ajouter un mot-clé déjà connu (Priority: P1)

La personne ajoute, depuis la section « Mots-clés », un ou plusieurs mots-clés déjà connus de la bibliothèque affichée. Le bouton « + » suit celui des collections. Il agit section ouverte ou fermée, sans changer ce dépliage. Le sélecteur reste ouvert le temps d’ajouter plusieurs mots-clés. Un mot-clé déjà associé à toute la cible n’est pas associé une seconde fois.

**Why this priority**: C’est le geste principal. La consultation de l’histoire 1 suffit à le vérifier, et la création de l’histoire 3 n’est pas nécessaire pour ajouter un mot-clé qui existe déjà.

**Independent Test**: Dans une bibliothèque qui a déjà « Portrait » et « Lieux › Architecture », sélectionner deux photos, ouvrir le sélecteur une seule fois, ajouter les deux. Chaque photo les porte, une fois chacun, y compris si la sélection de la grille a changé entre les deux ajouts. « Architecture » seul, s’il existe à part de « Lieux › Architecture », reste un autre mot-clé.

**Acceptance Scenarios**:

1. **Given** au moins une photo sélectionnée dans le résultat affiché, **When** la personne active le « + » à droite du titre « Mots-clés », section ouverte ou fermée, **Then** un sélecteur compact s’ouvre. La section ne change pas d’état. Le libellé accessible du bouton est « Ajouter un mot-clé ».
2. **Given** ce sélecteur, **When** la personne cherche, **Then** la liste se réduit aux mots-clés de la bibliothèque affichée dont un composant contient le texte, avec la même règle que la liste déjà livrée : la casse et la forme Unicode sont ignorées, les accents restent significatifs. Chaque libellé complet est accessible, y compris un chemin long ou un nom tronqué à l’écran. Les mots-clés des autres bibliothèques n’apparaissent pas.
3. **Given** la liste, **When** un mot-clé est déjà associé à toutes les photos ciblées, **Then** il est indiqué comme tel et le choisir n’ajoute pas une seconde association ni une seconde pastille. **When** il n’est associé qu’à une partie de la cible, **Then** il est indiqué comme partiel et le choisir l’associe aux photos ciblées qui ne l’ont pas, sans retirer les autres mots-clés.
4. **Given** le sélecteur ouvert, **When** la personne ajoute plusieurs mots-clés l’un après l’autre, **Then** elle n’a pas à rouvrir le sélecteur entre chaque ajout. Chaque ajout réussi apparaît sur les photos ciblées. Un mot-clé qui devient commun à toute la cible change d’indication aussitôt. Une aide discrète dit que l’ajout est enregistré dans Culling et qu’il n’est pas déjà inscrit dans les fichiers. Échap, un clic à l’extérieur, ou un second clic sur « + » ferme le sélecteur sans nouvel ajout. Si l’ajout fait sortir des photos du résultat filtré, la cible capturée à l’ouverture reste celle de l’opération jusqu’à la fin.
5. **Given** le sélecteur ouvert sur une cible, **When** la sélection affichée change avant un ajout, **Then** cet ajout porte encore sur les photos capturées à l’ouverture, pas sur la nouvelle sélection. Le sélecteur indique sur combien de photos il porte dès qu’il y en a plusieurs.
6. **Given** aucune photo sélectionnée, **When** la personne cherche à ajouter un mot-clé, **Then** l’ajout est indisponible. L’explication accessible est le message déjà affiché, « Aucune photo sélectionnée ». Les sections Mots-clés, Collections et Personnes restent absentes, comme aujourd’hui.
7. **Given** un mot-clé hiérarchique déjà connu, tel que « Lieux › Architecture », **When** la personne l’ajoute, **Then** la photo reçoit ce chemin entier. Le filtre du parent « Lieux » retrouve la photo, comme pour un mot-clé lu dans un fichier. La pastille montre le chemin entier, pas un parent inventé en plus.

---

### User Story 3 - Créer un mot-clé et l’associer (Priority: P1)

Quand la recherche ne trouve rien, la personne peut créer le nom saisi et l’associer aux photos ciblées. Un nom vide est refusé. Un nom qui ne diffère d’un mot-clé existant que par la casse ou les espaces ne crée pas un second mot-clé. La création et l’association réussissent ensemble, ou l’échec est visible et rien n’est annoncé comme réussi.

**Why this priority**: Ajouter seulement des mots-clés déjà lus dans des fichiers empêcherait de nommer une photo avec un mot nouveau. La règle d’unicité doit être fixée avant le premier enregistrement.

**Independent Test**: Saisir «  Reportage  » alors qu’aucun composant ne contient ce texte : l’action « Créer “Reportage” » associe ce mot-clé. Saisir ensuite « reportage » ou « Reportage » ne crée pas un doublon. Saisir seulement des espaces ne propose pas de création. Un échec d’enregistrement laisse les photos comme avant et affiche une erreur.

**Acceptance Scenarios**:

1. **Given** une recherche dont aucun mot-clé de la bibliothèque ne contient le texte, et un nom qui reste non vide une fois les espaces de début et de fin retirés et les espaces internes superflus réduits, **When** la personne regarde le sélecteur, **Then** une action « Créer “…” » propose ce nom nettoyé, en conservant la casse et les accents saisis.
2. **Given** cette action, **When** la personne la confirme, **Then** le mot-clé est créé et associé à toutes les photos de la cible capturée, dans la même opération. Il apparaît dans la section et dans la liste des mots-clés de cette bibliothèque. Les autres mots-clés des photos restent.
3. **Given** un nom qui, après la règle de comparaison déjà utilisée pour les mots-clés, est le même qu’un mot-clé de la bibliothèque, **When** la personne tente de le créer, **Then** aucun second mot-clé n’est créé. L’existant est associé. « Architecture », « architecture » et «  Architecture  » sont le même nom. « Architecture » et « Architécture » restent deux noms, parce que l’accent est conservé. « Architecture » et « Lieux › Architecture » restent deux mots-clés.
4. **Given** un nom vide, fait seulement d’espaces, ou sans caractère visible après nettoyage, **When** la personne cherche à le créer, **Then** l’action de création n’est pas proposée. Rien n’est enregistré.
5. **Given** un nom qui contient « / », « | » ou « › », **When** la personne le crée parce qu’aucune recherche ne le trouve, **Then** ces caractères restent dans un seul nom. Ils ne fabriquent pas un parent et un enfant.
6. **Given** un échec d’enregistrement, **When** l’opération se termine, **Then** un message visible explique l’échec, le reste de l’inspecteur reste utilisable, les mots-clés affichés sont ceux encore enregistrés, et aucun message ne dit que l’ajout a réussi.

---

### User Story 4 - Retrouver les associations après relecture (Priority: P1)

La personne quitte l’application, la rouvre, filtre par le nouveau mot-clé, ou relit les fichiers. Les associations qu’elle a ajoutées sont toujours là. Les photos et les sidecars n’ont pas changé. Une relecture ne transforme pas un mot-clé seulement lu dans un fichier en un ajout local, et elle n’efface pas un ajout local.

**Why this priority**: Un ajout qui disparaît au redémarrage ou à l’actualisation, ou qui écrit dans la photothèque, ne respecte pas le contrat déjà en place. Cette histoire se vérifie avec des associations enregistrées, même sans repasser par le sélecteur.

**Independent Test**: Associer « Reportage » à deux photos d’une bibliothèque temporaire, fermer, rouvrir, filtrer : les deux photos reviennent. Actualiser après avoir retiré ce mot-clé du fichier, s’il y était aussi par une lecture, le laisse affiché parce qu’il a été ajouté dans l’application. Le dossier de photos et l’absence de sidecar restent identiques. Les réglages d’écriture des notes et des décisions restent ceux d’avant.

**Acceptance Scenarios**:

1. **Given** des associations enregistrées, **When** l’application est quittée puis rouverte sur le même catalogue, **Then** les mêmes photos portent les mêmes mots-clés ajoutés. Aucune photo n’est relue pour cela.
2. **Given** un mot-clé ajouté ou créé, **When** la personne filtre la grille par ce mot-clé, ou ouvre une collection intelligente qui repose déjà sur ce filtre, **Then** les photos qui le portent sont retrouvées, descendants compris pour un chemin déjà hiérarchique, et les photos qui ne le portent pas restent dehors.
3. **Given** un mot-clé seulement lu dans un fichier, et que la personne ne l’a pas ajouté elle-même, **When** une relecture ou une reconstruction des lectures ne le trouve plus dans le fichier, **Then** il disparaît de la photo, comme aujourd’hui.
4. **Given** un mot-clé que la personne a ajouté, y compris s’il était déjà lu dans le fichier au moment de l’ajout, **When** une relecture ne le trouve plus dans le fichier, **Then** il reste associé. Les autres mots-clés lus sont mis à jour comme aujourd’hui. L’ajout n’est pas présenté comme provenant du fichier s’il n’y est plus.
5. **Given** l’écriture des mots-clés n’est pas activée, ou le fichier n’est pas pris en charge, **When** on compare le dossier avant et après l’association, **Then** aucun octet de photo n’a changé et aucun sidecar n’a été créé. Les accords d’écriture des notes et des décisions ne sont ni lus pour accepter l’association, ni modifiés. L’association locale reste.
6. **Given** deux bibliothèques, **When** un mot-clé est créé dans l’une, **Then** l’autre ne le propose pas et n’en hérite pas. Le même libellé peut exister dans les deux, séparément.

---

### User Story 5 - Atteindre l’ajout dans un panneau étroit (Priority: P2)

La personne utilise le clavier, un lecteur d’écran ou la largeur minimale. La recherche, le focus, Échap et les noms longs restent cohérents. « + » et « +N » ne se déclenchent pas ensemble.

**Why this priority**: Le parcours des quatre premières histoires est utilisable à la souris sans celle-ci. La largeur minimale et le clavier sont le risque propre à l’ajout d’un second bouton sur la ligne des pastilles.

**Independent Test**: À 1 020 × 640, avec un mot-clé plus long que la ligne et d’autres mots-clés masqués, « +N » et « + » restent visibles et activables séparément. Tab atteint le repliage, les pastilles ou « +N », puis « + ». Échap ferme le sélecteur. Le focus se voit.

**Acceptance Scenarios**:

1. **Given** le clavier sur l’inspecteur, **When** la personne avance le focus, **Then** l’ordre est : repliage, pastilles ou « +N » s’ils sont là, « + », puis le contenu ouvert ou le sélecteur s’il est ouvert. Le focus est visible. Le repliage annonce ouvert ou fermé.
2. **Given** le focus sur « + », « +N » ou une pastille, **When** la personne l’active, **Then** une seule action a lieu. « + » ouvre ou ferme le sélecteur sans déplier. « +N » déplie sans ouvrir le sélecteur et sans filtrer. Une pastille filtre sans déplier et sans ouvrir le sélecteur.
3. **Given** le sélecteur ouvert, **When** la personne tape, **Then** le texte alimente la recherche. Les raccourcis de décision et de note ne s’appliquent pas en plus. Échap ferme le sélecteur et rend le focus au « + ».
4. **Given** la fenêtre à sa largeur minimale et la colonne d’aperçu à sa largeur actuelle, **When** un mot-clé est très long, **Then** le texte se tronque, et le chevron, « +N » s’il existe, et « + » restent visibles et activables. La largeur minimale de la fenêtre ne grandit pas.
5. **Given** un changement de photo sans que la personne ait placé le focus dans l’inspecteur, **When** la sélection change, **Then** le focus ne s’y place pas tout seul.

---

### User Story 6 - Décider d’écrire les mots-clés (Priority: P1)

La personne peut autoriser l’écriture des mots-clés dans les photos de la bibliothèque, à part des notes et des décisions. Le même signet d’écriture sert. L’accord est un autre choix. Sans cet accord, les ajouts restent dans Culling.

**Why this priority**: Écrire dans un original est une décision distincte de l’association. La réutiliser depuis les étoiles ou les décisions contredirait les accords déjà séparés.

**Independent Test**: Bibliothèque avec un signet d’écriture valide, accords des notes et des décisions inchangés. La première association propose « Enregistrer les mots-clés dans les photos ? ». « Pas maintenant » garde l’association et ne modifie aucun fichier. « Activer l’écriture » mémorise l’accord de cette bibliothèque et reprend les ajouts en attente. Le désactiver plus tard arrête les écritures non encore engagées et ne retire rien des fichiers.

**Acceptance Scenarios**:

1. **Given** un signet d’écriture utilisable et aucun accord de mots-clés, **When** la personne ajoute ou crée un mot-clé, **Then** l’association est enregistrée d’abord. Une modale demande « Enregistrer les mots-clés dans les photos ? », avec « Activer l’écriture » et « Pas maintenant ». Le texte dit que l’activation écrit aussi les ajouts déjà en attente, sans créer de fichier à côté des photos.
2. **Given** cette modale, **When** la personne choisit « Pas maintenant », **Then** aucun fichier n’est modifié, l’association reste, et les accords des notes et des décisions restent ceux d’avant.
3. **Given** cette modale, **When** la personne choisit « Activer l’écriture », **Then** l’accord est mémorisé pour cette bibliothèque seulement. Il ne coche pas l’accord des notes ni celui des décisions. Les ajouts en attente de cette bibliothèque sont proposés à l’écriture.
4. **Given** un signet absent ou qui ne se résout plus, **When** l’écriture des mots-clés est demandée, **Then** le parcours déjà utilisé pour choisir le dossier de la bibliothèque s’ouvre. Annuler ce choix laisse les associations dans Culling et ne modifie aucun fichier.
5. **Given** l’accord activé, **When** la personne le désactive plus tard pour cette bibliothèque, **Then** une écriture non encore engagée dans le remplacement n’a pas lieu. Un remplacement déjà engagé se termine. Les mots-clés déjà vérifiés dans les fichiers n’en sont pas retirés. L’association dans Culling reste.
6. **Given** deux bibliothèques, **When** l’accord est activé pour l’une, **Then** l’autre ne l’hérite pas.

---

### User Story 7 - Écrire l’ajout dans un fichier compatible (Priority: P1)

Quand l’accord des mots-clés est actif, chaque ajout est écrit dans les fichiers pris en charge, sans effacer les mots-clés déjà là, sans sidecar, et sans toucher aux pixels, aux étoiles, aux décisions ni aux images auxiliaires. Un fichier refusé garde l’association. Le succès n’est annoncé qu’après une relecture qui confirme l’ajout et la conservation des mots-clés préexistants.

**Why this priority**: L’association seule ne suffit plus au parcours demandé. Elle reste la source qui survit quand le fichier ne peut pas être modifié.

**Independent Test**: Sur des copies temporaires, un JPEG pris en charge sans mot-clé reçoit le nom ajouté ; un JPEG qui en a déjà garde les anciens et gagne le nouveau, une seule fois. Un format refusé, un HEIC hors de la structure comprise, ou un échec de vérification laisse l’association et remet l’original si la vérification échoue après remplacement. Aucun sidecar n’apparaît.

**Acceptance Scenarios**:

1. **Given** l’accord actif et un fichier pris en charge sans mot-clé, **When** la personne ajoute un nom simple, **Then** ce nom est ajouté dans `dc:subject`, pas dans un autre champ créé pour l’occasion. La relecture confirme ce nom et l’absence de perte. L’état passe à vérifié. Une seconde activation ne réécrit pas ce fichier pour le même ajout.
2. **Given** un fichier pris en charge qui a déjà des mots-clés, **When** la personne en ajoute un qui n’y est pas, **Then** la liste existante reste, libellés compris. Le nouveau n’est pas un doublon de comparaison. Les étoiles, la décision, les pixels, le contenu compressé, les profils, l’orientation et les propriétés non comprises restent.
3. **Given** un chemin hiérarchique déjà porté par un champ hiérarchique compris de ce fichier, **When** la personne associe ce chemin, **Then** il est ajouté à ce champ, avec son séparateur déjà utilisé, sans aplatir le chemin et sans réécrire les libellés existants. Un nom saisi qui contient « / », « | » ou « › » reste un seul nom dans `dc:subject`. Il ne crée pas un parent.
4. **Given** un chemin à plusieurs composants et un fichier sans champ hiérarchique compris, **When** la personne l’associe, **Then** le fichier n’est pas modifié pour ce chemin. L’association locale reste. Le message dit que la hiérarchie n’est pas écrite. Elle n’est pas copiée dans `dc:subject`.
5. **Given** un fichier dont l’écriture des étoiles est possible mais dont la structure des mots-clés n’est pas comprise, ou un format refusé pour les étoiles, **When** la personne ajoute un mot-clé, **Then** le fichier n’est pas modifié. La limite est dite précisément. L’association reste dans Culling, en échec ou en attente selon le cas, jamais comme vérifiée.
6. **Given** un HEIC de la famille déjà comprise pour la note, **When** l’ajout est écrit, **Then** seul le XMP de l’image principale, selon les références du conteneur, reçoit le champ autorisé. Les métadonnées et les mots-clés des images auxiliaires restent. Un HEIC refusé pour la note est refusé pour les mots-clés.
7. **Given** un sidecar déjà à côté de la photo, **When** l’ajout est écrit dans l’image, **Then** le sidecar n’est ni créé, ni modifié, ni supprimé. La lecture continue de le prendre en compte selon les règles actuelles. L’interface le dit si ce sidecar peut encore porter des mots-clés que le fichier image ne montre pas à lui seul.
8. **Given** le fichier a changé depuis le dernier état commun, **When** l’écriture est préparée, **Then** un mot-clé apparu ailleurs est conservé. Un mot-clé que Culling avait vérifié et qui a été retiré ailleurs n’est pas réintroduit. L’association locale de ce mot-clé reste, les deux états sont visibles, et aucun des deux n’est choisi à la place de la personne.
9. **Given** plusieurs photos ciblées, de formats ou d’accords différents, **When** l’opération se termine, **Then** le bilan sépare les fichiers modifiés et relus, les attentes, et les échecs. La cible reste celle capturée au « + ». Une demande identique déjà en cours n’est pas lancée une seconde fois. Une écriture de note ou de décision sur la même photo ne part pas en même temps et ne retire pas les mots-clés, pas plus que l’écriture des mots-clés ne retire la note ou la décision.
10. **Given** la vérification après remplacement ne confirme pas l’ajout ou montre une perte, **When** l’échec est constaté, **Then** l’original est remis lorsque c’est encore sûr. L’association locale reste. Le message ne dit pas que le fichier contient l’ajout.

---

### Edge Cases

- Aucune photo sélectionnée : message actuel « Aucune photo sélectionnée ». Pas de section Mots-clés, donc pas de « + ». L’explication accessible est ce message.
- Une seule photo : pas de distinction commun / partiel. Tous les mots-clés affichés sont ceux de cette photo.
- Sélection multiple dont une photo quitte le résultat avant l’ouverture du sélecteur : elle ne fait pas partie de la cible. Après l’ouverture, elle reste dans la cible capturée tant qu’elle existe encore, même si la sélection ou le filtre change.
- Photo ciblée disparue au moment de l’ajout : elle n’est pas associée. Le message dit ce qui a été fait et ce qui manquait. Il ne dit pas que la photo disparue a reçu le mot-clé. Les photos encore là sont associées ensemble, ou, si l’enregistrement échoue, aucune ne l’est.
- Cible devenue vide : rien n’est écrit, et le sélecteur l’explique.
- Mot-clé déjà porté par le fichier au moment de l’ajout : une seule pastille. L’association locale est retenue. Si cet ajout n’a jamais été vérifié dans le fichier, une relecture qui l’en retire ne retire pas l’association. S’il avait été vérifié puis retiré ailleurs, il n’est pas réécrit en silence : les deux états restent visibles.
- L’ajout fait sortir la photo du filtre affiché : la cible copiée à l’ouverture du sélecteur continue de recevoir les ajouts de cette opération. La grille peut se réduire. La sélection visible ne devient pas la nouvelle cible.
- Ajout répété du même mot-clé : une seule association par photo.
- Recherche vide : toute la liste de la bibliothèque, aucun « Créer ».
- Recherche qui trouve un préfixe plus long, par exemple « Arch » alors que « Architecture » existe : la liste montre « Architecture ». « Créer “Arch” » n’apparaît pas, parce que la règle est « aucun résultat », pas « aucun nom exactement égal ».
- Nom qui ne diffère que par des espaces internes : « Archi  tecture » et « Archi tecture » sont le même nom, comme la comparaison déjà en place.
- Chemin hiérarchique existant proposé dans la liste : choisi tel quel. Le texte saisi ne découpe jamais un nouveau chemin.
- Ancêtre déjà connu, proposé par la liste de la bibliothèque : il peut être ajouté comme les autres. L’ajouter n’associe pas ses enfants.
- Lecture en attente et ajout local déjà présent : les mots-clés ajoutés sont visibles, et la phrase de lecture reste. L’ajout ne fait pas croire que la lecture du fichier est terminée.
- Lecture échouée et ajout local : les mots-clés ajoutés sont visibles, avec l’avis de lecture déjà existant. La section ne dit pas « Aucun mot-clé ».
- Avertissement IPTC, sidecar illisible, ambigu ou écarté : les phrases actuelles restent. Un ajout ne les efface pas.
- Changement de bibliothèque : le sélecteur se ferme. Les mots-clés de l’autre bibliothèque ne sont pas proposés. L’état ouvert ou fermé de la section reste celui de l’inspecteur, comme dans la slice 035.
- Relancement : les quatre sections redeviennent fermées. Les associations, elles, sont relues.
- Décision, note, personnes, collections, tri, affichage et filtres autres que le mot-clé ajouté : inchangés dans leur geste. Le filtre par mot-clé retrouve en plus les nouvelles associations.
- Photo remplacée sur place ou recréée après avoir été vue absente : l’association suit l’identité de photo déjà en vigueur. Cette slice ne crée pas de règle d’identité nouvelle.
- Suppression d’une association, renommage, fusion, suppression d’un mot-clé pour toute la bibliothèque : hors périmètre. Rien de tout cela n’est proposé. L’écriture ne retire pas un mot-clé déjà présent dans le fichier.
- Désactivation de l’écriture des mots-clés pendant un remplacement déjà commencé : ce remplacement se termine. Les suivants non engagés ne partent pas. Les mots-clés déjà vérifiés dans les fichiers restent dans les fichiers.


## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: La section « Mots-clés » MUST conserver la ligne compacte de la slice 035 : chevron, titre, résumé sur une ligne quand la section est fermée, pastilles puis « +N » selon la largeur, phrases d’attente, d’échec et d’incomplétude distinctes d’un vrai vide.
- **FR-002**: Un bouton « + » MUST apparaître à droite du titre « Mots-clés » dès qu’au moins une photo du résultat affiché est sélectionnée, section ouverte ou fermée. Son libellé accessible MUST être « Ajouter un mot-clé ». Il MUST NOT changer l’état ouvert ou fermé.
- **FR-003**: « +N » MUST continuer d’ouvrir la section, sans filtrer et sans ouvrir le sélecteur. Une pastille MUST continuer de filtrer, sans changer le dépliage et sans ouvrir le sélecteur. Activer « + » MUST NOT activer « +N », et l’inverse.
- **FR-004**: La section ouverte MUST montrer chaque mot-clé associé une seule fois, avec sa provenance. La provenance MUST distinguer un mot-clé lu dans le fichier, un mot-clé ajouté dans l’application, et un mot-clé qui a les deux origines. L’état d’écriture MUST être visible sans seconde pastille : enregistré dans Culling, en attente d’écriture, vérifié dans le fichier, ou en échec ou en conflit.
- **FR-005**: Pour plusieurs photos sélectionnées, la section MUST distinguer les mots-clés communs et les mots-clés partiels, y compris dans le libellé accessible, sans se fier à la seule couleur. Elle MUST NOT présenter comme commune une liste encore incomplète parce qu’une photo ciblée n’est pas encore lue.
- **FR-006**: Sans photo sélectionnée, l’ajout MUST être indisponible, avec l’explication accessible déjà affichée. La section Mots-clés MUST rester absente dans cet état.
- **FR-007**: Le sélecteur MUST proposer les mots-clés déjà connus de la bibliothèque affichée, et aucun mot-clé d’une autre bibliothèque. La recherche MUST réutiliser la règle de la liste existante.
- **FR-008**: Le sélecteur MUST indiquer les mots-clés déjà associés à toute la cible et ceux associés à une partie seulement. Un choix MUST pouvoir être répété pour plusieurs mots-clés sans refermer le sélecteur. Une association déjà complète MUST NOT être dupliquée.
- **FR-009**: Ajouter un mot-clé MUST l’associer à toutes les photos de la cible capturée qui ne l’ont pas, sans retirer leurs autres mots-clés.
- **FR-010**: La cible MUST être l’ensemble des photos sélectionnées dans le résultat affiché au moment où « + » est activé. Un changement de sélection, ou le fait qu’un ajout fasse sortir des photos du filtre, MUST NOT déplacer cette cible avant la fin de l’opération.
- **FR-011**: « Créer “…” » MUST être proposé seulement quand la recherche ne retourne aucun mot-clé et que le nom nettoyé n’est pas vide. Le nom MUST être nettoyé par la règle de comparaison déjà utilisée pour les mots-clés : espaces de bord retirés, espaces internes réduits, casse ignorée pour l’identité, accents conservés, forme Unicode unifiée.
- **FR-012**: Créer un mot-clé MUST l’associer à la cible dans une seule opération. Si un mot-clé de même identité existe déjà, l’opération MUST réutiliser celui-là et MUST NOT en créer un autre.
- **FR-013**: Un nom saisi MUST NOT être découpé en hiérarchie, quels que soient les caractères « / », « | » ou « › ». Un chemin hiérarchique déjà connu MUST rester proposable et associable tel quel.
- **FR-014**: Un échec d’enregistrement MUST rester visible, MUST NOT être annoncé comme un succès, et MUST laisser les associations à leur dernier état enregistré.
- **FR-015**: Les créations et les associations MUST être retrouvées après un redémarrage, dans la section, dans la liste des mots-clés et dans les filtres et collections intelligentes qui utilisent ce mot-clé.
- **FR-016**: Une relecture ou une reconstruction des mots-clés de fichiers MUST NOT effacer une association ajoutée dans l’application. Elle MUST continuer de remplacer les mots-clés qui proviennent seulement des fichiers.
- **FR-017**: Un sidecar MUST NOT être créé ni réécrit. Tant que l’accord des mots-clés n’est pas actif, ou que le fichier n’est pas pris en charge, la photo MUST rester inchangée. Les accords d’écriture des notes et des décisions MUST NOT être réutilisés ni modifiés par cette écriture. L’association locale MUST survivre à un refus, un report ou un échec.
- **FR-018**: Le style MUST rester celui de l’inspecteur compact : fond sombre chaud, texte ivoire, accent cuivre ou pêche limité aux accents déjà utilisés. Le focus, Échap, les noms longs et la colonne étroite MUST garder « + » et « +N » séparés et activables.
- **FR-019**: La suppression d’une association, le renommage, la fusion et la suppression d’un mot-clé pour toute la bibliothèque MUST NOT être ajoutés.
- **FR-020**: L’écriture des mots-clés MUST avoir son propre accord par bibliothèque, mémorisé à part de ceux des notes et des décisions, et MUST réutiliser le signet d’écriture déjà prévu. La modale MUST s’intituler « Enregistrer les mots-clés dans les photos ? » et offrir « Activer l’écriture » et « Pas maintenant ». Elle MUST dire que l’activation reprend les ajouts en attente. Sans signet utilisable, le choix de dossier déjà livré MUST être réutilisé.
- **FR-021**: Un nom d’un seul composant MUST être ajouté dans `dc:subject` d’un fichier pris en charge, sans remplacer la liste et sans réécrire un libellé déjà présent de même identité. Si ce nom simple serait absorbé à la lecture suivante par l’unique chemin hiérarchique déjà présent, le fichier MUST NOT être modifié pour ce nom, et l’association locale du nom simple MUST rester. Un chemin à plusieurs composants MUST être ajouté seulement à un champ hiérarchique déjà présent et compris sur ce fichier. Il MUST NOT être aplati dans `dc:subject`. IPTC Keywords MUST NOT être écrit. Un champ absent MUST NOT être créé pour porter une hiérarchie. Si `dc:subject` existe et n’est pas une liste comprise, le fichier MUST être refusé plutôt que la liste remplacée.
- **FR-022**: Pour un HEIC, l’écriture MUST viser les métadonnées de l’image principale selon les références du conteneur, et MUST laisser les images auxiliaires inchangées. Les pixels, contenus compressés, profils, orientations, étoiles, décisions et propriétés non prises en charge MUST rester.
- **FR-023**: Le succès MUST être une relecture qui confirme les ajouts demandés et la présence des mots-clés qui étaient déjà dans le fichier et qui n’ont pas été retirés ailleurs. Un ajout déjà vérifié MUST NOT être réécrit à chaque activation. Avant remplacement, un changement externe MUST être détecté : un mot-clé nouveau ailleurs est conservé ; un mot-clé vérifié puis retiré ailleurs n’est pas réintroduit, et le conflit reste visible.
- **FR-024**: Les écritures de mots-clés, de notes et de décisions d’une même photo MUST être ordonnées pour qu’aucune n’efface le champ de l’autre. Les demandes identiques MUST être dédoublonnées. Pour plusieurs photos, le bilan MUST séparer réussites, attentes et échecs sur la cible capturée.
- **FR-025**: Cette écriture dans les originaux MUST rester dans l’exception 2.10.0. Elle MUST NOT élargir les exceptions de note ou de décision, ni écrire un format dont les tests d’écriture et de préservation n’ont pas réussi. Une valeur présente dans `dc:subject` MUST NOT être présentée comme une écriture IPTC ni comme un sidecar.

### Key Entities

- **Mot-clé de fichier**: chemin lu dans une photo ou un sidecar, avec sa provenance de lecture. Une relecture peut le remplacer. Il n’est pas, à lui seul, un ajout de la personne.
- **Association locale**: lien choisi dans l’application entre une photo et un mot-clé de la bibliothèque. Il survit à une relecture et à un échec d’écriture. Une photo et un mot-clé n’ont qu’un seul lien de ce genre.
- **Suivi d’écriture**: pour ce lien, l’état enregistré dans Culling, en attente, vérifié, en échec ou en conflit, et le dernier ensemble de mots-clés du fichier avec lequel Culling était d’accord. Ce n’est pas une seconde association.
- **Mot-clé de la bibliothèque**: identité déjà utilisée pour les filtres, propre à la bibliothèque affichée. Deux bibliothèques ne partagent pas leur liste. Un chemin hiérarchique existant et un nom simple de même dernier mot restent distincts.
- **Cible d’ajout**: photos sélectionnées dans le résultat affiché, copiées à l’ouverture du sélecteur, dans l’ordre affiché, sans doublon.
- **Sélecteur**: recherche, liste filtrée, indication des associations déjà faites, et création seulement sans résultat. Il n’est pas mémorisé d’un lancement à l’autre.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Pour une sélection d’une à vingt photos, la personne voit soit tous les mots-clés associés section ouverte, soit le résumé à une ligne et le bon « +N » section fermée, sans mot-clé d’une photo qui n’est plus sélectionnée.
- **SC-002**: Dans un seul sélecteur, trois mots-clés existants ajoutés se retrouvent chacun une fois sur chacune des photos ciblées qui ne les avaient pas, et les mots-clés préexistants sont encore là.
- **SC-003**: Trois saisies du même nom qui ne diffèrent que par la casse ou les espaces produisent un seul mot-clé dans la bibliothèque, associé aux photos ciblées.
- **SC-004**: Après fermeture et réouverture, les photos ciblées portent encore ces mots-clés, et un filtre sur l’un d’eux retourne exactement les photos qui le portent dans cette bibliothèque.
- **SC-005**: Après une relecture qui retire le mot-clé du fichier, un ajout local reste visible, et un mot-clé qui n’avait été que lu disparaît.
- **SC-006**: Sans accord de mots-clés, ou sur un fichier non pris en charge, l’ajout laisse les fichiers et l’absence de sidecar identiques. Les accords des notes et des décisions sont inchangés. Avec l’accord, un fichier pris en charge gagne le mot-clé demandé, garde ses mots-clés préexistants, et ne gagne aucun sidecar.
- **SC-007**: Si la sélection change pendant que le sélecteur est ouvert, l’ajout suivant ne concerne aucune photo qui n’était pas dans la cible capturée. Sans sélection, l’ajout n’est pas proposé et la raison est annoncée.
- **SC-008**: Un enregistrement qui échoue n’ajoute aucune association de cette opération et affiche une erreur, sans message de succès.
- **SC-009**: À la largeur minimale actuelle, « + » et « +N » restent tous deux activables, et activer l’un ne déclenche pas l’autre. Échap ferme le sélecteur.
- **SC-010**: Après un échec de vérification, l’original est restauré lorsque c’est encore sûr, l’association locale est toujours là, et le bilan d’un groupe sépare au moins une réussite, une attente et un échec quand ces trois cas sont présents.

## Assumptions

- Le vocabulaire proposé est celui de la bibliothèque affichée. Le modèle actuel range et filtre les mots-clés par bibliothèque, pas pour l’ensemble des bibliothèques.
- La règle d’unicité et de comparaison existe déjà pour les mots-clés lus : nettoyage des espaces et des contrôles, casse ignorée, accents conservés, forme Unicode unifiée. Un nom simple et un chemin hiérarchique qui se termine par le même mot restent deux identités, comme « Architecture » et « Lieux › Architecture » aujourd’hui. Aucun plafond de longueur nouveau n’est ajouté : la liste et l’inspecteur tronquent l’affichage.
- « Créer “…” » n’apparaît que si la recherche ne retourne rien. Un texte qui n’est qu’un préfixe d’un mot-clé trouvé ne crée pas ce préfixe.
- Ajouter un mot-clé déjà lu dans le fichier enregistre quand même l’association locale, sans seconde pastille, pour qu’une relecture ne l’efface pas.
- La cible reprend la règle des actions groupées : photos sélectionnées qui sont dans le résultat affiché, dans l’ordre de ce résultat, au moment du « + ».
- L’identité des photos ne change pas. Une association suit la photo déjà connue. Un fichier vu absent puis recréé au même chemin reste une nouvelle photo, sans hériter des associations.
- L’inspecteur compact de la slice 035 est conservé, avec un écart voulu : quand plusieurs photos sont sélectionnées, la section Mots-clés décrit la sélection, et plus seulement la photo principale. Personnes, détails techniques, collections et bloc de groupe ne changent pas de rôle.
- Le « + » des collections reste un menu qui se referme après un choix. Le sélecteur de mots-clés reste ouvert entre plusieurs ajouts, parce que le geste demandé est différent.
- L’association locale et l’écriture dans le fichier sont deux faits. La première ne dépend pas de la seconde. Aucun sidecar n’est créé ni réécrit, que l’écriture des mots-clés soit active ou non.
- L’exception 2.10.0, acceptée le 2026-12-07, autorise l’ajout de mots-clés dans un fichier pris en charge après un accord distinct. Elle ne retire pas l’interdiction d’écrire un sidecar, ni celle de modifier les mots-clés depuis l’écriture des notes ou des décisions.
- La prise en charge des étoiles ne prouve pas celle des mots-clés. La matrice des formats réellement candidats est dans le plan et le contrat d’écriture. IPTC n’est pas écrit : le lecteur ne le réunit pas avec le XMP, et aucun moteur ne l’écrit.
- Un sidecar retenu continue d’être lu avec l’image et n’est pas modifié. L’écriture dans l’image ne le met pas à jour.
- La suppression, le renommage, la fusion et l’oubli d’un mot-clé restent hors périmètre, de même que l’association d’une personne. L’écriture n’est pas une suppression.
