# Contrat : interface des rapprochements

**Statut (2026-12-02)** : **livraisons 1 et 2 validées par l'utilisateur (2026-12-02)**. Les textes ci-dessous sont ceux de `RelocationText` (pur : `RelocationSheet.swift` pour la L1, `RelocationProposalViews.swift` pour la L2) ; ils sont testés **comme textes** (`RelocationModelTests`, `RelocationProposalModelTests`), pas lus ni écoutés. Ce qui relève de la **livraison 2** est marqué « L2 ».

## 1. Ce qui est ajouté, et ce qui ne l'est pas

- **Un avis** après l'actualisation, sous l'en-tête de la bibliothèque affichée : non modal, fermable, jamais une alerte, avec l'annonce VoiceOver du texte (annonce **non écoutée**).
- **Une ligne « Rapprochements »** dans la barre latérale, **seulement** s'il y a quelque chose à montrer (rapprochement appliqué ou photo mise à part). Elle ouvre une **feuille** (`sheet`). **Ce n'est pas une vue** : `ViewScope` ne change pas, la grille n'est pas remplacée, la sélection n'est pas touchée.
- **Une feuille « Rapprochements »**, largeur minimale 520 × 360, deux sections, chacune absente si vide : **Retrouvées** (historique expliqué, avec **Défaire**) et **Mises à part** (photos dont le fichier a disparu ou a été remplacé ; décisions et collections conservées à part).
- **Aucune** autre section de barre latérale, aucun menu, aucun raccourci système.
- **L2** : section « À rapprocher » (propositions, une carte par photo mise à part avec **tous** ses candidats), écran de **confirmation** (remplace la liste dans la feuille), **refus mémorisé**, recherche pour le **rattachement à la main**, ligne de l'avis et ligne de la barre latérale aussi quand des propositions existent. **Non écrit** : « Oublier » un départ.

## 2. Textes (`RelocationText`)

