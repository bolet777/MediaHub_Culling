# Research: Notation par étoiles

Décisions d'implémentation pour `specs/018-star-rating`. Les justifications d'architecture restent dans `docs/`. Ceci ne les recopie pas.

## 1. Où ranger la note

- **Decision**: une table `cull_rating`, une ligne seulement quand une note existe. « Sans note » est l'absence de ligne. La ligne porte `asset_id`, `stars` (1 à 5) et `updated_at`. Pas de clé étrangère vers `src_asset`.
- **Rationale**: `cull_decision.flag` est obligatoire, et l'absence de ligne signifie « Sans décision » (`specs/002-photo-decisions/research.md`, section 1). Une colonne `stars` sur cette table obligerait soit une décision pour pouvoir noter, soit un drapeau nul, ce qui changerait le sens déjà testé de « pas de ligne ». La personne doit pouvoir noter puis décider (FR-006, FR-007). Une table `cull_` séparée garde les deux faits indépendants : noter ne réécrit aucune décision, et le schéma refuse 0, car 0 n'est pas une note.
- **Alternatives considered**: colonne nullable sur `cull_decision`, comme le schéma d'étude `flag` + `stars`. Écartée pour cette slice : elle mélange deux gestes dans une ligne dont le drapeau ne sait pas être vide. Stocker 0 pour « Sans note ». Écartée : l'emplacement actuel dit déjà que les étoiles vides ne sont pas une note de zéro, et une valeur 0 se confond avec « jamais notée » dans une requête. Colonnes `lib_id` et `rel_path` sur la note. Écartées ici : elles obligeraient à réécrire les mises à jour de contexte du rapprochement. L'identifiant de photo suffit ; il n'est jamais réattribué.

## 2. Écart avec l'étude

- **Decision**: l'étude place `stars` dans `cull_decision` (`docs/02-architecture.md`, section 6) et parle d'étoiles 0 à 5 (section 5). Cette slice crée `cull_rating` et ne stocke pas 0. Elle ne lit pas `xmp:Rating` et n'affiche pas la note dans « Dans le fichier ».
- **Rationale**: la séparation des gestes est celle du paragraphe précédent. L'étude distingue déjà `file.rating` et `cull.stars`, et interdit la reprise implicite. Ne pas lire le fichier est le moyen sûr de ne pas l'importer. L'affichage à part et la reprise explicite restent au suivi (`specs/README.md`).
- **Alternatives considered**: ajouter la colonne et rendre `flag` nullable. Écartée : elle réouvre le modèle de la slice 002. Lire `xmp:Rating` pour l'afficher en gris sans l'écrire dans `cull_rating`. Écartée : cela ajoute une lecture et un second nombre à côté de la note, hors du geste demandé.

## 3. Pas d'avance après une note

- **Decision**: `rate` n'appelle pas `selectPhoto(after:)`. La case « Passer à la photo suivante après une décision » ne change pas de libellé, de préférence ni d'effet sur Conserver, À revoir et Rejeter. Son aide ajoute qu'une note ne fait pas avancer. Aucune seconde case.
- **Rationale**: la demande fixe ce défaut pour pouvoir noter puis décider. Une préférence de plus serait un second réglage pour un cas que la demande écarte.
- **Alternatives considered**: suivre la case existante. Écartée : noter 3 ferait quitter la photo avant la décision. Avancer toujours. Écartée pour la même raison.

## 4. Raccourcis

- **Decision**: le caractère produit `1`…`5` pose la note, `0` efface. Même garde que `DecisionShortcut.isAllowed` : pas de Commande, Option ni Contrôle, pas de répétition, vue au clavier, fenêtre principale, ni feuille ni panneau, une photo sélectionnée. Maj n'est pas bloquante. On lit le caractère produit, pas `charactersIgnoringModifiers`, pour qu'un clavier qui n'obtient le chiffre qu'avec Maj puisse noter. `&`, `é` et les autres caractères ne notent pas.
- **Rationale**: la slice 002 a réservé les chiffres aux étoiles et a choisi le caractère produit pour les lettres, afin que la disposition du clavier ne décide pas à la place de la personne. Les chiffres suivent la même idée. Le traitement reste dans `keyDown` de la grille et de `ViewerCanvas`, pas dans un menu.
- **Alternatives considered**: codes de touches de la rangée supérieure. Écartés : sur un clavier français, ces touches produisent `& é " ' (` sans Maj. Pavé numérique seul. Écarté : le caractère `0`…`5` couvre le pavé s'il produit ces caractères. Effacement par Suppression. Écarté : la touche évoque une destruction, déjà refusée pour « Sans décision ».

