# Découpage possible en futures slices

Découpage rédigé le 2026-12-08. **Mise à jour : 2026-12-13.**

## État au 2026-12-10

La [slice 041](../../specs/041-indexation-semantique-locale-persistante/spec.md) (indexation sémantique locale persistante) est **close avec réserves** le 2026-12-09. Détail : [verification.md](../../specs/041-indexation-semantique-locale-persistante/verification.md). Passe de clôture : **2009** tests exécutés, **62** ignorés, **0** échec.

Elle a livré le fichier `ai_` séparé du catalogue, la file d’indexation, la reprise après interruption, l’exclusion des vecteurs périmés, les couples DNG+JPEG encodés par le JPEG, et un encodeur mock plus un Core ML opt-in. Elle n’est pas une validation produit distribuable : le modèle n’est pas dans l’application, les licences du paquet ne sont pas closes pour une diffusion, la charge réelle sur 8 Go n’est pas mesurée.

Les étapes 0 à 3 de la [preuve de concept](06-preuve-de-concept.md) sont documentées dans ce dossier : vecteurs synthétiques, Crossmodal-3600, conversion Core ML, contrôles Swift natifs. Le modèle retenu pour l’index est mSigLIP, révision consignée dans la spec 041. La copie de photos personnelles et la mesure mémoire sur une machine de 8 Go restent à faire ; elles ne sont pas la slice suivante.

**Slice 042 — close avec réserves (2026-12-09).** Recherche par contenu dans l’interface (mode « Contenu », import local, analyse explicite, HEIC). [verification.md](../../specs/042-recherche-par-contenu/verification.md). Le modèle n’est pas embarqué ; l’essai manuel checklist n’a pas été fait.

**Slice 045 — faite avec réserves (2026-12-10).** Le modèle v2 est copié dans le `.app` au build, vérifié par empreintes (cache au lancement suivant) et résolu sans import : embarqué, ou remplacement explicite. [verification.md](../../specs/045-modele-embarque/verification.md). **Réserve de licence** : BLOQUANT-L1 et BLOQUANT-L2 ne sont pas clos (redistribution non validée juridiquement ; pas de diffusion publique).

**Slice 044 — implémentée (2026-12-10), clôture code ; essai manuel utilisateur restant.** Analyse en arrière-plan : démarrage auto, pause/reprise, thermique/batterie, état d’analyse unifié, ETA, indicateur hors Contenu, mesures M7–M9. [verification.md](../../specs/044-analyse-arriere-plan/verification.md). **046** spécifiée (2026-12-10). **047** UX zone d'état recherche : **faite (2026-12-11)** sauf essai manuel utilisateur ([verification](../../specs/047-ux-zone-etat-recherche/verification.md)). **048** optimisation suite de tests : **faite avec réserves (2026-12-13)** — profils `core` / `fast` / `integration` / `full`, horloge injectée, **full** ~6 min (seuil 360 s légèrement dépassé) ; L5 banc partagé et T060 reportés ; [verification](../../specs/048-optimisation-tests/verification.md). **049** fondations localisation : **faite avec réserves (2026-12-13)** — [verification](../../specs/049-fondations-localisation/verification.md). Qualité des requêtes sémantiques : **hors numéro 049** (slice ultérieure).

**Plan de match proposé** (non acquis) : **043** recette d’image v2 — **faite avec réserves (2026-12-09)** ([verification](../../specs/043-recette-image-v2/verification.md)) : espace v2, `thumb512-transform`, parallélisme ×4, réimport paquet ; essai manuel et Mac 8 Gio non clos ; **044** pause/reprise, chaleur, batterie, débit — **implémentée (2026-12-10)** ; **045** modèle embarqué dans le `.app` — **faite avec réserves (2026-12-10)**, licences L1/L2 non closes ; **046** « rien ne ressort » — **spécifiée (2026-12-10)** ([spec](../../specs/046-rien-ne-ressort/spec.md), [measures.md](../../specs/046-rien-ne-ressort/measures.md)) ; **047** UX ligne d'état recherche — **faite (2026-12-11)** sauf essai manuel ([verification](../../specs/047-ux-zone-etat-recherche/verification.md)) ; **048** optimisation suite de tests — **faite avec réserves (2026-12-13)** ([verification](../../specs/048-optimisation-tests/verification.md)) ; **049** qualité des requêtes (non ouverte).

## 1. Slices

