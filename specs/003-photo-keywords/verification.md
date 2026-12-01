# Bilan de vérification : 003-photo-keywords (en cours)

Ce document distingue quatre choses, qu'il ne faut pas confondre :

1. ce qui est **implémenté** (tâches cochées dans `tasks.md`) ;
2. les **contrôles automatisés** exécutés par l'agent (`swift test`, compilation) ;
3. les **essais manuels réalisés par l'utilisateur**, avec son vrai clavier et sa vraie souris ;
4. les **essais manuels encore ouverts** (ceux que personne n'a faits).

Une tâche cochée ne prouve pas qu'un critère est atteint. Un test automatisé ne remplace pas un essai manuel, et inversement.

Date : 2026-12-01. Les tests et contrôles de l'agent ont utilisé des dossiers, fixtures, catalogues et préférences temporaires ; aucune bibliothèque réelle, aucune application installée n'a été ouverte ou lancée par l'agent, aucune touche système n'a été émise, aucune métadonnée n'a été écrite, rien n'a été installé dans `/Applications`, aucun commit ni push (le commit local de la slice 003 est créé après l'acceptation de livraison de l'utilisateur, voir « Statut de la slice » ; aucun push).

## Statut de la slice

**Close le 2026-12-01 sur acceptation de livraison de l'utilisateur, avec réserves (ci-dessous) ; commit local dédié, aucun push.**

- **Jalon 1** (story 1, T001 à T022) : codé et **validé à la main par l'utilisateur** (section 3).
- **Story 2** (T023 à T033) : codée et **validée à la main par l'utilisateur le 2026-12-01**, après la correction du défaut de disposition de son premier essai (sections 3 et 4 bis).
- **Story 3** (actualisation, T034 à T041) : **implémentée et couverte par des tests automatisés** (section 2). **Livraison acceptée par l'utilisateur sur la base des tests automatisés ; procédure manuelle d'actualisation non exécutée.** Ce n'est **pas** une validation manuelle : la checklist sur fixtures (`quickstart.md`, section 5) n'a pas été faite.
- **Finition** : T043 à T046, T048, T049 et T050 (acceptation de livraison) faites ; **T042 remplacée** (deux commandes d'export et de modification de fixtures à la place d'un script) ; **T047 non exécutée** (essai manuel de l'utilisateur, non fait).
- **Réserves conservées** : tout ce que la section 4 liste comme non essayé, et les limites des sections 5 et 6, restent ouvertes et **ne sont pas traitées** ici.

## 1. Fonctionnalités implémentées

| Fonctionnalité | Story | Où |
|---|---|---|
| Lecture des mots-clés de l'image (XMP) et des sidecars `.xmp` en arrière-plan après la découverte, rangés dans le catalogue privé (`src_meta`, `src_sidecar`, `src_keyword`, `src_tag`) ; lecture seule sur les fichiers | US1 | `MetadataReader.swift`, `SidecarMatching.swift`, `KeywordIndexer.swift`, `CatalogKeywords.swift` |
| Union image et sidecar avec provenance en texte ; normalisation (casse, Unicode, accents conservés) ; mot-clé plat absorbé seulement si un seul chemin finit par ce nom | US1 | `Keyword.swift`, `KeywordReading.swift` |
| Bloc « Mots-clés » de la photo sélectionnée (jamais ceux d'une autre), états, remarques, avertissement IPTC | US1 | `KeywordPanel.swift`, `AppModel.selectedKeywordInfo` |
| IPTC : quand XMP et IPTC existent, les mots-clés IPTC ne sont pas lus et la photo l'indique ; lecture complète de l'IPTC **différée** | US1 | `iptc_unread`, `PhotoKeywordInfo.isPotentiallyIncomplete` |
| Bouton « Mots-clés » et liste des mots-clés de la bibliothèque : une ligne par chemin (ancêtres compris), indentation, nombre de photos (descendants compris), champ de recherche (composant contenant le texte, casse ignorée, accents conservés) qui ne filtre pas la grille | US2 | `KeywordFilterBar.swift` (`KeywordListView`), `KeywordListSearch`, `AppModel` |
| Filtre par **un seul** mot-clé (chemin et descendants) : barre « Filtre : … · n photos sur N », « Retirer le filtre », mention « résultat partiel, lecture en cours », mention distincte « résultat potentiellement incomplet » (IPTC non lu, N = bibliothèque), message « Aucune photo ne porte plus ce mot-clé. » sans retrait automatique | US2 | `KeywordFilterBar.swift`, `LibraryWindow.swift`, `AppModel.applyKeywordFilter` / `clearKeywordFilter` |
| Clic sur un mot-clé du bloc : applique le filtre de ce chemin | US2 | `KeywordPanel.swift` |
| Grille, sélection, aperçu, flèches et **avance automatique** sur les photos **affichées** ; sélection vidée si elle sort du filtre | US2 | `AppModel.displayedPhotos`, `selectPhoto(after:)` |
| Filtre retiré au changement de bibliothèque ; clavier rendu à la grille à chaque choix, retrait, ouverture et fermeture de la liste ; pendant que la liste est ouverte, le retour dans la fenêtre ne reprend pas le focus au champ | US2 | `AppModel` |
| Libellés d'accessibilité et annonce `NSAccessibility` au changement de filtre | US2 | `KeywordFilterBar.swift`, `KeywordPanel.swift` |
| Commande « Actualiser » (⌘R, active seulement avec une bibliothèque affichée) : relit mots-clés des images et sidecars (ajouts, modifications, suppressions), recalcule provenances et avertissements, **sans** vider la grille, la sélection, le filtre ni toucher aux décisions de tri ; les photos non modifiées ne sont pas relues, celles dont un fichier est illisible sont retentées | US3 | `AppModel.refresh()`, `KeywordRefresh.swift`, `MediaHubCullingApp.swift` |
| Filtre actif conservé pendant l'actualisation : résultats et compteurs suivent les fichiers ; sélection conservée si sa photo reste dans les résultats, sinon vidée avec l'aperçu **sans** en choisir une autre | US3 | `AppModel` |
| Avancement compréhensible (« Actualisation : lecture des mots-clés, n sur N »), bilan en fin de lecture (photos relues, fichiers illisibles) et ligne d'état **« Données anciennes »** quand le dossier est introuvable, le parcours échoue, la lecture s'arrête ou des fichiers n'ont pas pu être relus : un échec n'est jamais présenté comme « Aucun mot-clé » | US3 | `KeywordRefreshStatusLine`, `KeywordRefreshText`, `AppModel.keywordFreshness` |
| Une seule actualisation à la fois (demandes répétées ignorées, y compris pendant l'ouverture) ; changement de bibliothèque : lecture arrêtée, résultat tardif ignoré ; une lecture plus ancienne ne peut pas écraser une plus récente (garde de portée et refus du catalogue : `read_at` plus ancien) | US3 | `AppModel` (`activeRun`, `WorkScope`), `CatalogKeywords.swift` (`KeywordWriteResult.stale`) |

Les choix faits là où le contrat laissait un cas ouvert sont dans `contracts/filtre-mots-cles.md`, section 5 bis.

Hors périmètre, non touché (vérifié par `git diff` pour la story 3) : `upsertPhotos`, `removePhotos`, `setDecision`, `SupportedFormats`, migrations `v1` et `v2`, `Package.swift` (aucune dépendance ajoutée). `Discovery.swift` n'a, côté slice 001, qu'un contrôle d'annulation avant `removePhotos` (story 3). Aucun appel d'écriture de fichier ni de métadonnées dans le code de la slice.

## 2. Contrôles automatisés exécutés

**Passe complète après la story 3 (2026-12-01)** : `swift build` sans erreur ; `swift test` : **331 tests, 0 échec, 2 sautés par construction** (les deux de `KeywordFixtureExportTests`, qui n'écrivent que si leur variable d'environnement est définie) : `MediaHubCullingTests` 154, `CullingMediaTests` 77, `CullingCoreTests` 100. 293 avant la story 3 : **+38** (37 exécutés, 1 sauté) : 12 de `KeywordRefreshTests` (nouveau, CullingMediaTests), 4 de `KeywordCatalogTests` (écriture plus ancienne refusée), 16 de `KeywordRefreshModelTests` (nouveau), 3 de `KeywordGridTests`, 2 de `KeywordLayoutTests`, 1 test sauté de `KeywordFixtureExportTests`. Copie isolée reconstruite par `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build` (non lancée, rien dans `/Applications`). Les commandes d'export et de modification de fixtures ont été essayées une fois sur un dossier jetable créé puis supprimé, jamais sur `/tmp/culling-keyword-fixtures` ; la seconde modification du même dossier est bien refusée.

**Story 3 : ce que ces tests établissent** (vrai indexeur sur les 29 photos de `KeywordFixtures`, un « autre outil » simulé par `KeywordFixtures.mutateForRefresh` qui ne touche que les fixtures temporaires) : mot-clé ajouté et retiré dans l'image, sidecar ajouté, modifié, corrompu, réparé, supprimé : mêmes `Photo.id`, lignes `cull_decision` identiques à l'octet près, dossier jamais écrit ; filtre actif, grille, sélection, résultats et compteurs (« Lieux › Architecture » 8 → 7) ; sélection sortie des résultats vidée sans autre choix ; bilan chiffré (9 photos relues dont 4 aux fichiers illisibles : les 3 fichiers déjà illisibles et le sidecar abîmé) ; demandes répétées, changement de bibliothèque pendant la lecture, résultat tardif d'une ancienne lecture, échec de lecture, bibliothèque absente, fichier disparu, échec d'écriture du catalogue ; vraie grille (photos, sélection, clavier, défilement) ; vraie `LibraryWindow` (taille minimale et trois colonnes inchangées avec la ligne d'avancement, l'avertissement « données anciennes » et le bilan, même à 1020 × 640 avec filtre). La limite d'identité est **caractérisée** par un test, pas présentée comme une fonction.

**Contrôle par mutation** : la garde `.stale` du catalogue, la garde de portée des callbacks de lecture et le refus des demandes répétées ont été désactivés ensemble, en une seule passe : les tests concernés ont échoué (catalogue, `SlowReader`, demandes répétées, lecture tardive), puis le code a été remis en l'état. Chaque garde n'a pas été désactivée isolément.

**Ce que ces tests ne prouvent pas** : le vrai ⌘R du menu ; le rendu de la ligne d'état et de l'avancement ; VoiceOver ; un vrai digiKam ou autre outil qui réécrit les fichiers **pendant** une actualisation ; les performances sur une grande bibliothèque ; la lecture d'un sidecar dans un dossier choisi par le panneau système.

**Passe complète après la correction de disposition (2026-12-01)** : `swift test` : **293 tests, 0 échec, 1 sauté par construction** (`KeywordFixtureExportTests`, sans sa variable d'environnement) : `MediaHubCullingTests` 133, `CullingMediaTests` 64, `CullingCoreTests` 96. Les 143 tests des slices 001 et 002 passent toujours, 105 tests du jalon 1, 40 de la story 2 et 5 de la régression de disposition (`KeywordLayoutTests`) s'y ajoutent. (La passe précédente, avant la régression, était de 288 : elle n'avait **pas** vu le défaut, parce qu'aucun test ne montait la fenêtre entière.) `swift build` sans erreur. Copie isolée reconstruite par `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build` (non lancée, rien dans `/Applications`).

Une première passe complète (286 tests) avait précédé l'ajout de deux tests de `KeywordFilterTests` (vingt décisions enchaînées, décisions pendant la lecture) ; la passe de 288 les inclut.

Pendant le développement, seules les suites touchées ont été relancées : `KeywordFilterTests`, `KeywordGridTests`, `KeywordListSearchTests` et un test de `KeywordCatalogTests` (nouveaux) ; `DecisionSelectionTests` et `DecisionGridTests` cinq fois de suite (voir ci-dessous).

**Story 2 : ce que les 40 nouveaux tests établissent** (modèle réel, vrai indexeur sur les 29 photos de `KeywordFixtures`, fenêtre hors écran pour la grille) : `Architecture`, `Lieux › Architecture` et `Styles › Architecture` filtrent 6, 8 et 2 photos distinctes ; un parent ramène ses descendants ; le nombre de la liste est celui de la barre ; N est la bibliothèque entière ; un seul filtre ; sélection vidée si elle sort, jamais remplacée, conservée au retrait ; filtre sans résultat actif et retirable ; changement de bibliothèque (filtre retiré, non conservé au retour, limites remises à zéro) ; résultat partiel pendant la lecture et mention IPTC distincte (N = 1, bibliothèque, pas les 6 photos affichées) ; vingt décisions enchaînées avec avance, toutes sur la bonne photo affichée, aucune photo masquée décidée ; flèches bornées à la grille filtrée ; lettres du champ = texte, raccourcis rendus à la fermeture.

**Ce que ces tests ne prouvent pas** : le rendu de la barre, de la liste et de son champ dans la vraie fenêtre ; le vrai `TextField` SwiftUI (un champ AppKit de substitution joue son rôle pour la garde, comme pour la slice 002) ; le clic réel ; VoiceOver et l'annonce vocale ; les performances d'une grande liste ou d'une grande bibliothèque ; la lecture d'un sidecar dans un dossier choisi par le panneau système (sandbox).

### Attente SQLite dans `TestCatalog.swift` (vérifiée et retirée)

Ajoutée pendant le jalon 1 : `sqlite3_busy_timeout(db, 5_000)` dans `TestCatalog.withDatabase`, donc pour **toute** connexion SQLite brute de test (`rawExecute`, `rawQuery`, versions statiques `rawDecisionRows(at:)` et `rawExecute(_:at:)`). Ce n'était **pas** une pause systématique : `busy_timeout` est un délai **maximal** de retry sur un verrou, qui rend la main aussitôt quand la base est libre. Mais il **masquait une vraie course** : un test de la slice 002 (`testTheErrorMessageIsClearedByAChangeOfLibrary`) écrit dans le catalogue par une connexion brute pendant que le modèle, depuis la slice 003, écrit les mots-clés en arrière-plan. Le test a donc été corrigé à la source : le délai est **retiré**, et `DecisionSelectionTests` et `DecisionGridTests` (les seules suites qui ouvrent une connexion brute avec un modèle vivant) injectent `IdleKeywordIndexer`, qui n'écrit rien : plus d'écrivain concurrent, donc plus de course, sans attente. Ces deux suites (38 tests) ont été relancées cinq fois de suite sans échec ni « locked ». Aucun délai de production n'a été modifié. Aucune connexion brute de test n'attend plus un verrou : une collision future échouerait bruyamment au lieu d'être absorbée.

## 3. Essais manuels réalisés par l'utilisateur

**Validation manuelle du jalon 1, réalisée par l'utilisateur, le 2026-12-01.** Séparée des tests automatisés ci-dessus. Il a rapporté que les contrôles du jalon 1 passent :

- Architecture et les chemins hiérarchiques restent distincts ;
- les provenances image / sidecar / les deux s'affichent correctement ;
- `xmp-et-iptc.jpg` affiche Architecture et l'avertissement attendu ;
- les mots-clés et avertissements suivent correctement les changements rapides de sélection ;
- les décisions de tri restent intactes.

Rien d'autre n'est consigné : aucun détail sur le déroulé de ces essais n'a été donné ni n'est supposé ici (copie, dossier, nombre d'essais, etc.). Les contrôles ci-dessus sont ceux de `quickstart.md`, sections 1 et 2, tels que l'utilisateur les a rapportés ; les points de ces sections qu'il n'a pas cités (par exemple la progression de lecture, GIF et WebP, XMP abîmé, empreinte du dossier) ne sont **pas** présentés comme faits.

**Validation manuelle de la story 2, réalisée par l'utilisateur, le 2026-12-01.** Séparée des tests automatisés de la section 2. Il a rapporté que les sept contrôles manuels de la story 2 passent : recherche, filtrage et compteurs, retrait du filtre, sélection et aperçu, tri sous filtre, clavier et changement de bibliothèque. L'ouverture du menu « Mots-clés » et le défilement sont également confirmés après la correction décrite en 4 bis. Rien d'autre n'est consigné : aucun détail sur le déroulé de ces essais n'a été donné ni n'est supposé ici.

## 4. Essais manuels encore ouverts

| Essai | Où |
|---|---|
| **Story 3, NON EXÉCUTÉ (livraison acceptée sans cet essai)** : modification des fixtures par l'outil désigné, ⌘R réel, avancement et bilan, grille et sélection conservées, filtre et compteurs mis à jour, sélection vidée quand sa photo sort, décisions inchangées, empreinte du dossier | `quickstart.md`, section 5 |
| Rendu réel de la barre, de la liste, de la ligne d'avancement, de l'avertissement « données anciennes » et du bilan (alignement, taille, lisibilité), VoiceOver et annonce | à voir à la main (le rendu de la barre et de la liste n'est pas cité dans le rapport de la story 2) |
| Texte exact de la mention « Résultat potentiellement incomplet… » : proposé, à valider | `contracts/filtre-mots-cles.md`, section 3 |
| Comportement du focus au clic dans le champ puis au retour dans l'application | `quickstart.md`, section 4 |
| Sections 6 à 8 du quickstart (persistance, empreinte du dossier, lecture par le panneau système) | finition (T047), **non exécutées** |

## 4 bis. Régression de l'essai manuel de la story 2 (2026-12-01)

**Constaté par l'utilisateur** (capture à l'appui, que l'agent n'a pas pu consulter) : en cliquant sur « Mots-clés », le bouton disparaît, la barre latérale semble vide, la disposition change et le haut de la grille est coupé, la zone centrale ne défile plus. Story 2 non validée **à ce moment-là** (validée ensuite, voir la fin de cette section).

**Reproduit** hors de l'application, dans une fenêtre réelle de test montant la vraie `LibraryWindow` sur `/tmp/culling-keyword-fixtures` (29 photos, lecture seule) : à l'ouverture de la liste, la taille minimale demandée par SwiftUI à la fenêtre passe de 640 à plus de 2 200 pt de haut ; le `NSSplitView` (barre latérale comprise) devient plus haut que la fenêtre et est décalé de plus de 700 pt vers le haut ; la grille mesure 1 772 pt.

**Cause constatée** (bissection : retrait de chaque élément de la liste, un par un) : les textes multilignes de la liste (phrase sur le sens des nombres, mention d'incomplétude IPTC) et de la barre (mention d'incomplétude) portaient `.fixedSize(horizontal: false, vertical: true)` dans des conteneurs de largeur flexible. SwiftUI calcule alors la taille **minimale** de la fenêtre avec une largeur minuscule : le texte se casse presque lettre par lettre et sa hauteur explose. Ni la `ScrollView` de la liste, ni le champ de recherche, ni le focus, ni `PhotoGrid` (AppKit) n'étaient en cause : remplacer la `ScrollView` par un bloc fixe ou retirer le champ ne changeait rien ; retirer les `fixedSize` rendait la taille minimale de 640.

**Même défaut, latent depuis la slice 002** : les bannières d'erreur de décision et de lecture des mots-clés (pleine largeur de fenêtre) portaient le même modificateur ; un test le prouve (taille minimale de 5 202 et 8 310 pt avec une bannière affichée). Elles n'ont jamais été vues dans la vraie fenêtre (limite déjà connue de la slice 002). Corrigées de la même façon.

**Correction** : retrait de `.fixedSize(horizontal: false, vertical: true)` sur ces cinq textes (`KeywordFilterBar.swift`, `DecisionPanel.swift`) ; un `Text` sans ce modificateur passe à la ligne tout seul quand il a la largeur. Les colonnes de largeur fixe (aperçu de 340 pt) gardent le leur : sans effet sur la taille minimale. Règle écrite en tête de `KeywordFilterBar.swift` et de la bannière.

**Test de régression** : `KeywordLayoutTests` (5 tests). Ils montent la vraie `LibraryWindow` (cadre 1020 × 640 minimum, thème sombre) et vérifient, avant, pendant et après chaque étape (ouverture, recherche, recherche vide, fermeture, choix d'un mot-clé avec mention d'incomplétude, filtre sans résultat à chemin très long, fenêtre à sa taille minimale, bannières d'erreur) : taille minimale inchangée (640), split view égal à la fenêtre, barre latérale identique, colonne centrale de même place et de même largeur, grille dans la fenêtre, grille qui défile. Vérifié que ces tests **échouent** (48 échecs) quand un `fixedSize` est remis sur le texte de la liste.

**Vérification dans une fenêtre réelle** : **partielle, et pas un essai de l'utilisateur**. Le pilotage de l'application par Computer Use est impossible (Accessibilité et Enregistrement d'écran non accordés à l'outil) : aucun clic ni aucune touche n'a donc été envoyé à `.build/app-test/MediaHubCulling.app`, que l'agent a seulement lancée pour constater son état puis fermée. La disposition a été vérifiée dans une **vraie fenêtre à l'écran du processus de test** (vraie `LibraryWindow`, vrai modèle, fixtures), capturée par `screencapture` ciblant cette seule fenêtre : avant, liste ouverte, recherche, filtre actif avec mention, filtre retiré ; barre latérale et trois colonnes inchangées. Cette capture est faite sur une fenêtre du processus de test, non sur la copie isolée, et **n'a pas essayé** le clic réel, le focus du vrai champ ni la molette : ils restent à votre essai.

**Suite** : l'utilisateur a refait l'essai de la story 2 après la correction le 2026-12-01 et rapporte qu'elle passe, ouverture du menu et défilement compris (section 3).

## 5. Limites connues de la story 2

- **Pas de lecture complète de l'IPTC** : le filtre l'indique (mention d'incomplétude) mais ne la corrige pas. Amélioration différée.
- **XMP intégré corrompu** non détecté (fixture F22) ; documenté, jamais présenté comme acquis.
- **Liste de très grande taille** : elle est relue à chaque écriture de lecture tant qu'elle est ouverte ; non mesuré sur de grandes bibliothèques. Le filtre, lui, ne relit que les identifiants du mot-clé.
- **Photos pas encore lues** : elles ne portent aucun mot-clé pour le filtre ; pas d'indicateur propre à ce cas en dehors de « lecture en cours ».
- **Le champ de recherche n'est pas pris d'office à l'ouverture** de la liste (contrat : le clavier reste à la grille) : on y entre par un clic.
- **Identité** : inchangée, toujours un chemin (la story 3 n'y touche pas, voir la section 6). Le filtre n'écrit rien, ne lit que `src_tag` et `src_asset` ; aucune ligne de `cull_decision` n'est touchée par le code de la story 2. La limite d'une photo vue absente puis recréée reste ouverte (T040, story 3).

## 6. Story 3 : limites et effet sur l'identité

- **Identité (T040)** : `upsertPhotos`, `removePhotos`, `setDecision`, `SupportedFormats` et les migrations `v1` et `v2` sont identiques à la slice 001 et 002 (`git diff`). Le seul ajout côté slice 001 est dans `Discovery.swift` : un contrôle d'annulation avant `removePhotos`, qui évite qu'une découverte remplacée par une plus récente retire des photos sur une liste de fichiers plus ancienne. Cela **ne réduit pas** la limite connue (un fichier **vu absent** par une découverte complète, par exemple pendant qu'un outil réécrit l'image, est retiré ; recréé, il est une **nouvelle** photo sans décision, et l'ancienne décision reste inerte) et ne l'**aggrave** pas. Un test la caractérise.
- **Données anciennes** : si le dossier est introuvable, si le parcours échoue, si la lecture s'arrête ou si des fichiers n'ont pas pu être relus, la ligne d'état le dit ; les mots-clés restent ceux de la dernière lecture et restent filtrables. Une photo dont un fichier est illisible est « non lue », jamais « Aucun mot-clé ».
- **Non couvert** : ⌘R réel, rendu, VoiceOver, un vrai outil qui réécrit pendant l'actualisation, grandes bibliothèques.
- **Fenêtre de course restante** : un fichier qui disparaît entre la découverte et la lecture est compté « non relu » (données en partie anciennes) ; il n'est retiré qu'à la découverte suivante.