## 5. Une photo, un groupe, la vue agrandie, la comparaison

- **Decision**: `rate` suit la fourche de `decide`. Si la vue agrandie ou la comparaison est ouverte, ou s'il y a moins de deux photos, la cible est `selectedPhotoID` (photo affichée, ou volet actif : c'est déjà la sélection). Sinon la cible est la liste fixée par `SelectionRules.target` au moment du geste. Le volet inactif de `ViewerCanvas` ignore déjà la frappe.
- **Rationale**: réutiliser la cible existante évite une seconde notion de « photo notée ». La comparaison et la vue agrandie réduisent ou remplacent la sélection multiple ; la notation groupée reste un geste de la grille.
- **Alternatives considered**: noter les deux volets. Écartée par la demande. Noter la photo principale quand plusieurs sont sélectionnées. Écartée : la rangée du panneau de groupe mentirait.

## 6. État mixte et annulation

- **Decision**: `GroupRatingSummary` est pur. Uniforme : la rangée se comporte comme pour une photo. Mixte : aucune étoile sélectionnée, « Sans note » non sélectionné, phrase « Notes variées : … » avec les seuls comptes non nuls, de 5 vers 1 puis « sans note ». L'annulation de groupe réutilise `UndoManager` et `decisionRevision`. Une écriture réussie de décision ou de note incrémente ce compteur et retire l'annulation précédente. Le rétablissement d'une note passe par `setRatings` avec les valeurs d'avant, relevées dans la transaction. Une note seule ne s'enregistre pas dans le gestionnaire d'annulation. Aucune confirmation avant le geste.
- **Rationale**: c'est la protection déjà retenue pour les décisions groupées (`specs/011-multi-selection/research.md`, section 8). Le compteur n'est pas asserté par les tests actuels ; l'élargir aux notes ne change pas son rôle. `performGroupUndo` doit distinguer une note d'une décision, sinon il restaurerait le mauvais fait.
- **Alternatives considered**: un second compteur. Écarté : deux annulations empilées se contredisent. Annuler aussi la note d'une seule photo. Écarté : les décisions seules ne le font pas, et la demande lie l'annulation protégée au groupe. Confirmation si les notes diffèrent. Écartée pour la même raison que dans la slice 011.

## 7. Ce que l'enregistrement ne touche pas

- **Decision**: `setRating` et `setRatings` n'ouvrent aucun fichier et n'écrivent ni `cull_decision`, ni les tables `src_`, ni `cull_member`, ni `ai_technical`. La découverte, la lecture de mots-clés et la lecture technique n'écrivent pas `cull_rating`. Un fichier synthétique qui porte `xmp:Rating` reste sans ligne de note.
- **Rationale**: constitution, principes III et IV. Le test d'empreinte de dossier et la comparaison d'octets de `cull_decision` sont les protections. Pas de nouvelle lecture ImageIO.
- **Alternatives considered**: recopier `xmp:Rating` à la première découverte quand aucune note n'existe. Écartée : c'est une importation implicite.

## 8. Rapprochement

- **Decision**: la note est une donnée de la personne, au même titre qu'une décision. Un renommage ou un déplacement déjà reconnu garde le même `asset_id` : la ligne `cull_rating` suit, sans colonne de contexte à réécrire. Une photo candidate qui a déjà une note n'est pas fusionnée automatiquement. Une note plus ancienne que l'observation qui écarte la photo est mise à part, pas appliquée au fichier retrouvé. Au rattachement manuel, deux notes différentes exigent un choix explicite, rien n'est écrasé en silence ; une seule note est gardée telle quelle ; deux notes égales gardent celle du départ et journalisent l'autre. Défaire restitue les lignes mises de côté, sans réécrire `stars` ni `updated_at`. Défaire refuse si la note a changé depuis, ou si la note actuelle n'est plus celle que le rattachement avait laissée. Les champs ajoutés à la preuve sont optionnels : une preuve déjà enregistrée, sans ces champs, se relit. La version de preuve reste 1. Pas de `lib_id`, pas de `rel_path`, pas de nouvelle règle d'identité.
- **Rationale**: sans cela, la ligne resterait sur un identifiant supprimé et la note deviendrait inaccessible. Le chemin est celui déjà écrit pour `cull_decision` : mêmes conflits, même journal, même refus d'annulation.
- **Alternatives considered**: laisser la note orpheline. Écartée par la demande : une étoile ne doit pas devenir inaccessible après un rapprochement. Inventer une fusion automatique des deux notes. Écartée : deux notes différentes se présentent, elles ne se mélangent pas.

