# Contrat : sélection multiple et actions groupées

**Date** : 2026-12-02. **Statut** : brouillon à relire. Ce contrat fixe les **gestes**, les **touches**, les **textes** et les **états** observables. Les tests de `plan.md` le citent ; un texte qui change ici change **aussi** son test.

## 1. Gestes dans la grille (souris)

| Geste | Effet | Spec |
|---|---|---|
| Clic | `{p}`, principale `p` | FR-001 |
| ⌘-clic sur une photo non sélectionnée | ajoute `p` (principale, ancre) | FR-002 |
| ⌘-clic sur une photo sélectionnée | la retire ; nouvelle principale = dernière ajoutée encore présente | FR-002 |
| ⇧-clic | remplace par la plage ancre → `p` (grille affichée) | FR-003 |
| ⌘⇧-clic | ajoute la plage à la sélection | FR-003 |
| Clic en zone vide | vide la sélection ; **inchangé** avec ⌘ ou ⇧ | FR-006 |
| Double-clic (sans modificateur) | ouvre la vue agrandie sur la photo double-cliquée, sélection `{photo}` | FR-011 |
| Double-clic avec ⌘ ou ⇧ | n'ouvre rien | FR-011 |

Le clic donne le focus à la grille. **Aucun** geste n'écrit dans le catalogue.

## 2. Touches (grille premier répondeur)

