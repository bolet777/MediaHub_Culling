# Contrat : arbre des périodes, barre de la vue, messages

**Statut (2026-12-02)** : implémenté et clos le 2026-12-02. Les textes ci-dessous seront ceux de `PeriodText` (`Sources/MediaHubCulling/PeriodTree.swift`), purs, donc testables sans fenêtre.

Réutilise sans les redéfinir : la grille, la sélection, l'aperçu, les pastilles, le clavier, l'avance automatique (001 à 003) ; la barre de portée, `requestGridFocus`, le nombre « provisoire » (004 à 006) ; la ligne de bibliothèque (`SidebarRow`). Référence visuelle : `Maquette/maquette2.png` (lignes de la barre latérale ; l'arbre n'y figure pas : lignes indentées du même style, `research.md`, section 4).

## 1. Vocabulaire

« Période », « dossiers », « sans mois », « hors structure ». **Jamais** « prise le », « daté de », « date de la photo », « de mars 2024 » dit comme une date de prise de vue (FR-019). Pour le détail, l'infobulle de la section dit : « Périodes lues dans les dossiers AAAA/MM de la bibliothèque, pas dans la date de prise de vue. »

## 2. Place et forme

| Élément | Règle |
|---|---|
| Place | **immédiatement sous la ligne de la bibliothèque affichée**, dans la zone qui défile ; aucune section de plus, aucun titre |
| Présence | seulement si la bibliothèque est affichée **et** a au moins une année reconnue (FR-008) ; sinon rien |
| Ligne de la bibliothèque | un **chevron** (zone de clic distincte du texte) à sa gauche **seulement** quand l'arbre existe ; il replie ou déplie tout l'arbre. Le reste de la ligne garde son geste actuel (afficher la bibliothèque, ou quitter la collection, la personne **ou la période** si elle est déjà affichée) |
| Ligne d'année | indentée d'un cran ; chevron à gauche ; texte « 2024 » ; nombre à droite |
| Ligne de mois | indentée de deux crans ; sans chevron ; « Mars » ; nombre à droite |
| « Sans mois » | dernière ligne des mois de l'année, **même indentation que les mois** ; nombre à droite |
| « Hors structure » | **après** la dernière année, indentation des années, sans chevron ; nombre à droite |
| Ordre | **années de la plus récente à la plus ancienne** ; mois de janvier à décembre ; « Sans mois » après les mois ; « Hors structure » en dernier |
| Libellés des mois | « Janvier », « Février », « Mars », « Avril », « Mai », « Juin », « Juillet », « Août », « Septembre », « Octobre », « Novembre », « Décembre » (liste fixe) |
| État initial (premier affichage et relancement) | l'arbre est présent ; années **repliées**, sauf celle de la période affichée (dépliée) |
| Sélection | la ligne de la période affichée est sur le fond « sélectionné » ; **la ligne de la bibliothèque ne l'est plus** (jamais deux lignes surlignées, comme pour une collection) ; choisir une **année** surligne l'année (ses mois ne le sont pas) |
| Nombres | chiffres à chasse fixe, séparateur de milliers français ; suffixe « … » pendant une découverte ou une lecture ; **jamais** de ligne à « 0 » |
| Bibliothèque `missing` ou `inaccessible` | l'arbre reste ; son infobulle ajoute « D'après le catalogue : le dossier n'est pas disponible. » ; les nombres sont ceux du catalogue |
| Clavier | le focus clavier de la grille n'est pas déplacé par un simple dépliage ; choisir une période le rend à la grille (`requestGridFocus`) |

**Disposition** (régression de la 003, reprise comme règle) : aucun `.fixedSize(horizontal: false, vertical: true)` ; lignes sur une seule ligne, tronquées au milieu si nécessaire (« Hors structure » et « Septembre » tiennent à la largeur minimale) ; l'indentation ne pousse jamais le nombre hors de la barre ; quarante années dépliées défilent avec la barre latérale ; taille minimale de la fenêtre et trois colonnes **inchangées**.

