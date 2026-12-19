# Tasks: Barre d'outils macOS native

**Input**: [spec.md](spec.md)

## Phase 1 : avant le code

- [x] T001 Spécification, décisions D1 à D7.
- [x] T002 `LibraryToolbarCharacterizationTests` : 9 tests, verts sur le code d'avant (SC-001).
- [x] T003 Sonde `ToolbarBridgingChromeTests` : pont des scènes, marqueur dans la barre, vrai clic, menu natif lu ouvert. Verte.
- [x] T004 Les deux classes sont inscrites dans `Scripts/test.sh` (profil fast pour la caractérisation, groupe série pour la sonde) et dans `Tests/README.md`.
- [x] T005 **Accord de l'auteur avant tout code de production.**

## Phase 2 : support de test et tests rouges

- [x] T006 Support partagé : montage d'`AppWindowRoot` avec le pont, recherche des marqueurs depuis le cadre de la fenêtre, `openAndRead` pour les menus natifs (repris de la sonde).
- [x] T007 `LibraryToolbarChromeTests` (US1, US3, US4, US5) : rouge sur le code d'avant.
- [x] T008 Abandon du brouillon au choix d'une option (FR-009) : `FilterSessionFlowTests` et `LibraryPresentationModelTests` réécrits, rouges.

## Phase 3 : code

- [x] T009 Chrome de la fenêtre (FR-001) : retrait de `hiddenTitleBar`, `.toolbar(.hidden)`, `TitleBarSpace`, `contentTopInset` ; `.windowToolbarStyle(.unified)`.
- [x] T010 Titre et sous-titre (FR-002) sur la colonne de détail.
- [x] T011 `LibraryToolbar.swift` (FR-004 à FR-008) : champ sans sélecteur, segmenté Nom/Contenu, Filtres, menus natifs Trier et Affichage.
- [x] T012 Abandon au choix (FR-009) dans `AppModel+FilterHeader.swift`.
- [x] T013 Retraits (FR-010, D4) : `HeaderMenuButton`, `FilterSearchRow`, `openMenu`, `open`, `closeMenu`, `togglePresentationMenu`, `closePresentationMenu`, `LibraryPresentationMenu`, les `zIndex` liés. Plafond d'`AppModelLineCeilingTests` abaissé.
- [x] T014 Contenu sous la barre (FR-011, FR-012) : retrait de la ligne du titre, « Collection intelligente… » dans la rangée des pastilles.
- [x] T015 Ancre du panneau Filtres (FR-013).
- [x] T016 Visionneuse et comparaison : titre seul (FR-014).
- [x] T017 ⌘F (FR-015) : jeton dans `FilterBarModel`, élément « Rechercher… » / « Find… » (2 chaînes).

## Phase 4 : tests adaptés et clôture

- [x] T018 Tests d'interface adaptés selon [verification.md](verification.md). Chaque ligne y est confirmée ou corrigée.
- [x] T019 Sabotages, dont celui de `ContentSearchChromeTests` (SC-002).
- [x] T020 `./Scripts/test.sh full` (SC-004), lignes (SC-005).
- [ ] T021 Contrôle manuel par l'auteur (SC-006) :
  1. Fenêtre à 1 020 × 640 : menu » lisible en français et en anglais (`CULLING_FORCE_LANGUAGE=en`).
  2. Plein écran : la barre se montre au survol, le panneau Filtres reste placé.
  3. ⌘F depuis la grille, puis Échap.
  4. VoiceOver sur le titre, le sous-titre et chaque commande.
  5. Visionneuse et comparaison : titre seul.
  6. Panneau Filtres ouvert : clic dans la barre (recherche, Trier, Affichage).
  7. Mode sombre : pas de couture entre la barre, la grille et la colonne d'aperçu.
- [ ] T022 Commit local après validation.
