# Research : borner et purger le cache de vignettes

**Date** : 2026-12-06. Décisions pour [plan.md](plan.md). Les mesures sont dans [measures.md](measures.md).

## 1. Le code actuel confirme l’audit

**Decision** : partir de `ThumbnailLoader`, sans nouveau chargeur.

**Rationale** : au commit `a5b313444a0a9dd8ccd701dd277f7ffedf53c276`, `ThumbnailRequest.cacheKey` assemble bibliothèque, chemin, taille, date et côté ; `NSCache.countLimit` vaut 800 ; `writeToDisk` écrit un JPEG atomique dans `Caches/MediaHubCulling/thumbnails` et ne supprime rien. Le commit digiKam `a0f2ef62` n’est pas une dépendance.

**Alternatives considered** : un second cache à côté de l’actuel. Écarté : deux dossiers à purger, et les appelants connaissent déjà `ThumbnailLoader`.

## 2. Unité de coût mémoire

**Decision** : `bytesPerRow × height` du `CGImage` décodé. Le produit `largeur × hauteur × 4` n’est qu’une estimation de contrôle.

**Rationale** : sur toutes les images 8 bits de la campagne, les deux nombres ont coïncidé (512×384 = 786 432 octets). La résidence du processus était plus haute (delta 593 Mio pour 558 Mio de tampons ; 2,2 fois les tampons sur l’échantillon bruité). Le budget de 256 Mio porte sur les tampons retenus, pas sur la résidence, que le chargeur ne commande pas entièrement.

**Alternatives considered** : garder 800 entrées. Écarté : ces 800 ont pesé 558 Mio. Un plafond d’octets laisse plus de petites vignettes et arrête les grandes.

## 3. Budgets

**Decision** : 256 Mio décodés, refus de rétention au-dessus de 8 Mio par entrée ; 1 Gio sur disque, refus de conserver un fichier au-dessus de 2 Mio ; dépassement temporaire de 16 Mio pour les écritures déjà lancées.

**Rationale** : voir measures.md, section 7. 256 Mio tiennent environ 341 vignettes 512×384. La relecture disque bruitée (1,14 ms) est très en dessous de la génération (15,92 ms). 1 Gio tient environ 8 900 fichiers à la médiane bruitée de 120 014 octets. Quatre décodages concurrents au plafond de 2 Mio font 8 Mio ; 16 Mio couvre cet écart. Les 6 % de RAM de digiKam ne sont pas repris.

**Alternatives considered** : 128 Mio et 512 Mio. Pas de campagne comparable : ce sont des alternatives non mesurées, pas des résultats écartés. Un panneau pour les régler. Écarté : pas de besoin démontré. Les valeurs initiales restent dans un seul type, modifiable dans le code.

## 4. Récence sans parcours à chaque accès

**Decision** : une table en mémoire, clé de variante vers date d’usage et taille du fichier. Elle est mise à jour à la lecture et à l’écriture. Elle est relue depuis un index dans le dossier de cache au lancement, et réécrite à la fin d’une purge ou quand le chargeur n’a plus de demande. Une demande qui connaît sa clé ne liste pas le dossier.

**Rationale** : le code actuel ne liste pas le dossier. Introduire une liste à chaque `load` remplacerait une croissance disque par un coût régulier. L’index manquant ou illisible autorise **une** liste, qui prend la date de fichier comme récence initiale (FR-018, FR-009).

**Alternatives considered** : la date de fichier comme seule récence, mise à jour à chaque lecture. Écarté : cela réécrit un attribut disque par vignette affichée. Un index dans le catalogue SQLite. Écarté : FR-019, le catalogue n’est pas touché.

## 5. Écriture et purge

**Decision** : l’écriture reste un remplacement atomique dans le dossier de cache. Le chemin temporaire est enregistré tant que l’écriture vit. La purge ne retire que des fichiers réguliers dont le chemin résolu est sous le dossier de cache résolu, et seulement s’ils sont des vignettes gérées choisies par récence, ou des temporaires enregistrés sans écriture vivante. Une entrée en cours de lecture ou d’écriture est sautée. Un lien n’est pas suivi. Si le dossier fourni est lui-même un lien, aucune purge. Un dossier réel explicitement injecté, comme celui des tests, reste un cache légitime.

**Rationale** : `Data.write(options: .atomic)` est déjà le mode d’écriture. La mesure de corruption a montré que `load` refait la vignette quand le JPEG du cache ne se décode pas (`try?` sur la lecture disque, puis décodage de l’original). Il faut garder ce repli et ne pas élargir les chemins supprimables.

**Alternatives considered** : supprimer tout fichier inconnu du dossier. Écarté : un fichier déposé là par erreur serait détruit. Il reste, et il compte comme obstacle s’il empêche le plafond (FR-013).

## 6. Coordination

**Decision** : le décodage reste limité à quatre travaux, comme aujourd’hui. Le nettoyage est une tâche séparée, réveillée quand le total suivi dépasse 1 Gio après une écriture terminée, et au premier usage si l’index manque. Il ne prend pas le limiteur de décodage. Les lectures ne l’attendent pas. Un résultat dont la génération de cellule a changé continue d’être ignoré par les appelants actuels ; cette slice ne modifie pas `PhotoItem`, `PreviewController` ni `ViewerController`, sauf si un test montre qu’un appel de cache les force à changer.

**Rationale** : la constitution demande le travail lourd hors du fil d’interface. Le dépassement de 16 Mio est le seul écart accepté, le temps des écritures déjà comptées.

**Alternatives considered** : purger sur le fil d’affichage quand le plafond est franchi. Écarté : FR-010.

## 7. Cache déjà présent

**Decision** : au premier lancement avec index absent, adopter chaque fichier régulier dont le nom est 64 caractères hexadécimaux et l’extension `.jpg`. Récence initiale : date de modification. Puis une purge en arrière-plan si la somme dépasse 1 Gio. Pas de vidage préalable.

**Rationale** : c’est le nom produit par `cacheKey` aujourd’hui. Les autres noms ne sont ni adoptés ni supprimés.

**Alternatives considered** : vider le dossier à la mise à jour. Écarté : FR-018.
