# Vérification : 008 Retrouver une photo renommée ou déplacée (livraisons 1 et 2)

**Date** : 2026-12-02 | **Statut** : livraison 1 **implémentée et validée manuellement par l'utilisateur le 2026-12-02** (voir « Validation de l'utilisateur ») ; **livraison 2 implémentée, testée automatiquement, et validée manuellement par l'utilisateur le 2026-12-02** (quatre contrôles, voir « Validation de l'utilisateur (livraison 2) » ; sections 8 à 15 ci-dessous ; la section 15 décrit deux **défauts relevés après la livraison 2 et corrigés** avant cet essai) ; **slice close le 2026-12-02**, commit local unique de la slice, aucun push.

Les sections 1 à 7 décrivent **l'état de la livraison 1** (761 tests à ce moment-là) ; elles restent exactes et **ne sont pas réécrites**. La livraison 2 est décrite à partir de la section 8, avec le total actuel (**830 tests** après la correction de la section 15 ; 817 à la fin de la livraison 2 proprement dite).

Ce document sépare ce qui est **vérifié par test automatisé**, ce qui est **mesuré**, et ce qui est **non vérifié**. Tout a été fait sur des **dossiers et catalogues temporaires** : aucune bibliothèque réelle, aucun catalogue réel, aucune application installée, aucun projet voisin, aucun `/Applications`, aucune touche système synthétique, aucun commit, aucun push.

## Validation de l'utilisateur (livraison 1)

**2026-12-02** : l'utilisateur a indiqué avoir **validé manuellement la livraison 1**. **Aucun détail** des scénarios exécutés ni de leurs résultats n'a été communiqué : **rien n'est consigné ici au-delà de cet accord**. Cet accord ne change ni les limites ni les mesures ci-dessous, qui restent **non vérifiées** : APFS sur une machine seulement, VoiceOver non écouté, disposition de la feuille sans test de géométrie, vrai démontage de volume non essayé, performance seulement mesurée sur catalogue.

## Validation de l'utilisateur (livraison 2)

**2026-12-02** : l'utilisateur a indiqué **avoir réalisé lui-même les quatre contrôles manuels de la livraison 2 et qu'ils passent**, avec la copie isolée de test (`com.mediahub.MediaHubCulling.test`) et un dossier de démonstration neuf. Résultats rapportés **par lui**, consignés ici **tels qu'il les a énoncés** et **sans détail ajouté** :

1. **Proposition après copie**, absence de choix présélectionné et **protection de « Oublier »** ;
2. **Refus mémorisé** et **résolution explicite du conflit de décisions** ;
3. **Annulation** avec **restitution des décisions et des appartenances** ;
4. **Retouche mise à part** sans rapprochement automatique.

