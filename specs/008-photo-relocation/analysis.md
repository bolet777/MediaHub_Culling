# Analyse de cohérence : 008 Retrouver une photo renommée ou déplacée

**Date** : 2026-12-02. **Portée** : `spec.md`, `plan.md`, `research.md`, `data-model.md`, `contracts/*.md`, `quickstart.md`, `tasks.md`, `checklists/requirements.md`. **Analyse en lecture seule des documents** : aucun code, aucun test, aucun catalogue n'a été lu ou modifié pour la produire, hors la lecture du code source déjà citée dans `research.md`, section 1.

**Mise à jour (livraison 2)** : la livraison 2 est implémentée ; ses écarts avec le plan (T028 à T030) sont dans `tasks.md`, « Compte rendu de la livraison 2 » : **aucune migration** (relevé JSON facultatif au lieu de `displaced_*`), pas d'« Oublier », fichiers de tests regroupés. L'hypothèse A7 (les tests `testDecidedPhotoThatDisappears…` et `testReplacedInPlace…` passent sans modification) est **vérifiée** par la passe complète (`verification.md`).

**Statut (mis à jour après la livraison 1)** : analyse **d'avant implémentation**, conservée pour mémoire ; la livraison 1 est implémentée (voir `tasks.md`, « Compte rendu », et `verification.md`). **Deux hypothèses de cette analyse se sont révélées fausses** : (1) « tests existants inchangés » : 9 fichiers de tests existants ont été modifiés (6 attentes de schéma, 3 suites lancées avec un observateur sans identifiant) ; (2) « HFS+ en automatique » : retiré, APFS seul en L1. Le risque 3 (coût) est **mesuré** (`verification.md`).

## 1. Couverture des exigences par les tâches

| Exigence | Tâches |
|---|---|
| FR-001 rapprochement automatique à preuve forte | T004, T006, T011, T013, T014 |
| FR-002 aucun signal faible suffisant | T004, T011 |
| FR-003 photo sans donnée non suivie (R0) | T011, T013 |
| FR-004 non résolu (L1) ou proposé (L2) | T013, T028, T030 |
| FR-005 ambiguïtés : aucun automatisme | T004, T028 |
| FR-006 rien après découverte non complète | T003, T023, T025 |
| FR-007 une transaction | T013, T023 |
| FR-008 signaux enregistrés, explication calculée | T006, T013, T018 |
| FR-009 défaire | T017, T021, T022 |
| FR-010 conflit | T028, T030 |
| FR-011 avis après actualisation | T012, T016, T024 |
| FR-012 cohérence des vues | T012 |
| FR-013 `baseline`, orphelins non touchés | T003, T008, T010 |
| FR-014 rien écrit hors catalogue | T010 (empreinte de dossier), T011 |
| FR-015 hors thread, annulable, sans hachage | T008, T010 (annulation), T009 |
| FR-016 migration, retour arrière testé | T005, T007, T017 |
| FR-017 tests existants inchangés | point de contrôle SC-005 de la phase 2, T015, T035 |
| FR-018 vocabulaire | T004, T018, T020 |
| FR-019 accessibilité, disposition | T020 |
| FR-020 volume différent | T023, T025 |

| Critère | Tâches |
|---|---|
| SC-001, SC-002 | T011, T028 |
| SC-003 | T017, T018 |
| SC-004 | T023 |
| SC-005 | contrôle de la phase 2, T015, T035 |
| SC-006 | T005, T017 |
| SC-007 (mesure) | T009 |
| SC-008 (manuel) | T027, T035, T036 |

| Story | Tâches | Livraison |
|---|---|---|
| US1 | T011 à T016 | L1 |
| US2 | T017 à T022 | L1 |
| US3 | T023 à T026 | L1 |
| US4 | T028 à T030 | L2 |

| Mutation (`contracts/rapprochement-regles.md`, section 6) | Test attendu |
|---|---|
| M01, M02, M03, M04, M05, M15 | T004 (`RelocationRulesTests`) |
| M06 | T004, T011 |
| M07, M16 | T028 |
| M08, M09, M10 | T023 |
| M11, M12 | T011 |
| M13, M14 | T017 |

Aucune exigence sans tâche ; aucune tâche sans exigence ou risque listé (T001 à T003, T009 sont des préparations et mesures assumées).

## 2. Écarts trouvés entre les documents, et ce qui en a été fait