L’ordre d’origine (2026-12-08) est conservé. La première ligne de ce tableau a été scindée : l’indexation est la 041 ; la recherche visible est la suite.

| Ordre | Slice | Statut | Résultat visible | Laisse de côté |
|---|---|---|---|---|
| 1a | **Indexation locale persistante** | **Faite** — [041](../../specs/041-indexation-semantique-locale-persistante/spec.md), clôture avec réserves | Fichier SQLite séparé. Analyse par lots, annulable, reprenable. Vecteur périmé non servi. Plafond mémoire du pipeline. JPEG et PNG ; couple DNG+JPEG = le JPEG. | Recherche dans l’interface, modèle embarqué, DNG seul, pause sur chaleur ou batterie, plancher de score, changement de modèle, matrice en 8 bits, index approché |
| 1b | **Chercher par contenu dans l’interface** | **Close avec réserves (2026-12-09)** — [042](../../specs/042-recherche-par-contenu/spec.md), [verification.md](../../specs/042-recherche-par-contenu/verification.md) | Mode « Contenu », import, analyse, grille classée, **HEIC** analysé comme JPEG (orientation EXIF non corrigée). | Modèle embarqué, essai manuel T034, Mac 8 Gio, qualité requête, plancher de score, RELEASE perf, comparatif Swift/Python bibliothèque réelle |
| 2 | **Une analyse qui dure** | **Implémentée (044, 2026-12-10)** — [verification](../../specs/044-analyse-arriere-plan/verification.md) | Auto-start, pause/reprise, thermique/batterie, ETA, message unique, indicateur global. M10 = essai manuel fluidité. | file multi-bibliothèques |
| 3 | **DNG seuls et couples DNG+JPEG** | Partiel (HEIC livré en **042**) | Couple DNG+JPEG inchangé ; HEIC/HEIF en analyse de contenu (042). | DNG seul encore non encodé ; orientation EXIF (proposition **043**) |
| 4 | **Dire quand rien ne ressort** | **Spécifiée (2026-12-10)** — [046](../../specs/046-rien-ne-ressort/spec.md) | Bandeau « aucune photo ne ressort nettement » (étalonné par mesure), grille atténuée + « Afficher quand même », « Afficher 200 de plus », priorité couverture < 20 % analysé. | seuil réglable par l'utilisateur ; τ provisoire en code |
| 4b | **UX zone d'état recherche** | **Faite (2026-12-11)** sauf essai manuel — [047](../../specs/047-ux-zone-etat-recherche/spec.md), [verification](../../specs/047-ux-zone-etat-recherche/verification.md) | Ligne d'état unifiée, bandeaux prioritaires, Détails popover, Limites ⓘ champ, « Afficher 200 de plus » au pied de grille, migration 045 en Réglages + indicateur. | essai manuel T062 |
| 4c | **Optimisation suite de tests** | **Faite avec réserves (2026-12-13)** — [048](../../specs/048-optimisation-tests/spec.md), [verification](../../specs/048-optimisation-tests/verification.md) | Profils `core` / `fast` / `integration` / `full` ; horloge injectée ; **full** ~6 min (2191 / 81). | L5 (T051–T052) et T060 **reportés** ; seuil 360 s légèrement dépassé |
| 5 | **Qualité des requêtes** | **Non ouverte (049)** | Reformulations, suggestions, aide à la description (hors redécoupage UX 047). | — |
| 6 | **Changer de modèle sans mélange** | Non ouverte | Importer un second paquet. La recherche continue sur l'ancien pendant la nouvelle analyse. Bascule, puis libération du disque. | plusieurs modèles actifs à la fois |
| 7 | **Grandes bibliothèques** | Non ouverte | Mesures à 100 000 photos et au-delà, puis seulement ce qu'elles exigent : matrice 8 bits, fichier projeté en mémoire, ou index approché. | recherche dans plusieurs bibliothèques |
| 8 | **Analyser hors de la bibliothèque affichée** | Non ouverte | Une file d'analyse. Les bibliothèques accessibles sont analysées l'une après l'autre. | — |

La recherche dans l’interface est le plus petit parcours encore absent. Avec l’index de la 041, elle suffit à juger la fonction sur une bibliothèque de quelques dizaines de milliers de photos.