## 3. Accessibilité

| Ligne | Libellé |
|---|---|
| Bibliothèque (avec arbre) | « Bibliothèque X, 29 photos, arbre des périodes déplié » (ou « replié ») |
| Année | « 2024, 11 photos, repliée » ou « dépliée », « sélectionnée » si c'est la vue |
| Mois | « Mars 2024, 8 photos », « sélectionnée » si c'est la vue |
| Sans mois | « 2024, sans mois, 2 photos » |
| Hors structure | « Hors structure, 5 photos » |
| Provisoire | « nombre provisoire » à la place du nombre (comme `CollectionText.rowLabel`) |

Le chevron d'une année a son propre libellé (« Déplier 2024 » / « Replier 2024 ») et son propre rôle de bouton.

## 4. Barre de la vue (au-dessus de la grille)

Même barre que pour une collection ou une personne (même place, même style, même bouton de sortie).

| Cas | Texte |
|---|---|
| Mois | « Période (dossiers) : mars 2024 · 8 photos sur 29 » |
| Année | « Période (dossiers) : 2024 · 11 photos sur 29 » |
| Sans mois | « Période (dossiers) : 2024, sans mois · 2 photos sur 29 » |
| Hors structure | « Période (dossiers) : hors structure · 5 photos sur 29 » |
| Partiel | suffixe « · résultat partiel, lecture en cours » tant qu'une découverte ou une lecture est en cours |
| Bouton | « Toute la bibliothèque » (un clic ; sélection conservée ; clavier à la grille) |
| Infobulle | « Photos des dossiers 2024/03 et de leurs sous-dossiers. La date de prise de vue n'est pas utilisée. » (année : « des dossiers 2024 » ; sans mois : « directement dans 2024 ou dans un sous-dossier qui n'est pas un mois » ; hors structure : « hors des dossiers AAAA/MM ») |
| Annonce | « Période mars 2024. 8 photos sur 29. » ; à la sortie : « Période quittée. 29 photos. » |

`N` (« sur 29 ») est **le nombre de l'en-tête de la bibliothèque** (`libraryPhotoCount`), jamais celui d'une autre vue.

## 5. Grille vide

| Cas | Message | Bouton |
|---|---|---|
| Période affichée devenue vide (actualisation) | « Aucune photo dans cette période. » | « Toute la bibliothèque » |
| Aucun autre cas vide | (la bibliothèque vide a son message actuel ; aucune période ne peut être choisie) | — |

La vue **ne se ferme jamais seule** (comme la personne affichée à « 0 »).

## 6. Gestes

| Geste | Effet |
|---|---|
| Clic sur le texte d'une année, d'un mois, de « Sans mois » ou de « Hors structure » | vue de cette période (`replaceScope`) ; clavier à la grille ; la même période déjà affichée : aucun effet |
| Clic sur le chevron d'une année | plie ou déplie les mois ; **ne choisit pas** ; vue et sélection inchangées ; clavier inchangé |
| Clic sur le chevron de la bibliothèque | plie ou déplie l'arbre ; mêmes garanties |
| Clic sur la ligne de la bibliothèque **déjà affichée** | quitte une collection, une personne **ou une période** (inchangé pour un simple filtre) |
| Bouton « Toute la bibliothèque » | quitte la période |
| Choisir une collection, une personne ou un mot-clé | remplace la période (`contracts/vue-exclusive.md`) |
| Choisir une autre bibliothèque | la période n'est pas conservée ; l'arbre de la nouvelle est montré, années repliées |

## 7. Ce que l'arbre ne fait pas

Il ne propose ni tri par date de prise de vue, ni création de dossier, ni déplacement, ni renommage, ni glisser-déposer, ni recherche, ni combinaison avec un autre critère ; il ne lit aucun fichier et n'écrit rien.
