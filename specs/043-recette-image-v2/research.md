# Recherche : Recette d’image v2

**Date** : 2026-12-09  
**Mesures** : [measures.md](measures.md)

## 0. Décisions de Cyril (porte T001, 2026-12-09)

1. **Réindexation complète acceptée.** Les vecteurs v1 restent sur disque. Ils ne sont jamais servis quand l’espace actif est v2. La purge est une autre slice.
2. **Recette retenue : `thumb512-transform`.** `CGImageSourceCreateThumbnailAtIndex`, `ThumbnailMaxPixelSize` 512, `kCGImageSourceCreateThumbnailWithTransform`, puis bicubique 256. Identifiant manifesté : `exif-thumb512-bicubic-v2`. Critère d’invariance sur copies synthétiques (tags 3, 6 et 8) : médiane ≥ 0,995 et minimum ≥ 0,97. La photo du minimum 0,97 des mesures M4 est identifiée plus bas (section 8) avant de figer ce seuil.
3. **Paquet déjà importé : réimport obligatoire.** Pas de script de migration. Un manifeste de texte couplé à l’espace v1 est refusé à l’import (`SemanticModelStore`), avant tout chargement Core ML. S’il est déjà installé, le lancement signale « modèle à réimporter » sans toucher à l’index ni aux photos. `outils` `ajouter-manifeste-texte.py` écrit un manifeste v2 sur une copie du paquet, jamais sur le POC d’origine.

## 8. Minimum 0,97 de M4 (photo et tag)

Sonde `testM4NamesTheMinimumOptIn` (debug, mêmes 8 JPEG d’orientation 1, graine `0x0430_4F52_494E`, copies JPEG qualité 0,95, modèle du paquet de démo). Sortie : `.build/image-recipe-v2-m4-argmin.txt`. L’empreinte du dossier photos est identique avant et après (assertion du test, lecture seule).

Le minimum n’est pas un tag. Il est une seule photo : `2025/10/IMG_E0743.JPG`, tag 6, cosinus brut **0,9687** (le tableau M4 arrondit à 0,97). La même photo au tag 3 vaut 0,9701, au tag 8 vaut 0,9927. Les sept autres photos restent ≥ 0,9897 sur les trois tags. Le tag 6 des autres photos est entre 0,9897 et 0,9994 : ce n’est pas un défaut du tag 6, ni du tag 3.

Ce n’est pas non plus un type. Les huit fichiers sont en Display P3. `IMG_0356_EDITED.JPG` est plus petit (711×556) et reste ≥ 0,996. Plusieurs fichiers ont des dimensions EXIF qui ne collent pas au JPEG ; celui-ci est le seul dont l’aspect EXIF (1152×2048) s’écarte fortement du JPEG réel (985×1098). Les pixels EXIF décrivent une autre image que le fichier. La copie synthétique, elle, est réencodée depuis le décodage du JPEG.

Options testées sur cette paire, tag 6 :

- miniature 768, avec transformation : **0,9958**
- miniature 512 avec `kCGImageSourceShouldAllowFloat` : **0,9687** (aucun effet)

Le flottant ne change rien. Une miniature 768 remonterait ce cas au-dessus de 0,995, mais le creux n’est ni un tag ni un type de photo. La recette figée reste `thumb512-transform`, comme décidé. Le seuil d’acceptation des tests synthétiques PNG (médiane ≥ 0,995 et minimum ≥ 0,97) n’est pas abaissé. Le 0,97 publié est l’arrondi de ce seul fichier, pas un plancher de tous les tags.

## 1. Identité du nouvel espace (id, recette, empreinte)

**Décision (proposée)** :

- `id` : `msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768` (nom à figer à l’implémentation si collision).
- `preprocessRecipe` : `exif-thumb512-bicubic-v2` (reflète le chemin retenu par M2 ; ajuster si la porte change le chemin).
- `modelRevision`, `dimension`, `normalization`, `weightPrecision`, `schemaVersion` : **identiques** à v1.
- `modelBundleFingerprint` : **inchangé** (`e1550aacc87b31798a70a557e03e0c6169c2294afd8169eb40307c0d591102dd`) — mêmes artefacts image `.mlmodelc`.
- `tokenizerRevision` côté image : inchangé ; côté **texte** : bump mineur si le manifeste texte versionne le couplage.

