# Feature Specification: Course de l'import du modèle et erreurs muettes

**Feature Branch**: `093-risques-import-erreurs` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-18

**Status**: Close le 2026-12-18 (contrôle manuel réussi)

**Input**: ordre fixé par l'auteur le 2026-12-18, étape 2 : la slice « risques ». Elle couvre la course de l'import du modèle sémantique, avec un test qui la reproduit d'abord, et les `catch {}` vides (`upsertPhotos`, restauration).

**Constat avant** (2026-12-18, lu dans le code) :

- `cancelSemanticModelImport` met `semanticModelImportScope` à `nil` tout de suite, alors que la tâche d'import tourne encore. Elle ne s'arrête qu'au prochain `isCancelled` du magasin, et la copie ou l'auto-contrôle peuvent prendre plusieurs secondes.
- Un nouvel import peut alors démarrer. Les deux tâches écrivent dans le même dossier `SemanticModel` : déplacement vers la destination, suppression du paquet « précédent ».
- À sa fin, l'ancienne tâche remet `semanticModelImportScope` et `semanticModelImportCancelFlag` à `nil`, sans vérifier qu'ils sont encore les siens. Elle applique aussi son résultat : un succès pose le marqueur de remplacement, un refus affiche son erreur. Ses étapes (`onStep`) réaffichent « import en cours ».
- « Rétablir le modèle d'origine » reste actif pendant un import. Si l'import réussit ensuite, il repose le marqueur que la restauration venait de retirer.
- `performSemanticModelRestore` et `performRedundantImportRemoval` ignorent l'erreur (`catch {}`) : rien n'est dit si le marqueur ou le paquet n'a pas pu être retiré.
- `AppModel` (vérification des photos affichées) ignore l'erreur de `upsertPhotos` (`catch {}`). Le comportement est voulu et commenté : la taille et la date connues restent, le prochain retour relance la vérification. Mais un échec répété reste invisible.
- Hors liste, même forme : `SemanticIndexingCoordinator` ignore l'échec de `recoverAbandonedInProgress` (`catch {}`). Il n'est pas traité ici et reste noté.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Un seul import à la fois, même après une annulation (Priority: P1)

La personne annule un import, puis en relance un aussitôt. Le second ne démarre qu'une fois le premier vraiment arrêté. Pendant ce temps, le panneau reste sur « import en cours ». La fin du premier n'efface pas l'état du second.

**Independent Test**: `SemanticModelImportRaceTests`, avec un import injecté que le test libère étape par étape.

**Acceptance Scenarios**:

1. **Given** un import A en cours, **When** on l'annule puis on demande un import B avant la fin de A, **Then** B n'est pas lancé (une seule exécution) et l'état reste « import en cours ».
2. **Given** A annulé, **When** A rend `cancelled`, **Then** l'état revient à celui d'avant l'import, aucune erreur n'est affichée, et un nouvel import peut démarrer.
3. **Given** A annulé, **When** A rend quand même un succès (le paquet a été déplacé avant que l'annulation soit vue), **Then** ce succès est appliqué : le disque contient ce modèle, l'état le dit.
4. **Given** un import en cours, **When** une étape d'un import précédent arrive, **Then** elle ne change pas l'état affiché.

### User Story 2 - Pas de restauration pendant un import (Priority: P1)

« Rétablir le modèle d'origine » et « Retirer la copie » sont désactivés pendant un import. Le modèle les refuse aussi s'ils sont appelés.

**Independent Test**: `SemanticModelImportRaceTests`.

**Acceptance Scenarios**:

1. **Given** un import en cours, **When** la restauration est confirmée, **Then** rien n'est retiré. **When** l'import réussit, **Then** le remplacement est actif, comme demandé par l'import.

### User Story 3 - Une restauration qui échoue le dit (Priority: P2)

Si le marqueur ou le paquet ne peut pas être retiré, une ligne l'indique dans les réglages de la recherche par contenu. Elle disparaît à l'action suivante sur le modèle.

**Independent Test**: dossier du magasin en lecture seule, puis restauration confirmée.

**Acceptance Scenarios**:

1. **Given** un remplacement actif et un dossier où rien ne peut être retiré, **When** on confirme la restauration, **Then** le message « Le modèle d'origine n'a pas pu être rétabli… » s'affiche et l'état montre la source réelle (toujours le remplacement).
2. Même chose pour « Retirer la copie », avec son propre message.

### User Story 4 - L'échec de l'enregistrement d'une photo vérifiée laisse une trace (Priority: P3)

Le comportement ne change pas. Un échec est écrit dans le journal du système (`Logger`, sous-système `com.mediahub.culling`, catégorie `Catalog`), sans texte affiché.

**Independent Test**: lecture du code. Le catalogue n'offre pas de moyen simple de forcer cet échec dans un test hébergé.

## Requirements *(mandatory)*

- **FR-001** : l'annulation ne libère pas la place de l'import. `semanticModelImportScope` reste posé jusqu'à la fin de la tâche ; seule la tâche le retire, et seulement si c'est encore le sien (identité de portée).
- **FR-002** : l'état « import en cours » reste affiché après une annulation, jusqu'à la fin de la tâche. Le résultat `cancelled` remet l'état d'avant, sans message.
- **FR-003** : les étapes et le résultat d'une tâche qui n'est plus l'import courant sont ignorés.
- **FR-004** : le travail d'import (chargement du texte, tokenizer, encodeur, `importPackage`) sort d'`AppModel+ContentSearchModel.swift` vers `SemanticModelImportRunner`, injectable. Le comportement de production ne change pas.
- **FR-005** : restauration et retrait de copie sont refusés pendant un import, au modèle et dans les boutons.
- **FR-006** : un échec de restauration ou de retrait de copie publie un message localisé (fr, en), effacé à l'action suivante sur le modèle.
- **FR-007** : l'échec de `upsertPhotos` dans la vérification des photos affichées est journalisé ; le comportement reste celui du commentaire.

## Success Criteria *(mandatory)*

- **SC-001** : le test de course est rouge sur le code d'avant (deux exécutions, état effacé), vert après.
- **SC-002** : plus aucun `catch {}` vide dans `AppModel*.swift`.
- **SC-003** : `./Scripts/test.sh full` vert.
- **SC-004** : contrôle manuel : annuler puis relancer un import, et rétablir le modèle d'origine.
