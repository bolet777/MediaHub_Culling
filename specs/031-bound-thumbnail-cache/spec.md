# Feature Specification: Borner et purger le cache de vignettes

**Feature Branch**: `031-bound-thumbnail-cache` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created**: 2026-12-06

**Status**: close le 2026-12-06, avec réserves. Les budgets et la purge sont livrés. La suite complète reste en échec pour dix assertions antérieures à cette tranche. La sonde de réactivité n’est pas un défilement dans la fenêtre. Détail : [verification.md](verification.md).

**Input**: Maîtriser la mémoire et le disque des vignettes, sans ralentir la navigation ni toucher aux photos et au catalogue. Les budgets viennent des mesures du 2026-12-06, pas des seuils de digiKam.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Garder assez de vignettes en mémoire, pas toute la bibliothèque (Priority: P1)

La personne fait défiler la grille. Les vignettes déjà vues reviennent tout de suite. La mémoire occupée par ces vignettes décodées reste sous un plafond, même après un long parcours.

**Why this priority**: Le cache actuel s’arrête à 800 vignettes et a retenu 558 Mio décodés sur le parcours mesuré. C’est le coût le plus visible.

**Independent Test**: Charger 1 000 vignettes au côté habituel, avec un seul chargeur. Les octets décodés encore retenus ne dépassent pas 256 Mio. Une vignette dont le décodage dépasse 8 Mio n’est pas gardée en mémoire, et la cellule en cours peut quand même l’afficher.

**Acceptance Scenarios**:

1. **Given** un dossier temporaire de 1 000 images et un cache mémoire vide, **When** chaque vignette au côté habituel est demandée une fois, **Then** la somme des tampons décodés encore retenus est au plus 256 Mio.
2. **Given** ce parcours terminé, **When** la personne revient sur une vignette encore dans le budget, **Then** elle réapparaît sans être redécodée depuis l’original.
3. **Given** une vignette dont le tampon décodé dépasse 8 Mio, **When** elle est demandée, **Then** elle peut s’afficher pour cette demande et elle n’entre pas dans le cache mémoire.
4. **Given** une vignette plus petite que 8 Mio qui ne tient plus dans les 256 Mio, **When** elle est retenue, **Then** des vignettes moins récentes sont lâchées jusqu’à ce que le total revienne au plus à 256 Mio, et la nouvelle vignette reste.

---

### User Story 2 - Le dossier de vignettes cesse de grandir sans limite (Priority: P1)

Les vignettes déjà fabriquées restent sur le disque pour éviter de les refaire. Le dossier a un plafond. Quand il est dépassé, les vignettes les moins récemment utilisées partent en premier, y compris d’anciennes variantes devenues inutiles.

**Why this priority**: Le dossier mesuré est passé de 1 000 à 1 360 fichiers dès que le côté demandé ou le fichier source changeait, sans jamais rien retirer.

**Independent Test**: Remplir le cache au-delà de 1 Gio avec des fichiers de vignettes produits par l’application, puis redemander les plus récents. Le dossier revient au plus à 1 Gio, et les vignettes redemandées sont encore là.

**Acceptance Scenarios**:

1. **Given** des vignettes dont la somme dépasse 1 Gio, **When** le nettoyage a fini, **Then** le dossier des vignettes gérées pèse au plus 1 Gio.
2. **Given** deux variantes de la même photo, dont une seule a été redemandée, **When** le plafond oblige à retirer quelque chose, **Then** la variante non redemandée part avant la variante récente.
3. **Given** cinq passages sur exactement les mêmes vignettes, **When** on compare le dossier à la fin du premier et à la fin du cinquième, **Then** il n’a pas gagné plus de 1 Mio.
4. **Given** un fichier de vignette de plus de 2 Mio, **When** l’écriture se termine, **Then** ce fichier n’est pas conservé dans le cache disque.
5. **Given** des écritures déjà commencées, **When** leur somme fait dépasser le plafond d’au plus 16 Mio, **Then** ce dépassement est toléré le temps de ces écritures, puis le nettoyage ramène le dossier au plafond sans attendre la fin du défilement.

---

### User Story 3 - Nettoyer sans bloquer la grille et sans sortir du cache (Priority: P2)

Le nettoyage se fait à l’écart du défilement. Il ne parcourt pas tout le dossier à chaque vignette. Il ne peut pas supprimer une photo, un sidecar, un catalogue, ni un fichier hors du cache. Une bibliothèque momentanément indisponible ne fait pas disparaître ses vignettes.

**Why this priority**: Un plafond inutile s’il fige la grille ou s’il efface des originaux.

