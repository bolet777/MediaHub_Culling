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

- Repères sous les étoiles : disque 16 pt, bande 18 pt, glyphes teintés (sauge `#8FAE93`, cuivre `#C8825F`, terracotta `#C98478`), pas de symbole blanc.
- Voile rejet : `imageLayer.opacity = 0.80` seulement si rejet + photo présente + image affichée ; nom, étoiles, icône, cadre à 1.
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

**Opacité voile** : valeur conservée à **0,80** ; la relecture visuelle ne justifie pas d'ajustement dans 0,75–0,85. Réserve : la fenêtre réelle et les vraies photos peuvent diverger des JPEG synthétiques des captures.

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