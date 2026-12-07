# Vérification — Section Note compacte (037)

**Date** : 2026-12-07  
**Référence** : [`Maquette/droite-compact.png`](../../Maquette/droite-compact.png)

## Tests automatisés

| Suite | Résultat | Remarque |
|-------|----------|----------|
| `NoteCompactStarTests` | Vert | Parité `ThumbnailStarClick` |
| `NoteCompactStatusTests` | Vert | Priorités S11/S7, S2≠S10, review |
| `NoteCompactMenuTests` | Vert | Grant/activation selon modèle temporaire |
| `NoteCompactLayoutTests` | Vert | Pas de « / 5 », menu ≥ 28 pt (marker) |
| `NoteCompactSnapshotTests` | Vert avec `CULLING_NOTE_COMPACT_SNAPSHOT` | Skippé sans variable (1 test ignoré en filtre sans env.) |
| `swift build` | Vert | 2026-12-07 |
| Passe `swift test` complète | Vert | Session implémentation 037 ; `CullingCore` 394 tests, 0 échec (sortie suite) |
| Filtre `NoteCompact*` | Vert | 13 tests, 1 ignoré (snapshot sans env.), 0 échec |

## Captures hors écran (`CULLING_NOTE_COMPACT_SNAPSHOT`)

Générées dans `specs/037-section-note-compacte/captures/` :

| Fichier | État illustré |
|---------|----------------|
| `culling-seule.png` | Note locale, autorisation/activation manquante |
| `format-non-pris-en-charge.png` | PNG, « Dans Culling uniquement » |
| `notes-differentes.png` | Culling ≠ fichier |
| `selection-multiple.png` | Deux photos sélectionnées |
| `reference-maquette.png` | Copie de la maquette |

**Non généré automatiquement** : échec d’écriture vérifié, conflit de synchronisation (`ratingSync.conflict`), « Écrite dans le fichier » après écriture réelle.

## Essais manuels (`quickstart.md`)

| Contrôle | Fait | Distinct des tests |
|----------|------|---------------------|
| Parité étoiles 0→1→0, 3→1→0 | Non | — |
| Menu Annuler / Écrire / Résoudre | Non | — |
| ⓘ clavier + Échap | Non | — |
| VoiceOver menu et étoiles | Non | — |

## Réserves ouvertes

- Essai réel d’écriture JPEG/HEIC avec confirmation « Écrite dans le fichier ».
- Scénario échec (fichier verrouillé) et conflit sync dans la fenêtre.
- Registre complet `swift test` non relancé pour clôture formelle si la passe complète échoue ailleurs (hors slice).