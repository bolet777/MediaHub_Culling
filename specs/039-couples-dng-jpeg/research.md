# Research : Couples DNG+JPEG

## 1. Cause de l’absence

**Decision** : le DNG n’est pas une photo tant que l’extension n’est pas acceptée. Le corriger commence par `SupportedFormats` et par la contrainte `src_asset.ext`, pas par le filtre ni par la vignette.

**Rationale** : l’essai du 2026-12-07 ([diagnostic.md](diagnostic.md)) a mis un JPEG décodable sous le nom `.DNG`, à côté d’un JPEG et d’un DNG seul. Les deux `.DNG` étaient lisibles par ImageIO (`public.jpeg`, vignette produite) et absents du catalogue. Un `.jpg` illisible, lui, est resté listé. `FileFormat` n’a pas de cas DNG, mais le filtre n’est jamais atteint. Aucun code ne groupe deux fichiers.

**Alternatives considered** : traiter l’absence comme un échec de décodage (contredit par l’essai) ; n’afficher le DNG que s’il se décode (interdit par la spécification : un refus ne doit pas le faire disparaître).

## 2. Périmètre DNG, pas tous les RAW

**Decision** : seule l’extension `dng` entre. `cr2`, `cr3`, `nef`, `arw`, `raf`, `orf`, `rw2` et les autres restent ignorés.

**Rationale** : la demande nomme les couples DNG+JPEG. ImageIO annonce `com.adobe.raw-image` et beaucoup de RAW propriétaires sur macOS 26.7.3 ; les annoncer n’est pas une promesse de décodage.

**Alternatives considered** : ouvrir tous les types ImageIO (hors demande, et le message actuel dit déjà que les RAW propriétaires ne sont pas pris en charge).

## 3. Migration `v19-dng-couple`

**Decision** : une migration GRDB 7.12.1, identifiant `v19-dng-couple`, en contrôle de clés étrangères `.deferred` (le défaut de `registerMigration`). Elle recrée `src_asset` avec `dng` ajouté à la contrainte `ext`, copie toutes les lignes, conserve les `id`, rétablit l’index `src_asset_root_order` et la valeur `sqlite_sequence` de `src_asset`. Elle crée ensuite `cull_capture_pair`. Le tri lexicographique laisse `v9-src-root-hidden` en dernier. Les tests qui comptent 18 migrations passent à 19 ; ceux qui attendent `v9` en dernier restent vrais.

**Rationale** : SQLite ne modifie pas un `CHECK` par `ALTER TABLE`. Le mode `.deferred` désactive les clés pendant la migration et les revérifie avant l’enregistrement, ce qui est la procédure exigée par SQLite pour recréer une table citée par d’autres. Perdre `sqlite_sequence` réattribuerait d’anciens identifiants : une décision orpheline pourrait se rattacher à un autre fichier.

**Alternatives considered** : stocker le DNG hors de `src_asset` (les décisions et les collections ne le verraient pas) ; élargir le `CHECK` sans préserver la séquence (identité cassée).

## 4. Relation sans fusion

**Decision** : `cull_capture_pair` relie au plus deux identités, avec `ON DELETE SET NULL` sur chaque photo et aucune cascade vers l’autre photo ni vers ses notes, décisions, mots-clés ou collections. La suppression d’une bibliothèque réellement effacée peut supprimer la relation (`root_id`), pas les fichiers. Le choix `separated` est la seule préférence persistée. La représentation consultée ne l’est pas : au relancement, le JPEG redevient la représentation initiale.

**Rationale** : la spécification exige deux identités, une relation réversible, et la survie des données de l’autre membre. Le modèle d’identité actuel retire la ligne d’un fichier vu absent et ne réutilise pas son identifiant. La clé dossier + nom survit à ce remplacement d’identifiant ; les données de tri, elles, restent sur l’ancien identifiant, comme aujourd’hui.

**Alternatives considered** : une seule ligne de catalogue pour les deux fichiers (perd l’identité et l’écriture par membre) ; ne rien persister et recalculer toujours (oublie « Afficher séparément » au relancement).

## 5. Veto de prise de vue

**Decision** : la clé est le dossier et le nom. Le veto lit, seulement pour un candidat, `DateTimeOriginal` (à défaut `DateTimeDigitized`), `BodySerialNumber` et `ImageUniqueID`. Écart d’instants connu supérieur à 2 secondes, ou deux séries connues différentes, ou deux identifiants connus différents : pas de couple. Champ absent : pas une contradiction. L’heure de fichier n’est pas lue pour cela. Aucun fuseau n’est inventé. Ces champs ne sont pas stockés et ne nourrissent pas l’arbre des périodes.

