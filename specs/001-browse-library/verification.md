# Bilan de vérification : 001-browse-library

Ce document distingue trois choses : ce qui est **implémenté** (tâches
cochées dans `tasks.md`), ce qui est **vérifié** (critère de `spec.md`
effectivement observé, et comment), et ce qui reste **ouvert**. Une tâche
cochée ne prouve pas qu'un critère est atteint.

Date : 2026-12-01. Les tests automatisés et les essais de l'agent ont utilisé
des dossiers et images temporaires ; aucune bibliothèque réelle n'a été
ouverte par l'agent. Ses essais ont utilisé une copie isolée de l'application
(`CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test`, `.build/app-test/`,
conteneur séparé).

## Statut de la slice

**Clôturée pour son usage** (2026-12-01) : les 25 tâches sont faites, les
63 tests automatiques passent, et l'utilisateur a validé à la main le clavier
de la grille et le relancement. **Clôturée avec des limites non vérifiées**,
conservées explicitement dans « Reste ouvert » : performances, volumes
externes, vraies photos HEIC et WebP, EXIF et orientation. Clore la slice ne
valide pas ces points.

## Légende

- **Test auto** : `swift test` (63 tests, 0 échec ; dernière exécution le
  2026-12-01, avant le premier commit : 26 `MediaHubCullingTests`,
  18 `CullingMediaTests`, 19 `CullingCoreTests`).
- **Essai de l'agent** : application sandboxée, vrai panneau de choix de
  dossier, dossiers temporaires, observé par capture d'écran ou lecture de
  l'interface d'accessibilité.
- **Essai de l'utilisateur** : contrôle manuel fait à la main par
  l'utilisateur, avec le vrai clavier et la vraie souris. Voir la section
  suivante. Il n'est **pas** un test automatisé et l'agent ne l'a pas observé.
- **Fenêtre hors écran** : test XCTest dans une `NSWindow` réelle mais sans
  clavier ni souris du système ; les touches sont livrées au premier
  répondeur.
- **Ouvert** : non vérifié.

## Essais manuels de l'utilisateur (2026-12-01)

Ces cinq contrôles ont été **réalisés par l'utilisateur lui-même** le
2026-12-01, avec l'application lancée à la main. Il a déclaré qu'ils passent
tous. Ils comblent les « essais réels » du clavier laissés ouverts plus bas.
Ce compte rendu repose sur sa déclaration : l'agent ne les a pas rejoués, et
l'utilisateur n'a pas précisé le dossier utilisé, ni le nombre de pressions,
ni s'il s'agissait de la copie isolée ou de l'application normale. Aucune
valeur n'est donc inventée ici.

| # | Contrôle | Résultat |
|---|---|---|
| 1 | Les flèches changent la sélection et l'aperçu correspond à la photo sélectionnée | **Passe** |
| 2 | Les flèches fonctionnent après un clic sur une photo | **Passe** |
| 3 | Les flèches fonctionnent après un changement de bibliothèque | **Passe** |
| 4 | Les flèches fonctionnent après ⌘O puis Échap | **Passe** |
| 5 | ⌘Q puis relance : les bibliothèques sont retrouvées | **Passe** |

Ce que ces contrôles établissent : la correction du clavier de la grille tient
dans l'usage réel (vrais événements système) pour les quatre moments
demandés, et l'aperçu suit la sélection. Le contrôle 5 confirme SC-003 en
conditions réelles.

Ce qu'ils n'établissent **pas** : voir « Reste ouvert, explicitement ». Aucune
des limites de cette liste n'est levée par ces essais.

## Critères de réussite