Ces constats sont **distincts des tests automatisés** (sections 8 à 15) : ils ne les remplacent pas et ne prouvent rien de plus que ce qu'ils disent. **Réserves maintenues, non levées par cette validation** : la **pagination** (« n affichés sur N », « Afficher davantage ») **n'a pas été vérifiée graphiquement** (la démonstration de 20 photos n'atteint pas les limites) ; **VoiceOver** non écouté ; **systèmes de fichiers autres qu'APFS** (HFS+, exFAT, réseau, iCloud, Dropbox) non vérifiés ; **volumes réellement démontés** non essayés ; **limites de détection du contenu** (changement de contenu à identifiant égal, enregistrement par fichier temporaire d'un éditeur : voir section 12) ; **performances non mesurées de bout en bout** (mesures de catalogue seulement). La validation de la livraison 1 (accord sans détail) reste telle qu'elle est consignée plus haut.

## 1. Résultat de la suite

`swift build` : réussi. `swift test` : **761 tests, 0 échec, 10 sautés par construction** (les fixtures exportées sur demande : 7 des slices précédentes + 3 de la 008, qui s'activent par variable d'environnement). Par cible : `MediaHubCullingTests` 338, `CullingMediaTests` 182, `CullingCoreTests` 241. La 008 ajoute **67 tests** : `RelocationRulesTests` 15, `RelocationCatalogTests` 11, `RelocationDiscoveryTests` 29, `RelocationModelTests` 7, `RelocationFixtureExportTests` 3 (sautés sans variable), `RelocationMeasureTests` 1, plus 1 test dans `ManualCollectionModelTests`.

Les 29 tests de `RelocationDiscoveryTests` **s'exécutent sur le vrai système de fichiers** du dossier temporaire ; ils se sautent d'eux-mêmes si ce dossier n'est pas en APFS avec une identité de volume. Ici ils n'ont **pas** été sautés.

## 2. Garanties vérifiées par test (et ce qui les établit)

| Garantie | Tests |
|---|---|
| Un renommage ou déplacement d'un fichier **non modifié**, sur APFS, avec référence valide, rend à la photo ses décisions et ses collections ; aucun `flag`, `updated_at`, `added_at` ni `collection_id` modifié ; copies de contexte à jour | `RelocationDiscoveryTests` (renommage, déplacement, dossier renommé, chaîne, retour au même chemin) |
| **Échange de deux noms** : chaque décision suit **son** fichier | `RelocationDiscoveryTests` (via R13 puis rapprochement par identifiant) |
| Une copie, un lien dur (dans ou hors de la bibliothèque, créé après la référence), un fichier supprimé puis recréé, une écriture atomique : **jamais** de rapprochement | `RelocationDiscoveryTests`, `RelocationRulesTests` |
| **Remplacement au même chemin par un autre fichier** (identifiant différent) : l'ancienne photo est **mise à part** avec ses décisions ; le nouveau fichier est une photo sans décision ; la décision n'est **jamais** appliquée à l'autre image | `RelocationDiscoveryTests` |
| Un enregistrement par fichier temporaire d'un éditeur (écriture atomique) est **indistinguable** d'un remplacement : décisions mises à part, **non perdues** | `testAnAtomicSafeSaveIsIndistinguishableFromAReplacementAndIsSetAside` |
| **Ambiguïté** : deux fichiers présents partageant l'identité ; deux départs pour un candidat : **aucun rapprochement**, tout conservé | `RelocationRulesTests`, `RelocationCatalogTests` |
| **Conflit** : un candidat qui porte déjà une décision ou une collection est refusé, les deux photos restent telles quelles | `RelocationRulesTests`, `RelocationCatalogTests` |
| **Données antérieures à la référence** : jamais rapprochées (pas de certification rétroactive) ; catalogue d'avant la 008 : référence « tardive » ; modification sur place : la référence est renouvelée, une décision plus ancienne ne suit plus | `RelocationDiscoveryTests`, `RelocationRulesTests` |
| Volume : identité inconnue d'un côté, autre volume, sous-montage : **aucun automatisme** ; autre disque monté au même chemin : rien retiré ni rapproché, geste explicite « Utiliser ce volume » | `RelocationRulesTests`, `RelocationDiscoveryTests`, `RelocationModelTests` (observateur de test : **aucun volume réel démonté**) |
| **Découverte incomplète** (sous-dossier illisible, annulation, dossier absent) : rien retiré, rien rapproché, catalogue identique ; l'heuristique du dossier suspect ne remplace **jamais** ce contrôle | `RelocationDiscoveryTests`, `RelocationModelTests` |
| **Dossier suspect** (vide, ou moins de la moitié de vingt photos connues ou plus) : données conservées, avis explicite, reprise par l'actualisation suivante ou « Retirer quand même » ; une réorganisation massive qui ne fait pas disparaître la moitié n'est pas bloquée | `RelocationDiscoveryTests`, `RelocationModelTests` |
| **Interruption** : découverte annulée = rien changé, la suivante retrouve la photo ; échec **pendant** le rapprochement = aucun état partiel, la relance suivante réussit | `testACancelledDiscoveryChangesNothing…`, `testAFailureDuringReconciliationLeavesNoPartialState…` (`RelocationDiscoveryTests`) |
| **Défaire** : restaure décisions et appartenances à la photo d'origine, **ne déplace aucun fichier** (instantané du dossier identique), crée une photo neuve pour le fichier, **veto** (la paire n'est pas rapprochée de nouveau) ; **refuse sans rien modifier** si la photo n'est plus à l'emplacement enregistré, si le fichier a changé, si la **décision** a été modifiée depuis, si une **collection** a été ajoutée depuis, si un rapprochement plus récent existe, si déjà défait | `RelocationDiscoveryTests`, `RelocationModelTests` |
| **Migration** `v7-relocation` depuis un catalogue précédent (simulé en retirant la table et la ligne de migration) : trois tables, aucune table existante modifiée, décisions et identifiants intacts ; échec en cours de migration : retour arrière atomique | `RelocationCatalogTests` + les 6 attentes de schéma évoluées |
| **Retour arrière réel** : une version précédente de l'application ouvre un catalogue migré (migrateur v1–v6 : migration inconnue ignorée, `hasBeenSuperseded`), lit ses décisions ; ses suppressions de photos **suppriment en cascade** les observations (recalculables) et **jamais** les décisions | `RelocationCatalogTests` |
| Contraintes de base : observation utilisable ⇒ APFS, volume connu, un seul lien ; un seul départ ouvert par photo | `RelocationCatalogTests` |
| Rien n'est écrit dans les dossiers de photos | instantanés de dossier dans `RelocationDiscoveryTests` et `testRenamedPhotoFollowsItsMembership…` |
| Résultat **indépendant de l'ordre** des entrées | `RelocationRulesTests` (listes à graine fixe) |
| Textes : avis, explications, refus d'annulation ; mots interdits absents ; boutons « Retirer quand même » et « Utiliser ce volume » avec confirmation, inactifs pendant une découverte | `RelocationModelTests` |

## 3. Mutations (rejouées pour ce bilan)

Dix-sept mutations ont été appliquées **une par une** au code de production du dépôt, avec la suite de la 008 (`RelocationRulesTests|RelocationCatalogTests|RelocationDiscoveryTests|RelocationModelTests`) ; le fichier est restauré après chaque essai et **sa somme SHA-256 est contrôlée** (identique à la fin pour les trois fichiers). **Chaque mutation fait échouer au moins un test.** (Numérotation de ce bilan ; elle ne reprend pas celle de `contracts/rapprochement-regles.md`, section 6.)

| Mutation | Tests en échec |
|---|---|
| M01 date non comparée | 1 |
| M02 taille non comparée | 2 |
| M03 système de fichiers autre qu'APFS accepté | 2 |
| M04 lien dur accepté | 6 |
| M05a deux départs pour un candidat | 2 |
| M05b deux candidats pour un départ | 2 |
| M08 candidat porteur de données accepté (conflit) | 3 |
| M09 veto ignoré à la recherche | 2 |
| M10 données antérieures à la référence acceptées | 3 |
| M11 veto écrit avec une autre clé | 1 |
| M12 `updated_at` réécrit (I2) | 4 |
| M13 autre identifiant au même chemin ignoré (R13) | 4 |
| M14 défaire ignore une décision modifiée | 2 |
| M15 défaire ignore une collection ajoutée | 1 |
| M16 garde du dossier suspect supprimée | 4 |
| M17 garde de lecture incomplète supprimée | 3 |
| M18 garde de volume supprimée | 2 |

**Non mutés** (donc non prouvés par ce procédé) : atomicité de la transaction (testée par échec simulé, pas par mutation), garde d'annulation, écriture des observations par lot, algorithme de reprise du retour arrière.

## 4. Tests existants touchés (liste réelle)

**9 fichiers de tests existants** ont été modifiés ; l'hypothèse d'origine « un seul test évolue » était **fausse**.

- **6 attentes de schéma** (liste des migrations ou des tables : v6 → v7) : `CollectionCatalogTests`, `KeywordCatalogTests`, `ManualCollectionCatalogTests`, `PeopleCatalogTests`, `PeriodIndexTests` (`testThePeriodSliceAddsNoMigrationAndTheCatalogIsAtV7`), `RelaunchTests`.
- **3 suites de comportement** — `DecisionDiscoveryTests`, `KeywordRefreshTests`, `ManualCollectionModelTests` (assistant et 2 tests) : la découverte y tourne désormais avec un **observateur sans identifiant de fichier** (`NoIdentifierFileObserver`). Leurs **assertions sont inchangées** (elles décrivent le comportement sans rapprochement). **Conséquence à connaître** : ces suites ne couvrent plus le **vrai** observateur ; le comportement APFS est couvert par les tests **ajoutés** (`RelocationDiscoveryTests`, un test dans `ManualCollectionModelTests`).
- Les gardes `testDecidedPhotoThatDisappears…` et `testReplacedInPlace…` n'ont pas été touchées.

## 5. Mesures (jamais assertées)

Conditions : **une machine**, catalogue SQLite **temporaire**, 50 000 photos synthétiques, **sans parcours de dossier ni `stat`** (leur coût n'est **pas** mesuré). Test : `RelocationMeasureTests` (les durées sont affichées ; seule la justesse est assertée).

| Mesure | Sans observations | Avec observations |
|---|---|---|
| Première écriture de 50 000 photos | 0,63 s | 3,07 s |
| Redécouverte inchangée de 50 000 photos | 1,06 s | 3,42 s |
| Rapprochement de 1 000 départs parmi 50 000 photos | — | 0,46 s |

Surcoût d'écriture des observations : environ **2,4 s pour 50 000 photos** dans le catalogue. Le critère du plan (« plus de 20 % de ralentissement de la découverte ») **ne peut pas être évalué** sans mesurer le parcours des dossiers, des vignettes et de la lecture d'images : **non évalué**, pas déclaré acceptable. Repli décrit dans le plan si cela se révélait gênant : n'écrire que le changement. Ce n'est **pas** une validation de la performance de l'application.

## 6. Limites et non vérifié

- **Un seul système de fichiers observé : APFS, sur une machine.** HFS+, exFAT, FAT, NTFS, SMB, NFS, volume chiffré externe, volume cloné, iCloud Drive, Dropbox : **non vérifiés**, **aucun rapprochement automatique** (le signal est absent, jamais deviné).
- **Réutilisation d'identifiants de fichier** : jamais observée (aucune réutilisation sur ces essais) mais **non garantie** ; la parade est structurelle (taille et date à la nanoseconde égales, unicité, référence valide, données postérieures), pas une preuve.
- **Même identifiant, contenu modifié, date restaurée** (`touch -r`, outil de synchronisation) : **non détectable** (aucune lecture du contenu) ; une modification sur place qui change la taille ou la date renouvelle la référence.
- **Liens durs** : un fichier à plusieurs liens n'est jamais rapproché ; l'unicité des chemins ne prouve pas leur absence, c'est pourquoi le nombre de liens est lu et contrôlé.
- **Éditeurs par fichier temporaire** : traités comme un remplacement (décisions mises à part, **non perdues**, non appliquées).
- **Photos d'avant la 008** : référence **tardive** à la première actualisation ; une décision plus ancienne que cette référence n'est jamais rapprochée automatiquement. Aucune certification rétroactive.
- **Garde du dossier suspect** : une **heuristique** (dossier vide, ou moins de la moitié d'au moins 20 photos connues), pas une garantie ; elle s'ajoute aux contrôles de découverte complète sans les remplacer.
- **Mises à part** : leurs décisions et collections sont **conservées** ; la livraison 1 ne proposait pas de les rattacher à la main (**la livraison 2 le fait**, sections 8 et suivantes).
- **Interface** : textes testés comme textes ; **VoiceOver non écouté** ; **disposition de la feuille non testée en géométrie** (pas de `RelocationLayoutTests`) ; vrai démontage d'un volume non essayé.
- **Retour arrière** : vérifié avec le migrateur v1–v6 sur catalogue temporaire ; **jamais exécuté sur un catalogue réel** ; la migration `v7` n'a **jamais été appliquée à un catalogue réel** par l'agent.
- **Contrôles manuels** (`quickstart.md`) : l'utilisateur a validé la livraison 1 le 2026-12-02 sans communiquer le détail des scénarios exécutés ; **aucun résultat de contrôle précis n'est consigné** (voir « Validation de l'utilisateur »).
- La **démonstration** (script et test raconté) n'a pas ouvert l'application.

## 7. Démonstration réalisée (sans fenêtre, catalogue et dossier temporaires)

`CULLING_RELOCATION_STORY=1 swift test --filter RelocationFixtureExportTests/testTellTheRelocationStoryWhenAskedTo` : première découverte (20 photos), cinq décisions posées, « rangement » et « remplacement » appliqués au dossier temporaire, nouvelle découverte :

- **4 photos retrouvées** (renommée, déplacée, deux noms échangés), chaque décision sur **son** fichier ;
- **1 photo mise à part** (remplacée au même chemin) avec sa décision conservée ; le nouveau fichier est sans décision ;
- **Défaire** le déplacement : accepté ; **défaire** un autre rapprochement après avoir changé sa décision : **refusé** (`decisionChangedSince`), rien modifié.

Scripts : `Scripts/demo-library.sh --relocation` puis `--relocation-move … rangement|remplacement` (refus sans marqueur, d'un lien symbolique ou hors des répertoires temporaires ; **aucun** `rm -rf`).

---

# Livraison 2 : propositions à confirmer, refus mémorisés, rattachement à la main

Tout a été fait, comme en livraison 1, sur des **dossiers et catalogues temporaires**. **Aucune bibliothèque réelle, aucun catalogue réel, aucune application installée, aucun `/Applications`, aucune touche système synthétique, aucun commit, aucun push.** L'application construite n'a **pas été lancée**.

## 8. Résultat de la suite (passe complète en fin de livraison 2)

`swift build` : réussi. `swift test` : **817 tests, 0 échec, 10 sautés par construction** (les mêmes 10 qu'en livraison 1). Par cible : `MediaHubCullingTests` 350, `CullingMediaTests` 208, `CullingCoreTests` 259. Écart avec la livraison 1 (761) : **+56 tests** = `RelocationProposalRulesTests` 17, `RelocationProposalDiscoveryTests` 26, `RelocationProposalModelTests` 12, plus 1 mesure (`RelocationMeasureTests`). Les tests de la livraison 1 (`RelocationRulesTests` 15, `RelocationCatalogTests` 11, `RelocationDiscoveryTests` 29, `RelocationModelTests` 7) **n'ont pas été modifiés** et passent.

*(Chiffres ci-dessus : fin de la livraison 2, avant la correction ; le total actuel est dans la section 15.)*

**Tests existants touchés en livraison 2 : aucun test antérieur à la slice, aucun test de la livraison 1 n'a vu ses assertions changer.** Les seuls fichiers de tests de la slice qui ont évolué sont des **ajouts** : `RelocationFixtureExportTests` et `Support/RelocationFixtures.swift` (étapes `copie` et `retouche`), `RelocationMeasureTests` (un test de plus). **Aucune migration** (le catalogue reste en `v7-relocation`), donc aucune attente de schéma modifiée.

## 9. Garanties de la livraison 2 vérifiées par test

| Garantie | Tests |
|---|---|
| **Une proposition n'est jamais appliquée seule** : lire les propositions, afficher l'écran de confirmation, annuler ne change rien au catalogue | `RelocationProposalDiscoveryTests`, `RelocationProposalModelTests` |
| **Rien n'est proposé sur un nom, une taille ou une date seuls** ; une date à une nanoseconde près n'est pas la même date ; mêmes taille et date à la nanoseconde = proposition, avec l'identifiant de fichier dit **égal / différent / indisponible** | `RelocationProposalRulesTests`, `RelocationProposalDiscoveryTests` |
| Le **même chemin** seul est proposé (autre image au même chemin) ; cette proposition n'applique rien non plus | idem |
| **Tous** les candidats d'un départ sont montrés, dans un ordre stable, **aucun choisi** ; un candidat qui est avec preuve forte le fichier d'un **autre** départ n'est pas proposé pour celui-ci ; deux départs sans preuve forte peuvent se voir proposer le même candidat (la concurrence est dite) ; une photo n'est jamais proposée pour elle-même ; résultat indépendant de l'ordre des entrées | `RelocationProposalRulesTests`, `RelocationProposalDiscoveryTests` |
| **Sans identifiant de fichier utilisable** (volume non APFS simulé) : un renommage est **proposé, jamais appliqué**, et le texte dit « Rien ne prouve que ce soit le même fichier » | `testWithoutAnyUsableFileIdentifier…`, `RelocationProposalRulesTests` |
| **Refus mémorisé** : la paire refusée n'est pas reproposée après une nouvelle découverte ; le refus ne vaut que tant que le candidat est inchangé (autre taille ou date : la proposition peut revenir) ; un veto sur une autre photo ne masque pas le candidat ; refuser n'est possible que pour un départ ouvert, sinon rien n'est écrit ; idempotent | idem + `RelocationProposalModelTests` |
| **Confirmation** : la décision et les collections de la photo mise à part passent au fichier retrouvé dans **une** transaction ; aucun fichier n'est touché (instantané du dossier) ; `flag`, `updated_at`, `added_at` non réécrits ; l'entrée est en mode `confirmed` avec ses faits relevés | `RelocationProposalDiscoveryTests` |
| **Ce qui a été montré doit être encore vrai** : si le candidat, le départ, une décision ou une collection a changé depuis l'affichage, **rien n'est écrit**, l'écran est rechargé et **le choix déjà fait est oublié** ; départ plus ouvert, autre bibliothèque : refus sans écriture | `testWhatWasShownMustStillBeTrue…`, `testAConfirmationIsRefused…`, `testAnotherLibrariesPhotoIsRefused…`, `RelocationProposalModelTests` |
| **Conflit** : deux décisions **différentes** exigent un **choix explicite** (`choiceRequired` sinon, rien d'écrit) ; « Rattacher » inactif tant que le choix manque ; **aucun choix présélectionné** ; la décision écartée est **journalisée** dans la preuve et **rendue** à l'annulation ; décisions égales : aucun choix demandé | `RelocationProposalDiscoveryTests`, `RelocationProposalModelTests` |
| **Appartenances** : union sans doublon ; l'annulation rend à chaque photo les siennes | `testMembershipsAreUnitedWithoutDuplicates…` |
| **Annulation protégée (garantie de L1 préservée et étendue)** : refus sans rien écrire si la décision fusionnée a été modifiée, effacée, si une collection a été ajoutée ou retirée depuis (même sans changement de date) ; sinon tout est restitué et le fichier redevient une photo neuve ; la paire n'est pas reproposée | `testUndoIsRefused…` (4 tests), `testUndoingAConfirmation…`, `testKeeping…` |
| **Rattachement à la main** : recherche **dans la même bibliothèque**, bornée (40 résultats), jokers `%` `_` `\` échappés ; **même écran de confirmation** que pour une proposition ; sans aucun signal commun, l'écran dit « Aucun signal commun n'a été relevé : ce rattachement repose uniquement sur votre choix » | `testManualAttach…`, `testSearchEscapesWildcardsAndIsBounded`, `RelocationProposalModelTests` |
| Bornes : 20 candidats par départ, 200 groupes (limites d'affichage, dites) | `RelocationProposalRulesTests`, mesure |
| **Aucun geste d'écriture pendant une lecture**, fermeture de la feuille ou changement de bibliothèque : le brouillon est abandonné sans rien écrire ; la sélection de la grille est conservée | `RelocationProposalModelTests` |
| **Textes** : aucun des mots interdits (« reconnue », « fusionn… », « à coup sûr », « même image », « prouvé », « certain que », « garanti », « doublon », « écras… ») dans les textes de proposition et de confirmation ; chaque raison issue de taille et date dit « Rien ne prouve » ; un texte par refus | `testProposalTextsStateTheLimitsAndNeverClaimIdentity` |
| Preuve de livraison 1 toujours lisible, `carry` optionnel (une ligne de livraison 1 est affichée comme avant) | `testTheEvidenceOfAL1RelocationStaysReadable…` |
| Disposition : la fenêtre garde sa taille minimale avec l'avis, la feuille et l'écran de confirmation | `testTheProposalNoticeTheSheetAndTheConfirmationScreenKeepTheWindowMinimumSize` |
| Démonstration : les étapes `copie` et `retouche` du script produisent la proposition et le cas manuel annoncés | `testTheDemoFolderStepsProduceTheAnnouncedProposalAndTheManualCase` |

Les tests de découverte s'exécutent sur le **vrai système de fichiers** du dossier temporaire ; ici **aucun n'a été sauté**.

## 10. Mutations de la livraison 2 (rejouées pour ce bilan)

**Trente et une mutations** appliquées **une par une** au code de production, chacune avec les suites de la 008 (les six suites ciblées de la slice) ; fichier restauré après chaque essai, **somme SHA-256 contrôlée** (identique à la fin pour tous les fichiers). **Chaque mutation fait échouer au moins un test.**

**Trois mutations ont d'abord survécu** (P06, A02, A03) ; **des tests ont été ajoutés** (non la mutation retirée), puis les trois ont été rejouées et détectées :

| Survivante | Test ajouté |
|---|---|
| P06 identifiant égal sur deux volumes différents | `RelocationProposalRulesTests.testTheSameIdentifierOnTwoDifferentVolumesIsNeverEqual` |
| A02 geste d'écriture accepté pendant une lecture | `RelocationProposalModelTests.testNoWriteGestureActsWhileAReadIsRunning` |
| A03 choix conservé après changement de ce qui était montré | `RelocationProposalModelTests.testAChoiceAlreadyMadeIsDroppedWhenWhatWasShownChangesAgain` |

| Famille | Mutations (toutes détectées) |
|---|---|
| Proposition | P01 refus ignoré ; P02 date ignorée ; P03 taille ignorée ; P04 même chemin retiré ; P05 propriétaire plus fort ignoré ; P06 identifiant égal entre volumes |
| Confirmation | P07 choix non exigé ; P08 empreinte de l'écran non contrôlée ; P09 conflit jamais signalé ; P10 choix du candidat ignoré ; P11 décision écartée non journalisée ; P12 appartenance en double non retirée ; P13 ligne du candidat conservée ; P15 autre bibliothèque acceptée |
| Refus | P16 et P17 refus écrit avec une mauvaise clé |
| Annulation | P18a membres ignorés ; P18b décision modifiée ignorée ; P19 à P23 cinq omissions différentes dans la restitution faite par l'annulation (chacune retire un élément qu'elle doit rendre) |
| Recherche | P24 joker non échappé ; P25 recherche non bornée |
| Modèle | A01 confirmation sans choix ; A02 geste pendant une lecture ; A03 choix gardé après changement ; A04 refus non rafraîchi ; A05 choix présélectionné ; A06 brouillon gardé à la fermeture ; T01 `canConfirm` toujours vrai |

(P14 n'existe pas dans cette numérotation.) **La correction de la section 15 a sa propre campagne : 24 mutations, voir cette section.** **Non mutés** (donc non prouvés par ce procédé) : atomicité de la transaction de confirmation (testée par refus sans écriture, pas par mutation), disposition graphique, texte exact de chaque libellé.

## 11. Mesure de la livraison 2 (jamais assertée)

Conditions : **une machine**, catalogue SQLite **temporaire**, 50 000 photos synthétiques aux tailles et dates **toutes différentes**, 1 000 photos décidées **copiées puis supprimées** (autre identifiant, même taille et même date), **sans parcours de dossier**. Test : `RelocationMeasureTests`.

| Mesure | Durée |
|---|---|
| Propositions pour 1 000 départs (tous les groupes) | 0,44 s |
| Propositions avec la limite d'affichage (200 groupes, valeur par défaut) | 0,40 s |
| Aperçu d'un rattachement | 0,25 ms |
| Confirmation d'un rattachement | 0,58 ms |

Ce n'est **pas** une validation de la performance de l'application : les propositions sont calculées à chaque lecture de la feuille ou fin de découverte complète sur un catalogue de test ; le cas où **beaucoup** de fichiers partagent la même taille et la même date (copies en masse) **n'est pas mesuré** (les candidats sont alors bornés à 20 par départ à l'affichage seulement).

## 12. Limites et non vérifié (livraison 2)

- **Une proposition n'est pas une preuve d'identité** : elle repose sur taille et date de modification à la nanoseconde (et l'identifiant de fichier quand il existe). Deux fichiers **différents** peuvent partager les deux ; une confirmation est **un choix de l'utilisateur**, consigné comme tel (« Confirmé par vous… »), jamais une preuve.
- **Un seul système de fichiers observé : APFS, sur une machine.** L'identifiant « indisponible » (HFS+, exFAT, réseau…) n'est **simulé que par des tests** ; aucun volume réel de ces types n'a été essayé.
- **Les rapprochements restent dans une seule bibliothèque** ; entre bibliothèques, doublons, métadonnées modifiées, empreintes : hors périmètre.
- **« Oublier » un départ n'est pas écrit** (l'état `forgotten` du schéma n'est jamais écrit) ; les départs en attente restent sans limite de durée.
- **Défauts relevés après la livraison 2 (D6 non réalisé : « Oublier » pouvait retirer silencieusement les collections d'une photo mise à part ; compteurs et listes plafonnés à 200 sans le dire, entrées anciennes masquées durablement)** : **ce ne sont pas des réserves acceptées, ce sont des défauts, corrigés avant l'essai final** ; voir la section 15 (correction, tests, limites qui subsistent). Ce qui subsiste de ces deux points, sans l'atténuer : la suppression d'une **collection entière** (005) retire encore ses appartenances, y compris celles de photos mises à part (geste explicite, inchangé) ; l'interface (bouton grisé, raison écrite, pieds de liste « Afficher davantage ») **n'est vérifiée que par les modèles et les textes, jamais regardée**.
- **Deux photos mises à part concurrentes** pour un même fichier : la concurrence est **dite**, jamais tranchée ; l'utilisateur choisit, l'autre proposition reste visible mais exige son propre choix.
- **Refus lié au fichier tel qu'il est** : si le fichier est modifié ensuite (taille, date), la même paire peut être **reproposée**. Voulu, mais c'est une règle choisie, non une exigence de la spec.
- **Interface** : textes testés comme textes ; **VoiceOver non écouté** ; géométrie vérifiée **seulement** pour la taille minimale de la fenêtre (pas d'apparence, pas d'ordre de focus clavier vérifié à la main) ; **rendu graphique jamais regardé**.
- **Annulation d'une confirmation fusionnée** : refuse dès que la décision ou l'ensemble des appartenances diffère de l'état laissé par la confirmation (prudent : cela inclut un changement que l'utilisateur jugerait anodin) ; il n'y a pas de restitution partielle.
- **Contrôles manuels de la livraison 2** (`quickstart.md`, section « Livraison 2 ») : **faits et réussis par l'utilisateur le 2026-12-02** (voir « Validation de l'utilisateur (livraison 2) ») ; ils ne couvrent pas les limites de cette section.
- **Rétro-compatibilité** : aucune migration en livraison 2 ; la preuve enrichie (`kind`, `carry`) est **optionnelle** et une ligne de livraison 1 reste lisible (testé). **Non essayé** : ce que ferait un exécutable de la livraison 1 devant une ligne `confirmed` (il n'a jamais été conçu pour la lire).

## 13. Démonstration temporaire

Scripts : `Scripts/demo-library.sh --relocation` puis `--relocation-move <dossier> copie` (copie avec date conservée puis suppression de l'original) et `retouche` (suppression d'une image et ajout d'une **autre** image, sans rien en commun) ; mêmes refus qu'en livraison 1 (sans marqueur, lien symbolique, hors répertoires temporaires), **aucun** `rm -rf`. La démonstration racontée sans fenêtre est dans `RelocationFixtureExportTests/testTellTheRelocationStoryWhenAskedTo` ; **l'application n'a pas été ouverte** sur ces dossiers.

## 14. Copie isolée et état du dépôt

*(Constat de la livraison 2 ; la copie à utiliser pour l'essai final est `.build/app-test/MediaHubCulling.app`, voir la section 15.)* `Scripts/run-app.sh --build` : application assemblée dans `.build/app/MediaHubCulling.app` (signature de développement du trousseau), **non lancée**, **rien dans `/Applications`** (les deux applications présentes là, `MediaHubTimeline` et `MediaHubUI`, n'ont pas été touchées). `git status` : uniquement du code, des tests, des scripts et de la documentation de la slice ; aucun catalogue, cache, bibliothèque ni image. **Aucun commit, aucun push.**

## 15. Défauts relevés après la livraison 2, et leur correction (avant l'essai final)

Deux défauts ont été relevés en relisant le code pour répondre à la question « une action Oublier peut-elle rendre un rattachement impossible, et l'interface dit-elle que des entrées sont masquées ? ». Ils avaient d'abord été consignés comme limites ; **ce sont des défauts**, corrigés ici, sans migration ni changement de périmètre fonctionnel.

### 15.1 « Oublier » et photos en attente de rapprochement

- **Défaut** : « Oublier les photos introuvables » (005) supprimait les appartenances dont la photo est absente de `src_asset`, donc aussi celles d'une photo **mise à part** (qui n'a pas de ligne `src_asset`). Un rattachement ultérieur n'avait plus rien à restituer, **sans que rien ne soit dit**.
- **Correction** : la requête du catalogue (`forgetMissingMembers`) **exclut** les photos qui ont un départ ouvert ; la garde est dans le catalogue, donc valable pour toute commande héritée et **même si l'écran de confirmation d'oubli était déjà ouvert** (il ne retire alors que les autres). L'interface : « Oublier » est **grisé** quand rien n'est oubliable, avec une **raison écrite** (« 1 de ces photos attend un rapprochement. « Oublier » est indisponible… ») ; quand une partie seulement l'est, la raison dit que « Oublier » ne retire que les autres et la confirmation le précise.
- **Un test existant a évolué volontairement** (règle 005 changée) : `ManualCollectionModelTests` : `testAVanishedPhotoBecomesAMissingMember…ForgettingNeedsAConfirmation` est devenu `testAVanishedPhotoBecomesAMissingMemberNamedByItsOldPath…ForgettingIsNotOfferedWhileItWaitsForARelocation` : la **fin** du test affirme maintenant que l'oubli n'est pas proposé (la photo disparue est un départ) ; le flux de confirmation d'oubli reste couvert par le test de disposition de la 005 et par les nouveaux tests. Aucune autre assertion existante n'a été touchée.
- **Tests** : `RelocationLimitsCatalogTests` (garde du catalogue : rien n'est retiré pour une photo en attente, le rattachement restitue ensuite les collections, l'oubli reste possible pour une photo introuvable sans départ) ; `RelocationLimitsModelTests` (bouton indisponible, **confirmation d'oubli déjà ouverte** puis départ apparu : seules les autres appartenances sont retirées, et les anciennes introuvables restent oubliables).

### 15.2 Listes tronquées

- **Défaut** : l'historique, les mises à part, les propositions (200) et la recherche (40) étaient tronqués sans l'annoncer ; la ligne de la barre latérale comptait la liste tronquée ; les plus anciennes entrées pouvaient rester inaccessibles. Un défaut voisin : une photo dont le groupe de propositions n'était pas encore chargé pouvait être montrée « sans proposition ».
- **Correction** : les **totaux viennent du catalogue** (`COUNT`) ; chaque liste partielle dit « n affichés sur N » et propose **« Afficher davantage »** (pages de 50 entrées, 50 mises à part, 20 groupes de propositions, 20 candidats par photo, 40 résultats de recherche) ; la page ne fait que croître jusqu'au total, donc **aucune entrée ne reste inaccessible à cause d'un plafond** ; les départs qui ont une proposition sont connus même non chargés et ne sont jamais présentés comme « sans proposition ». La barre latérale utilise les totaux.
- **Tests** : `RelocationLimitsCatalogTests` franchit les **vraies** limites au niveau du catalogue (historique, mises à part, groupes de propositions, candidats, recherche : totaux exacts, chaque entrée atteinte page après page) ; `RelocationLimitsModelTests` vérifie au niveau du modèle les compteurs, « Afficher davantage », la recherche (page remise à zéro pour une nouvelle requête) avec des **pages réduites à 2** (réglage interne de test ; les constantes réelles ne sont pas franchies à ce niveau).

### 15.3 Résultats

| Contrôle | Résultat |
|---|---|
| Tests ciblés (`RelocationLimits`, `ManualCollection`) | 93 tests, 0 échec |
| Passe complète (`swift build`, `swift test`) | **830 tests, 0 échec, 10 sautés par construction** : `MediaHubCullingTests` 355, `CullingMediaTests` 208, `CullingCoreTests` 267 ; **+13 tests** = `RelocationLimitsCatalogTests` 8 + `RelocationLimitsModelTests` 5 |
| Mutations de la correction | **24 sur 24 détectées** (4 sur la garde de l'oubli, 20 sur les totaux, pages, « Afficher davantage » et remises à zéro) ; aucune survivante, donc aucun test ajouté pour elles |
| Intégrité des sources | SHA-256 des six fichiers mutés **identique** à celui d'avant la campagne (`/tmp/mut4/sha.txt` comparé après) |
| Copie isolée | `.build/app-test/MediaHubCulling.app` **reconstruite** avec `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test` ; `CFBundleIdentifier` et signature portent `com.mediahub.MediaHubCulling.test` ; le binaire contient les textes de L2 et de la correction (« Afficher davantage », « Afficher davantage de candidats », « … en attente de rapprochement … ») ; **non lancée**, rien dans `/Applications` |

**Incident de la campagne de mutations, dit tel quel** : le pilote de mutations, lancé en arrière-plan, a été **interrompu deux fois** (par la fin de son interpréteur de commandes) pendant la première mutation, **laissant la mutation G01 (garde de l'oubli retirée) dans le fichier source**. Je l'ai détecté en comparant les SHA-256, remis la ligne d'origine à la main, **vérifié que la somme redevenait identique**, puis relancé la campagne complète depuis le début. Une mutation (L06) a en outre fait tourner un test pendant plus de cinq minutes ; **le test a été borné** : `waitUntil` échoue maintenant explicitement au bout de son délai, et les boucles « Afficher davantage » s'arrêtent à la première attente sans progrès. Un processus de test bloqué dans une boucle sans `await` ne serait pas borné par ce délai : **non traité**.

### 15.4 Limites qui subsistent (non atténuées)

- **Le rendu n'a jamais été regardé** : bouton grisé, raison écrite, pieds de liste « n affichés sur N » et « Afficher davantage » ne sont vérifiés que par l'état du modèle et les textes ; aucune assertion ne touche la vue SwiftUI.
- **Les pages du modèle sont testées avec une taille de 2** ; les tailles réelles (50, 20, 40) ne sont franchies qu'**au niveau du catalogue**. La démonstration de 20 photos ne permet pas de les voir à la main.
- **Supprimer une collection entière** (005) retire encore les appartenances de ses photos mises à part : geste explicite, inchangé, non présenté comme protégé.
- **L'invite d'oubli enrichie prévue en D6 n'existe pas sous cette forme** : l'action est **bloquée et expliquée** (décision plus protectrice que celle de `research.md`, qui l'écartait ; voir la ligne D6 mise à jour).
- Une photo dont le groupe de propositions n'est pas encore calculé peut brièvement être absente des deux listes (le temps du calcul) ; elle n'est jamais présentée « sans proposition » à tort. **Non mesuré à grande échelle** : le coût de « Afficher davantage » recalcule les propositions (0,4 s pour 1 000 départs en mesure de catalogue, jamais mesuré dans la fenêtre).
- **« Oublier » un départ** n'existe toujours pas ; les départs restent sans limite de durée.
- **Contrôles manuels de l'essai final** : **faits et réussis par l'utilisateur le 2026-12-02** (quatre contrôles de `quickstart.md`, section « Livraison 2 », avec la copie `.test` et une vérification de **chemins et contenus** (l'ancienne commande `snap` hachait la liste des chemins : un fichier modifié sans changer de nom donnait la même empreinte ; elle est abandonnée)).

## 16. Clôture (2026-12-02)

La slice est **close** après la validation manuelle des deux livraisons par l'utilisateur (voir « Validation de l'utilisateur (livraison 1) » et « (livraison 2) »). Aucun code n'a changé depuis la passe complète de la section 15 (830 tests verts, 10 sautés) : **aucun test n'a été relancé pour la clôture documentaire**. Un **commit local unique** de la slice est créé (builds, caches, catalogues et données personnelles exclus ; `.gitignore` inchangé) ; son identifiant est dans `git log`. **Aucun push.** La méthode d'essais proportionnée (constitution, principe VI, version 2.2.0 ; gabarits `plan` et `tasks`) est consignée dans ce même commit et ne s'applique pas rétroactivement à la 008.

