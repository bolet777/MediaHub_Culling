# Audit de complexité et plan de réduction progressive

Date : 14 décembre 2026. État audité : dossier de travail après la clôture de la
slice 060. Cet audit remplace, pour l'état courant, les constats structurels de
[`04-analyze-architecture.md`](04-analyze-architecture.md), qui portaient sur
l'état antérieur à la slice 011. Il ne remplace ni l'étude d'architecture, ni
la constitution, ni les spécifications des slices déjà livrées.

Il n'ouvre aucune slice et ne propose aucune modification fonctionnelle. Les
slices 061 à 069 ci-dessous sont un ordre de travail indicatif. La première
retenue devra recevoir sa propre spécification, son plan et ses tâches Spec Kit.
Les obligations d'évolution du code sont le principe VIII de la constitution.
Ce document décrit la dette constatée ; il ne les recopie pas.

## 1. Méthode et limites

L'audit a relu :

- la constitution 2.11.1, en particulier la préservation des originaux,
  l'interface réactive et la stratégie de tests proportionnée ;
- `docs/README.md`, `specs/README.md` et `Tests/README.md` ;
- les six pistes indiquées : `MediaHubCullingApp.swift`, `PhotoGrid.swift`,
  `FilterBar.swift`, `DecisionCommandBar.swift`, `SemanticIndex.swift` et
  `RatingFileWrite.swift` ;
- les contrôleurs, extensions d'`AppModel`, vues et tests directement liés ;
- les hotspots voisins apparus pendant la lecture : rapprochements, publication
  de la grille, recherche par contenu et recherche de photos semblables.

Les constats marqués **vérifiés** viennent du code ou de tests existants. Les
éléments marqués **à mesurer** ne sont pas présentés comme des défauts établis.
Aucune mesure de performance, aucun test et aucune application graphique n'ont
été lancés pour cet audit documentaire. Conformément au principe VI, les
résultats verts déjà consignés sont réutilisés ; chaque future slice fera ses
tests ciblés, puis la clôture prévue par la constitution.

## 2. Verdict

Le découpage en modules reste cohérent :

- `CullingCore` porte le catalogue et les règles sans interface ;
- `CullingMedia` porte les fichiers, images et modèles ;
- `MediaHubCulling` assemble SwiftUI et AppKit.

La complexité actuelle n'appelle pas une nouvelle architecture globale. Elle se
concentre dans quelques carrefours :

1. `AppModel` orchestre trop de domaines et publie trop d'états indépendants ;
2. `PhotoGrid.swift` réunit le pont SwiftUI, les interactions AppKit, la
   sélection, le défilement et deux familles de cellules ;
3. les filtres et les recherches ont une interface de présentation dispersée
   entre `FilterBar.swift` et `AppModel` ;
4. la zone décision/note reçoit un contrat de propriétés très large ;
5. `SemanticIndex` et `RatingFileWrite` concentrent des garanties critiques qui
   rendent toute modification coûteuse à raisonner.

Découper un fichier n'accélère pas l'application. Les slices proposées cherchent
d'abord à réduire les responsabilités et les dépendances. Les bénéfices de
performance ne seront revendiqués que si une mesure avant/après les établit.

## 3. Flags prioritaires

Les numéros de ligne ci-dessous datent du 14 décembre 2026. Ils se décalent à
chaque extraction : les re-mesurer au début de chaque slice.

### F1 — `AppModel` est le principal hotspot de maintenabilité

**Vérifié.** `AppModel` commence à
`Sources/MediaHubCulling/MediaHubCullingApp.swift:304`, dans un fichier de
6 100 lignes, et se prolonge dans plusieurs fichiers `AppModel+*.swift`. Il
possède notamment :

- l'état de bibliothèque et la publication du résultat
  (`MediaHubCullingApp.swift:305-332`) ;
- collections, personnes et périodes (`MediaHubCullingApp.swift:337-391`) ;
- décisions, notes et écritures de fichiers
  (`MediaHubCullingApp.swift:395-438`) ;
- filtres et recherche (`MediaHubCullingApp.swift:441-469`) ;
- sélection, undo, découverte et erreurs
  (`MediaHubCullingApp.swift:476-539`) ;
- état sémantique et recherche par contenu
  (`MediaHubCullingApp.swift:539-579`) ;
- rapprochements (`MediaHubCullingApp.swift:625-653`) ;
- préférences, viewer, comparaison, focus et dépendances
  (`MediaHubCullingApp.swift:663-791`).

Ce n'est pas seulement une question de taille. `selectedPhotoID.didSet`
déclenche les informations de mots-clés, les appartenances, le viewer, la
comparaison, la lecture automatique et l'état de décision de fichier
(`MediaHubCullingApp.swift:476-498`). `recomputeDisplayedPhotos` combine la
portée active, les filtres, les couples, le tri, la recherche par contenu, la
recherche semblable et la sélection (`MediaHubCullingApp.swift:2050-2092`).

**Responsabilités séparables :**

- session de rapprochement ;
- coordination des écritures de note ;
- portée et projection de la bibliothèque affichée ;
- session de filtres et d'en-tête ;
- session sémantique/recherche.

**Dépendances et vigilance :**

- `@MainActor` et `ObservableObject` imposent de préserver l'ordre des
  publications visibles par SwiftUI ;
- les propriétés `private` ne doivent pas être élargies en bloc pour permettre
  des extensions dans d'autres fichiers ;
- la sélection et la portée sont liées au viewer, à la comparaison, au focus et
  à l'avance automatique ;
- les écritures catalogue groupées et leur undo doivent rester transactionnels ;
- la note locale, la note lue et l'état d'écriture du fichier restent trois
  faits distincts.

**Tests existants :** `ScopeTransitionTests`,
`ScopeTransitionPeriodTests`, `SelectionGridTests`, `SelectAllTests`,
`DecisionSelectionTests`, `GroupUndoTests`, `StarKeepModelTests`,
`FileWriteModelTests`, `NotesWriteActivationTests`,
`PickWriteModelTests`, `KeywordWriteActivationTests`,
`AppModelSemanticIndexingTests`, `SemanticPauseResumeTests`,
`SemanticBackgroundRobustnessTests`, `ContentSearchModelTests` et
`ContentSearchNoWriteTests`.

**Manques utiles :**

- ~~une caractérisation ciblée « portée active + écriture de note en attente +
  changement de bibliothèque »~~ — couverte par la slice 062
  (`FileWriteModelTests`) ;