Trois garanties de l’index sont déjà dans la 041 : la reprise après interruption, une mémoire bornée sur le pipeline, et l’exclusion des vecteurs périmés. On peut reporter la matrice en 8 bits, le fichier projeté et l'index approché. La pause explicite, la chaleur et la batterie restent dans la slice 2.

## 2. Ce que la recherche dans l’interface doit encore trancher

La 041 a déjà fixé le stockage, la portée, les essais et la reprise. Le tableau de 2026-12-08 est repris ci-dessous avec l’état au 2026-12-09.

| Question | Proposition de l'étude | État au 2026-12-09 |
|---|---|---|
| Où ranger les vecteurs | Fichier SQLite séparé du catalogue, sans migration de `catalog.sqlite`. | **Tranché pour les vecteurs** : fichier `ai_`. L’identité d’instance est, elle, dans `cull_catalog_meta` du catalogue (041, T003). |
| Comment fournir le modèle | Import explicite d'un paquet, empreinte vérifiée. | **Tranché pour l’usage local par la 045** : le modèle v2 est embarqué au build. « Remplacer le modèle… » garde l’import 042. **Réserve de licence** : L1/L2 non clos, pas de diffusion publique. |
| Portée de l'analyse | La bibliothèque affichée. | **Tranché par la 041.** |
| Coupe | Les 200 plus proches. | À trancher dans la spec de la recherche UI. |
| Score affiché | Aucun sur la grille. | À trancher dans la spec de la recherche UI. |
| Texte de l'interface | Mots de proximité. Aucun mot de certitude. | À trancher dans la spec de la recherche UI. |
| Essais | Encodeurs remplacés par des doubles déterministes. Aucun poids dans le dépôt, aucun téléchargement pendant les tests. | **En vigueur** (mock 041). La qualité du vrai modèle se vérifie hors de la suite de tests. |
| Reprise | Même règle que [03](03-architectures.md), section 2.2. Un lot interrompu est refait. Un vecteur périmé n'est pas servi. | **Tranché par la 041**, avec les réserves de sa vérification (tâches partielles T012, T017, T019, T021–T023, T033–T034, T038, T040). |
| Mémoire | File et lots bornés. La matrice a une taille connue. Dépasser le plafond arrête l'analyse et décharge le modèle, plutôt que de grandir sans limite. | File et lots bornés dans la 041. La matrice de recherche et le déchargement mesuré du modèle restent pour la recherche UI et les mesures. |

## 3. Points de gouvernance

Cette étude ne modifie pas la constitution. État au 2026-12-09.

| Point | État |
|---|---|
| Hypothèse ouverte « licences des modèles » | Modèle retenu : mSigLIP. NOTICE Pillow et conditions du checkpoint rédigés pour la 041. **Non clos pour une diffusion** : poids hors Git, pas de validation juridique. |
| Hypothèse ouverte « moteur Facet » | La recherche sémantique n'en a pas besoin. L'hypothèse reste ouverte pour les autres analyses. |
| Contraintes techniques de la constitution (Swift, ImageIO, SQLite) | Core ML et Accelerate sont utilisés par la 041, comme composants du système. La constitution n’a pas été amendée pour les nommer. |
| Famille `ai_` | Les vecteurs en relèvent. Aucune table `src_` n’est écrite. La 041 a ajouté `cull_catalog_meta` (clé `catalog_instance_id`) pour lier le fichier `ai_` au bon catalogue. |
| Sandbox | Inchangé : pas de téléchargement du modèle par l’application. |
| Principe VI | Les essais de qualité sur images réelles personnelles demandent toujours un accord. Le corpus public et les contrôles synthétiques ne le remplacent pas. |

## 4. Hors périmètre maintenu

Ces fonctions sont voisines. Elles ne sont pas préparées par les slices ci-dessus.

| Fonction | Remarque |
|---|---|
| Photos semblables à une photo | Les vecteurs d'image le permettraient. Autre parcours, autre interface. |
| Collection intelligente par contenu | Demande une nouvelle version de règle et une politique de rafraîchissement. |
| Recherche dans toutes les bibliothèques | L'application ne charge qu'une bibliothèque à la fois. |
| Texte visible dans les photos | Reconnaissance de caractères. Autre modèle, autre index. |
| Reconnaissance de personnes | Autre modèle, autres enjeux. |
| Mots-clés proposés par l'IA | Écrirait une suggestion là où la recherche ne fait que classer. |
| RAW propriétaires | Exclus par la slice 039. |
