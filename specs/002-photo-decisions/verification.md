# Bilan de vérification : 002-photo-decisions

Ce document distingue quatre choses, qu'il ne faut pas confondre :

1. ce qui est **implémenté** (tâches cochées dans `tasks.md`) ;
2. les **contrôles automatisés** exécutés par l'agent (`swift test`, compilation) ;
3. les **essais manuels déjà validés par l'utilisateur**, faits par lui avec son
   vrai clavier et sa vraie souris ;
4. les **essais manuels encore ouverts** (ceux que personne n'a faits).

Une tâche cochée ne prouve pas qu'un critère est atteint. Un test automatisé
ne remplace pas un essai manuel, et inversement.

Date : 2026-12-01. Les tests et les contrôles de l'agent ont utilisé des
dossiers, catalogues et préférences temporaires ; aucune bibliothèque réelle,
aucune application installée n'a été ouverte ou lancée par l'agent, aucune
touche système n'a été émise.

## Statut de la slice

**Clôturée le 2026-12-01**, avec des limites ouvertes (section 8). Les quatre
user stories sont codées et les 143 tests automatisés passent. L'utilisateur a
fait ses essais à la main et déclaré qu'ils passent (sections 3 et 4) : T030 et
T031 de `tasks.md` sont faites. Les limites suivantes ne sont **pas** levées par
cette clôture : rendu réel de la bannière d'erreur et VoiceOver, identité après
remplacement ou déplacement de fichier, limites héritées de la slice 001.

## 1. Fonctionnalités implémentées

| Fonctionnalité | Story | Où |
|---|---|---|
| Conserver, À revoir, Rejeter, Sans décision : boutons du bloc « Votre décision » et raccourcis `P`, `R`, `X`, `U`, avec la garde du contrat | US1 | `DecisionPanel.swift`, `DecisionShortcut.swift`, `PhotoGrid.swift`, `AppModel.decide` |
| Décisions enregistrées dans `cull_decision` (catalogue privé), relues par observation, jamais modifiées par la découverte | US1, US2 | `Catalog.swift`, `AppModel.select(libraryID:)` |
| Retrouvées après fermeture complète et relance, après changement de bibliothèque, pour une bibliothèque absente (photos indisponibles) | US2 | `AppModel` (souscription par bibliothèque, aucun filtre sur l'état) |
| Pastille dans la grille : coche (Conserver), horloge (À revoir), croix (Rejeter), rien pour « Sans décision ». Disque sombre de 22 pt au coin haut droit, symbole et liseré teintés, libellé d'accessibilité « Décision : … ». Seule la pastille de la cellule concernée est mise à jour, sans recharger la vignette | US3 | `Theme.swift`, `PhotoGrid.swift` (`TileView`, `PhotoItem`) |
| Case « Passer à la photo suivante après une décision » : visible dans le bloc, **désactivée par défaut**, mémorisée dans les préférences. Activée : avance d'une photo après Conserver, À revoir ou Rejeter, **seulement après un enregistrement réussi** ; jamais après « Sans décision », en cas d'erreur, pour une photo disparue, ni au-delà de la dernière photo. La grille défile jusqu'à la nouvelle sélection. Le clavier revient à la grille après chaque action et après un clic sur la case | US4 | `AppModel.decide`, `setAdvanceAfterDecision`, `DecisionPanel.swift`, `PhotoGrid.applySelection` |

Hors périmètre, non touché : `Sources/CullingMedia/`, `upsertPhotos`,
`removePhotos`, `Package.swift` (aucune dépendance ajoutée).

## 2. Contrôles automatisés exécutés

**Passe complète finale (2026-12-01, après les trois correctifs de fin)** : `swift test` : **143 tests, 0 échec**
(`MediaHubCullingTests` 82, `CullingMediaTests` 24, `CullingCoreTests` 37).
Les 63 tests de la slice 001 passent toujours ; la slice 002 en compte 80.
`swift build` sans avertissement ni erreur ; copie isolée reconstruite par
`CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build`
(signature « Apple Development » locale, application non lancée).

Pendant le développement, seules les suites ciblées ont été relancées
(`GridScrollTests`, `GridKeyboardTests`, `DecisionGridTests`, `DecisionSelectionTests`), puis la suite complète une fois le code arrêté.

**Ajoutés dans cette passe (US2, US3, US4 et identité)**

| Fichier | Ce qu'il prouve | Nouveaux tests |
|---|---|---|
| `DecisionSelectionTests` | un nouveau modèle sur le même catalogue retrouve les décisions, « Sans décision » reste distinct de « À revoir » ; une découverte complète après relance ne modifie aucune ligne (`updated_at` compris) ; deux bibliothèques aux mêmes noms de fichiers ne s'échangent aucune décision, avant et après relance ; bibliothèque absente : photos indisponibles, décisions lisibles, décider reste possible ; option désactivée par défaut et aucune écriture sans geste ; avance une seule fois après chacune des trois décisions, jamais après « Sans décision », reste sur la dernière photo (décision enregistrée) ; décision déjà enregistrée à l'identique : avance, sans réécriture ; **échec d'écriture : pas d'avance, message, état du catalogue conservé** ; photo disparue : pas d'avance ; 44 actions enchaînées sans attendre, avec des changements de sélection, chacune sur la bonne photo ; l'aperçu suit la sélection après chaque avance ; option relue par un nouveau modèle ; clic sur la case rend le clavier à la grille | 14 |
| `DecisionGridTests` (fenêtre hors écran, modèle réel) | chaque cellule porte la pastille de sa décision, symboles distincts, aucune pastille sans décision ; changer une décision ne touche que la pastille de sa cellule (aucune cellule rechargée) ; la sélection ne change aucune pastille ; pastille de la cellule sélectionnée, décision du modèle et libellé disent la même chose pendant un parcours aux flèches ; décision au clavier mise à jour sur la bonne cellule ; cellule hors écran amenée à l'écran avec sa pastille ; autre bibliothèque : aucune pastille héritée ; avance : la grille défile jusqu'à la nouvelle sélection, le clavier reste à la grille, le raccourci suivant et une flèche agissent aussitôt, pas de défilement inutile | 10 |
| `DecisionDiscoveryTests` | fichier **remplacé sur place** garde sa décision ; fichier **disparu puis recréé** (absence vue par une découverte) devient une nouvelle photo sans décision, l'ancienne reste inerte | 1 |

**Correctifs de fin (2026-12-01, demandés avant l'essai final)**

| Point | Ce qui a changé | Contrôle automatisé (hors écran, sans touche système) |
|---|---|---|
| 1. Erreur d'écriture (FR-019) | L'alerte modale est remplacée par une **bannière non modale** en bas de la fenêtre (`DecisionErrorBanner`) : texte d'erreur, annonce VoiceOver, croix de fermeture. Elle s'efface à la décision suivante enregistrée ou au changement de bibliothèque | `DecisionSelectionTests` : message présent, `notice` (alerte) nil, état affiché inchangé, aucune avance, erreur effacée par un enregistrement réussi ou la fermeture ; bannière hébergée sans feuille ni session modale, qui ne prend de la place qu'avec une erreur. `DecisionGridTests` : après l'erreur, flèches et raccourcis continuent d'agir, pastille inchangée, l'avance reprend après un enregistrement réussi |
| 2. Décision identique | Comportement validé par l'utilisateur et documenté : avance sans réécriture ; « Sans décision » n'avance jamais | `DecisionSelectionTests` : les trois décisions rejouées à l'identique avancent, lignes et `updated_at` intacts ; « Sans décision » (identique ou non) n'avance pas |
| 3. Défilement aux flèches | **Défaut reproduit** : aux flèches, la sélection sortait de la zone visible (143 échecs). `moveSelection` utilise désormais le même défilement que l'avance automatique (`scrollIntoView`) | `GridScrollTests` (4) : après chaque flèche bas (toutes les rangées, franchissement du bord inférieur) puis haut (retour au bord supérieur), et droite/gauche une par une sur 60 photos, la cellule est entièrement dans la zone visible ; sélection du modèle lointaine ramenée à l'écran ; l'arrivée de photos ne fait pas défiler |

**Ce que ces contrôles ne sont pas** : ils tournent dans une fenêtre hors écran,
avec des événements livrés au premier répondeur. Ils ne valident ni le
défilement, ni la bannière, ni VoiceOver dans la vraie fenêtre. Les libellés
d'accessibilité de la bannière ne sont pas lus par un test (SwiftUI ne
construit pas son arbre d'accessibilité hors écran). Rien de cela n'est une
validation manuelle.

**Vérification par mutation** : trois régressions volontaires ont été
introduites une à une dans `AppModel.decide`, puis retirées : avance aussi après
« Sans décision » ; avance malgré une erreur d'écriture ; option activée par
défaut. Chacune fait échouer les tests visés. Le défilement a, lui, été
constaté en défaut avant correction (voir « Points signalés », 3).

**Rendu de la pastille** : dessinée hors écran (vignettes de 228 × 171 pt,
trois décisions, une vignette sélectionnée) et regardée sur un PNG temporaire,
supprimé ensuite. Les trois symboles se distinguent sans la couleur, la pastille
ne recouvre pas le centre de la vignette et ne se confond pas avec l'anneau de
sélection. C'est une observation de l'agent sur une image de test, pas un essai
dans la vraie fenêtre.

**Contrôles de code (T028)** : `Package.swift` et `Package.resolved` inchangés ;
`Sources/CullingMedia/` inchangé ; `upsertPhotos` et `removePhotos` inchangés (le
`git diff` de `Catalog.swift` n'y touche pas) ; aucun appel de suppression,
déplacement, renommage ou écriture de fichier dans `Sources/` hors
`CullingMedia/` ; seul `Catalog.swift` crée un dossier, celui du catalogue
(slice 001). Aucun test n'ouvre de bibliothèque ni de catalogue réels : tous les
`AppModel` de test reçoivent un dossier de catalogue temporaire, et les tests de
l'option utilisent une suite `UserDefaults` temporaire supprimée à la fin.

## 3. Essais manuels déjà validés par l'utilisateur

**Validation manuelle réalisée par l'utilisateur le 2026-12-01** (date du jour
de ce compte rendu). Ces cinq contrôles ont été faits par lui, avec son vrai
clavier et sa vraie souris. Ils ne sont **pas** des tests automatisés, et
l'agent ne les a ni observés ni rejoués. Il a déclaré qu'ils passent tous.

| # | Contrôle | Résultat | Correspond à |
|---|---|---|---|
| 1 | Les boutons changent correctement la décision | **Passe** | `quickstart.md` §1 ; FR-001, FR-003 |
| 2 | Les raccourcis `P`, `R`, `X`, `U` fonctionnent | **Passe** | `quickstart.md` §2 ; FR-006 |
| 3 | La décision affichée correspond à la photo sélectionnée | **Passe** | FR-008, FR-009 ; SC-008 (en partie) |
| 4 | Après ⌘O puis Échap, les raccourcis fonctionnent à nouveau | **Passe** | `quickstart.md` §3 ; FR-007, SC-006 (panneau système) |
| 5 | Les fichiers restent présents et inchangés | **Passe** | `quickstart.md` §7 ; FR-013, SC-005 |

Ce que ces contrôles établissent : le comportement de la User Story 1 tient
avec de vrais événements système, y compris la garde du panneau système.

Ce qu'ils n'établissent **pas** :

- Ils portent sur l'état de la slice **avant** les ajouts de cette passe (US2,
  US3, US4). Le code de `decide`, de la grille et de l'aperçu a changé depuis ;
  leur résultat n'est pas transposé à la version actuelle. La checklist finale
  (ci-dessous) a, elle, été passée sur la version finale.
- L'utilisateur n'a pas précisé le dossier utilisé, le nombre de pressions, ni
  si la copie isolée ou l'application normale était utilisée, ni comment il a
  vérifié le contrôle 5. Rien n'est inventé ici.
- Aucune pastille, aucune case « suivante » ni le relancement n'étaient
  livrés : ils ne sont pas couverts par ces cinq contrôles-là, mais par la
  checklist finale.

### Checklist finale

**Validation manuelle réalisée par l'utilisateur le 2026-12-01.** Après la
dernière reconstruction de la copie isolée (143 tests automatisés verts),
l'utilisateur a déclaré que les cinq contrôles de la checklist finale passent.
Ils ont été faits par lui, avec son vrai clavier et sa vraie souris ; l'agent
ne les a ni observés ni rejoués, et n'a émis aucune touche système.

| # | Contrôle de la checklist finale (énoncé de l'agent) | Résultat déclaré | Essai et critères |
|---|---|---|---|
| 1 | **Pastilles** : coche, horloge, croix sur trois photos ; rien après `P` puis `U` ; rien sur les autres vignettes | **Passe** | C ; FR-010, SC-001, SC-004 |
| 2 | **Avance automatique** : case décochée au départ ; `P`, `R`, `X` avancent ; décision déjà posée avance sans changer ; `U` n'avance jamais ; dernière photo : enregistre sans bouger | **Passe** | D ; FR-017, SC-008 ; décision identique (A11) |
| 3 | **Défilement** : aux flèches, au-delà du bas de la fenêtre puis retour ; avec l'avance, `P` sur la dernière photo visible ; photo sélectionnée visible, aperçu correct | **Passe** | E ; FR-009, FR-017 ; correctif T036 |
| 4 | **Persistance** : case décochée, ⌘Q, relance ; décisions, pastilles et case dans l'état laissé ; second dossier, décisions, passage de l'un à l'autre | **Passe** | A et B ; FR-011, FR-015, SC-002 |
| 5 | **Fichiers inchangés** : empreinte du dossier temporaire identique avant et après | **Passe** | F ; FR-013, SC-005 |

Ce que ces résultats ne disent pas, et que ce document ne déduit pas :

- l'utilisateur n'a pas précisé le dossier, le nombre de photos, la méthode de
  l'empreinte, ni la version exacte de l'application utilisée ; aucun de ces
  détails n'est inventé ici. La checklist visait la copie isolée reconstruite
  (`.build/app-test/`), sans que ce soit confirmé par l'utilisateur ;
- l'**essai G (message d'erreur) n'a pas été fait** : l'erreur d'écriture ne se
  provoque pas à la main sans abîmer un catalogue. Le rendu de la bannière, ses
  libellés VoiceOver et son annonce restent **non vus** ;
- aucun essai sur une bibliothèque réelle, ni avec un lecteur d'écran.

## 4. Essais manuels A à G : état

Les essais A à F de la procédure ont été couverts par la checklist finale de la
section 3 (faite par l'utilisateur le 2026-12-01). L'essai G n'a pas été fait.

| # | Essai | État | Critères |
|---|---|---|---|
| A | **Persistance** : décisions retrouvées après ⌘Q et relance | **Fait par l'utilisateur** (contrôle 4) | FR-011, SC-002, SC-004 |
| B | **Changement de bibliothèque** : chaque grille ne montre que ses décisions | **Fait par l'utilisateur** (contrôle 4) | FR-015 |
| C | **Pastilles** : coche, horloge, croix, rien sans décision | **Fait par l'utilisateur** (contrôle 1) | FR-010, SC-001 |
| D | **Passage à la suivante**, y compris décision identique et « Sans décision » | **Fait par l'utilisateur** (contrôle 2) | FR-017, SC-008 |
| E | **Défilement** aux flèches et avec l'avance | **Fait par l'utilisateur** (contrôle 3) | FR-009, FR-017 ; T036 |
| F | **Fichiers inchangés** | **Fait par l'utilisateur** (contrôle 5) | SC-005 |
| G | **Message d'erreur** : non provoquable à la main sans abîmer le catalogue | **Non essayé, ouvert** | FR-019 |

## 5. Critères de réussite

| Critère | État | Preuve | Limite |
|---|---|---|---|
| SC-001 trois décisions, boutons puis raccourcis, aperçu et grille d'accord | **Vérifié (test et utilisateur)** | Test : `DecisionGridTests`, `DecisionSelectionTests`. Utilisateur : contrôles 1 à 3 (2026-12-01) et checklist finale, pastilles. | Détails du dossier et de la méthode non consignés. |
| SC-002 relance : décisions retrouvées, aucune autre | **Vérifié (test et utilisateur)** | `DecisionSelectionTests` (modèle relancé sur le même catalogue), `DecisionTests`, `RelaunchTests` ; utilisateur : checklist finale, persistance après ⌘Q | Nombre de photos et de décisions non consignés. |
| SC-003 dix changements successifs | **Vérifié (test)** | `DecisionTests` | |
| SC-004 « Sans décision » indiscernable d'une photo jamais évaluée | **Vérifié (test et utilisateur)** | aucune ligne au catalogue, aucune pastille, texte de l'aperçu ; utilisateur : `P` puis `U` ne laisse aucune pastille | |
| SC-005 fichiers inchangés | **Vérifié (test et utilisateur)** | Tests : empreinte nom, taille, date avant et après. Utilisateur : contrôle 5 puis contrôle 5 de la checklist finale. | Méthode de l'empreinte de l'utilisateur non consignée. |
| SC-006 aucune décision pendant la saisie et le panneau système | **Partiel** | Test : champ de substitution. Utilisateur : contrôle 4 (⌘O puis Échap). | Aucune zone de saisie réelle n'existe. |
| SC-007 trente photos, une décision, vingt-neuf inchangées | **Vérifié (test)** | `DecisionTests` | |
| SC-008 vingt sélections, aperçu à la bonne décision | **Vérifié (test)**, **vérifié en partie (utilisateur)** | `DecisionSelectionTests`, `DecisionGridTests` ; utilisateur : contrôle 3 et avance de la checklist finale, sans nombre de pressions consigné | |
| SC-009 une seule table de plus | **Vérifié (test)** | `RelaunchTests` : `src_root`, `src_asset`, `cull_decision` | |

## 6. Identité des photos : non résolue

L'identité durable **n'est pas résolue** par cette slice. L'identité actuelle
est un chemin (bibliothèque et chemin relatif), vu par la découverte de la
slice 001, inchangée. Rien n'a été refondu et aucune décision n'est réattribuée
par rapprochement automatique.

| Cas | Ce qui se passe | La décision | Vérifié par |
|---|---|---|---|
| **Fichier remplacé sur place** : écrasé par un autre contenu, ou supprimé puis recréé **sans qu'aucune découverte n'ait vu le fichier absent** | même chemin, même photo (`Photo.id` conservé) | **conservée**, même si l'image est tout autre. Limite connue : l'identité est un chemin, pas un contenu | `DecisionDiscoveryTests` (modifié sur place ; remplacé sur place) |
| **Fichier disparu puis recréé au même chemin** : une découverte l'a vu absent d'un dossier lisible, puis il revient | la photo est retirée du catalogue (slice 001, FR-012), puis recréée avec un **nouvel identifiant** | **non retrouvée** : la nouvelle photo est « Sans décision ». L'ancienne décision reste dans `cull_decision`, inerte, jamais lue ni réattribuée | `DecisionDiscoveryTests` |
| Fichier renommé ou déplacé | nouvelle photo | non retrouvée, ancienne décision inerte | `DecisionDiscoveryTests` |
| Dossier absent ou inaccessible | aucune photo retirée, photos indisponibles | lisibles, modifiables | `DecisionSelectionTests` |

Ce qui sépare les deux premiers cas n'est ni le contenu du fichier ni son
nom : c'est qu'une découverte ait **observé l'absence** ou non. Pour
l'utilisateur, les deux situations se ressemblent (« j'ai remplacé un fichier »)
et ont des effets opposés sur la décision. Les deux sont des limites, pas des
fonctions. Elles sont suivies dans `specs/README.md`, « Suivi des chantiers »
(identité durable : **ouvert, non planifié**).

## 7. Points signalés, et leur suite

Les trois premiers points de la passe précédente ont été traités le
2026-12-01 à la demande de l'utilisateur. Points 2 et 3 : confirmés à la main
le même jour ; point 1 : toujours ouvert pour son rendu.

1. **FR-019, message d'erreur** : **corrigé**. Bannière non modale au lieu de
   l'alerte (voir section 2). Reste à voir à la main : l'apparence, les
   libellés VoiceOver, l'annonce. Non provoqué dans la vraie fenêtre (essai G
   non fait). **Reste ouvert.**
