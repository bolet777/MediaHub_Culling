# Contrat : zone Note compacte et statuts

Références : C-30 à C-43 de [correspondance.md](correspondance.md). Reprend [037 — statuts](../../037-section-note-compacte/contracts/statuts.md), [actions](../../037-section-note-compacte/contracts/actions.md) et [étoiles](../../037-section-note-compacte/contracts/etoiles.md).

## Disposition

```
Note   ★ ★ ★ ☆ ☆                           …
ⓘ  Dans Culling uniquement                      (statut court ; ⓘ si un détail existe)
JPEG écrit · DNG : dans Culling uniquement      (bilan par fichier, couple seulement)
```

Titre « Note » (trait d’en-tête), cinq étoiles (zones d’au moins 28 pt), menu « … » (`note-options-menu`, libellé « Options de la note », 32 × 32 pt). Statut : icône 16 pt, texte 12 pt, ⓘ 28 × 28 pt qui ouvre le détail en `popover`. La zone Note est la même pour une photo seule, un couple et un groupe ; seuls le statut et le menu diffèrent.

## Étoiles

Comportement de la slice 037, inchangé : un clic sur l’étoile n applique n ; un clic sur l’étoile 1 quand la note est déjà 1 retire la note (jamais un rejet) ; état mixte : aucune étoile pleine, pas de fraction ; parité avec `ThumbnailStarClick` ; raccourcis 1 à 5 et 0 ; étoiles atteignables par Tab (un arrêt par étoile, 28 × 28 pt au moins) et par VoiceOver ([focus.md](focus.md)).

## Statuts d’une photo seule (S0 à S17 de 037, plus un statut nouveau)

S0 à S17 : libellé, icône, détail et action de 037, **inchangés**. Seul S7 est précisé :

| ID | Condition | Statut court | Présentation |
|---|---|---|---|
| S7 | écriture vérifiée, relecture concordante, pas de conflit ni de différence, **fichier inchangé depuis l’écriture** | « Écrite dans le fichier » | calme (icône coche, texte secondaire) |
| S7a *(nouveau)* | écriture vérifiée, relecture concordante, mais taille ou date du fichier différentes de celles adoptées, ou taille et date de la photo non connues alors qu’une taille adoptée l’est | « Fichier modifié depuis l’écriture » | attention |
| S7b *(nouveau)* | écriture vérifiée, relecture concordante, mais aucune taille adoptée n’est connue | « État du fichier non confirmé » | attention |

Le détail ⓘ de S7a et S7b est `FileWriteCopy.caption` actuel (« Le fichier a changé depuis cette écriture. », « L’état du fichier n’est pas confirmé. »), inchangé. Le calcul de péremption est celui de `FileWriteCopy.stale`, exposé en interne sous la forme `FileWriteCopy.freshness` (même partition que `verifiedLine`) ; aucune lecture de fichier à l’affichage.

**Présentation d’attention** (FR-017) : les statuts `syncConflict`, `notesDiffer`, `writeFailed`, `readDisagrees`, `sidecarKeeps`, les cinq `review…` (S13 à S17) et les nouveaux S7a et S7b gardent l’icône que leur donne `NoteCompactPresentation` aujourd’hui, en teinte `Theme.peach`, avec le texte en `Theme.textPrimary` ; le menu « … » porte un point d’attention (décoration non interactive, valeur accessible « à traiter »). Les statuts calmes (`unrated`, `cullingOnly…`, `pendingWrite`, `writingNow`, `writtenVerified`) restent en `Theme.textTertiary`. L’attention ne dépend pas de la seule teinte : l’icône et le libellé diffèrent.

## Statuts d’un groupe ou d’un couple

| Contexte | Statut court | Détail |
|---|---|---|
| Notes identiques | `GroupRatingSummary.stateName` (S19) | aucun |
| Notes différentes | `GroupRatingSummary.mixedPhrase` (S18) | aucun |
| Couple, bilan d’un membre écrit | statut ci-dessus + ligne de bilan par fichier (`CoupleWriteReport`), **catégorie note seulement** ; le bilan d’une décision ou de mots-clés n’y est jamais montré (FR-033) | — |

En groupe ou en couple, aucun statut d’écriture de fichier n’est calculé : le `FileWriteRecord` d’un membre n’est jamais présenté comme celui du groupe (FR-027).

## Menu « Options de la note »

Entrées de 037 (`NoteMenuActionID`), mêmes libellés, conditions, confirmations (`NotesWriteAlert.confirm`, panneau de `grantWriteAccess`). Ajouts de **placement** seulement (le menu ne change pas d’ordre pour une photo seule) :

| Contexte | Entrées |
|---|---|
| Photo seule | Dans l’ordre de `resolveActions` (inchangé) : choisir le dossier (A4) ; activer ou désactiver l’écriture (A5) ; écrire ou réessayer (A1, A2) ; annuler l’écriture (A3) ; en différence ou conflit, écrire la note de Culling (A7) et reprendre la note du fichier ou du sidecar (A8), sinon reprendre la note du fichier (A6) |
| Groupe ou couple | « Sans note, raccourci 0 » (`rateGroup(nil)`), « Reprendre la note du fichier » si `canReleaseGroupNote` |
| Aucune entrée applicable | le menu « Options de la note » n’est pas affiché (FR-034) ; si le statut demande une attention sans action, il reste visible dans la ligne de statut |

Ouvrir le menu n’exécute aucune entrée. Une entrée n’écrit qu’une fois choisie. Les écritures déclenchées automatiquement par l’accord de notes restent celles d’aujourd’hui.

## Écriture ancienne

Une écriture dont la réponse arrive après un changement de sélection n’est jamais montrée comme l’écriture de la photo actuelle : l’état affiché est toujours celui de `selectedPhotoID` (inchangé). Une écriture vérifiée plus ancienne que le fichier ne produit pas S7 (S7a ou S7b).

## Test

- `InspectorNoteStatusTests` : S7, S7a, S7b ; S7 n’est jamais produit quand `writtenFileFreshness != .fresh` (propriété sur des combinaisons) ; présentation d’attention par statut ; point d’attention du menu.
- `InspectorNoteMenuTests` : entrées et conditions par contexte ; menu absent quand il n’y a aucune entrée ; aucune écriture à l’ouverture (compte de `writeSelectedFileRating`, fichier inchangé).
- `InspectorNoteStarTests` : clics, reclic sur 1, mixte, parité avec la vignette.
- Existants conservés tels quels : `NoteCompactStatusTests`, `NoteCompactMenuTests`, `NoteCompactStarTests`, `InspectorRatingClickTests`, `NotesWriteActivationTests`. À adapter et consigner : `NoteCompactLayoutTests` (position), `NoteCompactSnapshotTests` (captures).