**Independent Test**: Pendant un défilement, lancer un nettoyage. La grille continue de demander des vignettes. Un original, un lien qui sort du cache et un fichier déposé dans le dossier sans être une vignette gérée sont encore là après le nettoyage.

**Acceptance Scenarios**:

1. **Given** une grille qui charge des vignettes, **When** le dossier dépasse le plafond, **Then** le nettoyage ne retient pas le fil qui affiche la grille, et une vignette déjà prête s’affiche dans les temps de la section Succès.
2. **Given** une demande de vignette, **When** elle trouve une entrée déjà connue, **Then** aucun parcours de tout le dossier n’est fait pour cette demande.
3. **Given** le dossier de cache, un original à côté, et un lien symbolique dont la cible est hors du cache, **When** le nettoyage s’exécute, **Then** l’original et la cible du lien sont inchangés. Le lien n’est pas suivi pour une suppression.
4. **Given** un fichier quelconque posé dans le dossier de cache et qui n’est pas une vignette gérée, **When** le nettoyage s’exécute, **Then** ce fichier reste. S’il empêche de redescendre sous le plafond, le nettoyage s’arrête après les vignettes gérées et signale l’obstacle sans bloquer l’affichage.
5. **Given** une bibliothèque indisponible dont les vignettes sont encore récentes, **When** le nettoyage choisit quoi retirer, **Then** l’indisponibilité n’est pas une raison de les retirer.
6. **Given** une écriture de vignette interrompue qui a laissé un fichier temporaire enregistré par le cache, **When** le nettoyage suivant ne voit plus d’écriture en cours sur ce chemin, **Then** ce temporaire est retiré, et seulement lui.
7. **Given** une erreur de suppression, **When** elle se produit, **Then** l’affichage des vignettes continue, le fichier hors cache n’est pas tenté à nouveau par un autre chemin, et l’erreur est visible comme un échec de nettoyage, pas comme une perte de photos.

---

### User Story 4 - Refaire une vignette inutilisable, ignorer un résultat trop ancien (Priority: P2)

Si le fichier de cache manque, est illisible ou ne correspond plus à la variante, la vignette est refaite depuis l’original quand celui-ci peut être lu. Un chargement annulé ou trop ancien ne réaffiche pas l’image précédente.

**Why this priority**: La mesure a montré qu’un fichier de cache remplacé par du texte est déjà refait. Il faut que le plafond et la purge gardent ce comportement, ainsi que les clés et l’annulation actuelles.

**Independent Test**: Effacer une vignette, corrompre une autre, changer le côté demandé, puis annuler un chargement au profit du suivant. Chaque cas donne l’image de la demande encore en cours, ou une absence honnête, jamais l’image d’une autre demande.

**Acceptance Scenarios**:

1. **Given** une vignette supprimée du cache et un original lisible, **When** la cellule la redemande, **Then** elle est régénérée et peut être réécrite dans le cache si elle respecte les plafonds.
2. **Given** un fichier de cache illisible, **When** la même variante est redemandée, **Then** l’original est relu et le fichier inutilisable ne reste pas comme s’il était valide.
3. **Given** un original qui n’est pas lisible ou qui n’est pas disponible, **When** le cache n’a pas de vignette utilisable, **Then** rien n’est inventé et l’original n’est pas modifié.
4. **Given** deux demandes successives pour la même cellule, **When** la première se termine après la seconde, **Then** seule la seconde peut être affichée.
5. **Given** les clés actuelles, **When** la bibliothèque, le chemin, la taille, la date ou le côté demandé change, **Then** la variante est une autre entrée. Cette slice ne détecte pas un remplacement qui garderait la même taille et la même date.

---

### User Story 5 - Reprendre le cache déjà présent (Priority: P3)

Une personne qui a déjà un dossier de vignettes ne le perd pas au premier lancement de cette limite. Les fichiers déjà conformes sont reconnus. Le surplus part par les moins récents, en arrière-plan.

**Why this priority**: Utile, mais le plafond des histoires 1 et 2 a déjà de la valeur sur un dossier vide.

**Independent Test**: Préparer un dossier de vignettes au format actuel, au-dessus du plafond, avec des dates de fichiers distinctes. Au premier usage, les plus récentes restent, les plus anciennes partent, et aucun vidage total n’est exigé.

**Acceptance Scenarios**:

