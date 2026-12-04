# Tasks — 019

Lecture et filtre clos le 2026-12-03 sur les tests automatisés. T020 reste ouvert : les cinq contrôles manuels ne sont pas faits. Les tâches W restent reportées.

## Inspection

- [X] T001 Consigner le dossier recopié, les champs, l'essai ImageIO sous `/tmp` et l'amendement proposé (`research.md`).

## Lecture

- [X] T002 Types de note externe et de note affichée, sans lecture de fichier.
- [X] T003 Table `cull_rating_clear`. Poser 1 à 5 retire l'effacement. Effacer retire `cull_rating` et enregistre la valeur externe observée. Une photo jamais notée n'a aucune des deux lignes. La migration s'ajoute après `v10-cull-rating` sans prétendre changer le dernier identifiant au tri alphabétique.
- [X] T004 Lire `xmp:Rating`, `MicrosoftPhoto:Rating` et `acdsee:rating` sur des fichiers synthétiques. Ignorer `ISOSpeedRatings`. Ne pas ouvrir le dossier recopié dans un test.
- [X] T005 Sidecar prioritaire lorsqu'il contient le champ. Conserver la valeur de l'image à côté. Deux sidecars : le plus récent, l'autre signalé.
- [X] T006 Calcul de la note affichée selon `data-model.md`, y compris 0, -1, contradiction et lecture impossible.
- [X] T007 L'effacement suit l'`asset_id` dans le rapprochement existant : donnée de la personne, pas de fusion silencieuse, restitution à l'annulation, refus si une modification ultérieure rend la restitution conflictuelle.
- [X] T008 Publier la note externe avec les photos. La lecture n'écrit ni `cull_rating`, ni un fichier, ni un sidecar.

## Note affichée

- [X] T009 Ligne de provenance sous les étoiles, textes de `contracts/filtre-notes.md`. Le geste d'étoile écrit seulement l'intention Culling. « Reprendre la note du fichier » retire cette intention sans écrire.
- [X] T010 Essais : fichier 4 sans intention ; intention 2 contre fichier 5 ; effacement stable à relecture identique ; conflit sans écriture si l'externe change ; échec de lecture qui ne bascule pas sur « Sans note ».

## Filtre

- [X] T011 Prédicat « Sans note » et « Au moins n », n inclus. Exclure note inconnue, contradictoire, illisible avec valeur connue, et rejet -1.
- [X] T012 Cas de vue, section « NOTES », sept identifiants dont « À vérifier », comptes sur la bibliothèque.
- [X] T013 Barre « Filtre : … · n photos sur N », « 1 photo » au singulier, « Retirer le filtre ». Le choix n'est pas restauré au relancement.
- [X] T014 Choisir un mot-clé, une personne, une période ou une collection quitte la vue des notes, et l'inverse.
- [X] T015 Entrée et changement de choix : sélection selon `afterViewChange`, vues agrandie et comparaison fermées. Note changée pendant le filtre : `afterRefresh`.
- [X] T016 Une action de groupe vise les photos encore affichées et sélectionnées.
- [X] T017 Les décisions, mots-clés, personnes, collections et indicateurs ne sont pas réécrits par le filtre ni par la lecture de note. Aucun octet du dossier ouvert n'est modifié.
- [X] T018 Démonstration `--stars` : ajouter un JPEG synthétique porteur de `xmp:Rating`, dans le dossier temporaire déjà prévu. Pas de photo personnelle, pas de `rm -rf`.
- [X] T019 Tests ciblés, puis une passe `swift test` et une compilation `swift build`. Passe du 2026-12-03 : 1 387 tests, 42 ignorés, 0 échec. `swift build` réussit.
- [ ] T020 Cinq contrôles de `quickstart.md`, seulement lorsqu'ils sont demandés. Les consigner à part des tests automatisés. La clôture du 2026-12-03 ne coche pas cette tâche.

## Écriture — hors implémentation

Ces tâches attendent un accord séparé, l'amendement proposé et un droit de sandbox distinct. Elles ne s'exécutent pas avec la 019. La slice 021 les reprend sans les recopier : W04 y devient un refus, pas un sidecar. Leurs essais, le jour venu, n'utilisent que des copies temporaires.

- [ ] W01 Appliquer l'amendement seulement après acceptation du texte de `research.md`.
- [ ] W02 Changer la sandbox et les signets dans une slice qui le dit. Ne pas réutiliser un signet de lecture.
- [ ] W03 Prouver ou écarter l'écriture JPEG intégrée sur une copie temporaire qui porte déjà des mots-clés et un nom.
- [ ] W04 Écrire un sidecar `nom.ext.xmp` pour PNG et HEIC, ou refuser. Ne pas réécrire un sidecar existant en entier.
- [ ] W05 Refuser si la taille, la date ou la note ont changé depuis l'affichage.
- [ ] W06 Vérifier pixels, nombre d'images, mots-clés, noms, autres champs et images auxiliaires avant de remplacer. Sinon, laisser l'original et dire que le fichier n'a pas été modifié.
- [ ] W07 Ne jamais présenter la note du catalogue comme une note écrite dans le fichier.
- [ ] W08 Ne pas ouvrir le catalogue digiKam en écriture. DNG hors de ce premier périmètre.