| # | Écart | Traitement |
|---|---|---|
| A1 | La numérotation des tâches citée dans `research.md` (« T018 », « T-mutations ») et dans `spec.md` (« T-mesure », « T-validation ») ne correspondait pas au `tasks.md` final | **Corrigé** : renvois alignés (T009, T015, T032, T035, T036) |
| A2 | Le critère **SC-007** de `spec.md` est la **mesure** ; `research.md` et `tasks.md` l'employaient pour la **compatibilité des tests existants** (qui est **SC-005**) | **Corrigé** dans `research.md` et `tasks.md` |
| A3 | `research.md`, section 8, affirme qu'aucun test actuel ne supprime plus de la moitié d'une bibliothèque de vingt photos ou plus : **non vérifié** au moment de l'écrire | Rendu **vérification d'inventaire** de T002 (a), à consigner dans `verification.md`. Si un test existant le fait, **le seuil (D4) ou le test change, sur décision de l'utilisateur** |
| A4 | Le test de caractérisation de T003 « un dossier présent mais vide supprime les lignes » **fixe** un comportement que T023 remplace volontairement | **Assumé** : c'est un test écrit par la slice (pas un test antérieur) ; son remplacement est consigné ; la liste fermée de `research.md`, section 10, ne contient **que** des tests antérieurs (un seul à faire évoluer : T015) |
| A5 | `FakeFileObserver` (T001) dépend de l'interface définie à T008 | **Ordre explicite** dans T001 : l'API de test d'abord, branchement à T008 |
| A6 | `DiscoveryOutcome.completed(found:removed:)` est comparé par des tests existants (`Equatable`) : ajouter un champ peut casser une comparaison | Champ de plus **à valeur par défaut** (comme `notReread` de `KeywordIndexer`) ; **vérification d'inventaire T002 (c)** ; sinon variante, jamais assertion modifiée |
| A7 | Les tests existants `testDecidedPhotoThatDisappears…` et `testReplacedInPlace…` fixent « le fichier recréé n'hérite de rien ». La livraison 2 **propose** un retour au même chemin | Compatible **si** une proposition n'applique rien ; **explicitement exigé à T028** : ils passent sans modification |
| A8 | `.specify/feature.json` pointait encore vers la 007 | **Mis à jour** vers `specs/008-photo-relocation` (fichier **ignoré par Git** : aucun effet sur un commit) |
| A9 | `docs/02-architecture.md` décrit `src_fingerprint`, `content_hash`, `image_hash` | **Écart déclaré** dans `plan.md` ; à consigner à la clôture seulement (comme la 007) |

## 3. Points faibles connus (non corrigés, déclarés)

- **FR-015 « sans hachage »** n'est pas testé par un test dédié : il l'est **par construction** (`FileObserving` n'expose que `stat` et `statfs`, aucune lecture d'octets) et par relecture. **Une mutation « le code lit le contenu » n'existe pas** parmi les seize. À décider à T032 : en ajouter une (observateur qui échoue à la première lecture d'octets), recommandé, peu coûteuse.
- **Un seul système de fichiers observé** (APFS). [corrigé après la revue de l'utilisateur] L'automatique est **limité à APFS** ; HFS+ a été **retiré** de la liste (non vérifié).
- **Réécriture atomique par un service de synchronisation** : aucun essai. Un départ non résolu ne perd rien, mais l'effet sur l'expérience (propositions inutiles) n'est pas connu.
- **Le remplacement par une autre image au même chemin** reste **non détecté** : c'est la limite actuelle, conservée, déclarée au quickstart et dans la spec. Sa détection exige une empreinte (slice suivante B), et une empreinte d'aujourd'hui ne prouve rien sur le contenu **au moment de la décision**.
- **La première actualisation après la migration** ne reconnaît pas un renommage fait **avant** elle (aucune observation). C'est la conséquence de la règle « aucune identité imposée a posteriori » ; déclaré, non contournable sans inventer une preuve.
- Les **seuils de la garde de dossier suspect** (moitié, vingt photos) sont des **défauts** (D4), mesurés sur des tests synthétiques, **jamais** sur des bibliothèques réelles.

## 4. Décisions à relire (aucune n'est bloquante)

| # | Sujet | Défaut | Ce qui change si l'utilisateur refuse |
|---|---|---|---|
| **D1** | rapprochement **automatique** à preuve forte en L1 | oui, avec avis, explication, annulation | tout devient proposition : US1 est réécrite en « proposé » ; T013 applique zéro verdict seul ; la feuille de L2 passe en L1 |
| **D2** | feuille + ligne conditionnelle plutôt qu'une sixième vue | feuille | ajouter un cas à `ViewScope` et au contrat `vue-exclusive` de la 007 |
| **D4** | seuil du dossier suspect | vide, ou < 50 % de ≥ 20 photos | seuil à changer dans `research.md` section 8, T023, T025 |
| D3, D5, D6 | identité par la même ligne ; départs sans expiration ; **D6 corrigé : l'oubli 005 est refusé pour une photo en attente** (et non plus une invite enrichie) | défauts de `research.md`, section 12 | — |

**Décisions réellement bloquantes** : aucune. L1 peut commencer à la validation de D1 ; L2 attend le point d'arrêt 1.

## 5. Risques résiduels

1. **Faux rapprochement** : couvert par R1, R2, R4 et les mutations M01 à M06, mais le système réel (identifiants non conformes sur un volume exotique) n'est **pas** éprouvé. La parade est structurelle : liste fermée de systèmes de fichiers, `st_nlink` et `st_dev` contrôlés, unicité de l'identifiant parmi les photos présentes.
2. **Perte de données utilisateur dans la transaction** : une transaction, échec simulé, journal, défaire. **Jamais un `DELETE` de `cull_decision` ni de `cull_member`** par la 008 ; à confirmer par relecture de diff à T035 (`git diff` ne doit contenir **aucun** `DELETE FROM cull_decision` ni `cull_member` hors du geste existant d'oubli).
3. **Coût** : non mesuré avant T009 ; repli décrit (écrire seulement le changement).
4. **Compatibilité d'interface** : une ligne conditionnelle de plus dans la barre latérale ; `RelocationLayoutTests` y veille.
5. **Taille de la slice** : 36 tâches. **Découpée** : L1 livrable seule (T001 à T027, puis T031 à T036 sans M07 et M16).

## 6. Verdict (d'avant implémentation)

Les documents sont **cohérents entre eux** après les corrections A1 et A2 ; **aucune exigence sans tâche** ; les points faibles de la section 3 sont **déclarés**, pas masqués. **Arrêt** : aucune implémentation n'est commencée ; en attendant la relecture de D1, D2, D4.