## 9. Apparence

- **Decision**: cinq boutons, symbole `star` / `star.fill`, teinte cuivre déjà dans `Theme` pour les pleines, texte tertiaire pour les vides. Le texte sous les étoiles dit « Sans note » ou « n étoile(s) ». Le bouton « Sans note » est sous ce texte et au-dessus de « Sans décision ». Il est marqué seulement lorsque l'état uniforme est l'absence de note. L'identifiant de groupe reste `decision-rating-slot`. Les boutons sont `decision-rating-star-1` … `decision-rating-star-5` et `decision-rating-clear`. Ils ne prennent pas le focus. Le vert de la maquette n'est pas utilisé.
- **Rationale**: la maquette fixe la place, pas un verdict. Le bouton d'effacement reprend le rôle de « Sans décision ». Le texte porte le nombre quand la couleur ne suffit pas (FR-015).
- **Alternatives considered**: effacer en recliquant l'étoile active. Écarté : le geste est invisible et se confond avec « redemander la même note ». Pas de bouton, seulement la touche 0. Écarté : l'effacement ne serait pas accessible à la souris.

## 10. Tests déjà présents qui citent le schéma

Ces assertions décrivent le catalogue d'aujourd'hui. Elles changent seulement parce qu'une table et une migration s'ajoutent. Les comparaisons d'octets de `cull_decision` ne changent pas.

| Fichier | Ce qui change |
|---|---|
| `Tests/CullingCoreTests/RelaunchTests.swift` | la liste des tables gagne `cull_rating` |
| `Tests/CullingCoreTests/PeriodIndexTests.swift` | le nombre de migrations passe de 9 à 10 et la liste contient `v10-cull-rating`. L'ordre lexicographique garde `v9-src-root-hidden` en dernier : `v10` se classe avant `v2`. L'index de `v6-src-person` passe de 5 à 6. La liste des tables gagne `cull_rating` |
| `Tests/CullingCoreTests/KeywordCatalogTests.swift` | la liste des tables |
| `Tests/CullingCoreTests/CollectionCatalogTests.swift` | la liste des tables |
| `Tests/CullingCoreTests/ManualCollectionCatalogTests.swift` | la liste des tables |
| `Tests/CullingCoreTests/PeopleCatalogTests.swift` | la liste contient `v10-cull-rating` ; la dernière lexicographique reste `v9-src-root-hidden` |
| `Tests/CullingCoreTests/RelocationCatalogTests.swift` | le nombre de lignes de `grdb_migrations` passe de 9 à 10 et la liste contient `v10-cull-rating` ; la dernière lexicographique reste `v9-src-root-hidden` |
| `Tests/MediaHubCullingTests/DecisionPresentationTests.swift` | l'emplacement n'est plus « réservé » ni interdit au clic ; l'ordre sous les trois boutons et au-dessus de « Sans décision » reste |

`tests/README.md` décrit encore cet emplacement comme non interactif. La ligne est mise à jour quand les tests existent, sans réécrire l'historique des slices.

## 11. Démonstration et mutations

- **Decision**: `Scripts/demo-library.sh --stars` crée `/tmp/culling-demo-stars` avec six JPEG synthétiques. Le sixième porte un `xmp:Rating` de 3 dans le fichier. Aucune note n'est préécrite dans un catalogue. Mêmes refus que `--selection` : marqueur, dossier temporaire, lien symbolique, dossier non vide, `.mediahub`, aucune commande `rm -rf`. L'ouverture reste `./Scripts/run-app.sh`.
- **Mutations**, deux au plus, sur une copie jetable, somme SHA-256 avant et après, jamais sur le checkout de travail : **N01** l'écriture de groupe sans transaction commune laisse un succès partiel ; **N02** une note modifie `cull_decision` ou le dossier de photos. Pas de campagne, pas de mesure à 20 000 photos : l'écriture d'une ligne suit le chemin déjà accepté pour les décisions.
- **Alternatives considered**: réutiliser le dossier de mots-clés de 29 photos. Écarté : la démonstration demandée est courte, et une photo avec une étoile de fichier doit être identifiable sans parcourir les fixtures de la slice 003.

## 12. Reports

Filtre par étoiles. Règle de collection intelligente sur la note. Étoiles sous les vignettes. Lecture et reprise explicite de `xmp:Rating`. Préférence pour avancer après une note. Ils sont dans `specs/README.md`, suivi. Aucun n'est préparé au-delà de cette phrase. La note lors d'un rapprochement de deux identifiants est faite dans cette slice : elle reprend les protections déjà écrites pour une décision.
