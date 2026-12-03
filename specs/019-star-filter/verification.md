# Vérification : lire les étoiles et les filtrer

**Date** : 2026-12-03. **Statut** : **lecture et filtre clos le 2026-12-03**. L'accord de l'utilisateur autorise cette clôture sur les tests automatisés du § 3. Les cinq contrôles manuels du § 4 ne sont pas faits et ne sont pas présentés comme tels. Les tâches d'écriture restent reportées. Aucun push. Aucune bibliothèque réelle ouverte pour cette clôture. Aucune image, aucun sidecar et aucun droit de sandbox modifié. La commande d'ouverture reste `./Scripts/run-app.sh`.

## 1. Ce qui est livré

La note affichée suit l'intention Culling lorsqu'elle existe : une note de 1 à 5, ou un effacement explicite tenu à part. Une ancienne absence de `cull_rating` n'est pas réinterprétée comme un effacement. Sinon la note vient de `xmp:Rating`, du sidecar s'il contient le champ, sinon du fichier. Microsoft et ACDSee ne font que contredire. `ISOSpeedRatings` n'est pas une note.

« Sans note », « Au moins n étoiles » (n inclus, de 1 à 5) et « À vérifier » filtrent cette note. Une note rejetée, invalide, contradictoire, illisible ou intégrée non lue n'entre ni dans « Sans note » ni dans « Au moins n ». Elle reste dans la bibliothèque sans filtre et se compte dans « À vérifier ». La barre dit le choix et « n photos sur N ». « Retirer le filtre » rend la bibliothèque. Le choix n'est pas restauré au relancement. Un mot-clé, une personne, une période ou une collection quitte cette vue, et l'inverse.

« Reprendre la note du fichier » retire l'intention, étoiles ou effacement, sans écrire. Poser une note ne fait pas avancer. L'effacement suit l'identifiant dans le rapprochement déjà en place : même photo après un déplacement reconnu, choix avant un rattachement si les notes diffèrent, restitution à l'annulation, refus si une modification ultérieure rendrait cette restitution conflictuelle.

Pas d'étoiles sous les vignettes. Pas de collection intelligente sur la note. Pas de synchronisation générale. Pas d'écriture dans une image, un sidecar ou un catalogue digiKam.

## 2. Démonstration

`Scripts/demo-library.sh --stars` prépare `/tmp/culling-demo-stars`. `note-06.jpg` porte `xmp:Rating` 3. Le script ne contient pas `rm -rf`. Cette clôture ne lance pas la démonstration et n'ouvre pas le dossier.

## 3. Tests automatisés

La clôture est documentaire. Elle reprend la passe verte déjà consignée, sans la relancer.

**Passe complète** (`swift test`, 2026-12-03) : **1 387 tests** (`MediaHubCullingTests` 588, `CullingMediaTests` 458, `CullingCoreTests` 341), **42 ignorés par conception**, **0 échec**. `swift build` réussit. L'application n'a pas été lancée à la place des tests.

Suites ajoutées par la lecture et le filtre : `FileRatingRulesTests`, `RatingClearCatalogTests`, `RatingMetadataReadTests`, `NoteFilterModelTests`. `RatingRelocationTests` ajoute trois cas d'effacement. `SidebarPresentationTests` vérifie les sept libellés de la section « NOTES ». `RatingMetadataIsolationTests`, déjà présent, vérifie qu'une découverte ne pose pas de note et n'écrit pas le dossier.

Pas de campagne de mutations pour cette livraison.

### Ce que ces tests établissent

- Une étoile de fichier sans intention Culling est la note affichée. Une intention différente la couvre. Un effacement explicite ne laisse pas revenir la même valeur externe. « Reprendre la note du fichier » retire seulement l'intention.
- Une absence ancienne de `cull_rating` ne crée pas d'effacement. Rouvrir un ancien catalogue non plus.
- Le sidecar qui contient le champ l'emporte. Deux sidecars : le plus récent est retenu. Un sidecar illisible ne cède pas la place au fichier. Une relecture échouée garde la valeur déjà connue.
- Zéro de fichier rejoint « Sans note ». Rejet, valeur invalide, contradiction et lecture impossible restent hors de « Sans note » et de « Au moins n », et se comptent dans « À vérifier ».
- Le filtre suit la note affichée. Une photo qui en sort quitte aussi la sélection. Une autre vue quitte le filtre. Le relancement ne le restaure pas. Les décisions et les octets du dossier de test ne changent pas.
- L'effacement entre dans le rapprochement : une observation plus récente le met de côté, deux effacements ne demandent pas de choix, une étoile contre un effacement demande un choix.

### Ce que ces tests ne prouvent pas

Le rendu de la section et de la barre dans la fenêtre réellement regardée. Le clic réel. VoiceOver. Une photothèque personnelle. Les cinq contrôles de [quickstart.md](quickstart.md). L'écriture d'une note dans un fichier ou un sidecar. Les étoiles sous les vignettes.

## 4. Contrôles manuels

**Non réalisés.** L'accord du 2026-12-03 autorise la clôture de la lecture et du filtre sur le § 3. Il ne dit pas que les cinq contrôles ont été faits. Ils restent ceux de [quickstart.md](quickstart.md) : étoile de fichier, effacement distinct, « À vérifier », « Reprendre la note du fichier », vues et relancement. Aucun n'est coché.

## 5. Réserves maintenues

- GIF et WebP : le XMP embarqué n'est pas lu. Un sidecar de ces formats peut l'être. Ce n'est pas une note lue dans l'image.
- `Rating` et `RatingPercent` EXIF ne sont pas lus. IPTC n'a pas de champ d'étoiles. Le catalogue digiKam n'est pas ouvert.
- L'observation du dossier recopié `/Users/cyril/Pictures/TestMediaHubCulling` reste une observation de recherche, en lecture seule, antérieure à cette clôture. Elle n'est pas un test, pas un des cinq contrôles, et cette clôture ne rouvre pas ce dossier.
- Les étoiles sous les vignettes ne sont pas affichées. Le tableau de [docs/02-architecture.md](../../docs/02-architecture.md), section 5, n'est pas réécrit : sa ligne « Étoiles et coche sous chaque vignette » les attribue encore à `cull_decision`. La livraison ne les dessine pas. Le paragraphe des notes de fichier, section 6, décrit la lecture livrée.
- Pas de collection intelligente sur la note. Pas de constructeur général de filtres.

## 6. Écriture reportée

Les tâches W01 à W08 restent ouvertes. Elles ne font pas partie de cette clôture. L'amendement proposé dans [research.md](research.md) n'est pas appliqué. La constitution et la sandbox ne changent pas. Un signet de lecture n'est pas un droit d'écriture. HEIC, PNG et DNG ne sont pas promis en écriture intégrée. Aucune phrase de cette clôture ne dit qu'une note a été écrite dans un fichier.

## 7. Checklist

`checklists/requirements.md` : 16 critères, 16 cochés. Le fichier n'a pas été modifié pour cette clôture. Pas de `.specify/extensions.yml` : aucun hook.
