# Contrat : zone Décision compacte

Références : C-20 à C-29 de [correspondance.md](correspondance.md). Slices d’origine : 002, 011, 038, 039.

## Disposition

```
Décision                                   ⌫
[ ✓ Conserver ] [ ? À revoir ] [ ✕ Rejeter ]
Décisions variées : conservées 1 · rejetées 1      (seulement si variées)
⚠ avertissement de la décision écrite + actions     (seulement si pickNotice)
```

- Titre « Décision », 15 pt semi-gras, trait d’en-tête (`isHeader`).
- Gomme (`decision-choice-clear`, icône `eraser`) à droite du titre, zone 32 × 32 pt, libellé accessible « Retirer la décision », aide « Sans décision, raccourci U ». Inactive (atténuée) sans décision ; elle reste présente.
- Trois boutons (`decision-choice-keep|maybe|reject`) en ligne, largeur égale, hauteur 36 pt minimum, symbole puis libellé, 12,5 pt. `DecisionChoiceStyle.resolve` fournit contour, marque (`decision-active-mark`), graisse et couleurs. La réserve de marque est la même pour les trois, pour que l’état actif ne change aucune géométrie.
- Aucune lettre de raccourci sur la face. Libellé accessible et aide : `DecisionChoiceCopy.accessibilityLabel` actuel (« Conserver, raccourci P », « À revoir, raccourci R », « Rejeter, raccourci X. Ne supprime pas la photo. »), inchangés.

## États

| Contexte | Boutons | Gomme | Ligne sous les boutons |
|---|---|---|---|
| Photo sans décision | aucun actif | inactive, valeur « Sans décision » | aucune |
| Photo avec décision | un actif | active, valeur = décision | **aucune** (la ligne « Conservée » disparaît) |
| Groupe ou couple, décisions identiques | un actif | active | aucune |
| Groupe ou couple, décisions différentes | aucun actif | active | « Décisions variées : … » (`GroupActionText.decisionSummary`) |
| Groupe sans aucune décision | aucun actif | inactive | aucune |
| Photo indisponible ou illisible | actifs (la décision reste possible comme aujourd’hui) | selon décision | message d’indisponibilité dans l’en-tête |
| Aucune sélection | colonne absente | — | — |
| `pickNotice` présent | inchangé | inchangé | `PickNoticeView` : message + actions, non replié |

## Taille de texte et accessibilité

- `DecisionChoiceMetrics.scale` s’applique : texte `12,5 × min(échelle, 1,35)`, icône `18 × min(échelle, 1,2)`.
- Si le libellé ne tient plus sur une ligne à 85 % de sa taille, le bouton passe en mise en page verticale (symbole au-dessus du libellé) ; aucune troncature du libellé.
- Boutons, gomme et étoiles atteignables par Tab et VoiceOver (ajustement du 2026-12-07) ; les raccourcis P, R, X, U, 1–5, 0 restent gardés par la grille ; focus et retour : [focus.md](focus.md).
- Contraste renforcé et « sans la couleur » : `DecisionChoiceStyle` fait distinguer l’état actif par contour, marque et graisse, pas seulement la teinte.

## Effets

Inchangés : `model.decide(_:)`, `DecisionAction.clear`, gardes de sélection, avance automatique, annulation, écriture de la décision dans l’image (`DecisionPickSync`) et ses avertissements. L’ordre d’exécution ne change pas : décision, puis avance.

## Test

- `InspectorDecisionTests` : une ligne, trois boutons ≥ 36 pt, aucune ligne « Conservée », valeur accessible, gomme, libellés avec raccourci, divergences, `pickNotice` visible et actif.
- Existants à adapter et consigner : `DecisionCommandBronzeTests`, `DecisionPresentationTests`, `DecisionAccessibilityTests`, `InspectorLayoutTests`, `DecisionRejectCrossTests` (géométrie et libellé de carte seulement).