- une caractérisation « filtre appliqué + recherche par contenu + sélection » ;
- une vérification de l'annulation après le geste étoile → conserver sur une
  photo unique, distincte du groupe déjà couvert.

**Nature :** maintenabilité vérifiée. Le coût des publications SwiftUI et la
fréquence des recomputations sont **à mesurer**, pas présumés.

### F2 — `PhotoGrid` est un hotspot de comportement AppKit sensible

**Vérifié.** `PhotoGrid.swift` compte 2 344 lignes et réunit :

- le pont `NSViewRepresentable` et ses nombreuses entrées
  (`PhotoGrid.swift:12-93`) ;
- les règles d'ancrage et de métriques (`PhotoGrid.swift:97-230`) ;
- clavier, menus, glissement et sélection dans `GridCollectionView`
  (`PhotoGrid.swift:251-607`) ;
- données, mise à jour incrémentale, sélection et défilement dans
  `PhotoGridView` (`PhotoGrid.swift:609-1396`) ;
- les cellules grille et liste, leur chargement, l'accessibilité et le chrome
  (`PhotoGrid.swift:1410-2344`).

`PhotoGridView.apply` reçoit une longue liste d'arguments
(`PhotoGrid.swift:758-768`) et coordonne dans un même passage le changement de
mode, la disposition, les données, les badges, la sélection, le focus et
l'ancre (`PhotoGrid.swift:769-838`). Un rechargement complet efface la
sélection AppKit ; `reflect` doit la reposer
(`PhotoGrid.swift:887-920`, `PhotoGrid.swift:951-979`).

**Responsabilités séparables :**

- état immuable appliqué à la grille ;
- interaction clavier/menu/glissement ;
- restauration de défilement ;
- source de données et diff ;
- présentation commune des cellules grille/liste.

**Vigilance :**

- ne pas transformer une extraction en changement de politique de sélection ;
- conserver la principale, l'ancre Shift et toute la sélection après reload ;
- ne pas réintroduire de rechargement de vignette lors d'un changement de
  décision ou de note (`PhotoGrid.swift:858-884`) ;
- préserver l'ordre entre redimensionnement, layout AppKit et `apply` ;
- conserver l'annulation des demandes de miniatures hors écran.

**Tests existants :** `GridKeyboardTests`, `GridScrollTests`,
`GridAnchorTests`, `GridAnchorHostedTests`, `GridUpdatePathsTests`,
`GridUpdatePlanTests`, `GridReloadCharacterizationTests`,
`SelectionGridTests`, `DecisionGridTests`, `StarGridTests`,
`LibraryListTests`, `PhotoGridContextMenuTests` et les tests de grille par
portée.

**Manques utiles :**

- les trois chemins de mise à jour de la grille dans l'hôte SwiftUI réel ;
- le changement simultané mode liste/grille, diff de données et restauration
  d'ancre ;
- le menu de recherche semblable combiné au mode liste et à un changement de
  largeur.

**Nature :** maintenabilité et risque d'exécution vérifiés. Aucun problème de
performance nouveau n'est démontré depuis les slices 012, 055 et 057.

### F3 — filtres et recherches forment un contrat dispersé

**Vérifié.** `FilterBar.swift` compte 1 268 lignes. Il contient les textes et
présentations pures (`FilterBar.swift:16-158`), un layout générique
(`FilterBar.swift:164-260`), l'en-tête et ses menus
(`FilterBar.swift:281-616`), les chips et états de recherche
(`FilterBar.swift:621-920`), une extension d'`AppModel`
(`FilterBar.swift:923-999`) et le panneau de filtre
(`FilterBar.swift:1005-1268`).

Le brouillon est dans `filterPanel`, mais sa fermeture dépend aussi du
`didSet` de `collectionDraft` dans `AppModel`
(`MediaHubCullingApp.swift:360-367`). Le tri de proximité se décide dans
l'extension d'`AppModel` de `FilterBar.swift:957-992`, tandis que le classement
est appliqué dans `recomputeDisplayedPhotos`.

**Responsabilités séparables :**

- session du panneau et de son focus ;
- présentation de l'en-tête de recherche ;
- commandes appliquées au modèle ;
- présentation de l'analyse sémantique, distincte du filtre de nom.

**Vigilance :** panneau tenu sous une feuille, abandon par Échap/voile, focus
du champ, sélection conservée si elle reste visible, impossibilité
d'enregistrer une recherche de proximité comme collection intelligente.

**Tests existants :** `FilterPanelSessionTests`, `FilterBarModelTests`,
`FilterBarLayoutTests`, `FilterPanelInteractionTests`,
`FilterCriteriaTests`, `ContentSearchHeaderLayoutTests` et
`ContentSearchModelTests`.

**Manque utile :** interaction bout en bout entre panneau ouvert, mode contenu,
tri de proximité, chips et retour du focus.

**Nature :** maintenabilité. Aucun gain d'exécution n'est attendu d'une simple
extraction.

### F4 — `DecisionCommandBar` mélange contrat, présentation et copie

**Vérifié.** `DecisionCommandBar.swift` compte 1 381 lignes. Il contient les
identifiants d'accessibilité, les textes, les règles de présentation de la
note et de l'écriture (`DecisionCommandBar.swift:5-475`), les métriques et
styles (`DecisionCommandBar.swift:477-574`), puis la vue et toutes ses
sous-vues (`DecisionCommandBar.swift:576-1381`).

`DecisionCommandBar` reçoit plus de trente valeurs et actions
(`DecisionCommandBar.swift:576-611`). Les écritures réelles restent dans
`AppModel`, ce qui est une bonne séparation de sécurité, mais la construction de
l'état visible reste distribuée entre `PhotoPreview`, `InspectorModels`,
`DecisionCommandBar` et `AppModel`.

**Responsabilités séparables :**

- un état de présentation immuable du panneau ;
- les règles pures de différence/fraîcheur ;
- les actions de la vue ;
- le rendu et l'accessibilité.

**Vigilance :** ne pas déplacer la décision métier dans SwiftUI ; conserver les
distinctions note locale/fichier/sidecar, les états mélangés d'un groupe, le
focus clavier/VoiceOver et les cibles de 28 ou 36 points.

