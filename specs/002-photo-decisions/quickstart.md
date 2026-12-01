# Quickstart: Décisions sur les photos

> **État au 2026-12-01 (slice clôturée).** Les quatre user stories sont
> livrées. L'utilisateur a essayé à la main, le même jour, les cinq contrôles
> de la User Story 1 puis la checklist finale (pastilles, avance, défilement,
> persistance, fichiers inchangés), tous déclarés réussis ; voir
> [verification.md](verification.md), section 3. Ce guide reste rejouable. Non
> essayé : le rendu de la bannière d'erreur d'écriture (essai G).

Essai manuel de la slice, **à faire par l'utilisateur**, avec son vrai clavier
et sa vraie souris, sur un dossier temporaire. Il ne remplace pas les tests
XCTest. Ne désigner aucune bibliothèque, aucun catalogue ni aucun disque réels.

**Aucun outil ne doit émettre de touches synthétiques** (script, automatisation
d'interface, `osascript`, `cliclick`). Elles peuvent atteindre une autre
application au premier plan. Les essais ci-dessous se font à la main.

Prérequis et dossier de test : comme dans
[`specs/001-browse-library/quickstart.md`](../001-browse-library/quickstart.md),
section 1 (30 photos, un JPEG illisible, un sidecar, un RAW). Utiliser la copie
isolée de l'application pour ne pas toucher à la mémoire de l'application
normale :

```bash
swift test
CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh
```

Ajouter le dossier temporaire avec ⌘O (⇧⌘G pour saisir son chemin).

## 1. Décider avec les boutons

1. Sélectionner une photo en cliquant dessus. Le bloc « Votre décision » apparaît sous son nom : l'état affiché est « Sans décision », aucun bouton n'est en évidence.
2. Cliquer sur « Conserver ». L'aperçu indique « Conservée », le bouton est en évidence, la vignette porte une pastille avec une coche.
3. Cliquer sur « À revoir », puis « Rejeter ». Chaque fois, une seule décision est visible, et la pastille de la vignette change de symbole. La photo « Rejetée » reste dans la grille (SC-001, FR-014).
4. Cliquer sur « Sans décision ». La pastille disparaît, et l'état est le même que pour une photo jamais évaluée (SC-004). Comparer avec une photo voisine jamais évaluée.
5. Cliquer deux fois de suite sur « Conserver » : la décision reste « Conservée » (FR-004).
6. Immédiatement après un clic sur un bouton, appuyer sur une flèche : la sélection se déplace sans qu'il faille recliquer dans la grille.

## 2. Décider avec le clavier

Sans cliquer dans la grille après chaque action :

1. Flèche droite pour choisir une photo, puis `P`, `R`, `X`, `U` successivement : l'aperçu et la pastille suivent à chaque touche.
2. Avec les flèches, parcourir vingt photos en alternant `P`, `X`, `R` : à chaque photo, le nom et la décision de l'aperçu sont ceux de la vignette en surbrillance (SC-008).
3. Maintenir `X` enfoncé quelques secondes sur une photo : une seule décision, aucun passage sur une autre photo.
4. Appuyer sur ⌘P, ⌥P ou ⌃X : aucune décision ne change et aucune action de décision ne se déclenche.
5. Avant de sélectionner quoi que ce soit (juste après l'ajout d'un dossier), appuyer sur `P` : rien ne change.

## 3. Panneau système

1. Sélectionner une photo sans décision.
2. Ouvrir le panneau d'ajout (⌘O) et appuyer sur `P`, `R`, `X` dans le panneau. Annuler avec Échap.
3. La photo est toujours sans décision (SC-006). Appuyer sur `P` : elle devient « Conservée » (les raccourcis agissent de nouveau).

## 4. Relancer

1. Attribuer trois décisions différentes à trois photos. Attribuer une décision à une quatrième, puis revenir à « Sans décision ».
2. Quitter complètement (⌘Q), relancer avec la même commande.
3. Retrouver les trois décisions sur les mêmes photos et la quatrième sans décision. Aucune autre photo n'a de décision (SC-002).
4. Ajouter de nouveau le même dossier : une seule bibliothèque, mêmes décisions.

## 5. Passage à la photo suivante (User Story 4)

1. La case « Passer à la photo suivante après une décision » est décochée par défaut : décider ne déplace pas la sélection.
2. La cocher. `P` sur une photo : la photo suivante est sélectionnée, une seule fois. `R` et `X` de même. `P` sur une photo déjà « Conservée » : la décision reste et la sélection avance (confirmer un choix). `U` : la sélection ne bouge jamais. Sur la dernière photo : la décision s'enregistre et la sélection reste.
3. Aux flèches, descendre au-delà du bas de la fenêtre puis remonter : la photo sélectionnée reste toujours visible. Puis, dans la grille, placer la sélection sur la dernière photo visible de la fenêtre, puis `P` : la grille défile pour montrer la photo suivante, et l'aperçu est celui de cette photo.
4. Juste après avoir cliqué sur la case, appuyer sur une flèche, puis sur `P` : les deux agissent sans recliquer dans la grille.
5. Quitter, relancer : la case a l'état laissé.
6. La décocher avant de continuer.

## 6. Deux bibliothèques

Ajouter un second dossier temporaire. Décider dans chacun. Passer de l'un à l'autre : chaque grille ne montre que ses propres décisions (FR-015). Une flèche juste après le changement agit sur la nouvelle grille.

## 7. Aucune écriture

```bash
find "$ROOT" -type f -exec stat -f '%N %z %m' {} \; | sort > "$ROOT.after"
diff -u "$ROOT.before" "$ROOT.after"
rm -rf "$ROOT" "$ROOT.before" "$ROOT.after"
```

`diff` ne doit rien montrer (SC-005). Aucun sidecar n'est apparu à côté des
photos. Effacer le dossier temporaire termine l'essai.

## 8. Limite d'identité à connaître (ne pas la juger comme un défaut de cette slice)

Renommer, dans le dossier temporaire, une photo décidée, puis relancer : la photo
renommée apparaît sans décision, et l'ancienne a quitté la liste. C'est la limite
documentée de [research.md](research.md), section 4. Elle ne se règle pas dans cette
slice. À observer, pas à corriger.

Variante, **fichier remplacé sur place** : quitter (⌘Q), écraser dans le
dossier temporaire une photo décidée par une autre image (copier une autre
photo du dossier temporaire par-dessus, **sans** la supprimer d'abord et sans
que l'application tourne), relancer. La photo garde sa décision, même si
l'image est tout autre : l'identité est un chemin, pas un contenu. Ce n'est pas
le cas suivant, qui, lui, perd la décision.

Variante, **fichier disparu puis recréé au même chemin** (l'application a vu le
fichier absent entre-temps) : décider « Rejeter »
sur une photo du dossier temporaire, quitter (⌘Q), supprimer ce fichier **dans le
dossier temporaire** (jamais ailleurs), relancer : la photo n'est plus dans la
liste. Quitter, créer à la place un autre fichier de même nom (copier une autre
photo du dossier temporaire sous ce nom), relancer : la nouvelle photo est
« Sans décision ». La décision de l'ancienne reste dans le catalogue sans
s'attacher à elle. C'est voulu : aucune réattribution automatique. Le chantier
d'identité durable est suivi dans [`specs/README.md`](../README.md).

## Repartir de zéro (facultatif)

Comme dans la slice 001 : quitter la copie isolée puis supprimer uniquement son
conteneur de test, `~/Library/Containers/com.mediahub.MediaHubCulling.test/`.
Ne jamais supprimer le conteneur de l'application normale.