2. **Décision déjà enregistrée, avance activée** : **validé par l'utilisateur**
   (confirmer un choix fait avancer, sans réécriture) et documenté. « Sans
   décision » ne fait jamais avancer.
3. **Défilement aux flèches** : **défaut reproduit et corrigé** (section 2).
   Le test est hors écran. **Essai E fait par l'utilisateur le 2026-12-01 : la
   photo sélectionnée reste visible** (checklist finale, contrôle 3).
4. **T018** : le code de la souscription par bibliothèque avait été livré avec
   T012. Les tests de T017 le couvrent ; T018 est cochée.

## 8. Reste ouvert, explicitement

Aucun de ces points n'est levé par cette passe ni par les essais de
l'utilisateur ; ils ne doivent pas être présentés comme validés.

- **Identité durable** (section 6) : non résolue, non planifiée.
- **Limites de la slice 001** : performances et mémoire à grande échelle,
  volumes externes, vraies photos HEIC et WebP, EXIF et orientation
  ([001 `verification.md`](../001-browse-library/verification.md)). Les tests de
  cette slice utilisent 30 à 60 photos synthétiques.
- **Application en arrière-plan** : seule la garde « fenêtre principale active »
  est testée en isolation, sans essai manuel (aucune touche synthétique).
- **Zone de saisie réelle** : aucune n'existe ; la règle est testée avec un
  champ de substitution (A3 de `analysis.md`).
- **Symboles et libellés** (FR-014) : aucun symbole de suppression ; vérifié par
  revue et test de symboles, pas par un essai d'interface automatisé.
- **Rendu réel de la pastille, de la case et de la bannière d'erreur** : jamais vus par l'agent dans la
  vraie fenêtre (pas de touche synthétique pour ajouter un dossier). Seul le
  rendu hors écran d'une vignette a été regardé.
- **Aucun essai sur bibliothèque réelle**, volontairement.
- **Détails des essais de l'utilisateur** (dossier, volume, version exacte, méthode de l'empreinte) : non communiqués, non inventés.
- **Clôture** : la slice est close sur ces limites ouvertes, qu'une slice
  ultérieure devra reprendre explicitement. Elles ne sont pas traitées ici.