| Touche | Garde | Effet |
|---|---|---|
| ⌘A | **⌘ seul**, pas de répétition, grille premier répondeur, fenêtre principale et active, ni feuille ni modal | sélectionne toutes les photos du résultat affiché, y compris hors écran (FR-004). Un résultat vide vide la sélection. Aussi **Édition > Tout sélectionner** (même chemin ; un champ de texte garde le sien). |
| Échap | garde de la 010 (`viewerKey == .escape`) | 1) retire la marque « À comparer » s'il y en a une ; sinon 2) réduit la sélection multiple à la principale ; sinon n'est pas pris |
| ← → ↑ ↓ | aucun modificateur bloquant (⇧ n'en est pas un) | sélection = `{voisine de la principale}` ; ⇧ tenu : même effet (D2) |
| `P` `R` `X` `U` | `DecisionShortcut.isAllowed` (002), **inchangée** | 0-1 photo : 002 inchangée ; **≥ 2** : décision groupée (FR-016) |
| Espace | garde de la 009 | ouvre la vue agrandie sur la principale ; sélection `{principale}` (D4) |
| `C` | garde de la 010 | **exactement une** photo sélectionnée : comme la 010 ; **≥ 2** : **aucun effet**, marque inchangée |
| ⌘Z | chaîne de répondeurs (menu Édition) | annule la dernière décision groupée si elle est encore valable (FR-022) |

**Aucune touche** de cette slice n'agit : dans un champ de saisie (le champ est premier répondeur) ; avec une feuille ou un panneau modal ; fenêtre inactive ; touche répétée ; focus ailleurs que dans la grille.

## 3. Compteur et message de résultat

### Compteur (visible à partir de **deux** photos)

| Situation | Texte |
|---|---|
| 2 ou plus | « **12 photos sélectionnées** sur 240 affichées » |
| Un compte de 1 | **aucun compteur** |

Placé au-dessus de la grille (bandeau comme la marque de la 010), avec l'aide courte « Échap : revenir à une seule photo ». Valeur accessible : « 12 photos sélectionnées sur 240 ». Le panneau de droite répète « 12 photos sélectionnées ».

### Message de résultat (non modal, ne vole pas le focus)

| Cas | Texte exact |
|---|---|
| Décision, cas général | « **12 photos rejetées.** » (`conservées`, `à revoir`, `rejetées`) ; « Décision retirée de 12 photos. » pour « Sans décision » |
| Avec photos déjà dans l'état | suffixe : « 3 l'étaient déjà. » (« 1 l'était déjà. ») |
| Rien à changer | « Rien à changer : les 12 photos étaient déjà rejetées. » / « … n'avaient déjà aucune décision. » |
| Photos disparues | suffixe : « 2 photos n'existent plus : ignorées. » (« 1 photo n'existe plus : ignorée. ») |
| Cible entièrement absente | « Aucune des 12 photos n'existe plus. Rien n'a été modifié. » |
| Erreur d'écriture | « Les décisions n'ont pas pu être enregistrées : *cause*. Aucune des 12 photos n'a été modifiée. » |
| Ajout | « **12 photos ajoutées à « Lieux ».** » + « 3 y étaient déjà. » |
| Rien à ajouter | « Rien à ajouter : les 12 photos sont déjà dans « Lieux ». » |
| Ajout annulé par une erreur | « Les photos n'ont pas pu être ajoutées à la collection : *cause*. Rien n'a été ajouté. » (cause : `CollectionText.message(for:)` ou `localizedDescription`) |
| Après « Annuler » | « Décisions précédentes rétablies pour 12 photos. » (+ suffixe des photos disparues) |

Le **singulier** s'applique à **1**. « Annuler » (bouton) n'apparaît que sur un message de **décision** réussi qui a **changé** au moins une photo. Un bouton de fermeture existe toujours. **Les noms de collection** sont **tronqués sur une ligne** dans l'interface et **intacts** dans la valeur accessible.

## 4. Panneau de groupe (deux photos ou plus)

Ordre, de haut en bas, **à la place** de `DecisionPanel` et de `CollectionMembershipPanel` :

1. Titre « **12 photos sélectionnées** ».
2. **État du groupe** : « Toutes : conservées » (uniforme) **ou** « **Décisions variées** : conservées 5 · à revoir 2 · sans décision 3 » (mixte ; comptes **non nuls** seulement).
3. Quatre boutons **Conserver, À revoir, Rejeter, Sans décision** (touches `P R X U` dans l'infobulle). Un bouton est **marqué actif** seulement si l'état est uniforme et correspond. Aucun bouton actif en état mixte.
4. Ligne d'aide : « Sans effet d'avance automatique. » (case d'avance grisée, comme pendant la comparaison).
5. Menu « **Ajouter la sélection à une collection…** » : les collections manuelles de la bibliothèque ; **aucun** « Nouvelle collection… » (D3) ; **aucune** croix de retrait (FR-024).
6. Sous le titre « **Photo principale : nom** » : aperçu, mots-clés, personnes (**inchangés**, de la photo principale).

Les boutons et le menu ne prennent **pas** le focus ; le clavier revient à la grille après chaque action. « Retirer de la collection » de la barre est **grisé** avec l'infobulle « Sélectionnez une seule photo pour la retirer d'une collection. ».

Avec **0 ou 1** photo, le panneau est **celui d'aujourd'hui**, sans aucune différence.

## 5. Vignettes

| État | Rendu | Accessibilité |
|---|---|---|
| Non sélectionnée | comme aujourd'hui | comme aujourd'hui |
| Principale | cadre épais (comme aujourd'hui) | + « sélectionnée, photo principale » **seulement** si la sélection compte plusieurs photos |
| Sélectionnée, non principale | cadre fin **et pastille cochée** | + « sélectionnée » |

Aucune distinction par la couleur **seule**.

## 6. États observables et transitions

| Événement | Sélection après | Message de résultat |
|---|---|---|
| Changement de vue, filtre, période, collection, personne, bibliothèque | principale seule si affichée, sinon vide | **reste** (sauf bibliothèque : fermé) |
| Actualisation de la grille | intersection avec la grille ; jamais d'ajout | reste |
| Ouverture de la vue agrandie (Espace, double-clic) | `{principale}` | reste |
| Ouverture de la comparaison | `{photo active}` (010) | reste |
| Retour de la vue agrandie / comparaison | `{photo active ou vue}` (comme 009 / 010) | reste |
| Action groupée réussie | **inchangée** | remplace le précédent |
| Action groupée en erreur | **inchangée** | erreur |
| « Annuler » | **inchangée** | « Décisions précédentes rétablies… » |
| Autre décision écrite (une photo ou un groupe) | selon la règle | « Annuler » **retiré** ; le texte reste jusqu'à fermeture ou remplacement |

## 7. Erreurs et photos disparues : règle unique

- **Disparue** (absente du catalogue à l'écriture) : **ignorée, dite**, les autres écrites. Jamais silencieux.
- **Toute autre erreur** (disque, base, collection supprimée ou non manuelle, photo d'une autre bibliothèque) : **tout annulé**, dit, la sélection **inchangée**, aucun déplacement, aucune avance.

## 8. Ce que cette slice **ne fait pas**

Retrait groupé ; ⇧ + flèches ; nouvelle collection avec la sélection ; glisser-déposer ; suppression, déplacement, export de fichier ; modification de mots-clés, de personnes ou de métadonnées ; plusieurs niveaux d'annulation ; sélection persistée entre deux lancements.
