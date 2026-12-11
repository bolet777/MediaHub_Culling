# Feature Specification : UX zone d'état — recherche par contenu

**Feature Branch** : `047-ux-zone-etat-recherche`

**Created** : 2026-12-11

**Status** : **Spécifiée (2026-12-11)** — plan, tâches, contrats, checklists ; **STOP implémentation** (passe speckit uniquement).

**Input** : Réorganiser **sans changer le comportement fonctionnel** (analyse, classement, seuil 046, modèle) tout ce qui s'affiche sous la barre de recherche en mode Contenu : une ligne compacte en situation normale, bandeaux prioritaires pour erreur / résultat faible, détails en popover, limites dans le champ, migration en Réglages.

**Références** : [042](../042-recherche-par-contenu/spec.md) ([interface](../042-recherche-par-contenu/contracts/interface.md)), [044](../044-analyse-arriere-plan/spec.md) ([état analyse](../044-analyse-arriere-plan/contracts/etat-analyse.md)), [046](../046-rien-ne-ressort/spec.md) ([interface](../046-rien-ne-ressort/contracts/interface.md)), [research.md](research.md) (inventaire), [07-slices-possibles.md](../../docs/05-recherche-semantique/07-slices-possibles.md) (048 = qualité requête).

## Décisions reçues (non rouvrables)

