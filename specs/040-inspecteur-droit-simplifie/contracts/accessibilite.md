# Contrat : accessibilité, clavier et focus

## Libellés accessibles

| Commande | Libellé | Valeur |
|---|---|---|
| Gomme de décision | « Retirer la décision » (nouveau ; l’ancien libellé « Sans décision, raccourci U » devient l’aide) | « Sans décision » ou la décision courante |
| Bouton Conserver / À revoir / Rejeter | `DecisionChoiceCopy.accessibilityLabel` (existant) : « Conserver, raccourci P » / « À revoir, raccourci R » / « Rejeter, raccourci X. Ne supprime pas la photo. » | `DecisionChoiceCopy.selected` / `notSelected` (existants) |
| Groupe de décision | « Décision » | « Conservée », « À revoir », « Rejetée », « Sans décision », « Décisions variées » |
| Étoile n | `DecisionRatingCopy.starLabel(n)` ; l’étoile 1 à 1 : « Noter 1 étoile, retire la note » (`NoteCompactPresentation.starAccessibilityLabel`) | — |
| Menu de la note | « Options de la note » | « à traiter » si attention |
| ⓘ de la note | « Détails de la note » | — |
| Statut de la note | statut court | — |
| Menu de l’en-tête | « Actions du fichier » (photo) ou « Actions du couple » ; absent sans action (FR-034) | — |
| « 2 fichiers » | « 2 fichiers » | « déplié » / « replié » |
| Sélecteur JPEG \| DNG | « Fichier consulté » ; segments « Voir le JPEG » et « Voir le DNG » (noms actuels de 039, texte visible « JPEG » et « DNG ») | « Consulté : JPEG » ou « Consulté : DNG » |
| Agrandissement | « Agrandir » | — |
| Section | titre de la section | « dépliée » / « repliée » + résumé |
| « + » des mots-clés | « Ajouter un mot-clé » (existant) | — |
| « + » des collections | « Ajouter à une collection » (existant, une photo) ; `GroupActionText.addMenu` (groupe) | — |
| Interrupteur | « Avance automatique » | « activée » / « désactivée » |
| Réglages | « Réglages de l’inspecteur » | — |

Les libellés « Actions du fichier », « Actions du couple », « Fichier consulté » et « Agrandir » sont nouveaux, de même que les valeurs « replié », « déplié », « activée », « désactivée » quand le système ne les fournit pas déjà ; ils sont listés dans [correspondance.md](correspondance.md) § 9.

## Chaîne de tabulation

| Atteignable par Tab (focus cuivre visible) | Non atteignable par Tab (équivalent) |
|---|---|
| menu « … » de l’en-tête ; « 2 fichiers » ; segments JPEG \| DNG ; agrandissement ; **gomme ; boutons de décision (P, R, X) ; étoiles (un arrêt par étoile)** ; menu « … » de la note ; ⓘ ; en-têtes de section ; « + » ; « +N » ; Réglages ; interrupteur | aucun contrôle de l’inspecteur n’est réservé à la souris ; les raccourcis de la grille restent un équivalent supplémentaire |

Ordre de tabulation : en-tête, aperçu et sélecteur, décision, note, sections dans l’ordre, pied. Gestion du focus et retour à la grille : [focus.md](focus.md) (ajustement du 2026-12-07).

## Échap et retour du focus

Échap ferme l’élément ouvert le plus intérieur — popover ⓘ, feuille Réglages, menu, sélecteur de mots-clés — et rend le focus à son déclencheur. Il ne ferme pas l’inspecteur ni ne change la sélection ; hors élément ouvert, il garde le comportement actuel (vue agrandie, comparaison, sélection).

## Cibles et lisibilité

- Aucune cible interactive inférieure à 28 × 28 pt ; boutons de décision ≥ 36 pt de haut ; segments ≥ 32 pt.
- Pas de réduction de police sous celles d’aujourd’hui : titres 15 pt, corps 12 à 12,5 pt, tertiaire 11,5 pt.
- Contraste : textes `Theme.textPrimary`, `textSecondary` ; le tertiaire reste réservé aux informations d’appoint. L’état n’est jamais porté par la seule couleur.

## Test

`InspectorAccessibilityTests` (libellés et valeurs ci-dessus), `InspectorFocusTests` (liste focalisable ou non, Échap et retour du focus), `InspectorTargetSizeTests` (≥ 28 pt, ≥ 36 pt, pas inférieur à l’actuel). Existants : `DecisionAccessibilityTests` (à adapter et consigner).
