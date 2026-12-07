# Modèle : mots-clés depuis l’inspecteur

Les noms de champs ci-dessous sont la source des contraintes. Une tâche qui les réalise les cite tels quels.

Deux faits restent distincts. Le mot-clé de fichier est une ligne `src_tag` (`assigned = 1` pour une pastille), recalculée par la lecture. L’association locale est `AssociationCulling`. L’affichage les réunit par `path_key` et n’en fait pas une seule ligne de stockage.

`EtatDepliage.keywordsOpen` reste celui de la slice 035. Cette slice n’y ajoute pas de champ.

## NomSaisi

Nom proposé à la création. Pur : aucun accès fichier ni catalogue.

| Champ | Contrainte |
|---|---|
| `cleaned` | `KeywordNormalization.clean` de la saisie. Espaces de bord retirés, espaces internes réduits à un, contrôles retirés, NFC. La casse et les accents sont conservés. Vide si la saisie ne laisse aucun caractère |
| `comparisonKey` | `KeywordNormalization.comparisonForm` de la saisie. C’est le `path_key` d’un nom d’un seul composant. Vide exactement quand `cleaned` est vide |

`cleaned` vide : pas d’action « Créer », rien n’est écrit. `comparisonKey` égal à un `path_key` déjà connu de la bibliothèque : pas une création, réutilisation de ce mot-clé et de son libellé déjà enregistré. « / », « | » et « › » restent dans `cleaned`. Ils ne produisent pas un second composant. U+001F est retiré par `clean`.

Aucun plafond de longueur nouveau.

## AssociationCulling

Une association choisie dans l’application. Table `cull_keyword`.

| Champ | Contrainte |
|---|---|
| `asset_id` | entier, photo existante de la bibliothèque de la cible. Clé étrangère vers `src_asset(id)` avec suppression en cascade. Une photo retirée du catalogue perd ses associations. Une décision n’est pas touchée |
| `path_key` | texte non vide. Pour un nom créé : `NomSaisi.comparisonKey`. Pour un mot-clé déjà connu : le `path_key` existant, jamais recalculé depuis le libellé affiché. Clé primaire avec `asset_id` : une seconde association du même couple n’ajoute pas de ligne |
| `display_path` | texte non vide. Composants joints par U+001F, comme `src_tag.display_path`. Pour une création : l’unique composant est `NomSaisi.cleaned`. Pour une réutilisation : les composants déjà enregistrés, orthographe comprise. Ne remplace pas l’orthographe d’un mot-clé déjà connu |
| `added_at` | réel, instant de la première association de ce couple. Une association déjà présente ne le change pas |

`storeKeywordRead` et `clearKeywordIndex` ne suppriment ni ne réécrivent ces lignes. Les colonnes de note, de décision et les choix d’écriture de fichier ne sont pas lus ni écrits par cette association.

## CibleAjout

Copie prise à l’activation de « + ». Oubliée à la fermeture du sélecteur. Pas une donnée du catalogue.

| Champ | Contrainte |
|---|---|
| `photoIDs` | liste ordonnée, sans doublon, égale à `SelectionRules.target` au moment du « + » : photos sélectionnées qui sont dans le résultat affiché, dans l’ordre de ce résultat. Ne change pas si la sélection ou le filtre change ensuite. Vide : aucun enregistrement |
| `libraryID` | bibliothèque de ces photos. Un `asset_id` d’une autre bibliothèque est refusé et n’est pas écrit |

Au moment d’écrire, un identifiant qui n’existe plus est manquant : il n’est pas associé, et le message ne dit pas qu’il l’a été. Les identifiants encore présents de la même opération sont écrits dans une seule transaction. Si la transaction échoue, aucune ligne de cette opération n’est conservée.

## PresenceMotCle

Un mot-clé vu sur la sélection, pour l’inspecteur. Pas une ligne de catalogue.

| Champ | Contrainte |
|---|---|
| `pathKey` | texte non vide, identité du mot-clé |
| `presentCount` | entier ≥ 1, nombre de photos de la cible qui portent ce `pathKey` (fichier assigné, association locale, ou les deux) |
| `targetedCount` | entier ≥ 1, nombre de photos de la cible. Le même pour toutes les présences d’un calcul |
| `coverage` | `common` si `presentCount` = `targetedCount`. `partial` sinon. Absent si `presentCount` = 0 |

Une photo compte comme porteuse seulement si le mot-clé est connu pour elle. Une photo pas encore lue ne le porte pas. Ordre des présences : `pathKey` croissant, celui déjà produit par la consolidation. Une photo seule : toute présence affichée a `coverage` = `common`.

Le libellé accessible d’un `partial` dit que le mot-clé ne couvre pas toute la sélection. Le dessin ne s’appuie pas sur la seule couleur : pastille commune au fond actuel, pastille partielle au contour seul.

## LectureSelection

État de lecture de la cible, à côté des présences. N’invente pas une phrase.

| Champ | Contrainte |
|---|---|
| `kind` | `ready` si chaque photo a une lecture terminée. `empty` si `ready` et aucune présence, sans réserve d’incomplétude. `waiting` si au moins une photo est en attente et qu’aucune présence n’est connue. `failed` si aucune présence n’est connue et qu’au moins une photo est non lue, sans photo encore en attente. `mixed` si au moins une présence est connue et qu’au moins une photo n’est pas en lecture terminée |