| Critère | État | Preuve | Limite |
|---|---|---|---|
| SC-001 découverte progressive, 30 photos en moins de la limite | **Partiel** | Test auto : découverte par lots des 30 photos du dossier standard. Essai réel : dossier de 30 photos, grille remplie. | Le « avant la fin de la découverte » et le délai n'ont pas été **mesurés** : 30 fichiers locaux se découvrent trop vite pour l'observer. **Performance non mesurée.** |
| SC-002 vingt sélections successives, aperçu à jour | **Vérifié** | Test auto : `PreviewControllerTests` (20 sélections, image et nom corrects ; 20 sélections rapides avec décodages dans le désordre). Fenêtre hors écran : `GridKeyboardTests` (20 flèches, aucune annulée). Essai de l'agent : 20 flèches droites rapides → `IMG_0020`, 20 gauches → `IMG_0000`. **Essai de l'utilisateur** : contrôles 1 à 4, l'aperçu correspond à la sélection. | Le nombre de pressions de l'essai de l'utilisateur n'est pas consigné ; le chiffre « vingt » repose sur les tests automatiques et l'essai de l'agent. |
| SC-003 relancement sans nouveau choix | **Vérifié** | Essai de l'agent : fermeture complète, relancement, bibliothèque restaurée par signet, nouveaux fichiers trouvés, fichiers disparus retirés. Test auto : catalogue rouvert, signet conservé. **Essai de l'utilisateur** : contrôle 5, ⌘Q puis relance retrouve les bibliothèques. | Seulement avec la signature « Apple Development » locale ; avec une signature ad hoc, les signets ne survivent pas à une **reconstruction** (limite connue, `run-app.sh`). |
| SC-004 dossier déplacé | **Vérifié** | Essai réel : dossier déplacé, relancement, bibliothèque conservée, message « absente », photos indisponibles, l'application reste ouverte. Test auto : transitions d'état. | Dossier déplacé sur le même volume seulement. |
| SC-005 aucune écriture dans le dossier | **Vérifié** | Test auto : empreinte nom, taille, date avant et après. Essai réel : comparaison avant et après identique, aucun fichier nouveau. | |
| SC-006 fichier illisible | **Vérifié** | Test auto : JPEG illisible signalé, les autres atteignables. Essai réel : distinct dans la grille. | |
| SC-007 essai d'une trentaine de fichiers | **Vérifié** | Dossiers temporaires de 30 fichiers, supprimés. | Ce critère limite l'essai ; il ne démontre rien sur l'échelle. |

## Exigences notables

