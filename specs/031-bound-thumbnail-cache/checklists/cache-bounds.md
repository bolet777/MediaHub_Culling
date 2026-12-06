# Cache Bounds Requirements Checklist: Borner et purger le cache de vignettes

**Purpose**: Vérifier que les exigences de plafond, de purge et de protection des fichiers sont complètes, claires et mesurables avant l’implémentation.
**Created**: 2026-12-06
**Feature**: [spec.md](../spec.md)
**Depth**: standard
**Audience**: relecteur de la spécification, avant le plan d’implémentation

**Classement** : les questions d’exigences se jugent sur le texte. Elles sont cochées lorsque la spécification, après correction des formulations de mesure, y répond. Les preuves d’exécution restent ouvertes tant qu’un test ou une mesure d’après ne les a pas produites. Les cocher avant cela ne remplace pas la vérification.

## Questions d’exigences

## Requirement Completeness

- [x] CHK001 Les deux plafonds, mémoire et disque, sont-ils exigés séparément, avec une unité et une valeur ? [Completeness, Spec §FR-001, Spec §FR-004]
- [x] CHK002 Le sort d’une vignette trop grande est-il décrit à la fois pour la mémoire et pour le disque ? [Completeness, Spec §FR-002, Spec §FR-005]
- [x] CHK003 Le dépassement temporaire autorisé pendant les écritures déjà lancées est-il borné, puis résorbé ? [Completeness, Spec §FR-006]
- [x] CHK004 La reprise d’un dossier déjà peuplé, sans vidage obligatoire, est-elle une exigence et pas seulement une hypothèse ? [Completeness, Spec §FR-018, Spec §US5]
- [x] CHK005 Les fichiers temporaires abandonnés et les fichiers inconnus du dossier sont-ils distingués ? [Completeness, Spec §FR-013, Spec §FR-014]

## Requirement Clarity

- [x] CHK006 « Tampon réellement décodé » est-il une grandeur qu’on peut sommer, distincte de la résidence du processus ? [Clarity, Spec §FR-001, measures.md §4]
- [x] CHK007 « Moins récemment utilisé » précise-t-il ce qui compte comme usage, et le repli quand aucun index n’existe ? [Clarity, Spec §FR-007, Spec §Assumptions]
- [x] CHK008 Le plafond de 16 Mio est-il décrit comme une tolérance d’écritures en cours, et non comme un second plafond durable ? [Clarity, Spec §FR-006, Spec §Assumptions]
- [x] CHK009 « Emplacement de caches de cette application » est-il assez précis pour refuser une purge si le dossier résolu n’y est pas ? [Clarity, Spec §FR-012]

## Requirement Consistency

- [x] CHK010 La clé de variante citée dans l’histoire 4 est-elle la même que celle de FR-017, sans y ajouter la détection taille-et-date inchangées ? [Consistency, Spec §US4, Spec §FR-017, Spec §Hors périmètre]
- [x] CHK011 Les seuils de succès SC-001 à SC-005 reprennent-ils les mêmes plafonds et les mêmes bases que les exigences et les mesures ? [Consistency, Spec §Success Criteria, measures.md §8]
- [x] CHK012 L’absence de nouveau panneau est-elle compatible avec des budgets fixés dans les exigences, pas laissés au choix au moment de l’usage ? [Consistency, Spec §Assumptions, Spec §Hors périmètre]

## Scenario Coverage

- [x] CHK016 L’histoire mémoire est-elle démontrable sans le plafond disque, et l’histoire disque sans dépendre du nombre 800 ? [Coverage, Spec §US1, Spec §US2]
- [x] CHK017 Le nettoyage pendant le défilement et l’erreur de suppression ont-ils chacun une issue d’affichage ? [Coverage, Spec §US3, Spec §FR-010]
- [x] CHK018 La régénération distingue-t-elle original lisible, original illisible, et résultat de chargement trop ancien ? [Coverage, Spec §US4]

## Edge Case Coverage

- [x] CHK019 Un lien symbolique, un dossier de cache qui est lui-même un lien, et une cible hors du cache sont-ils couverts sans se contredire ? [Edge Case, Spec §Edge Cases, Spec §FR-011, Spec §FR-012]
- [x] CHK020 L’interruption au milieu d’un nettoyage dit-elle ce qui reste valide et ce qui est reconstruit ? [Edge Case, Spec §Edge Cases, Spec §FR-015]
- [x] CHK021 Une bibliothèque indisponible est-elle explicitement insuffisante pour justifier une suppression ? [Edge Case, Spec §FR-008]

## Non-Functional Requirements

- [x] CHK022 L’interdiction de parcourir tout le dossier à chaque accès est-elle une exigence, avec une exception unique de reprise ? [Non-Functional, Spec §FR-009]
- [x] CHK023 Le travail de nettoyage est-il situé hors du fil d’affichage, avec une erreur non bloquante ? [Non-Functional, Spec §FR-010]

## Dependencies & Assumptions

- [x] CHK025 Les budgets écartés, et la raison de ne pas reprendre les seuils de digiKam, sont-ils écrits avec les mesures ? [Assumption, Spec §Assumptions, measures.md §7]
- [x] CHK026 L’hypothèse que les photos réelles se situent entre les deux échantillons est-elle nommée comme une limite, pas comme une mesure ? [Assumption, Spec §Assumptions, measures.md §6]

CHK025 est cochée parce que le texte nomme maintenant 128 Mio et 512 Mio comme des alternatives non comparées, et écarte les seuils de digiKam. CHK026 est cochée parce que l’échantillon bruité est nommé comme une limite d’essai, pas comme un plafond garanti.

## Ambiguities & Conflicts

- [x] CHK027 Aucune exigence ne demande-t-elle à la fois de supprimer un fichier inconnu du dossier et de le conserver ? [Conflict, Spec §FR-013, Spec §FR-014]
- [x] CHK028 Le hors-périmètre « remplacement à taille et date égales » est-il compatible avec FR-017, qui garde ces deux valeurs dans la clé sans prétendre qu’elles prouvent le contenu ? [Consistency, Spec §FR-017, Spec §Hors périmètre]

## Preuves d’exécution

Ces quatre questions ne sont pas cochées tant que le test ou la mesure d’après ne les a pas produites.

- [x] CHK013 Le critère de cinq passages identiques dit-il à la fois la stabilité et le plafond, avec une tolérance chiffrée ? [Measurability, Spec §SC-002] Vérifié : trois essais, delta 0 octet entre la passe 1 et la passe 5, dossier sous 1 Gio ([measures-after.md](../measures-after.md)).
- [x] CHK014 Les temps de relecture et de génération sont-ils comparés à une base mesurée, et non à un ressenti ? [Measurability, Spec §SC-004, Spec §SC-005] Vérifié contre measures.md, section 8.
- [x] CHK015 La protection des fichiers extérieurs exige-t-elle une comparaison byte à byte, pas seulement une absence d’erreur ? [Acceptance Criteria, Spec §SC-006] Vérifié par `testPurgeProtectsOutsideFilesSymlinksAndInUseEntries`.
- [x] CHK024 Les temps d’acceptation interdisent-ils au nettoyage de dégrader la lecture d’une vignette déjà prête au-delà des bases mesurées ? [Non-Functional, Spec §SC-004, Spec §SC-005] Les relectures restent sous les seuils. La première écriture, elle, paie l’index : ce n’est pas le chemin d’une vignette déjà prête.