`empty` : ligne fermée sans résumé, contenu ouvert « Aucun mot-clé », comme une photo seule aujourd’hui. `waiting` et `failed` : phrase courte déjà produite pour cet état, jamais « Aucun mot-clé ». `mixed` : les présences sont toutes `partial`, et la phrase de lecture reste visible. `ready` avec des présences : pastilles, sans phrase d’attente.

Une réserve d’incomplétude déjà existante (IPTC, sidecar, anomalie) reste affichée selon la slice 035. Elle ne devient pas `empty`.

## SelecteurMotsCles

État d’interface. Perdu à la fermeture et au changement de bibliothèque. Pas dans le catalogue.

| Champ | Contrainte |
|---|---|
| `isOpen` | booléen, défaut faux. Passer à vrai capture `CibleAjout` et ne modifie pas `EtatDepliage.keywordsOpen`. Passer à faux oublie la cible et la saisie. Échap, clic à l’extérieur, second « + » ou changement de bibliothèque le mettent à faux |
| `query` | texte saisi, défaut vide. Vide ou seulement des espaces : liste entière de la bibliothèque, pas de création. Sinon : `KeywordListSearch.filter` sur cette liste |

La liste proposée est celle de la bibliothèque `CibleAjout.libraryID` : mots-clés de fichier, ancêtres compris, et mots-clés qui n’existent que par `AssociationCulling`. Une entrée dont le `path_key` est `common` sur la cible est indiquée et ne crée pas de ligne. Une entrée `partial` est indiquée et complète les photos qui ne l’ont pas. « Créer “…” » n’est présent que si le filtre retourne une liste vide et que `NomSaisi.cleaned` n’est pas vide. Le texte entre guillemets est `NomSaisi.cleaned`.

## Réunion affichée

Pour une photo, les pastilles sont l’union des `src_tag` assignés et des `AssociationCulling`, par `path_key`. La provenance de fichier reste « image », « sidecar » ou « image et sidecar ». S’y ajoute « ajouté dans Culling » quand une association existe. Si le fichier ne le porte plus, seule cette origine reste. Les ancêtres de fichier non assignés n’apparaissent pas, sauf association locale de cet ancêtre.

Sans aucune `AssociationCulling`, l’info de la photo principale (`selectedKeywordInfo`) reste celle d’aujourd’hui : mêmes états, mêmes notices, même ordre, mêmes textes de provenance.

## AccordMotsCles

Choix d’écriture des mots-clés, par bibliothèque. Distinct de l’accord des notes et de celui des décisions. Le signet d’écriture reste celui déjà stocké.

| Champ | Contrainte |
|---|---|
| `enabled` | nul, vrai ou faux. Nul : pas encore répondu. Faux : « Pas maintenant » ou désactivation. Vrai : « Activer l’écriture ». Ne recopie pas l’accord des notes ni celui des décisions |

Passer à faux n’efface pas `AssociationCulling` et ne retire pas un mot-clé déjà vérifié dans un fichier. Cela empêche un remplacement qui n’a pas encore commencé. Un remplacement déjà engagé se termine.

## SuiviMotCle

Une ligne par `AssociationCulling`, pas une seconde association. Une pastille reste unique.

| Champ | Contrainte |
|---|---|
| `relation` | `local` si l’association existe et que l’écriture n’est pas demandée. `pending` si l’accord est vrai et que le fichier ne contient pas encore l’ajout. `verified` si la dernière relecture a confirmé l’ajout et les mots-clés préexistants conservés. `failed` si le fichier a été refusé ou si la vérification a échoué. `conflict` si le dernier accord et le fichier ont divergé |
| `failureReason` | nul sauf si `relation` = `failed`. Alors une raison précise : format refusé, structure, hiérarchie absente, accès, fichier changé de façon illisible, vérification, ou lecture impossible. Pas une phrase générique seule |

`verified` n’est pas redemandé tant que l’association et le fichier n’ont pas changé. `failed` ou `conflict` ne supprime pas `AssociationCulling`.

## AccordFichier

Dernier état commun des mots-clés du fichier pour cette photo. Pas les mots-clés du sidecar.

| Champ | Contrainte |
|---|---|
| `pathKeys` | ensemble des `path_key` assignés lus dans le fichier au dernier succès vérifié. Vide si aucun accord n’a encore réussi |
| `writtenKeys` | sous-ensemble de `pathKeys` : ceux que Culling a lui-même fait écrire et qu’il a relus. Un mot-clé seulement préexistant n’y entre pas |

Avant remplacement, la lecture courante du fichier est comparée à ces ensembles. Voir [ecriture-mots-cles.md](contracts/ecriture-mots-cles.md).

## Transitions

| Geste | Effet | Effet interdit |
|---|---|---|
| « + » | inverse `SelecteurMotsCles.isOpen` et, à l’ouverture, fige `CibleAjout` | changer `keywordsOpen`, filtrer, écrire avant un choix |
| « +N » | `keywordsOpen` devient vrai | ouvrir le sélecteur, filtrer |
| Pastille | filtre ce `pathKey` | changer `keywordsOpen` ou `isOpen` |
| Choix dans le sélecteur | associe ce `pathKey` à `CibleAjout.photoIDs` | changer la cible, refermer le sélecteur |
| « Créer “…” » | crée si l’identité est nouvelle, associe la cible, laisse le sélecteur ouvert | découper une hiérarchie, annoncer un succès si l’écriture échoue |
| Échap | `isOpen` devient faux | associer la saisie en cours |
| Relecture de fichier | remplace `src_tag` et `src_keyword` | supprimer `AssociationCulling` |
| Relancement | `isOpen` faux, sections fermées | oublier `AssociationCulling` |