| Exigence | État | Preuve |
|---|---|---|
| FR-004 formats | **Partiel** | JPEG, PNG, TIFF, GIF, HEIC : générés par ImageIO et lus. WebP : fichier fixe de 1×1 pixel seulement (pas d'encodeur ImageIO). **Aucune vraie photo HEIC ou WebP d'appareil n'a été essayée.** |
| FR-009 / sandbox lecture seule | **Vérifié** | Entitlement `files.user-selected.read-only` ; signet créé en lecture seule ; aucune écriture constatée (SC-005). |
| FR-010 rien ne bloque la fenêtre, arrêt à l'abandon | **Partiel** | Test auto : annulation de la découverte et de l'aperçu précédent. Aucun essai de réactivité pendant une découverte longue ; aucune mesure sous charge. |
| FR-011 tests sans données réelles | **Vérifié** | Tous les tests utilisent `TemporaryLibrary` et un catalogue temporaire. |
| FR-012 fichiers disparus | **Vérifié** | Test auto et essai réel (SC-003). |
| Aucun trafic réseau | **Observé une fois** | Essai réel, sans outil dédié ; pas de test automatisé. |

## Clavier

**Causes reproduites et corrigées.**

1. La grille n'était pas première répondeuse après l'ouverture ni au retour du
   panneau d'ajout : les flèches ne lui parvenaient pas. Corrigé : jeton de
   focus demandé à l'ouverture, au changement de bibliothèque, au retour du
   panneau (validé ou annulé) et au retour dans l'application ; la grille
   reprend aussi le focus quand elle entre dans la fenêtre.
2. La sélection était publiée au tour de boucle suivant. Une mise à jour de
   vue ancienne pouvait défaire une flèche pressée entre-temps. Corrigé :
   publication synchrone, sans écho des changements appliqués par le modèle.
3. L'aperçu pouvait recevoir un résultat plus lent d'une sélection plus
   ancienne. Corrigé : `PreviewController`, dernière demande gagnante.

**Régressions couvertes** (les deux premières causes ont été réintroduites une
à une pour vérifier que les tests échouent) :

- publication différée : plusieurs tests échouent ;
- pas de reprise de focus : le retour du panneau et le changement de
  bibliothèque échouent. Le test « focus à l'ouverture » ne détecte pas à lui
  seul cette régression, car une fenêtre donne d'elle-même le focus à une vue
  au moment de devenir clé ; il ne remplace pas l'essai réel.

**Quatre moments demandés.**

| Moment | Test auto / hors écran | Essai de l'agent | Essai de l'utilisateur |
|---|---|---|---|
| Après ouverture, sans clic | Oui | Oui : focus sur la grille, 1re flèche → `IMG_0000` | Oui (contrôle 1) |
| Après un clic dans la grille | Oui (clic simulé : sélection et rappel du délégué) | Non fait | **Oui (contrôle 2)** |
| Après changement de bibliothèque | Oui (grille et modèle) | Non fait | **Oui (contrôle 3)** |
| Après retour du panneau d'ajout (⌘O puis Échap) | Oui (modèle : validé et annulé) | Non fait | **Oui (contrôle 4)** |

Les trois essais que l'agent avait laissés ouverts ont été interrompus :
l'automatisation du clavier système n'est pas fiable quand une autre
application passe au premier plan, et des touches synthétiques risquent
d'atteindre cette application. L'agent n'envoie plus de touches système
synthétiques sans contrôle explicite du focus. Ces trois moments sont
désormais couverts par les essais de l'utilisateur ci-dessus.

## Tâches : implémentées contre vérifiées

Les 25 tâches sont implémentées et cochées. Elles ne sont pas toutes
**vérifiées** au sens des critères ci-dessus :

- **T024** (exécuter le quickstart) : exécuté sur une copie isolée avec des
  dossiers temporaires (agent), puis les parties clavier (clic, changement de
  bibliothèque, retour du panneau) et le relancement ont été essayés à la main
  par l'utilisateur. La mesure de SC-001 n'a pas été faite : la tâche est
  close, ce point reste dans « Reste ouvert ».
- **T014, T017** (grille, aperçu) : implémentées et couvertes par tests hors
  écran ; l'apparence a été regardée sur des captures, sans comparaison
  mesurée avec la maquette.

## Reste ouvert, explicitement

Les essais de l'utilisateur du 2026-12-01 ne lèvent **aucun** des points
suivants. Ils ne doivent pas être présentés comme validés.

1. **Volume externe** : démontage pendant l'utilisation, disque lent, volume
   rebranché, signet vers un volume absent. Aucun essai n'a eu lieu. Le code
   traite un dossier absent ou refusé (`missing`, `inaccessible`) ; il n'a pas
   été éprouvé sur un vrai volume amovible ni réseau.
2. **Performances** : aucune mesure à l'échelle (milliers de photos, vraies
   photos de plusieurs mégaoctets, HEIC volumineux), ni de temps de
   démarrage, de consommation mémoire ou de fluidité du défilement. La mémoire
   stable de la grille n'est pas prouvée. SC-001 reste partiel.
3. **Vraies photos** : HEIC et WebP d'appareil, EXIF et orientation non
   essayés. Les images des tests sont synthétiques.
4. **Reconstruction avec signature ad hoc** : les autorisations de dossier
   doivent être redonnées (comportement système, documenté).

## Procédure courte pour essayer

Voir `quickstart.md`. En bref : `swift test`, puis `Scripts/run-app.sh` (ou la copie isolée avec
`CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test`), ajouter un dossier de
test avec ⌘O, essayer les flèches sans cliquer, cliquer puis flécher, changer
de bibliothèque, rouvrir le panneau et l'annuler, puis ⌘Q et relancer.
