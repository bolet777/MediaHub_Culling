# Research — slice 051 (lots B et D)

**Date** : 2026-12-13

## Lot B — filtres, barre latérale et inspecteur

Les libellés, aides, annonces et éléments d'accessibilité passent par `L10n`. Les choix de tri gardent une identité indépendante du titre rendu. Les sections repliées de l'inspecteur distinguent absence et statut par leur état de lecture ; la présentation de l'écriture des notes s'appuie sur le format et l'état d'écriture, sans chercher une phrase dans la légende.

Les périodes restent déterminées par les chemins, sans modifier `FolderPeriod`. L'année et le mois de dossier conservent leurs formats ASCII `AAAA` et `MM`. Le calendrier grégorien fournit les mois via `AppLocale.formatting` ; le mois est capitalisé dans l'arbre et en minuscules dans l'annonce. Les libellés « Sans mois » et « Hors structure » restent au catalogue.

## Lot D — rapprochements, bibliothèque et technique

Les avis, refus, aides et détails de rapprochement viennent du catalogue. La pagination distingue les listes par un type, et non par un nom traduit. Les dates conservent leurs formats `AppLocale`. La bibliothèque, la progression et les dialogues de dossier utilisent les mêmes accès à `L10n`. Les messages d'erreur de l'expérience technique sont localisés ; le jeton interne de refus de signet reste indépendant de la locale.

## Compteurs et périmètre

Le compte brut sélectionne les variations plurielles, et le nombre affiché est formaté avec `AppLocale`. Les combinaisons de compteurs (prises/fichiers, bilan d'actualisation, avis de collection, rapprochements) utilisent des clés de messages complets ou un pluriel de message complet avec des arguments positionnels. Aucune terminaison de pluriel n'est construite en Swift.

Le cliquet passe de **697 à 226** littéraux comptés sur 227 fichiers : lot B **296 → 0**, lot D **175 → 0**. Le catalogue passe de **351 à 1 005** entrées, sans modifier les entrées existantes. Les lots C, E et G, les chemins SQLite et d'écriture photo, la logique de recherche sémantique et les raccourcis ne changent pas. Les valeurs anglaises restent des fixtures `[TEST en]` jusqu'à la slice 053.

Voir [verification.md](verification.md) pour les résultats.

## Outil éphémère

Un script `merge-l10n-keys.py` a servi à fusionner des entrées JSON dans `Localizable.xcstrings` pendant la migration ; il n’est pas conservé dans le dépôt (copie hors repo pour archives locales).