1. **Given** un dossier déjà rempli de vignettes au nom actuel, **When** l’application s’en sert pour la première fois avec ces plafonds, **Then** elle ne l’efface pas en bloc.
2. **Given** ce dossier au-dessus de 1 Gio, **When** le premier nettoyage a fini, **Then** les fichiers gardés sont les plus récemment modifiés parmi les vignettes reconnues, dans la limite de 1 Gio.
3. **Given** l’index de récence absent ou illisible, **When** le cache est repris, **Then** une seule lecture du dossier rétablit la récence à partir des dates des fichiers, et les demandes suivantes ne relisent pas tout le dossier.

---

### Edge Cases

- Le dossier de cache est un lien dont la cible sort de l’emplacement de caches de l’application : aucun nettoyage n’a lieu.
- Deux chargements écrivent la même variante en même temps : un seul fichier final, et le dépassement temporaire reste dans les 16 Mio.
- Le plafond mémoire est atteint par beaucoup de petites vignettes : elles sont lâchées selon la récence, pas selon un nombre fixe de 800.
- Le disque est plein ou une suppression est refusée : la grille continue, l’échec de nettoyage est signalé, les originaux restent.
- Une bibliothèque disparaît de la liste alors que ses vignettes sont les seules présentes : elles restent jusqu’à ce que la récence et le plafond les désignent, pas parce que la bibliothèque manque.
- Le nettoyage est interrompu au milieu : au redémarrage, les fichiers terminés restent valides, les temporaires enregistrés sont repris, et un index à moitié écrit est reconstruit une fois depuis le dossier.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Le cache mémoire des vignettes décodées DOIT rester au plus à 256 Mio, comptés sur le tampon réellement décodé de chaque vignette retenue (`bytesPerRow × height`). Tous les chargeurs qui utilisent le même dossier de cache partagent cette somme. Le plafond n’est pas appliqué séparément à chaque instance.
- **FR-002**: Une vignette dont le tampon décodé dépasse 8 Mio NE DOIT PAS être retenue en mémoire. La demande en cours PEUT quand même l’afficher.
- **FR-003**: Quand une vignette admissible ne tient plus dans les 256 Mio, les vignettes mémoire les moins récemment utilisées DOIVENT être lâchées jusqu’à ce que le total revienne au plus à 256 Mio.
- **FR-004**: Le dossier des vignettes gérées DOIT rester au plus à 1 Gio une fois le nettoyage terminé.
- **FR-005**: Un fichier de vignette de plus de 2 Mio NE DOIT PAS être conservé.
- **FR-006**: Le dépassement de disque dû à des écritures déjà commencées DOIT rester au plus de 16 Mio, puis être résorbé sans bloquer l’affichage.
- **FR-007**: La purge disque DOIT retirer d’abord les vignettes gérées les moins récemment utilisées. Une variante qui n’est plus demandée devient ainsi candidate, sans liste séparée des variantes obsolètes. Une entrée en cours de lecture ou d’écriture n’est pas une victime tant que cet usage n’est pas terminé.
- **FR-008**: Une bibliothèque indisponible, masquée ou absente NE DOIT PAS, à elle seule, faire supprimer ses vignettes.
- **FR-009**: Une demande qui connaît déjà son entrée NE DOIT PAS parcourir tout le dossier. La reprise d’un index absent ou illisible PEUT lire le dossier une fois.
- **FR-010**: Le nettoyage DOIT s’exécuter hors du fil qui dessine la grille. Une erreur de nettoyage NE DOIT PAS empêcher d’afficher une vignette déjà disponible.
- **FR-011**: Aucune purge NE DOIT supprimer un original, un sidecar, un catalogue, ni un fichier dont le chemin résolu n’est pas dans le dossier de cache résolu. Un lien symbolique NE DOIT PAS être suivi pour choisir une cible à supprimer.
- **FR-012**: Si le dossier de cache est un lien, la purge DOIT être refusée en entier. Le dossier légitime est `Caches/MediaHubCulling/thumbnails`, ou un dossier réel explicitement fourni au chargeur et qui n’est pas un lien. Un dossier de test injecté entre dans ce second cas.
- **FR-013**: Un fichier présent dans le dossier mais qui n’est pas une vignette gérée ni un temporaire enregistré par le cache DOIT être laissé en place. S’il empêche le plafond, le nettoyage s’arrête sur les entrées gérées et signale l’obstacle.
- **FR-014**: Un temporaire enregistré par une écriture qui n’a pas abouti DOIT pouvoir être retiré au nettoyage suivant, lorsqu’aucune écriture ne l’utilise plus.
- **FR-015**: Après une interruption, les vignettes déjà terminées DOIVENT rester utilisables. Un index illisible DOIT être reconstruit une fois, sans vider le dossier.
- **FR-016**: Une vignette manquante, illisible ou refusée par les plafonds DOIT être régénérée depuis l’original quand l’original est lisible. L’original NE DOIT PAS être modifié.
- **FR-017**: Les clés actuelles DOIVENT rester celles d’une variante : bibliothèque, chemin, taille, date et côté demandé. L’annulation d’un chargement et le rejet d’un résultat trop ancien DOIVENT rester en place.
- **FR-018**: Le premier usage d’un dossier déjà peuplé NE DOIT PAS l’effacer en bloc. Les vignettes reconnues prennent leur récence initiale sur la date du fichier.
- **FR-019**: Le nettoyage NE DOIT PAS écrire dans le catalogue, ni dans un dossier de photos.