**Tests existants :** `DecisionPresentationTests`,
`DecisionCommandBronzeTests`, `InspectorDecisionTests`,
`InspectorRatingClickTests`, `InspectorNoteGroupTests`,
`InspectorNoteMenuTests`, `InspectorFocusTests`,
`FileWriteFreshnessTests`, `InspectorNoteStatusTests` et
`InspectorNoWriteTests`.

**Manques utiles :** matrice ciblée des statuts d'un couple et caractérisation
du nouvel indicateur géométrique avant déplacement de code.

**Nature :** maintenabilité.

### F5 — `SemanticIndex` concentre stockage, cycle de vie et protocole de commit

**Vérifié.** `SemanticIndex.swift` compte 1 343 lignes. `SemanticIndex` ouvre
et ferme le pool GRDB (`SemanticIndex.swift:94-179`), gère
ouverture/création/effacement/quarantaine (`SemanticIndex.swift:183-539`),
les états d'embedding (`SemanticIndex.swift:542-763`), le corpus
(`SemanticIndex.swift:765-872`), les migrations et conversions SQL
(`SemanticIndex.swift:874-1074`), puis le protocole de capture/commit
(`SemanticIndex.swift:1076-1343`).

Le type est `@unchecked Sendable` et protège sa fermeture par `NSLock`
(`SemanticIndex.swift:94-100`). Les mutations de fichier sont aussi
coordonnées avec des registres et services séparés.

**Responsabilités séparables :**

- cycle de vie du fichier SQLite ;
- schéma, migrations et conversion de lignes ;
- stockage des embeddings et lecture du corpus ;
- protocole transactionnel begin/commit/revert.

**Vigilance :**

- ne pas rendre publics des détails SQL pour faciliter le découpage ;
- conserver l'exclusion entre handles ouverts, mutation du fichier et sessions
  d'encodage ;
- conserver l'epoch, la séquence et le binding dans la même transaction ;
- préserver le refus plutôt que la récupération destructive lorsque l'identité
  n'est pas prouvée.

**Tests existants :** `SemanticIndexStorageTests`,
`SemanticIndexLifecycleTests`, `SemanticIndexFileMutationTests`,
`SemanticIndexServeV2Tests`, `SemanticIndexCrashRecoveryTests`,
`SemanticIndexAttemptsTests`, `SemanticIndexingTests`,
`SemanticIndexerParallelTests` et
`SemanticIndexerCancellationAttemptsTests`.

**Manque utile :** aucun manque fonctionnel bloquant n'est établi pour une
extraction interne. Les tests opt-in de modèle réel restent des validations
distinctes, pas un prérequis de refactorisation.

**Nature :** maintenabilité, concurrence et intégrité. La pagination du corpus
est déjà explicite ; aucun défaut de performance nouveau n'est vérifié.

### F6 — `RatingFileWrite` concentre une transaction critique et plusieurs codecs

**Vérifié.** `RatingFileWrite.swift` compte 1 220 lignes. L'API `ecrire`
enchaîne lecture, détection de format, vérification d'empreinte, préparation,
sauvegarde, journal, remplacement, relecture, constat et restauration
(`RatingFileWrite.swift:43-162`). Le même fichier contient ensuite :

- la restauration et les résultats publics (`RatingFileWrite.swift:167-369`) ;
- les opérations de remplacement (`RatingFileWrite.swift:371-462`) ;
- le parseur JPEG/Exif (`RatingFileWrite.swift:464-568`) ;
- l'analyse et l'édition XMP (`RatingFileWrite.swift:570-981`) ;
- la reconstruction JPEG et la vérification de préservation
  (`RatingFileWrite.swift:982-1220`).

Les writers HEIC, PNG et TIFF sont déjà délégués à des types spécialisés, mais
la façade conserve le parseur JPEG, le mini-parseur XML/XMP, la transaction de
fichier et les vérifications.

**Responsabilités séparables :**

- transaction prudente de remplacement ;
- détection et routage des formats ;
- codec JPEG/XMP ;
- vérification de préservation.

**Vigilance critique :**

- aucune écriture nouvelle, aucun format admis de plus ;
- sauvegarde hors du dossier des photos ;
- temporaire dans le même dossier seulement pour le remplacement ;
- second contrôle de changement externe avant et après remplacement ;
- restauration uniquement si les octets attendus sont encore présents ;
- aucune réécriture de sidecar, pixel, scan compressé ou métadonnée étrangère ;
- tests sur copies synthétiques ou temporaires uniquement.

**Tests existants :** `RatingWriteProbeTests`,
`HEICFileWriteProtectionTests`, `HEICGainMapFamilyTests`,
`FileWriteProtectionTests`, `FileWriteIntegrationTests`,
`CapturePairWriteTests`, `CompatibleNoteWriteTests` et
`FileWriteModelTests`.

**Manques utiles :**

- couverture TIFF plus symétrique avec JPEG/HEIC ;
- tests directs de la transaction de remplacement, sans monter `AppModel`,
  pour caractériser chaque sortie refus/restauration.

**Nature :** intégrité et maintenabilité. L'I/O et le décodage dominent
probablement le temps, mais cela reste **à mesurer** et ne motive pas le
découpage.

### F7 — hotspots secondaires à ne pas étendre

**Rapprochements.** `AppModel` conserve encore l'état de feuille, les pages, les
propositions, la recherche, les confirmations et les subscriptions
(`MediaHubCullingApp.swift:625-653`, `MediaHubCullingApp.swift:1771-2043`).
Les vues sont déjà séparées dans `RelocationSheet.swift` et
`RelocationProposalViews.swift`. C'est la première extraction la plus autonome.

**Recherche sémantique côté application.** Les extensions
`AppModel+Semantic*.swift` ont réduit la taille lexicale mais partagent toujours
un grand ensemble de propriétés mutables dans `AppModel`
(`MediaHubCullingApp.swift:539-579`, `MediaHubCullingApp.swift:716-748`).
Une extension n'est donc pas une frontière de responsabilité.

**Cellules grille/liste.** `PhotoItem` et `PhotoListItem` répètent la préparation
de vignette, les états de note/décision, le chargement, l'annulation et les
annonces d'accessibilité (`PhotoGrid.swift:1427-1640`,
`PhotoGrid.swift:2116-2299`). Leur rendu diffère réellement ; une extraction
doit partager le comportement sans forcer une hiérarchie spéculative.

## 4. Plan priorisé en slices

### Slice 061 — Extraire la session de rapprochement