**Implications** :

| Composant | Action |
|-----------|--------|
| Manifeste image v1 | Aucune modification fichier en dépôt |
| Manifeste texte | `pairedImageVectorSpaceID` → id v2 ; nouveau manifeste texte ou révision semver documentée |
| `SemanticTextBundle` | Refus import si paired ≠ espace actif app |
| Paquet Application Support | Ancien paquet texte + image reste sur disque ; texte invalide tant que non réimporté |
| `outils/ajouter-manifeste-texte.py` | Option `--image-space v2` ou valeur par défaut v2 après bascule |
| `SemanticModelStore` | Deux empreintes connues ; actif = v2 ; pas de mélange |

**Alternatives** :

- A) Nouvel empreinte manifeste image (rejeté : poids identiques, coût revalidation inutile).
- B) Même `id` avec bump recipe seulement (rejeté : [versionnement-vector-space.md](../041-indexation-semantique-locale-persistante/contracts/versionnement-vector-space.md) exige nouvel `id`).

## 2. Cohabitation vecteurs v1 dans `ai_`

**Décision** : conserver les lignes `ai_embedding` / états v1 sur disque ; `activeVectorSpaceID` et règles `servedEmbedding` ignorent tout vecteur dont `vector_space_id` ≠ actif. Compteurs recherche : « analysées » = valides **v2** seulement. Purge v1 = slice ultérieure.

**Alternative** : migration destructive au premier lancement v2 (rejetée : risque perte récupérable, constitution III).

## 3. Interface « réanalyse nécessaire »

**Décision** : réutiliser le panneau « Détails » et la ligne de couverture 042 : distinguer « fichiers non analysés » vs « analyse sur **ancienne recette** » via compteur dédié ou regroupement dans les raisons (ex. catégorie « Analyse ancienne »). Aucun démarrage automatique. Mots interdits recherche inchangés (FR-007 042).

**Alternative** : bannière bloquante unique (rejetée : trop agressive pour grandes bibliothèques partiellement indexées).

## 4. Chemin de décodage retenu (d’après mesures M2–M4)

**Décision (mesurée Release, [measures.md](measures.md))** :

- Retenir **`thumb512-transform`** puis bicubique 256.
- Justification : médiane **~68 ms** vs **~177 ms** (fullres) ; cosinus vs v1 orientation 1 = **1,00** ; invariance M4 médiane **1,00** (min **0,97**) ; recouvrement top-10 M5 moyen **9,1/10** vs v1.
- **Écarter** `thumb256-transform` : invariance M4 minimum **0,94** (tag 3) et fidélité o=1 médiane **0,97** sous le seuil proposé.

**Seuils contrat** : recouvrement top-10 moyen ≥ **7/10** (mesuré 9,1 pour `thumb512-transform`) ; invariance orientation cosinus ≥ **0,99** (mesuré médiane 1,00, min 0,97 — accepter marge min 0,97 sur 8 photos synthétiques ou augmenter échantillon à l’implémentation).

**Critère orientation** : cosinus ≥ **0,99** paires M4 pour la recette retenue (**PORTE T001** : valider min 0,97 vs exiger 0,99 strict).

## 5. Parallélisme et priorité

**Décision** : indexer avec **2–4** encodeurs parallèles max en Release si M3 monte le débit sans saturer ; conserver admission discovery/vignettes (041). QoS encodage `.utility` (042) sauf si M3 + essai UI montrent marge.

**Alternative** : parallélisme 8 par défaut (risque thermique → 044).

## 6. Paquet importé avec ancien manifeste texte

**Décision** : état `modelPairingOutdated` : recherche Contenu indisponible jusqu’à import d’un dossier paquet dont le manifeste texte déclare v2 ; message invitant à réimporter depuis la source du modèle (pas de téléchargement). Les vecteurs v1 restent sur disque mais ne comptent pas.

## 7. Migration sans `catalog.sqlite` / schéma `ai_`

**Décision** : **possible** — nouveau row `ai_vector_space`, embeddings v2 en INSERT normaux ; colonnes existantes suffisent. `catalog_instance_id` inchangé. Coût : taille disque double tant que v1 non purgé ; complexité compteurs.

**Si refusé** : seule alternative serait purge globale `markAllStale` + schéma (inutile si serve rule par espace).