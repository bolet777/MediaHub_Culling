# Quickstart: Collections intelligentes par mot-clé

> **État au 2026-12-01 : code livré, vérifié par des tests automatisés ; gestes 1 à 7 essayés et réussis par l'utilisateur le 2026-12-01 (voir `verification.md`, section 3) ; le geste 8 (facultatif) n'a PAS été fait à la main.** Il décrit l'essai **court** que l'**utilisateur** fera, avec sa souris et son clavier, sur des données de démonstration préparées par **une** commande. Rien ici n'est déclaré réussi par l'agent. Les chiffres (29 photos, 8 puis 7) sont ceux des fixtures de la slice 003.

Cet essai se fait sur la copie isolée, **jamais** sur une bibliothèque réelle ni sur les applications installées.

## Préparation (automatique)

1. Reconstruire la copie isolée (fait par l'agent à la clôture, sans installation ni lancement) : `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build`.
2. Préparer le dossier de démonstration, **une commande** :

   ```bash
   Scripts/demo-library.sh
   ```

   Elle crée `/tmp/culling-demo-collections`, y écrit les 29 photos de fixtures (synthétiques) et affiche son chemin. Un autre dossier se donne en argument, **sous `/tmp` ou `$TMPDIR` seulement**. Elle refuse un dossier existant non vide, un lien symbolique et tout dossier hors des répertoires temporaires ; elle n'écrit nulle part ailleurs, ne supprime rien et ne connaît aucune bibliothèque réelle. Pour recommencer : supprimez le dossier vous-même, ou donnez un autre chemin.
3. Lancer la copie isolée (`.build/app-test/MediaHubCulling.app`, par exemple `open` depuis le Finder) et ajouter ce dossier avec ⌘O (`/tmp` est un lien vers `/private/tmp` : au besoin, ⇧⌘G dans la fenêtre de choix pour saisir le chemin). Attendre que la lecture des mots-clés soit finie.

## Les gestes essentiels (8 gestes)

1. **Filtrer** : bouton « Mots-clés » de la barre de filtre, choisir « Lieux › Architecture ». La barre dit « Filtre : Lieux › Architecture · 8 photos sur 29 ».
2. **Enregistrer** : « Enregistrer comme collection… ». La feuille propose le nom « Architecture ». Cliquer « Créer ».
   *Attendu* : dans la barre latérale, section « COLLECTIONS INTELLIGENTES », une ligne « Architecture », « Mot-clé : Lieux › Architecture », « 8 » ; la barre au-dessus de la grille dit « Collection : Architecture · 8 photos sur 29 ».
3. **Quitter** : « Quitter la collection ». *Attendu* : les 29 photos.
4. **Retrouver** : cliquer la ligne « Architecture ». *Attendu* : les mêmes 8 photos qu'au geste 1, les flèches et `P` agissent aussitôt.
5. **Relancer** : ⌘Q puis relancer la copie isolée. *Attendu* : la collection est dans la barre latérale avec « 8 », aucun filtre actif.
6. **Renommer** : clic droit sur la ligne, « Renommer… », taper « Architectures », valider. *Attendu* : le nouveau nom, mêmes photos.
7. **Supprimer** : clic droit, « Supprimer… », confirmer. *Attendu* : la ligne disparaît, les 29 photos sont toujours là, les décisions déjà faites aussi (pastilles).
8. (facultatif, 2 gestes) **Suivre les fichiers** : refaire les gestes 1 et 2, puis, dans un terminal, `Scripts/demo-library.sh --refresh /tmp/culling-demo-collections` (une seule fois par dossier de démonstration ; un second appel est refusé) ; dans l'application, ⌘R. *Attendu* : la collection passe de **8 à 7** photos toute seule, sans autre geste.

## Vérifications que les tests ne remplacent pas

- La section « Collections intelligentes », la feuille de nom, le menu du clic droit et la confirmation ont un **rendu correct** (alignement, lisibilité, noms longs tronqués proprement) ; la fenêtre garde ses trois colonnes et son défilement.
- Le clic droit et la feuille se pilotent au clavier (tabulation, Entrée pour valider, Échap pour annuler) ; pendant la feuille, taper des lettres n'agit pas sur le tri.
- Un nom vide ou fait d'espaces est refusé avec un message sous le champ ; un nom déjà pris (casse ignorée, accents conservés) aussi : aucun suffixe automatique n'est ajouté, on choisit un autre nom.
- Une collection dont le mot-clé a disparu reste dans la liste avec « 0 » et la grille dit « Aucune photo ne porte plus ce mot-clé » (à voir en rejouant le geste 8 avec « Styles › Architecture »).
- VoiceOver lit les lignes et les messages (à essayer à part si vous le souhaitez).

## Non essayé volontairement

- Les collections **manuelles** (slice suivante).
- Une **bibliothèque réelle** : aucun essai.
- De grandes bibliothèques et les performances : non mesurées.