**Problème et bénéfice.** Retirer d'`AppModel` un sous-domaine autonome, réduire
le nombre de propriétés publiées observées par toute l'application et établir
un modèle d'extraction avant les zones plus centrales.

**Périmètre.**

- état, pagination, recherche, propositions, confirmations et subscriptions de
  rapprochement ;
- adaptation de `RelocationSheet` et `RelocationProposalViews` pour observer le
  sous-modèle ;
- façade minimale dans `AppModel` pour l'ouverture et les effets qui touchent la
  bibliothèque affichée.

**Exclusions.**

- aucun changement d'algorithme de rapprochement ou de catalogue ;
- aucune nouvelle identité de photo ;
- aucune modification du contenu des fichiers ;
- aucune refonte des vues de rapprochement.

**Interfaces.** Un `RelocationModel` `@MainActor`/`ObservableObject`, initialisé
avec `Catalog` et l'observateur de fichiers nécessaires. `AppModel` ne doit pas
exposer ses propriétés privées en écriture ; il reçoit des résultats structurés
quand la grille ou la bibliothèque doivent être actualisées.

**Dépendances.** Aucune autre slice. Elle prépare le patron des slices 062 et
067.

**Risques et garanties.** Conserver la pagination exacte, les refus, l'undo
prudent, l'annulation des tâches et l'absence de lecture du contenu pour les
rapprochements automatiques.

**Acceptation.**

- les vues de rapprochement n'observent plus `AppModel` pour leur état propre ;
- le comportement et les messages restent inchangés ;
- `AppModel` ne possède plus les tâches, pages et brouillons de rapprochement ;
- aucun accès n'est élargi au-delà du module pour permettre l'extraction.

**Tests.** Conserver et adapter `RelocationModelTests`,
`RelocationProposalModelTests`, `RelocationLimitsModelTests` et les tests
catalogue de rapprochement. Ajouter seulement une caractérisation de
changement de bibliothèque pendant une proposition si elle manque.

**Manuel nécessaire.** Ouvrir la feuille, charger une page supplémentaire,
annuler une proposition et la fermer pendant un calcul. Pas de photothèque
réelle nécessaire.

**Clôture.** Close le 2026-12-14. Validation manuelle réussie, passe complète
verte.

**Risque résiduel (sans correction).** `RelocationModel.canMutate` est une copie
de `AppModel.canRefresh`, poussée seulement par `activeRun.didSet` et
`activate`. Un changement de `catalog` ou de `fatalError` ne la met pas à jour.
Pas de défaut observé ; à garder en tête si 063 touche ces états.

### Slice 062 — Extraire la coordination des écritures de note

**Problème et bénéfice.** La file, les epochs, les sauvegardes, les reprises et
le pump de note occupent `AppModel` et lient état d'interface, autorisations et
transaction de fichier.

**Périmètre.**

- file `DirectFileWriteQueue`, travail en vol, epochs et pump ;
- préparation d'une commande structurée depuis l'intention locale ;
- retour structuré succès/refus/rebase vers `AppModel` ;
- maintien des choix d'activation et du message visible dans la couche
  application.

**Exclusions.**

- aucun changement de `RatingFileWrite` ni de format ;
- pas d'unification avec les écritures digiKam ou mots-clés ;
- pas de nouveau protocole générique d'écriture de métadonnées.

**Interfaces.** Un coordinateur `@MainActor` possédant la file et déléguant le
travail lourd existant hors du thread d'interface. Les entrées capturent
identité, valeur, droit et epoch ; les sorties ne modifient pas directement la
sélection.

**Dépendances.** 061 recommandée pour valider le patron de sous-modèle, sans
dépendance fonctionnelle.

**Risques et garanties.** Accord notes distinct, signet distinct de l'accord,
ordre des intentions, abandon avant remplacement seulement, changement externe,
restauration sûre, bilan par membre d'un couple, originaux protégés.

**Acceptation.**

- `AppModel` ne possède plus la boucle de drainage ni l'état interne de file ;
- les API utilisateur et les enregistrements catalogue restent identiques ;
- le travail fichier reste sérialisé et hors du thread principal ;
- aucune écriture n'est lancée par une simple observation ou ouverture.

**Tests.** `FileWriteModelTests`, `NotesWriteActivationTests`,
`FileWriteFreshnessTests`, tests de groupe/couple et les tests media de
protection. Ajouter la caractérisation portée active + écriture en attente +
changement de bibliothèque.

**Manuel nécessaire.** Sur des copies temporaires seulement : noter deux fois
rapidement, désactiver avant le second remplacement, puis vérifier un refus.

**Clôture.** Close le 2026-12-15.

- Contrôle A fait sur un original de la photothèque, pas sur une copie ; image
  vérifiée intacte, seule la note XMP a changé.
- Contrôles B et C simulés ; tests automatisés ajoutés en 069 (B : `testDisablingNotesStopsTheWriteHeldBeforeReplace`, C : `testAnExternalChangeWhileTheWriteIsHeldBeforeReplaceIsRefused`).
- Lecture SQLite sur le fil d'interface introduite par l'extraction, corrigée
  dans la même slice (`8c4ccef`).
- « En conflit » transitoire : comportement identique avant et après 062, pas
  de régression.

### Slice 063 — Isoler la portée et la projection de la bibliothèque

**Problème et bénéfice.** `recomputeDisplayedPhotos` est le carrefour de la
portée, des filtres, couples, tris, recherches et sélection. L'objectif est de
séparer le calcul de projection des effets d'interface, pas de réécrire les
features.

**Périmètre.**

- représentation explicite de la portée active ;
- entrée immuable du calcul : photos, critères, IDs, couples et ordre ;
- sortie : entrées, photos affichées, compte de fichiers et remappage de
  sélection ;
- `AppModel` conserve les subscriptions, viewer, comparaison et focus.

**Exclusions.**

- pas de requête catalogue nouvelle ;
- pas de cache spéculatif ;
- pas de changement de classement contenu/semblable ;
- pas de migration de sélection vers un framework.

**Interfaces.** Un type de projection pur ou à état borné, avec entrées et
sorties structurées. Les propriétés privées d'`AppModel` restent privées ; le
calcul reçoit des valeurs, il ne vient pas les chercher.

**Dépendances.** Après 061 et de préférence après 062, pour ne pas déplacer deux
carrefours à la fois.

