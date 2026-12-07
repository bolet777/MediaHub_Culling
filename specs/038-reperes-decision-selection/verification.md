# Vérification : Repères de décision et sélection

Date : 2026-12-07. Implémentation agent, sans commit ni installation dans `/Applications`.

## Analyse SpecKit (avant code)

| Artefact | État |
|---|---|
| `checklists/requirements.md` | coché (qualité de spec) |
| `checklists/presentation.md` | non coché (relecteur ; exigences jugées couvertes par spec/plan/research) |
| `checklists/accessibilite.md` | non coché (relecteur ; contrat `selection.md` + FR-014) |
| Couverture FR-001–FR-018 → tâches T001–T017 | complète |
| Écart constitution | cadre pêche → cuivre documenté dans `plan.md` |

## Exigences relues (implementation)

- Repères sous les étoiles : disque 16 pt, bande 18 pt, glyphes teintés (sauge `#8FAE93`, cuivre `#C8825F`, terracotta `#E09A88` sur disque `#4A342F`), pas de symbole blanc. Première livraison : `#C98478` / `#5A423D`.
- Voile rejet : `imageLayer.opacity = 0.50` seulement si rejet + photo présente + image affichée ; nom, étoiles, icône, cadre à 1. Première livraison : `0.80`, plage `0.75`–`0.85` close par le contrat.
- Cadre sélection : `#C8825F`, 3 pt principale / 1 pt secondaire ; coche pêche de groupe inchangée.
- Inspecteur : commandes en `Theme.copper` ; ligne d'état aux teintes de repère.
- Annonces : décision et sélection comme deux faits ; `prepareForReuse` remet voile, icône et cadre.
- Aucune modification de `ThumbnailLoader`, décisions, métadonnées ni scripts.

## Tests automatisés

Exécution du 2026-12-07 :

| Cible | Résultat |
|---|---|
| `swift test` | **1 766 tests**, 58 ignorés, **0 échec** (787 MediaHubCulling + 585 CullingMedia + 394 CullingCore) |
| `swift build` | réussi |
| Filtres quickstart (`DecisionMark*`, `DecisionVeil`, `DecisionSelectionChrome`, `DecisionCommandBronze`, `DecisionAccessibility`) | intégrés à la passe ci-dessus |
| `DecisionGridTests` / `DecisionPresentationTests` | 0 échec (régression teintes et symboles) |
| Mutation testing | non exécuté (hors périmètre tâche T017) |

