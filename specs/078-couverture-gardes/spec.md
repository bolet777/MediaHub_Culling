# Feature Specification: Couvrir les deux gardes des files d'écriture

**Feature Branch**: `078-couverture-gardes` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15

**Input**: décision de l'auteur du 2026-12-15 : « allons-y pour la 078 ». Les slices 076 et 077 ont chacune laissé une garde qu'aucun test n'attrapait quand on la retirait :

- 076, `PickWriteCoordinator` : l'identité du fichier que la file vient d'écrire (`writtenIdentity`) ;
- 077, `KeywordWriteCoordinator` : l'ensemble des couples photo + mot-clé en cours d'écriture (`inFlight`).

Slice de tests seulement : aucun code de l'application ne change.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Une décision suit le fichier que Culling vient d'écrire (Priority: P1)

Quand le fichier qu'une écriture de décision vient de produire n'a pas pu être observé, le catalogue garde l'ancienne taille et l'ancienne date. La décision suivante doit reconnaître ce fichier comme celui que la file a écrit, et l'écrire. Sans la garde, elle le prend pour une modification externe : le fichier garde l'ancienne décision et un avis s'affiche.

**Independent Test**: `PickWriteModelTests.testNextDecisionFollowsTheFileThisQueueWroteWhenItCouldNotBeObserved`.

**Acceptance Scenarios**:

1. **Given** l'écriture des décisions activée et un observateur de fichiers qui ne rend rien, **When** on conserve une photo puis on la rejette, **Then** le fichier porte « rejetée », le catalogue n'a pas adopté la première écriture, et aucun avis ne s'affiche.

### User Story 2 - Une photo en cours d'écriture n'est pas écrite deux fois (Priority: P1)

Quand une seconde passe d'écriture d'un mot-clé démarre pendant que la première écrit une photo, cette photo n'est ni réécrite ni comptée une seconde fois. Seules les autres photos de la seconde passe sont écrites et comptées.

**Independent Test**: `KeywordWriteActivationTests.testAPhotoAlreadyBeingWrittenIsNotWrittenAgainByASecondPass`.

**Acceptance Scenarios**:

1. **Given** l'écriture des mots-clés activée, **When** on ajoute un mot-clé à la photo a puis, sans attendre, le même mot-clé à a et b, **Then** les deux fichiers le portent et le dernier bilan dit « 1 écrits, 0 en attente, 0 en échec. ».

## Requirements *(mandatory)*

- **FR-001** : un test attrape le retrait de la mémorisation de `writtenIdentity` dans `PickWriteCoordinator`.
- **FR-002** : un test attrape le retrait de la garde `inFlight` dans `KeywordWriteCoordinator`.
- **FR-003** : aucun fichier de `Sources/` ne change.

## Success Criteria *(mandatory)*

- **SC-001** : les deux sabotages, faits dans une copie jetable, font échouer chacun le test qui lui correspond.
- **SC-002** : les deux tests sont verts sur le code actuel, trois exécutions de suite.
- **SC-003** : passe complète verte.

## Hors périmètre

- Toute modification des coordinateurs ou des règles `PickSyncRules`.
- La réduction d'`AppModel` : décision à part (voir la vérification de 077).