- Pastille **conservée** ; **même ligne** que le résumé : `[Contenu : … ✕]  {résumé}  {état analyse court}  Détails ▾  Tout effacer` (+ actions contextuelles Pause/Reprendre/Actualiser/Analyser).
- « Limites » → icône **ⓘ** dans le champ (feuille identique).
- Bannière copie modèle 045 → **Réglages > Avancé** uniquement (+ indicateur discret sur l'accès Réglages si pertinent).
- « Détails » → **popover** (comptes, vitesse, pause, liens Limites / réglages analyse).
- « Afficher 200 de plus » → **pied de la grille**.
- Pause/Reprendre / « Reprendre quand même » sur la **ligne** quand l'analyse tourne ou est en pause système.
- Fusion **couverture faible** (< 20 %, 046) + **analyse non lancée** : un message + **Analyser**.
- Bandeau 046 « Aucune photo ne ressort… » garde la **priorité** sur le résumé.
- Erreur bloquante modèle : **un** message, **un** bouton, **remplace** toute la zone d'état recherche.

## Clarifications

### Questions bloquantes (recommandation par défaut si silence)

| ID | Question | Recommandation |
|----|----------|----------------|
| Q-047-1 | « Tout effacer » sur la ligne retire-t-il **uniquement** la recherche contenu ou **tous** les filtres comme la chip row ? | **Contenu seulement** sur la ligne ; la chip row conserve « Tout effacer » pour l'ensemble des filtres (cohérence 026). |
| Q-047-2 | Indicateur discret migration 045 : où ? | **Point** cuivre sur le bouton « Réglages » du pied inspecteur (et entrée menu Réglages si ouvert depuis ailleurs) tant que `redundantImport` non traité. |
| Q-047-3 | Texte fusion couverture faible : garder le `%` (hors liste interdite 042 pour proximité) ? | **Oui** pour ce message d'**analyse** uniquement ; formulation : « Seulement {p} % des photos de cette vue sont analysées pour la recherche. » + **Analyser** (aligné 046 §1 P1, sans mot de certitude sur la proximité). |

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Lire l'essentiel en un coup d'œil (Priority: P1)

Avec une recherche « chien » active, analyse terminée, couverture suffisante, l'utilisateur voit **une seule ligne** : pastille, « 200 plus proches sur 9 971 », « Analyse terminée », **Détails**, **Tout effacer**. Hauteur ~ une ligne de texte.

**Independent Test** : tests de présentation avec doubles — matrice [contracts/etats-et-priorites.md](contracts/etats-et-priorites.md) état nominal → une ligne, hauteur ≤ 28 pt hors bandeau.

**Acceptance Scenarios** :

1. **Given** recherche active + analyse complète + E/T ≥ 20 % + match clear, **When** l'en-tête est rendu, **Then** pas de second bloc vertical sous la pastille (pas de rangée Limites, pas de rangée analyse séparée).
2. **Given** fenêtre 1 020 pt, **When** mesure layout hors écran, **Then** hauteur zone ≤ 28 pt (tolérance +4 pt Dynamic Type standard).

---

### User Story 2 — Priorités message unique (Priority: P1)

Erreur bloquante, couverture faible, bandeau 046, état analyse et résumé ne s'empilent pas hors combinaisons autorisées du contrat.

**Independent Test** : un test par cellule de la matrice priorités.

**Acceptance Scenarios** :

1. **Given** E/T < 20 %, **When** résultat affiché, **Then** message fusion analysé + bouton Analyser ; **pas** de bandeau 046 même si scores faibles.
2. **Given** E/T ≥ 20 % et weak match, **When** résultat affiché, **Then** bandeau 046 **sans** résumé proximité sur la même ligne (résumé masqué jusqu'à « Afficher quand même » ou requête nette).
3. **Given** modèle indisponible en recherche active, **When** rendu, **Then** zone remplacée par un bandeau unique + un bouton vers Réglages.

---

### User Story 3 — Détails et limites sans encombrer (Priority: P2)

Détails ouvre un popover avec comptes, ETA, pause, liens ; Limites via ⓘ dans le champ.

**Acceptance Scenarios** :

1. **Given** recherche active, **When** clic Détails, **Then** popover ancré (pas de feuille 360 pt) ; Tab atteint Pause puis lien Limites.
2. **Given** champ Contenu, **When** clic ⓘ, **Then** même contenu que l'ancienne feuille Limites.

---

### User Story 4 — Pied de grille pour pagination (Priority: P2)

« Afficher 200 de plus » n'apparaît plus sous les pastilles.

**Acceptance Scenarios** :

1. **Given** `canShowMore`, **When** grille affichée, **Then** bouton centré ou aligné au pied de la grille uniquement.

### Edge Cases

- Fenêtre étroite : troncature milieu de ligne ; Détails conserve au moins Pause et lien « Afficher dans Détails » pour actions qui ne tiennent pas.
- Recherche + **seule** pastille contenu : « Tout effacer » ligne = retirer contenu (Q-047-1 recommandé).
- `query.truncated` : mention courte en fin de ligne ou dans popover Détails si manque de place.
- Panneau carte mode Contenu **sans** recherche active : hors ligne unique ; reste sous le champ (non objectif −30 % hauteur sur ce panneau dans cette slice).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-047-01** : Une **ligne d'état unifiée** quand `isContentSearchActive`, composée au minimum de la pastille Contenu et d'un **seul** segment textuel principal (résumé **ou** état analyse **ou** message fusion couverture), sauf bandeau prioritaire.
- **FR-047-02** : Respecter la **matrice de priorités** [contracts/etats-et-priorites.md](contracts/etats-et-priorites.md) (erreur > faible 046 / couverture < 20 % > analyse S0–S6 > résumé).
- **FR-047-03** : Textes finaux et a11y dans [contracts/interface.md](contracts/interface.md) ; vocabulaire unique : **analysées**, **en attente**, **pas encore analysées** ; plus de mélange « restantes » / « non analysées » dans la zone.
- **FR-047-04** : **Détails** en popover ; contenu = comptes `DetailsFormatting` + état analyse complet + contrôles pause/reprise + liens Limites et Réglages analyse.
- **FR-047-05** : **Limites** uniquement via ⓘ champ ; retirer bouton Limites de la zone d'état.
- **FR-047-06** : **Migration 045** invisible dans l'en-tête recherche ; conserver actions Réglages existantes.
- **FR-047-07** : **Afficher 200 de plus** au pied de grille ; comportement 046 inchangé.
- **FR-047-08** : Aucune régression fonctionnelle 042/044/046 (classement, pause, seuils, atténuation).
- **FR-047-09** : Tests listés [contracts/validation.md](contracts/validation.md).

### Key Entities

- **Ligne d'état contenu** : vue pure dérivée de `ContentSearchStatusLineModel` ([data-model.md](data-model.md)).
- **Bandeau prioritaire** : erreur bloquante ou weak match 046 (existant, repositionné).
- **Popover détails** : surface transient, non modale.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-047-01** : En layout test 1 020 × 640, hauteur zone d'état recherche active (hors bandeau prioritaire) ≤ **28 pt** pour ≥ **90 %** des états de la matrice.
- **SC-047-02** : **0** régression sur tests 042–046 listés dans validation.md.
- **SC-047-03** : Inventaire : ≤ **2** messages redondants sur le même fait (audit research post-implémentation).
- **SC-047-04** : Chaque état matrice possède libellé VoiceOver documenté et testé.

## Assumptions

- Le panneau carte `ContentSearchStatePanel` (mode Contenu sans recherche validée) reste fonctionnellement identique ; compactage optionnel post-047.
- Slice **048** traitera la qualité des requêtes / reformulations ; hors 047.
- Dynamic Type : support jusqu'à +1 catégorie sans casser la hauteur cible (actions rabattues dans Détails).

## Maquettes ASCII (états — largeur normale ~1 020 pt)

Hauteur cible ligne : `┌───────────────────────────────────────────────  ~26pt ───┐`

### Nominal — résultat + analyse terminée

```
[ Contenu : chien ✕ ]   200 plus proches sur 9 971 · Analyse terminée     Détails ▾   Tout effacer
```

### Nominal — analyse en cours

```
[ Contenu : chien ✕ ]   200 plus proches sur 9 971 · Analyse en cours 1 204 sur 8 770     Pause   Détails ▾
```

### Couverture faible fusionnée (E/T < 20 %)

```
[ Contenu : plage ✕ ]   Seulement 6 % des photos de cette vue sont analysées pour la recherche.     Analyser   Détails ▾
```

*(Pas de bandeau « rien ne ressort » ; pas de « 200 plus proches » sur la même ligne.)*

### Bandeau 046 — résultat faible (E/T ≥ 20 %)

```
┌─ BANDEAU (~48pt) ─────────────────────────────────────────────────────────────┐
│ Aucune photo ne ressort nettement pour cette requête.                          │
│ Les photos ci-dessous sont les plus proches de votre description.  [Afficher quand même] │
└────────────────────────────────────────────────────────────────────────────────┘
[ Contenu : éléphant ✕ ]   (résumé masqué tant que bandeau affiché)              Détails ▾
```

### Erreur bloquante modèle

```
┌─ ZONE REMPLACÉE ──────────────────────────────────────────────────────────────┐
│ Le modèle de recherche n'est pas prêt.                    [ Ouvrir les réglages ] │
└────────────────────────────────────────────────────────────────────────────────┘
```

### Auto-démarrage (044)

```
[ Contenu : chien ✕ ]   L'analyse démarre dans 30 s     Annuler     Détails ▾
```

### Pause système

```
[ Contenu : chien ✕ ]   Analyse en pause — l'ordinateur chauffe 1 204 sur 8 770     Reprendre quand même   Détails ▾
```

### Actualiser disponible

```
[ Contenu : chat ✕ ]   200 plus proches sur 4 000 · Analyse terminée     Actualiser   Détails ▾   Tout effacer
```

### Classement en cours (transitoire)

```
[ Contenu : chien ✕ ]   ○ Classement des photos analysées…
```

### Champ recherche — Limites

```
┌ Nom │ Contenu │ Décrire ce que montre la photo…                              ⓘ  ✕ ┐
```

### Pied de grille — pagination

```
                    … photos …
┌──────────────────────────────────────────────────────────────────────────────────┐
│                        [ Afficher 200 de plus ]                                     │
└──────────────────────────────────────────────────────────────────────────────────┘
```

### Largeur étroite (~720 pt) — variante compacte

Voir [maquettes/largeur-etroite.md](maquettes/largeur-etroite.md).

## Dépendances

- **046** : bandeau faible, atténuation, seuil 20 % (comportement figé).
- **044** : états S0–S6, pause, auto-start.
- **045** : notices migration en Réglages seulement.