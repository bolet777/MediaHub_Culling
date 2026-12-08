# Contrat : pied de panneau et réglages

Références : C-29, C-60 à C-63 de [correspondance.md](correspondance.md).

## Pied (`inspector-footer`)

```
─────────────────────────────────────
→ Avance automatique        [ ● ]        ⚙ Réglages
```

- Filet `Theme.separator` au-dessus ; fond du panneau ; padding 12 pt ; hauteur d’environ 52 pt.
- « Avance automatique » : icône `arrow.right`, texte 12,5 pt, interrupteur (`decision-advance`), cuivre quand actif. Zone cliquable de tout le libellé.
- « Réglages » : bouton discret avec icône `gearshape`, libellé accessible « Réglages de l’inspecteur », zone 32 × 32 pt au moins (`inspector-settings`).
- Le pied est **hors défilement** tant que le contenu défilant dispose d’au moins 120 pt ; en dessous, il défile avec le contenu.

## Interrupteur « Avance automatique »

| Élément | Règle |
|---|---|
| Préférence | `advanceAfterDecision` (UserDefaults, clé inchangée) |
| Effet | « Après « Conserver », « À revoir » ou « Rejeter », la photo suivante est sélectionnée » ; jamais après « Sans décision » ; inchangé |
| Inhibitions | comparaison ouverte, sélection de deux photos ou plus : interrupteur inactif ; la phrase actuelle reste visible sous le pied quand il est inactif (`CompareText.advanceDisabled` « Inactif pendant la comparaison », ou `GroupActionText.noAdvance`) |
| Aide | l’aide actuelle de `DecisionAdvanceToggle.advanceHelp` (au survol et description accessible), selon le même ordre de priorité (groupe, comparaison, règle générale) |
| Style | `Toggle` en `.switch` à la place de `.checkbox` ; seule la forme change |
| Valeur accessible | « activée » / « désactivée » |
| Migration | aucune : la valeur lue au lancement est celle d’avant |

## Feuille « Réglages de l’inspecteur »

- `popover` ancré sur « Réglages » (bord supérieur), 280 pt de large, titre « Réglages de l’inspecteur ».
- Contient « Calculer à la sélection » (`technical-reading-automatic`) avec sa valeur actuelle et son aide actuelle (`TechnicalAutomaticToggle`), préférence `automaticTechnicalReading`, comportement de la slice 015 inchangé (`TechnicalAutomaticAppTests`).
- Échap ferme la feuille et rend le focus à « Réglages ». Ouvrir la feuille n’écrit rien ; basculer la valeur n’écrit que la préférence.
- Aucun autre réglage n’est ajouté.

## Focus

Voir [focus.md](focus.md) (F3, F4, F10) : après un clic de souris sur l’interrupteur ou sur « Réglages », la grille reprend le clavier (`requestGridFocus`) ; au clavier, le focus reste visible sur le contrôle. L’interrupteur est atteignable par Tab ; le repli `focusable(false)` n’est plus retenu.

## Test

`InspectorFooterTests` (présence sans défilement sections ouvertes, interrupteur inchangé de comportement, inhibition en comparaison et en groupe, préférence persistée sans migration, repli en fenêtre basse), `InspectorSettingsTests` (feuille, valeur, aide, Échap et retour du focus). Existants conservés : `TechnicalAutomaticAppTests`, `DecisionShortcutTests` (avance).