| Élément | Texte |
|---|---|
| Avis, photos retrouvées | « 5 photos retrouvées à un nouvel emplacement : vos décisions et vos collections les ont suivies. » (« 1 photo retrouvée à un nouvel emplacement : … ») |
| Avis, photos mises à part | « 2 photos dont le fichier est introuvable ou remplacé (dont 1 remplacée par un autre fichier) : décisions et collections conservées à part. » |
| Avis, dossier suspect | « Le dossier semble vide ou très différent ({n} trouvée(s) pour {m} connues). Rien n'a été retiré ni rapproché. Vérifiez le dossier ou le disque, puis actualisez ; si la bibliothèque est réellement vidée, vous pouvez la retirer quand même. » ; bouton « Retirer quand même » (confirmation) |
| Avis, lecture incomplète | « Certains dossiers n'ont pas pu être lus : la recherche est incomplète. Rien n'a été retiré ni rapproché. » |
| Avis, autre volume | « Ce n'est pas le même disque que celui enregistré pour cette bibliothèque. Rien n'a été retiré ni rapproché. Si vous avez remplacé le disque, utilisez ce volume. » ; bouton « Utiliser ce volume » (confirmation) |
| Bouton de l'avis | « Voir les rapprochements » |
| Barre latérale | « Rapprochements » + nombre de rapprochements appliqués et de photos mises à part ; libellé VoiceOver « Rapprochements, 3 retrouvées, 1 mise à part » |
| Titre de la feuille | « Rapprochements » ; sections « Retrouvées », « Mises à part » ; bouton « Fermer » (par défaut) |
| Bouton | « Défaire » (confirmation « Défaire ce rapprochement ? ») |
| Explication d'un rapprochement | « Même fichier sur le disque : même identifiant, même taille et même date de modification qu'avant son déplacement. » + si la référence est tardive : « Référence prise le {date} ; le contenu au moment de votre décision n'est pas vérifiable. » |
| Mise à part, disparue | « Le fichier n'est plus à cet emplacement et aucun fichier ne le remplace avec certitude. Vos décisions et vos collections sont conservées. » |
| Mise à part, remplacée | « Un autre fichier occupe maintenant cet emplacement (identifiant différent). Vos décisions et vos collections sont conservées à part et ne lui sont pas appliquées. » |
| Ce que la photo porte | « 1 décision, 2 collections » |
| Aide, Retrouvées | « Photos dont le fichier a changé d'emplacement et qui ont gardé leurs décisions et leurs collections. Aucun fichier n'a été déplacé ni modifié. » |
| Aide, Mises à part | « Les décisions et les collections de ces photos sont conservées à part. L'application ne les applique à aucun fichier sans preuve ; vous pouvez les rattacher à la main à un fichier de la bibliothèque, après avoir vu ce qui serait fait. » |
| Défaire : confirmation | « Le fichier à son nouvel emplacement redevient une photo sans décision. Vos décisions et vos collections restent avec la photo d'origine, mise à part. Aucun fichier n'est déplacé ni modifié. » |
| Défaire : refus (suffixe « Rien n'a été modifié. ») | déjà défait ; rapprochée plus récemment ; déjà mise à part ; photo plus à cet emplacement ; fichier changé depuis ; **décision modifiée depuis** (« Pour ne pas écraser votre changement, l'annulation n'est pas appliquée. ») ; **collection ajoutée depuis** (même formule) |
| État vide | « Aucun rapprochement pour cette bibliothèque. » |

Mots **jamais** employés : « identique » sans critère, « reconnue », « fusionnée », « à coup sûr », « même image ».

### Textes de la livraison 2 (`RelocationText`, extension de `RelocationProposalViews.swift`)

| Élément | Texte |
|---|---|
| Avis | « 2 photos mises à part ont peut-être été déplacées. Aucune n'a été modifiée : vous confirmez ou refusez chaque proposition. » + « Voir les rapprochements » |
| Section | « À rapprocher » ; aide : « Ces photos mises à part ont peut-être leur fichier ailleurs. Une proposition n'est pas une preuve : rien n'est appliqué sans votre confirmation, et aucun fichier n'est déplacé ni modifié. « Ce n'est pas la même » est mémorisé pour ce fichier tel qu'il est ; vous pouvez toujours rattacher à la main. » |
| Cartes | « PHOTO MISE À PART » (chemin, « Décision : Conserver · Collections : A, B » ou « Aucune décision ni collection », explication) ; « FICHIER RETROUVÉ » (chemin, données, une ligne par raison, concurrence) |
| Raison, taille et date, identifiant indisponible | « Taille et date de modification identiques. L'identifiant de fichier n'est pas disponible sur ce disque. Rien ne prouve que ce soit le même fichier. » |
| Raison, taille et date, identifiant différent | « … mais l'identifiant de fichier est différent : ce peut être une copie. Rien ne prouve que ce soit le même fichier. » |
| Raison, identifiant égal non appliqué | « Même identifiant de fichier, même taille et même date de modification. L'application ne l'a pas appliqué toute seule (plusieurs candidats, fichier déjà décidé ou déjà noté, ou décision ou note plus ancienne que la référence). » |
| Raison, même chemin | revenu après avoir disparu / autre fichier à ce chemin (identifiant différent) / « Un fichier occupe le même emplacement… » ; toujours « Son contenu n'a pas été vérifié. » |
| Concurrence | « Ce fichier est aussi proposé pour 2 autres photos mises à part. » |
| Boutons de la carte | « Examiner… » (ouvre la confirmation, **n'écrit rien**), « Ce n'est pas la même » (écrit le refus), « Rattacher à une autre photo… » |
| Boutons de « Mises à part » | « Rattacher à une photo… » (recherche) |
| Confirmation | titre « Rattacher cette photo à ce fichier ? » ; les deux cartes ; « CE QUI A ÉTÉ RELEVÉ » + « Ce n'est pas une preuve que ce soit le même fichier. » ; si deux décisions diffèrent : « Les deux ont une décision différente. Choisissez celle à garder ; l'autre est mise de côté et Défaire la restitue. » avec deux lignes à choisir, **aucune présélectionnée** ; si deux notes diffèrent : « Les deux ont une note différente. Choisissez celle à garder ; l'autre est mise de côté et Défaire la restitue. », **aucune présélectionnée** ; « APRÈS LE RATTACHEMENT » (décision, note, collections réunies, remplacement de la photo du fichier, restitution par Défaire, « Aucun fichier n'est déplacé, renommé ni modifié. ») ; boutons « Annuler » (Échap, **par défaut**) et « Rattacher » (inactif tant qu'un choix exigé n'est pas fait) |
| Aucun signal | « Aucun signal commun n'a été relevé : ce rattachement repose uniquement sur votre choix. » |
| Refus de confirmer (suffixe « Rien n'a été modifié. ») | plus en attente ; fichier plus dans la bibliothèque ; autre bibliothèque ; choix d'abord (« Choisissez d'abord la décision à garder. », « Choisissez d'abord la note à garder. ») ; **« Les décisions, les notes, les collections ou le fichier ont changé depuis l'affichage. Relisez ce qui est affiché, puis choisissez de nouveau. »** ; identité d'origine non rendable |
| Défaire : refus L2 | « Les décisions, les notes ou les collections que ce rapprochement avait réunies ont changé depuis (retrait, ajout ou modification). Pour ne rien écraser ni ressusciter, l'annulation n'est pas appliquée. Rien n'a été modifié. » Une note modifiée depuis dit : « Vous avez modifié la note de cette photo depuis le rapprochement. Pour ne pas écraser votre changement, l'annulation n'est pas appliquée. Rien n'a été modifié. » |
| Explication d'une confirmation | « Confirmé par vous. Relevé au moment de la confirmation : taille identique, date de modification identique, identifiant de fichier absent ou différent. Cela ne prouve pas que ce soit le même fichier. » (+ « Le fichier portait déjà des données : une décision a été mise de côté (Défaire la restitue) ; 1 collection a été réunie. ») ; « Rattaché à la main par vous. » pour la règle `manual` |

Mots interdits supplémentaires pour la L2 (vérifiés par test) : « reconnue », « fusionn… », « à coup sûr », « même image », « prouvé », « certain que », « garanti », « doublon », « écras… » — ce dernier **dans les textes de proposition et de confirmation** ; les refus de l'annulation l'emploient, au contraire, pour dire ce qu'ils évitent (« Pour ne pas écraser votre changement… »).

## 3. Comportement

- Une ligne défaite reste visible (« Défait · {date} », sans bouton). **Défaire** n'est proposé que pour le rapprochement **appliqué le plus récent** de la photo. Il **ne déplace aucun fichier**, restaure les copies de contexte, rend à la photo d'origine ses décisions et appartenances, crée une photo neuve pour le fichier, rouvre le départ et enregistre un **veto** (la paire n'est pas rapprochée de nouveau). Il **refuse** (message ci-dessus, rien de modifié) s'il écraserait un changement fait depuis par l'utilisateur.
- **Retirer quand même** et **Utiliser ce volume** demandent une confirmation, ne sont jamais l'action par défaut et sont inactifs pendant une découverte (`canRefresh`).
- La feuille **ne préselectionne** aucune action ; la fermeture rend le clavier à la grille ; la photo sélectionnée est conservée.
- Quand la garde du dossier suspect se déclenche : **rien n'est retiré ni rapproché**, les données sont conservées, l'avis dit pourquoi, et la **reprise** est l'actualisation suivante (qui remet tout en ordre si les fichiers sont revenus) ou « Retirer quand même ».

- **L2** : « Examiner… » ne fait que **lire** ; « Ce n'est pas la même » est immédiat (une ligne de refus, idempotente), sans confirmation, et l'aide dit que le rattachement à la main reste possible ; « Rattacher » revérifie ce qui a été affiché (sinon écran relu, choix à refaire, rien d'écrit) ; Échap annule la confirmation ou la recherche **avant** de fermer la feuille ; les gestes d'écriture sont inactifs pendant une lecture (`canRefresh`) ; fermer la feuille ou changer de bibliothèque abandonne la confirmation sans rien écrire ; les propositions sont recalculées en arrière-plan (ouverture de la feuille, fin de découverte, changement des photos mises à part, après chaque geste).

## 4. Accessibilité et disposition

- Libellés VoiceOver **présents** (testés comme textes) ; **non écoutés**.
- Feuille utilisable à la largeur minimale ; chemins longs coupés au milieu ; défilement vertical. Un test de géométrie vérifie que l'avis des propositions, la feuille et l'écran de confirmation ne changent pas la taille minimale de la fenêtre ; **le rendu graphique réel n'est pas vérifié** (essai à la main).

## 5. Ce que l'interface ne fait jamais

Elle n'écrit rien dans les dossiers, ne renomme ni ne déplace de fichier, ne supprime aucune décision ni appartenance, n'applique jamais à un fichier les décisions d'une photo mise à part, ne préselectionne rien, ne présente jamais une preuve comme une certitude.

## Correction avant l'essai final : listes par pages et « Oublier » protégé

**Listes par pages.** Aucun compteur plafonné n'est présenté comme un total : les nombres de la barre latérale, de l'avis et des sections viennent des **totaux du catalogue**. Une liste partielle affiche, sous ses entrées, « 50 rapprochements affichés sur 237. » (noms : « rapprochements affichés », « photos à rapprocher affichées », « photos mises à part sans proposition affichées », « photos affichées » pour la recherche) et un bouton **« Afficher davantage »** (« Afficher davantage de candidats » dans la carte d'une photo, libellé VoiceOver avec son chemin). Pages : 50 rapprochements, 50 mises à part, 20 groupes de propositions, 20 candidats par photo, 40 résultats de recherche. Rien n'est affiché quand tout est montré. La page ne diminue pas ; elle est remise à zéro à l'ouverture de la feuille, et la page de la recherche à chaque nouvelle requête. Ces pieds de liste sont **testés par l'état du modèle et les textes, jamais regardés**.

**« Oublier les photos introuvables » (005).** Quand des photos introuvables d'une collection attendent un rapprochement : « 1 de ces photos attend un rapprochement. « Oublier » est indisponible. Leur appartenance à la collection est ce qu'un rattachement doit leur rendre : elle n'est pas oubliable tant que la photo est en attente. Consultez « Rapprochements » pour la rattacher à un fichier. » (« n de ces photos attendent… » ; s'il reste des photos oubliables : « « Oublier » ne retire que l'autre / les n autres. »). Le bouton est **grisé** (libellé VoiceOver : « Oublier est indisponible : les photos introuvables attendent un rapprochement ») quand rien n'est oubliable ; la confirmation précise « 1 photo en attente de rapprochement n'est pas concernée ».

