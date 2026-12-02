# Specification Quality Checklist: Retrouver une photo renommée ou déplacée

**Purpose**: Validate specification completeness and quality before proceeding to implementation
**Created**: 2026-12-02
**Feature**: [spec.md](../spec.md)

**Statut (mis à jour)** : la livraison 1 est **implémentée et validée par l'utilisateur** (2026-12-02) ; la livraison 2 est **implémentée et validée par l'utilisateur** (2026-12-02, quatre contrôles) ; slice close. Cases cochées = vérifiées par relecture des documents ; cases non cochées = écart **déclaré**, pas oublié.

## Content Quality

- [ ] No implementation details (languages, frameworks, APIs) : **écart assumé**. Comme pour les slices 005 à 007, `spec.md` nomme des tables (`src_file_obs`, `cull_relocation`), la migration `v7-relocation` et `stat` dans ses exigences (FR-014, FR-016), parce que la contrainte de la slice porte sur les données de l'utilisateur et sur le catalogue. Le **vocabulaire produit** (photo, emplacement, rapprochement, proposition) est tenu en tête de spec.
- [x] Focused on user value and business needs
- [x] Written for non-technical stakeholders (les user stories, pas les FR)
- [x] All mandatory sections completed

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain (aucun ; les défauts D1 à D6 sont **à relire**, aucun n'est bloquant : `analysis.md`, section 4)
- [x] Requirements are testable and unambiguous (chaque FR a au moins une tâche de test : `analysis.md`, section 1)
- [x] Success criteria are measurable (SC-007 est une **mesure**, non une promesse ; SC-008 est **manuel**)
- [ ] Success criteria are technology-agnostic : **partiel** (SC-004 et SC-006 parlent de tables)
- [x] All acceptance scenarios are defined
- [x] Edge cases are identified (huit cas de la demande + écriture atomique, sidecar, Unicode, synchronisation non vérifiée, anciennes données)
- [x] Scope is clearly bounded (L1, L2, slices suivantes A à D : `research.md`, section 7)
- [x] Dependencies and assumptions identified

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows
- [ ] Feature meets measurable outcomes defined in Success Criteria : **L1 : vérifié par tests et mesures sur fichiers temporaires** (`verification.md`) ; SC-008 (manuel) **non fait** ; SC-001 à SC-004 de la L2 non évalués
- [ ] No implementation details leak into specification : voir la première case

## Garde-fous propres à la 008

- [x] Aucun chemin, nom, taille seule, date seule ni empreinte périmée n'est une preuve suffisante (R4)
- [x] Aucun cas non fiable n'est fusionné en silence (non résolu en L1 ; **proposé et jamais appliqué sans geste en L2**)
- [x] Aucune identité certaine n'est imposée aux anciennes données (`research.md`, section 9)
- [x] Une découverte incomplète, un volume absent ou différent ne supprime ni ne rapproche rien (R6, FR-006, FR-020)
- [x] Aucune écriture hors catalogue (R11, FR-014)
- [x] La migration et le retour arrière sont **testés sur catalogues temporaires** ; **jamais exécutés sur un catalogue réel**
- [x] Données de l'utilisateur et index recalculables sont séparés (`data-model.md`)
- [x] Pas d'empreinte ni de lecture de contenu en 008 ; hachage futur = slice avec progression et annulation
- [x] Limites et **non vérifié** déclarés (un seul système de fichiers, **APFS seul automatique**, HFS+, exFAT, réseau, synchronisation, VoiceOver, volume réel démonté ; liens durs ; même identifiant avec contenu changé)
- [x] Tests prévus sur fichiers et catalogues **temporaires** uniquement
- [x] Arrêt après la livraison 1 pour validation (reçue) ; arrêt après la livraison 2 pour validation finale (reçue) ; commit local unique à la clôture, aucun push
