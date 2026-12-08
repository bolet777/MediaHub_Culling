# Contrat : gestion du focus et retour à la grille

Ajustement du 2026-12-07, avant implémentation. Il remplace la décision « décisions, étoiles et gomme non focalisables » (clarification Q3 d'origine, `accessibilite.md`, `reglages.md`, research § 11, tâches T005, T036, T043).

## Principe

Les raccourcis de la grille (P, R, X, U, 1 à 5, 0) **ne changent pas** : ils n'agissent que si la grille est le premier répondeur (`DecisionShortcut.Environment.gridIsFirstResponder`). Mais décisions, gomme, étoiles, menus, interrupteur et réglages ne sont plus réservés à la souris et aux raccourcis : ils sont atteignables au clavier et à VoiceOver.

## Règles

| # | Situation | Comportement attendu |
|---|---|---|
| F1 | Tab depuis la grille | le focus entre dans l'inspecteur au premier contrôle de l'en-tête, focus cuivre visible ; Maj-Tab revient vers la grille |
| F2 | Ordre de tabulation | en-tête (menu « … », « 2 fichiers », sélecteur JPEG \| DNG, agrandir), gomme, Conserver, À revoir, Rejeter, étoiles (un arrêt par étoile, 28 × 28 pt au moins), menu de la note, ⓘ, sections et leurs « + », interrupteur, Réglages |
| F3 | Clic de souris sur une commande de l'inspecteur | l'action s'exécute, puis la grille reprend le clavier (`requestGridFocus`), comme aujourd'hui : P, R, X, 1 à 5 répondent aussitôt |
| F4 | Activation au clavier (Espace, Retour) ou par VoiceOver d'une décision, d'une étoile, de la gomme, du menu ou d'une section | l'action s'exécute **sans** reprendre le focus à la grille : il reste sur la commande, visible, pour enchaîner |
| F5 | Une décision avec « Avance automatique » change la photo | la commande est recréée ; la grille reprend le focus (`requestGridFocus`) et la nouvelle photo est annoncée par sa sélection |
| F6 | Les raccourcis alors que le focus est dans l'inspecteur | ils n'agissent pas (garde `gridIsFirstResponder` inchangée) ; la commande focalisée se déclenche par Espace ou Retour, libellé accessible = « Conserver, raccourci P » |
| F7 | Échap sur un contrôle de l'inspecteur sans élément ouvert | le focus retourne à la grille ; la sélection ne change pas |
| F8 | Ouverture d'un menu, d'un popover ⓘ ou de la feuille Réglages | rien n'est écrit ; Échap ferme l'élément le plus intérieur et rend le focus à son déclencheur |
| F9 | Un contrôle qui disparaît pendant qu'il a le focus (note, menu, « + » masqué par FR-034) | le focus passe à la grille, jamais à une zone morte |
| F10 | Clic sur l'interrupteur ou Réglages | comme F3 ; au clavier, comme F4 |

## Mise en œuvre prévue (présentation seulement)

- `AppModel.inspectorKeyboardActivation` : indicateur à usage unique, posé par un enrobage d'action quand l'activation ne vient pas d'un clic de souris (`NSApp.currentEvent` n'est pas un événement de pointeur). `decide`, `rate`, `decideGroup`, `rateGroup` et `releaseGroup` l'honorent dans leur `defer { requestGridFocus() }` : pas de reprise de focus si l'indicateur est posé et que la photo ne change pas (F4), reprise sinon (F3, F5).
- Aucune règle de décision, de note, de synchronisation ou de format ne change.

## Ce qui n'est pas démontrable hors écran

Les tests posent l'ordre de tabulation, le premier répondeur après un clic synthétique, après une activation synthétique au clavier et l'absence de reprise de focus. Ils ne prouvent ni le comportement réel du clavier système (Accès complet au clavier), ni VoiceOver, ni Voice Control. Ces essais restent **non faits** dans `verification.md` jusqu'à ce qu'une personne les exécute.