Nouveaux fichiers : `DecisionMarkStyleTests`, `DecisionMarkGridTests`, `DecisionVeilTests`, `DecisionSelectionChromeTests`, `DecisionCommandBronzeTests`, `DecisionAccessibilityTests`, `DecisionMarkSnapshotTests` (ignoré sans variable d'environnement).

## Captures hors écran

Générées avec :

```bash
CULLING_DECISION_MARK_SNAPSHOT=specs/038-reperes-decision-selection/captures swift test --filter MediaHubCullingTests.DecisionMarkSnapshotTests
```

Fichiers dans `captures/` : `grille-decisions.png`, `grille-selection-mixte.png`, `grille-claire-sombre.png`, `liste-rejet.png`, `grille-etroite.png`, `grille-large.png`.

**Ce ne sont pas** l'essai de [quickstart.md](quickstart.md) sections 1–7. `Maquette/decision.png` n'a pas servi d'oracle.

### Relecture visuelle des captures (agent, 2026-12-07)

Essai limité aux PNG générés (pas la fenêtre AppKit interactive) :

| Critère | Grille claire / sombre | Liste |
|---|---|---|
| Coche sauge discernable à ~16 pt | oui (`grille-decisions.png`, `grille-claire-sombre.png`) | — |
| Horloge cuivre discernable | oui | — |
| Croix terracotta discernable | oui sur vignette sombre | oui (`liste-rejet.png`) |
| Voile uniquement sur la photo rejetée | oui (pavé intérieur plus sombre sur `sombre.jpg`) | oui (miniature seule) |
| Cadre cuivre sélection pleine opacité | oui (contour net sur sélection) | oui (bordure miniature) |
| Étoiles / texte / icônes non atténués | oui | oui |

**Opacité voile, première relecture** : valeur alors conservée à **0,80**. Cette relecture ne porte pas sur la révision ci-dessous. Les PNG de `captures/` montrent encore cette première livraison. Ils n'ont pas été régénérés.

## Révision du voile et de la croix

Date : 2026-12-07. Demande explicite, hors de la plage `0.75`–`0.85`.

- Couche image des rejets, grille et liste : `0.50`. Conserver, à revoir et sans décision restent à `1`.
- Nom, étoiles, icône et cadre restent à opacité `1`. Le cadre cuivre reste celui de la sélection.
- Croix : `#E09A88` sur `#4A342F`, contraste supérieur à la coche et à l'horloge. Symbole `xmark`, 9 pt, heavy.
- Aperçu détaillé, vue agrandie, comparaison, cache et fichiers non modifiés.

Tests ciblés du 2026-12-07, après `swift build` réussi : **32 tests, 0 échec** (`DecisionMarkStyleTests` 3, `DecisionVeilTests` 5, `DecisionSelectionChromeTests` 2, `DecisionMarkGridTests` 1, `DecisionChoiceStyleTests` 4, `DecisionCommandBronzeTests` 1, `DecisionAccessibilityTests` 2, `DecisionGridTests` 11, `DecisionPresentationTests` 3). Ils couvrent l’opacité 0,50, le contraste de la croix, la réutilisation, le rejet sélectionné et le passage rejeté → conservé. Passe complète non relancée pour cette révision. La première livraison de la slice comptait **1 766 tests**. Aucun commit, aucun push, aucune installation. Quickstart et VoiceOver toujours non faits.

## Révision du grand X

Date : 2026-12-07. Le grand X s’ajoute au voile 0,50 et à la petite croix. Il ne les remplace pas.

- Grille et liste, centré sur la vignette rejetée. Trait `#E09A88` à l’opacité `0.64`, halo `#4A342F` à `0.46`.
- Taille : 62 % du petit côté, trait `max(2,25 pt, 11 % du petit côté)`, halo `1,75` fois plus large, arrêt avant les 3 pt du cadre.
- Le cadre cuivre reste au-dessus, à pleine opacité. Le X n’est pas une vue : clic, glisser-déposer et étoiles inchangés.
- Retrait immédiat si la décision n’est plus rejeter, et à `prepareForReuse`.
- Absent de l’aperçu détaillé, de la vue agrandie et de la comparaison. Fichier, image décodée et cache inchangés.
- Les captures de `captures/` n’ont pas été régénérées : elles montrent encore le voile d’origine, sans ce X.

Tests ciblés du 2026-12-07 : **16 tests, 0 échec** (`DecisionRejectCrossTests` 5, `DecisionVeilTests` 5, `DecisionSelectionChromeTests` 2, `DecisionMarkStyleTests` 3, `DecisionMarkGridTests` 1). Ils couvrent la vignette de liste à 32 pt et une grande cellule, une photo claire et une photo sombre, le cadre cuivre, l’absence de vue supplémentaire, le clic, l’étoile, la petite icône hors de la photo, et le retrait à la réutilisation. Passe complète non relancée. Aucun commit, aucun push, aucune installation. Quickstart et VoiceOver toujours non faits.

## Révision bronze incrusté

Date : 2026-12-07. Le double trait terracotta (`0.64` et halo `0.46`) est remplacé par la variante 3 de `Maquette/bronzeincruste.png`.

- Une silhouette, opacité `0.50`, bronze `#5C4034`. `0.13` ne se lisait pas sur une photo claire déjà voilée. Le croisement n’est pas plus opaque que les bras.
- Bord intérieur vers `#2A1C16`, liseré vers `#E4D0C0`, sans relever cette opacité. Épaisseur `max(4 pt, 26 % du petit côté)`, diagonales du rectangle, coins arrondis de 10 pt.
- Le voile `0.50` reste sur la couche image seulement. Le calque du X reste à l’opacité 1.
- Cadre cuivre inchangé, au-dessus. Petite icône, nom et étoiles inchangés.
- Pas de filtre sur la photo. Fichier, image décodée et cache inchangés.
- Compromis : ce n’est pas une gravure des pixels. Le relief de la maquette est un changement de teinte sur le bord du X. Le coin du dessin est un arrondi circulaire ; le masque continu de la vignette fait la découpe visible.

Captures hors écran, pas un essai dans la fenêtre : [captures/hors-ecran-bronze/](captures/hors-ecran-bronze/). Les PNG plus anciens de `captures/` montrent encore le X d’avant. Quickstart et VoiceOver toujours non faits.

Tests ciblés du 2026-12-07, après `swift build` réussi : **17 tests, 0 échec** (`DecisionRejectCrossTests` 6, dont les captures hors écran, `DecisionVeilTests` 5, `DecisionSelectionChromeTests` 2, `DecisionMarkStyleTests` 3, `DecisionMarkGridTests` 1). Ils couvrent la liste à 32 pt, une grande cellule, le portrait et le paysage, une photo claire et une photo sombre, le cadre cuivre, le clic, l’étoile, la petite icône hors de la photo, et le retrait à la réutilisation. Passe complète non relancée. Aucun commit, aucun push, aucune installation.

## Essais réels (non automatisés)

| Essai | Statut |
|---|---|
| [quickstart.md](quickstart.md) §1–7 (vraie fenêtre, `./Scripts/run-app.sh`) | **non réalisé** |
| VoiceOver (§6) | **non réalisé** |
| Contraste système « augmenter le contraste » / « différencier sans la couleur » dans la fenêtre | **non réalisé** |
| Photothèque personnelle | **non utilisée** (données synthétiques / temporaires seulement) |

## Réserves ouvertes

- Clôture technique possible sur tests + captures ; acceptation produit attend une passe manuelle quickstart et VoiceOver.
- Le cadre de sélection n'est plus pêche : comportement attendu par `Maquette/decision.png`, pas par l'ancien rendu `maquette2` seul.