### Key Entities

- **Variante de vignette** : une photo telle qu’elle est demandée pour un côté donné. Deux côtés, ou deux dates de fichier, sont deux variantes. La clé actuelle les distingue.
- **Coût décodé** : la taille du tampon de la vignette après décodage. C’est l’unité du budget mémoire.
- **Entrée disque** : le fichier de la variante dans le dossier de cache, avec sa taille et sa récence d’usage.
- **Récence** : le dernier usage connu. À la reprise d’un dossier sans index, la date du fichier sert de récence initiale.
- **Temporaire enregistré** : un chemin que l’écriture a déclaré, dans le dossier de cache, et qui n’est pas encore le fichier final.
- **Obstacle** : un fichier du dossier qui n’est ni une vignette gérée ni un temporaire enregistré. Il n’est pas supprimé.

## Success Criteria *(mandatory)*

- **SC-001**: Après 1 000 chargements au côté habituel, les vignettes décodées encore retenues pèsent au plus 256 Mio, que ce total vienne d’un ou de plusieurs chargeurs du même dossier. La base mesurée est 558,4 Mio pour un chargeur qui gardait jusqu’à 800 images.
- **SC-002**: Cinq passages sur les mêmes variantes n’augmentent pas le dossier de plus de 1 Mio entre la fin du premier et la fin du cinquième, et le dossier reste au plus à 1 Gio.
- **SC-003**: Un parcours qui change des côtés et des fichiers sources laisse le dossier à 1 Gio ou moins.
- **SC-004**: Sur l’échantillon bruité de la mesure, la relecture disque médiane reste au plus à 5 ms (base 1,14 ms) et la génération médiane au plus à 32 ms (base 15,92 ms).
- **SC-005**: Une vignette déjà en mémoire se relit en au plus 0,05 ms hors de l’appel asynchrone (base 0,016 ms).
- **SC-006**: Un original, un sidecar, un catalogue et la cible d’un lien placés pour l’essai restent byte à byte identiques après une purge qui a bien retiré des vignettes.
- **SC-007**: Un fichier de cache illisible est remplacé par une vignette régénérée quand l’original se lit, et un résultat de chargement annulé n’est pas affiché.
- **SC-008**: Un dossier déjà rempli au-dessus du plafond n’est pas vidé d’un coup : après le premier nettoyage, il reste des vignettes, les plus récentes d’abord, dans la limite de 1 Gio.

## Assumptions

- Les budgets de [measures.md](measures.md) sont les valeurs initiales acceptées. 128 Mio de mémoire et 512 Mio de disque n’ont pas fait l’objet d’une comparaison complète : ce sont des alternatives non mesurées, pas des résultats écartés. Aucun réglage visible n’est ajouté. Les nombres restent modifiables dans le code, à un seul endroit.
- Le côté habituel reste celui d’aujourd’hui. Cette slice ne change pas la taille affichée des cellules.
- « Récemment utilisé » veut dire demandé pour l’affichage ou écrit par le cache. La date du fichier ne sert qu’en l’absence d’index.
- Le dépassement de 16 Mio n’autorise pas à garder ce surplus : il autorise seulement à finir les écritures déjà lancées.
- L’écart entre les fichiers unis (environ 5,6 Kio) et l’échantillon bruité (médiane 120 Kio, maximum observé 120 194 octets) décrit ces essais, pas un encadrement garanti des photos réelles. Le plafond de 1 Gio s’appuie sur cet échantillon haut sans le traiter comme un maximum.
- digiKam n’est pas une source de seuils ni de code.

## Hors périmètre

- Métadonnées, étoiles, décisions, autorisations et synchronisation.
- Budget de pleine résolution du visualiseur.
- Refonte des filtres, du parcours de découverte ou d’un planificateur général.
- Détection d’un remplacement de fichier qui garderait la même taille et la même date.
- Reprise du code ou des dépendances de digiKam.
- Nouveau panneau de réglages.