**Rationale** : la demande interdit de regrouper sur la seule heure, et demande d’écarter une association manifestement fausse. Deux secondes couvrent un arrondi de sous-seconde sans accepter une autre prise. Ne pas stocker la date évite une seconde navigation.

**Alternatives considered** : exiger une date des deux côtés (laisserait seuls des couples sans métadonnées, cas fréquent d’un JPEG exporté) ; utiliser l’heure de modification (un copie a une autre heure) ; `CIRAWFilter` (rendu développé, hors périmètre).

## 6. Sidecar `nom.xmp`

**Decision** : `nom.ext.xmp` reste attaché au fichier exact. Si le seul motif d’ambiguïté de `nom.xmp` est le couple (exactement un JPEG et un DNG de ce nom), le sidecar reste retenu par le JPEG et n’est pas lu pour le DNG. Tout autre partage de nom garde la règle actuelle : ambigu, attaché à personne.

**Rationale** : aujourd’hui `nom.xmp` se lie à l’unique photo de ce nom. Indexer le DNG rendrait ce sidecar ambigu et pourrait, à la relecture, retirer des mots-clés du JPEG. La spécification interdit cette perte et interdit aussi de copier le sidecar vers le DNG.

**Alternatives considered** : laisser l’ambiguïté actuelle (régression du JPEG) ; attacher `nom.xmp` aux deux (copie de fait).

## 7. Publication et filtres

**Decision** : une entrée groupée n’existe dans le résultat que si les deux membres y sont et que `separated` vaut 0. Sinon chaque membre présent est autonome. La sélection d’une entrée groupée produit les deux identités, une fois. ⌘A développe les entrées du résultat puis déduplique. L’ordre croissant utilise le chemin du JPEG pour un couple, puis le chemin du fichier pour une entrée seule. Le décroissant est l’inverse exact de cette liste d’entrées.

**Rationale** : c’est la clarification du 2026-12-07. Elle rend vrais en même temps « le couple cible les deux » et « un membre exclu n’est pas touché ».

**Alternatives considered** : garder le badge même si un membre est filtré (l’action viserait un fichier invisible, ou viserait les deux) ; compter les entrées comme des fichiers (le compteur ment).

## 8. Consultation

**Decision** : « Voir le DNG » décode le fichier DNG par le même ImageIO que les autres photos. Le libellé dit DNG. Si ImageIO ne produit pas d’image, l’état illisible s’affiche et le JPEG voisin n’est pas substitué. « Voir le JPEG » décode le JPEG et le dit. L’identité d’entrée ne change pas. Pas de `CIRAWFilter` : un DNG réel peut n’offrir qu’un aperçu embarqué, et ce fait doit être dit dans l’essai manuel, pas compensé par un autre fichier.

**Rationale** : l’essai synthétique a prouvé qu’un contenu JPEG renommé `.dng` est classé `public.jpeg`. Ce n’est pas un DNG d’appareil. ImageIO annonce `com.adobe.raw-image`, sans preuve sur un fichier réel.

**Alternatives considered** : afficher le JPEG quand le DNG échoue (interdit) ; promettre un négatif développé (non vérifié, hors de cette slice).

## 9. Écriture

**Decision** : les listes d’extensions de `RatingFileWrite`, `KeywordFileWrite` et `PickLabel` ne changent pas. Le geste sur un couple lance le chemin déjà existant pour le JPEG et enregistre le DNG comme local, sans ouvrir le DNG en écriture. Le bilan concatène les deux résultats. Le texte quand le JPEG est écrit et le DNG ne l’est pas est « JPEG écrit · DNG : dans Culling uniquement ».

**Rationale** : la constitution refuse le DNG avant toute écriture. Un bilan unique « écrit » serait faux.

**Alternatives considered** : sidecar XMP pour le DNG (interdit) ; recopier la note JPEG dans le DNG (interdit).

## 10. Fixtures

**Decision** : les tests fabriquent des octets temporaires. Un `.dng` illisible prouve qu’il reste listé. Un JPEG renommé `.dng` ne prouve pas le décodage d’un DNG. Le veto est testé sur des valeurs injectées ; une lecture ImageIO de `DateTimeOriginal` peut être prouvée sur un JPEG synthétique annoté. Un essai opt-in sur copies temporaires de vrais DNG reste hors de la passe par défaut, sur le modèle des essais HEIC déjà gardés derrière une variable d’environnement. Il n’est pas écrit dans cette commande.

**Rationale** : principe VI, et limite constatée le 2026-12-07.

**Alternatives considered** : chercher un DNG dans les photos personnelles (interdit).
