# Quickstart : lecture technique

**Date** : 2026-12-02, clôture le 2026-12-03.

## Expérimentation native (voie retenue)

Tests ciblés `TechnicalIndicatorsTests` sur JPEG et PNG synthétiques temporaires. Copie sandboxée d'essai, identifiant `com.mediahub.MediaHubCulling.technical-experiment`, droits actuels, argument `--technical-experiment` et variable `CULLING_TECHNICAL_EXPERIMENT=1`. Elle quitte avant l'interface. Pas de photothèque réelle, pas de Python, pas de modification du dépôt Facet ni des droits.

## Annexe : procédure Python, non retenue

**Statut d'origine** : procédure écrite avant la sonde. Ne pas la lancer. Le bilan est [experiment-report.md](experiment-report.md).

## 0. Accord, puis expérimentation isolée

Seulement après un accord explicite, avec `CULLING_TECHNICAL_EXPERIMENT=1` :

1. Vérifier qu'un Python `>= 3.10` est déjà là. S'il n'y est pas, s'arrêter. Ne pas en télécharger.
2. Créer un `venv` **privé**, hors du Facet personnel et hors de `/Applications/Facet.app`.
3. Y installer seulement `numpy`, `opencv-python-headless`, `scipy` et `pillow`. Consigner les versions exactes installées, pas seulement les planchers de `research.md`, § 3.
4. Déposer le commit `2dadc489713887c56cd899c6db27dfa8c824013a` par `git archive` dans ce dossier privé, avec le fichier `LICENSE` de ce commit. Ne rien écrire dans le dépôt Facet.
5. Lancer les calculs **depuis la copie sandboxée** de Culling, sur des JPEG et PNG **synthétiques** d'un dossier temporaire : dégradé sombre, cadre uni, mire de contours, une image avec étiquette d'orientation EXIF. Douze fichiers au plus. Un script lancé seulement depuis le Terminal ne démontre pas cet accès.
6. Consigner : modules chargés (sans torch, insightface, mediapipe), valeurs réellement renvoyées, écart plein cadre / 1 600 px, temps à froid et à chaud, taille du `venv`, empreinte du dossier d'images et du dépôt Facet inchangées. Le relevé n'ajoute pas un plafond 0–10.

**Point de décision.** Présenter les chiffres et s'arrêter. Aucun seuil de coût n'est convenu : des chiffres favorables ne passent pas aux sections suivantes. La migration et l'interface attendent une décision explicite. Si le lancement sandboxé exige de changer la sandbox, les permissions ou le mode de distribution, présenter les options avant de continuer, et ne pas désactiver la sandbox pour faire réussir l'essai.

## 1. Démonstration dans l'application

Copie isolée : `.build/app-test/MediaHubCulling.app`, identifiant `com.mediahub.MediaHubCulling.test`. Lancement : `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh`. Dossier synthétique hors de toute photothèque.

**Résultat manuel du 2026-12-03**, séparé des tests : l'utilisateur accepte le panneau simplifié et rapporte que les cinq contrôles passent. L'invalidation après remplacement d'un fichier n'est pas comptée dans cette validation. Le détail est dans [verification.md](verification.md), § 4.

**1. Lire trois photos**
Ajouter le dossier de démonstration par le panneau. Sélectionner trois JPEG ou PNG, dont une image sombre et une image douce. Choisir « Lire les indicateurs ».
*Voir* : lignes compactes Netteté, Luminance moyenne, Tons sombres et Tons clairs en pourcentages. « Détails du calcul » est fermé. Aucun mot qui juge, aucune note sur 10, aucune jauge de netteté.

**2. Décisions**
Poser Conserver sur l'une, avant ou pendant la lecture.
*Voir* : la pastille reste. Les indicateurs ne disent pas de garder ou de rejeter.

**3. Refus, erreur, périmé**
Demander la lecture sans sélection, puis avec toutes les photos du dossier (plus de douze), puis avec le TIFF et le fichier illisible. Remplacer ensuite un JPEG déjà lu et actualiser.
*Voir* : chaque refus dit pourquoi. Le TIFF et l'illisible n'ont pas de nombre. La photo remplacée n'affiche plus ses anciens nombres comme actuels.

**4. Autre bibliothèque**
Ouvrir `/tmp/culling-013-demo-autre` par le panneau.
*Voir* : ce dossier ne montre pas les nombres du premier. Revenir au premier les retrouve. Une lecture déjà finie ne reprend pas toute seule.

**5. Comparaison et collection**
Comparer deux photos déjà lues. Revenir à la grille. Créer une collection manuelle et l'ouvrir.
*Voir* : la comparaison, la sélection multiple et la collection se comportent comme avant. Chaque indicateur reste sur sa photo.

Dossiers : `/tmp/culling-013-demo` et `/tmp/culling-013-demo-autre`. Images synthétiques seulement.

## 2. Ce que cette démonstration ne vérifie pas

Les RAW, le HEIC, une vraie photothèque, VoiceOver, la couleur à l'écran. Le temps et la mémoire des 24 et 48 Mpx sont dans [native-experiment-report.md](native-experiment-report.md), pas dans ces dossiers.