**Risques et garanties.** Exclusivité des portées, filtres appliqués dans la
portée, couples complets, ordre stable, sélection vidée seulement si requise,
ancre Shift et principale conservées, viewer/comparaison fermés aux mêmes
moments.

**Acceptation.**

- une seule fonction d'`AppModel` applique la sortie de projection ;
- les règles de sélection sont testées par résultat observable ;
- aucune vue ne dépend de l'organisation interne du nouveau type ;
- aucun changement de temps d'exécution n'est revendiqué sans mesure.

**Tests.** `ScopeTransitionTests`, `ScopeTransitionPeriodTests`,
`SelectAllTests`, tests grille par portée, `FilterBarModelTests`,
`ContentSearchModelTests`, `SimilarPhotoSearchModeTests` et
`StarKeepModelTests`. Ajouter filtre + contenu + sélection.

**Manuel nécessaire.** Parcours court bibliothèque → collection → personne →
période → filtre → recherche contenu, en vérifiant la principale et le retour.

**Clôture.** Close le 2026-12-15. `LibraryProjection` (type sans état) calcule
grille, classement et sélection ; `recomputeDisplayedPhotos` applique sa sortie.
Deux duplications retirées : réordonnancement contenu/semblables et instantané
de la recherche par contenu. Passe complète verte, contrôle manuel réussi.
La portée reste dérivée des propriétés publiées (changer cela toucherait les
vues) ; la lecture des couples sur le fil principal reste préexistante.

### Slice 064 — Réduire le contrat et le couplage de `PhotoGrid`

**Problème et bénéfice.** La grille reçoit trop d'arguments et son contrôleur
AppKit orchestre données, présentation, sélection et scroll.

**Périmètre.**

- une valeur `PhotoGridSnapshot` immuable remplace la liste d'arguments
  d'`apply` ;
- extraction des interactions et de la restauration de scroll derrière des
  interfaces internes étroites ;
- partage du comportement de cellule commun sans fusionner les layouts grille
  et liste.

**Exclusions.**

- aucune modification visuelle ;
- aucun nouvel algorithme de diff ;
- aucun changement de cache de vignettes ;
- le simple déplacement de déclarations en extensions ne suffit pas.

**Dépendances.** Après 063, pour que le producteur du snapshot soit stable.

**Risques et garanties.** Sélection multiple complète, principale, focus,
ancrage de largeur, défilement manuel, clic étoile, menu contextuel et
annulation des miniatures.

**Acceptation.**

- `PhotoGridView.apply` reçoit un snapshot cohérent ;
- les composants extraits ne lisent pas directement `AppModel` ;
- les changements de décision/note n'entraînent toujours pas de reload de
  vignette ;
- les trois chemins de diff passent dans l'hôte SwiftUI.

**Tests.** Toute la famille `Grid*`, `SelectionGridTests`,
`PhotoGridContextMenuTests`, `StarGridTests`, `DecisionGridTests` et
`LibraryListTests`. Ajouter les caractérisations hébergées signalées en F2.

**Manuel nécessaire.** Redimensionner avec une sélection multiple, passer
grille/liste, défiler immédiatement et ouvrir le menu « Semblables ».

**Clôture.** Close le 2026-12-15. `PhotoGridView.apply` reçoit un
`PhotoGridSnapshot` ; `GridScrollKeeper` porte l'état d'ancrage derrière
`GridScrollHost` ; `GridCollectionView` adresse une `GridIntent` à un
`GridInteractionOwner` ; vignette et ligne partagent `GridCellContent`.
`PhotoGrid.swift` passe de 2 347 à 115 lignes ; `PhotoGridView.swift` (754)
reste au-dessus de 500 lignes, justifié dans la spec (SC-003). Les manques F2
sont couverts par `GridHostedUpdateTests`. Passe complète verte, contrôle
manuel réussi. Les fermetures publiques de `PhotoGridView` restent : le pont
et les harnais les posent une à une.

### Slice 065 — Donner une frontière à la session de filtres

**Problème et bénéfice.** Le panneau, son brouillon, son focus, la feuille de
collection et le mode de recherche sont distribués entre vue et `AppModel`.

**Périmètre.**

- sous-modèle de session du panneau et de l'en-tête ;
- état de brouillon, couverture par feuille, focus et commandes d'abandon ;
- état de présentation nom/contenu/proximité construit à partir des contrôleurs
  existants.

**Exclusions.**

- `FilterCriteria` et son format persistant ne changent pas ;
- aucun filtre nouveau ;
- pas de fusion entre recherche de nom, contenu et proximité.

**Interfaces.** La vue observe un objet ciblé. L'application du brouillon émet
des critères structurés vers la projection 063. Les actions sémantiques restent
dans leur session.

**Dépendances.** 063.

**Risques et garanties.** Brouillon non appliqué, feuille tenue, Échap/voile,
chips immédiates, focus rendu à la grille, tri de proximité distinct de la
préférence de tri.

**Acceptation.**

- `FilterBar.swift` ne contient plus d'extension métier d'`AppModel` ;
- les vues de filtre n'observent pas tout `AppModel` pour leur état de session ;
- collections intelligentes et critères persistés sont inchangés.

**Tests.** `FilterPanelSessionTests`, `FilterBarModelTests`,
`FilterBarLayoutTests`, `FilterPanelInteractionTests`,
`FilterCriteriaTests`, `ContentSearchHeaderLayoutTests` et tests de proximité.

**Manuel nécessaire.** Brouillon abandonné, feuille de collection annulée,
mode contenu puis recherche semblable, retour du focus.

### Slice 066 — Stabiliser le contrat de la zone décision/note

**Problème et bénéfice.** Réduire le grand initializer implicite de
`DecisionCommandBar` et rendre explicite l'état visible, sans déplacer la
logique métier dans SwiftUI.

**Périmètre.**

- `DecisionPanelState` immuable pour décision, note, différence, fraîcheur et
  actions disponibles ;
- `DecisionPanelActions` ou fermetures groupées ;
- builders purs dans la couche application ;
- vues SwiftUI limitées au rendu.

**Exclusions.**

- aucune règle de décision, note ou écriture ne change ;
- aucune nouvelle action ;
- aucune reprise du travail local tant qu'il n'est pas stabilisé.

**Dépendances.** Indépendante de 064-065.

**Risques et garanties.** États mélangés, couples, provenance, fraîcheur,
accessibilité, focus, Dynamic Type et géométrie du repère actif.

**Acceptation.**

- la vue reçoit un état cohérent plutôt qu'une trentaine de paramètres ;
- les builders ne lisent ni n'écrivent de fichier ;
- les tests portent sur les états visibles, pas sur les noms des sous-vues.

**Tests.** Famille `DecisionPresentation`/`InspectorDecision`/`InspectorNote`,
tests de fraîcheur et de focus. Ajouter la matrice couple et le repère actif
stabilisé.

**Manuel nécessaire.** Une photo, sélection mixte, couple, note divergente,
clavier et taille de texte accrue.

**Clôture.** Close le 2026-12-15. `DecisionCommandBar` reçoit `DecisionPanelState`
et `DecisionPanelActions` (2 entrées au lieu de 31), construits par des builders
purs. Le code d'affichage jamais atteint (chemin non compact, carte de
différence non appelée) est retiré : 1 381 → 1 085 lignes, sans changement
visible. Passe complète verte, contrôle manuel réussi. Reste à décider :
`NotePanelPresentation.storage` et `AppModel.selectedClearHighlighted`, sans
appelant en production.

**Clôture.** Close le 2026-12-15. `FilterPanelModel`, sous-modèle observé, porte
la session du panneau et ses deux jetons de focus ; `AppModel` garde les gardes
et les effets, relaie les changements et conserve sa façade. Le menu Trier et
les textes de l'en-tête de recherche par contenu passent dans des constructeurs
purs (`FilterHeaderPresentation.swift`) ; l'extension d'`AppModel` quitte
`FilterBar.swift` (1 268 → 1 213 lignes). Parcours bout en bout caractérisés
avant le déplacement (`FilterSessionFlowTests`). Passe complète : un échec hors
slice (course de migration dans `CullingCore`, instable). Contrôle manuel
réussi. Reste une lecture de la façade dans `KeywordFilterBar.swift`. Deux
défauts antérieurs relevés (bouton désactivé non visible, rangée de pastilles
étroite en recherche de proximité) : correctif séparé.

### Slice 067 — Extraire la session sémantique de l'application

**Problème et bénéfice.** Les fichiers `AppModel+Semantic*.swift` séparent le
texte mais pas la propriété de l'état. Une session dédiée doit posséder tâches,
tokens, progression, pause et disponibilité.

**Périmètre.**

- état de modèle/import, run, auto-start, pause, débit et corpus ;
- annulation au changement de bibliothèque ;
- pont minimal vers la projection 063 et l'en-tête 065.

**Exclusions.**

- aucun modèle nouveau, téléchargement ou réseau ;
- aucun changement de ranking ;
- `SemanticIndex` reste inchangé dans cette slice.

**Interfaces.** `SemanticSearchSession` `@MainActor` observée par les vues
concernées. Les services existants restent injectés. Les résultats portent un
token de génération/bibliothèque avant application.

**Dépendances.** 063 et 065. Prérequis : stabiliser
`testFakeAutoStartClockAdvances`, instable pendant la clôture de 062 (horloge
factice à 85 au lieu de 50).

**Risques et garanties.** Travail lourd hors UI, annulation bornée, callbacks
périmés ignorés, pause utilisateur prioritaire, aucune écriture dans les
photos, corpus figé pendant une recherche.

**Acceptation.**

- les tâches et propriétés sémantiques de session ne résident plus dans
  `AppModel` ;
- la recherche sans modèle et sans index reste utilisable comme aujourd'hui ;
- aucun appel réseau ni écriture de photo n'apparaît.

**Tests.** Suites `AppModelSemanticIndexing`, `SemanticAutoStart`,
`SemanticPauseResume`, `SemanticBackgroundRobustness`,
`ContentSearchCorpusCache`, `ContentSearchRefresh` et
`ContentSearchNoWrite`.

**Manuel nécessaire.** Démarrer, mettre en pause, changer de bibliothèque,
revenir et lancer une recherche ; modèle synthétique ou temporaire seulement.

**Clôture.** Close le 2026-12-15. `SemanticSearchSession` possède le run,
le démarrage automatique et son compte à rebours, la pause, les conditions
système et le débit : les 28 propriétés et 5 tâches sortent d'`AppModel`, qui
fournit le contexte par `SemanticSessionHost` et garde une façade d'une ligne.
Trois fichiers `AppModel+Semantic*.swift` retirés, `AppModel+SemanticIndexing`
réduit aux opérations d'index. `shutDown()` annule désormais toutes les tâches
(la surveillance système survivait à l'arrêt). Prérequis traité :
`FakeAutoStartClock` réveillait toutes les attentes et avançait l'heure au
réveil (`testFakeAutoStartClockAdvances` à 85) ; 20/20 après correctif. Les
rappels portaient déjà jeton, portée et bibliothèque. **Reste** : l'état du
modèle et de l'import, et le corpus de la recherche par contenu, demeurent dans
`AppModel` (gestion du modèle et contrôleur de recherche, research §3). Passe
complète verte, contrôle manuel réussi.

### Slice 068 — Séparer le stockage interne de `SemanticIndex`

**Problème et bénéfice.** Isoler le schéma et les opérations SQL du cycle de vie
du fichier et du protocole transactionnel de commit.

**Périmètre.**

- store interne pour migrations, conversions et requêtes ;
- service interne de cycle de vie pour ouverture/création/quarantaine/erase ;
- façade `SemanticIndex` inchangée pour les appelants.

**Exclusions.**

- aucune migration de schéma ;
- aucun changement de format de vecteur, pagination ou retry ;
- aucune API publique nouvelle.

**Dépendances.** Indépendante de 067, mais à réaliser après pour éviter deux
changements simultanés sur la chaîne sémantique.

**Risques et garanties.** `@unchecked Sendable`, fermeture unique, handles,
admission exclusive, epoch/séquence/binding atomiques, récupération après
crash.

**Acceptation.**

- surface publique et schéma identiques ;
- aucun détail SQL rendu public ;
- refus et erreurs conservent leur classification ;
- tests de concurrence et crash inchangés.

**Tests.** Toute la famille `SemanticIndex*`, plus indexeur parallèle et
annulation. Aucun test de modèle réel n'est exigé pour ce refactor interne.

**Manuel nécessaire.** Aucun : les comportements sont non graphiques et
couverts par données temporaires.

**Clôture.** Close le 2026-12-15. `SemanticIndex.swift` passe de 1 343 à 222
lignes : `SemanticIndexSchema` (configuration, pool, migrations, identité),
`SemanticIndexStore` (SQL sur un `Database`, jamais de transaction propre),
`SemanticIndexLifecycle` (ouverture, création, quarantaine, effacement), et deux
extensions pour les opérations et le protocole de commit. Inventaire public
identique, SQL identique au diff, tous les fichiers sous 500 lignes. Correctif
hors découpage, en commit séparé : une ouverture concurrente pouvait voir le
fichier fraîchement créé avant ses migrations (`legacyFileWithoutInstanceID`,
échec instable vu en 065) ; elle attend désormais la fin de la création
initiale. Test déterministe ajouté, 30/30. **Reste** : l'attente n'a pas de
délai si la création ne finit jamais ; elle peut toucher brièvement le fil
principal via les appels synchrones existants. Passe complète verte, contrôle
manuel réussi.

### Slice 069 — Séparer transaction fichier et codec JPEG/XMP

**Problème et bénéfice.** Rendre la transaction critique lisible séparément des
parsers et vérificateurs de formats, sans étendre les formats admis.

**Périmètre.**

- transaction sauvegarde/remplacement/relecture/restauration ;
- codec JPEG/XMP interne ;
- routage vers les writers HEIC/PNG/TIFF existants ;
- façade publique `RatingFileWrite` conservée ;
- tests automatisés des contrôles B et C de 062 : désactivation des notes avant
  remplacement, refus sur changement externe. **Couvert en 069** : B existait
  déjà, C ajouté dans `NotesWriteActivationTests`.

**Exclusions.**

- aucune nouvelle structure acceptée ;
- aucun changement de champs, conversions ou diagnostic ;
- aucun sidecar ;
- pas d'optimisation de décodage sans mesure distincte.

**Dépendances.** 062 doit être terminée pour stabiliser l'appelant. Indépendante
de 068.

**Risques et garanties.** Toutes les garanties du principe III, octet par
octet, plus changement externe et restauration prudente.

**Acceptation.**

- mêmes entrées, sorties et diagnostics publics ;
- la transaction ne connaît pas la syntaxe XMP ;
- le codec ne connaît pas les signets, sauvegardes ou remplacements ;
- aucune admission supplémentaire dans les tests de formats.

**Tests.** Toute la famille d'écriture de note et de protection. Ajouter la
symétrie TIFF et des tests directs de transaction sur copies temporaires. Une
mutation ciblée sur changement externe/restauration peut être justifiée dans
une copie jetable du dépôt, conformément à la constitution.

**Manuel nécessaire.** Un parcours court sur copies temporaires JPEG, HEIC,
PNG et TIFF : poser, remplacer, retirer, provoquer un refus. Jamais sur un
original personnel.

**Clôture.** Close le 2026-12-15. `RatingFileWrite.swift` passe de 1 219 à
164 lignes (façade, détection et préparation par format). Sortent :
`NoteFileTransaction` (sauvegarde, journal, remplacement, relectures,
restauration ; reçoit des octets préparés et une fermeture de constat, ne
connaît aucun format), `JPEGNoteCodec` (sans accès disque), `XMPNoteEditing`,
`NotePreservationCheck` et les types publics. Inventaire public identique, diff
normalisé limité au câblage, tous les fichiers sous 500 lignes. Tests ajoutés :
symétrie des sorties de la transaction sur JPEG/PNG/TIFF, transaction appelée
directement sur des octets quelconques, contrôle C de 062. Mutation de la garde
de relecture avant remplacement détectée par 4 tests. Exemption de
localisation `rating_write_internal_diagnostics` étendue à `XMPNoteEditing`
(littéraux XML internes, jamais affichés). Passe complète verte, contrôle
manuel réussi sur copies JPEG, HEIC, PNG et TIFF.

## 5. Dépendances et ordre recommandé

Ordre : **061 → 062 → 063 → 066 → 064 → 065 → 067 → 068 → 069**.

066 passe avant 064-065 : elle en est indépendante et prolonge la zone note
de 062.

- 061 valide une extraction autonome d'état observable.
- 062 applique ce patron à la zone la plus sensible d'`AppModel`.
- 063 stabilise ensuite le carrefour de publication.
- 066 stabilise ensuite le contrat de la barre de décision.
- 064 et 065 réduisent les interfaces de la grille et des filtres sur cette
  base.
- 067 puis 068 séparent application et stockage sémantiques.
- 069 vient après l'extraction de son appelant et garde le risque original
  isolé dans une slice dédiée.

Patron d'extraction : un sous-modèle observé (`ObservableObject`, comme 061)
si des vues affichent son état ; un coordinateur non observé (comme 062) sinon.

Les slices 061, 062, 063 et 067 réduisent réellement le couplage d'`AppModel`.
Les slices 064, 065 et 066 réduisent les contrats entre interface et état. Les
slices 068 et 069 réduisent la charge de raisonnement sur des composants
critiques. Un simple déplacement en extensions ou en fichiers ne satisfait pas
à lui seul leurs critères.

## 6. Stratégie de tests commune

Pour chaque slice :

1. ajouter d'abord les caractérisations manquantes uniquement pour les risques
   explicitement cités ;
2. exécuter les tests ciblés du hotspot et de ses dépendances directes ;
3. adapter les harnais seulement si l'interface publique du composant change ;
4. conserver les assertions métier, la sélection, les transactions et les
   protections d'originaux ;
5. utiliser seulement fixtures synthétiques, catalogues et dossiers
   temporaires ;
6. faire les rares vérifications manuelles listées dans la slice, sans les
   présenter comme des tests automatisés ;
7. livrer dans un commit séparé toute correction hors du périmètre de la
   slice (tests d'une autre slice, test instable) ;
8. ne pas synchroniser un test sur une pause arbitraire : attendre un état
   observable ou une barrière ;
9. à la clôture, exécuter une passe complète et une compilation selon la
   constitution et `Tests/README.md`, une seule fois sauf échec ou modification
   ultérieure.

Les tests ne doivent pas figer le nombre de fichiers, les noms privés ou la
position lexicale d'une méthode. Ils doivent observer les sorties, publications,
sélections, transactions, octets et états visibles qui constituent les
garanties.

## 7. Points à mesurer séparément

Ces questions ne conditionnent pas les extractions de maintenabilité :

- nombre et durée des recomputations de résultat pendant une actualisation de
  grande bibliothèque ;
- coût des publications SwiftUI d'`AppModel` avant et après extraction ;
- temps du thread principal pendant une longue file d'écritures de note ;
- coût du ranking contenu ou proximité au-dessus du budget synchrone actuel ;
- coût mémoire et CPU des deux présentations de cellule pendant un long
  défilement.

Toute future slice de performance doit définir sa mesure avant modification et
ne pas attribuer un gain d'exécution à un simple découpage de fichiers.

### Remède de fond noté le 2026-12-18 : `AppModel` en `@Observable`

Mesures des slices 089 et 090, fenêtre affichée, Librairie (81 102 photos). `AppModel` est un `ObservableObject` : chaque `@Published` modifié fait réévaluer toutes les vues qui l'observent. C'est le cas de la grille, de l'inspecteur et du panneau de filtres, même quand seul un détail les concerne.

Un clic sur une étoile provoque ainsi plusieurs dessins complets : l'étoile, la décision, la relecture des notes, puis l'état de l'écriture. Chacun relance des calculs proportionnels à la taille de la bibliothèque. La 090 traite ces calculs un par un : index des notes, cible des gestes, positions dans la grille.

Le remède de fond est de passer `AppModel` à l'observation fine de Swift (`@Observable`, macOS 14). Une vue ne serait alors réévaluée que pour les propriétés qu'elle lit. C'est une refonte : toutes les vues, `@ObservedObject` / `@StateObject`, les `$model.x` et les tests qui observent `objectWillChange` sont concernés. Elle est hors slice : à planifier, avec mesure fenêtre affichée avant et après.

### Essai `@Observable` (2026-12-18)

Essai sur la branche `observable-appmodel` (commit `1425fe4`, **non fusionné, non maintenu**). `AppModel` et ses quatre sous-modèles (filtres, session sémantique, recherche par contenu, photos semblables) passent en `@Observable`. Seules les 104 anciennes propriétés `@Published` sont observées ; les 104 autres variables sont `@ObservationIgnored`.

Mesures (`StarClickMeasureTests`, release, fenêtre affichée, médianes de 15 clics, deux passes de chaque côté) :

| | `main` (`8358f0a`) | `@Observable` | Écart |
|---|---|---|---|
| 81 102 : clic | 29–30 ms | 17–23 ms | −25 à −40 % |
| 81 102 : plus long blocage | 79 ms | 74–81 ms | aucun |
| 81 102 : temps occupé par clic | 402–407 ms | 356–369 ms | −10 % environ |
| 12 374 : clic | 22 ms | 11–15 ms | −40 % environ |
| 12 374 : plus long blocage | 24 ms | 18–21 ms | faible |

**Conclusion.** Le gain porte sur le clic, déjà sous l'objectif de 50 ms. Le plus long blocage ne bouge pas : il vient du travail du modèle après le clic (`applyNoteSources`, `recomputeDisplayedPhotos`, plan de la grille), pas des redessins SwiftUI. `@Observable` n'est donc pas le remède du blocage. C'est ce travail qu'il faut viser.

**Affichages qui dépendaient d'un rafraîchissement accidentel.** Six tests de l'inspecteur échouent (`InspectorLayoutTests`, `InspectorColumnAlignmentTests`). En cause, les informations de la photo sélectionnée : `keywordInfo` et `peopleInfo` sont observées, mais leurs lecteurs les comparent à `keywordInfoPhotoID` et `peopleInfoPhotoID`, non observés et écrits après elles. Le redessin déclenché par l'information lit encore l'ancien identifiant et montre « en attente ». Sur `main`, une publication ultérieure sans rapport rattrape l'affichage. Affichages touchés :

1. le compteur des personnes ;
2. le compteur des mots-clés ;
3. l'état de lecture des mots-clés (« Mots-clés pas encore lus » au lieu de « Aucun mot-clé lu ») ;
4. les pastilles de mots-clés et la colonne « + » ;
5. les actions d'ajout de la ligne (cible du clic absente).

Le même motif (un lecteur qui mêle état observé et état ignoré) peut exister ailleurs, sans test qui le voie.

**Coût estimé pour finir.**

- Rendre ces lecteurs justes : observer les identifiants, ou les écrire avec l'information. Puis relire chaque propriété calculée d'`AppModel` qui lit un état ignoré.
- Réécrire les sondes des tests qui vérifient des états intermédiaires (`ScopeTransition*`, `PeriodModelTests`, `StarClickDisplayModelTests`) : l'observation regroupe les changements et ne rend pas chaque valeur comme Combine.
- Garder le renommage `CullingCore.Observation` → `FileObservation` (37 fichiers), sans lequel la macro ne compile pas.
- Faire un contrôle manuel de toute l'interface.

Ordre de grandeur : une slice complète, de taille comparable à 076, pour environ 10 ms de gain sur le clic.

### Second chantier `AppModel` noté le 2026-12-19 (pas maintenant)

Après le chantier des types (`docs/07-chantier-types.md`, journal
`docs/07-journal.md`), `AppModel.swift` reste à 3 999 lignes : il est le
coordinateur central, une exception écrite (plan §6) avec un cliquet à
4 000 lignes. Extractions restantes, ≈ 435 lignes à risque faible ou moyen :

| Candidat | Gain ≈ | Risque |
|---|---:|---|
| Relais `objectWillChange` regroupés | 45 | faible |
| Index des positions dans la grille (`photoPositionsStorage`, `entryPositionsStorage`, `actionTargetCache`) | 50 | moyen (clic, bancs) |
| Brouillon de collection intelligente et sa validation | 150 | moyen (catalogue `cull_` seulement) |
| Déroulement de la découverte et vérification des fichiers affichés | 190 | moyen à élevé |

Plus tard, chacun **derrière un arrêt obligatoire** (écriture dans les
fichiers) :
- la planification des écritures d'étiquettes de choix (≈ 90 lignes, sur le
  modèle de `NoteWriteScheduling`) ;
- l'écriture des mots-clés depuis le sélecteur (≈ 30 lignes).

À considérer à part, risque élevé :
- la chaîne de classement de la recherche par contenu (≈ 90 lignes, bancs de
  recherche) ;
- les relais du panneau de filtres (≈ 40 lignes, beaucoup de vues).

Après chaque extraction, descendre le plafond d'`AppModelLineCeilingTests`.
