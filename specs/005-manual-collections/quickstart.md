# Quickstart: Collections manuelles

> **État au 2026-12-01 : slice close.** L'utilisateur a réalisé les sept contrôles qui recouvrent les gestes 1 à 7 le 2026-12-01 (réussis, consignés dans `verification.md`). **Les gestes facultatifs 8 (collection vide) et 9 (fichiers disparus, `--vanish`) n'ont pas été rapportés comme essayés ; le 9 n'a pas été essayé à la main.** L'agent n'a émis aucune touche ni clic système. Les chiffres (29 photos) sont ceux des fixtures de la slice 003.

Cet essai se fait sur la copie isolée, **jamais** sur une bibliothèque réelle ni sur les applications installées.

## Préparation (automatique)

1. Reconstruire la copie isolée (fait par l'agent à la clôture, sans installation ni lancement) : `CULLING_BUNDLE_ID=com.mediahub.MediaHubCulling.test Scripts/run-app.sh --build`.
2. Préparer le dossier de démonstration, **une commande** (la même que pour la slice 004) :

   ```bash
   Scripts/demo-library.sh /tmp/culling-demo-manual
   ```

   Elle crée ce dossier, y écrit les 29 photos de fixtures (synthétiques) et un marqueur caché `.culling-demo-fixtures`, puis affiche son chemin. Sans argument, elle utilise `/tmp/culling-demo-collections` : si ce dossier existe encore de la slice 004, elle le **refuse** (non vide) ; donnez alors un autre chemin. Le dossier est **sous `/tmp` ou `$TMPDIR` seulement** ; elle refuse un dossier existant non vide, un lien symbolique et tout dossier hors des répertoires temporaires. Pour recommencer : supprimez le dossier vous-même, ou donnez un autre chemin. **`--vanish` n'accepte que ce dossier-là** : un dossier créé par une version plus ancienne du script n'a pas le marqueur et est refusé.
3. Lancer la copie isolée (`.build/app-test/MediaHubCulling.app`, par exemple `open` depuis le Finder) et ajouter ce dossier avec ⌘O (`/tmp` est un lien vers `/private/tmp` : au besoin, ⇧⌘G dans la fenêtre de choix pour saisir le chemin). Attendre la fin de la lecture des mots-clés.

## Les gestes essentiels (9 gestes)

1. **Créer depuis une photo** : sélectionner une photo, dans le panneau de droite « Ajouter à une collection… » › « Nouvelle collection… », taper « À imprimer », « Créer ». *Attendu* : dans la barre latérale, section « COLLECTIONS » (au-dessus de « COLLECTIONS INTELLIGENTES »), une ligne « À imprimer · 1 » ; le bloc « Collections » de la photo la montre ; la grille n'a pas changé.
2. **Ranger** : sélectionner deux autres photos, pour chacune « Ajouter à une collection… » › « À imprimer ». *Attendu* : « 3 » ; la collection est cochée et inactive dans le menu de la photo déjà rangée.
3. **Retrouver** : cliquer la ligne « À imprimer ». *Attendu* : la grille montre exactement les 3 photos, dans l'ordre de la bibliothèque, barre « Collection : À imprimer · 3 photos sur 29 » ; les flèches et `P` agissent aussitôt.
4. **Retirer** : photo sélectionnée dans la collection, « Retirer de la collection » (barre) ou la croix du bloc. *Attendu* : la photo quitte la grille, « 2 », la **sélection passe à la photo voisine** ; la photo retirée est toujours dans la bibliothèque (« Quitter la collection »), sa pastille de décision n'a pas bougé.
5. **Relancer** : ⌘Q puis relancer la copie isolée. *Attendu* : « À imprimer · 2 » avec ses 2 photos, aucune collection active.
6. **Renommer** : clic droit sur la ligne, « Renommer… », « À imprimer en A3 », valider. *Attendu* : le nouveau nom, mêmes photos.
7. **Supprimer** : clic droit, « Supprimer… ». *Attendu* : la confirmation dit que seul le regroupement disparaît. Confirmer : la ligne disparaît, les 29 photos et leurs décisions sont toujours là.
8. (facultatif, 2 gestes) **Collection vide** : le bouton « + » de l'en-tête, créer « Vide ». *Attendu* : « 0 » ; l'ouvrir montre une grille vide qui explique comment la remplir.
9. (facultatif, 3 gestes) **Une photo disparue** : dans l'application, filtrer « Lieux › Architecture » et ranger dans une collection (par exemple « Archi ») **trois photos nommées** : `gothique.tiff`, `branche-a.jpg` et `reunion-commune.jpg` ; puis, dans un terminal, `Scripts/demo-library.sh --vanish /tmp/culling-demo-manual` (une seule fois par dossier de démonstration : `gothique.tiff` est supprimé, `branche-a.jpg` est renommé `branche-a-renommee.jpg`, `reunion-commune.jpg` est réécrit au même chemin) ; dans l'application, ⌘R, puis ouvrir la collection. *Attendu* : la photo **réécrite en place** est toujours membre ; la **supprimée** et la **renommée** ne sont plus affichées ; la ligne porte un marqueur ; le message sous la barre nomme leur ancien chemin et dit qu'**aucun rapprochement** n'est fait ; le fichier renommé, nouveau, n'est dans **aucune** collection. « Oublier » (confirmer) : le message et le marqueur disparaissent, les photos présentes ne bougent pas.

## Vérifications que les tests ne remplacent pas

- La section « COLLECTIONS », le bloc « Collections » de la photo, le menu d'ajout, la feuille, le clic droit et les confirmations ont un **rendu correct** (alignement, lisibilité, noms longs tronqués proprement) ; la fenêtre garde ses trois colonnes et son défilement.
- Après un choix dans le menu d'ajout ou un clic sur une croix, les flèches et `P` agissent aussitôt (le clavier n'est pas volé).
- Pendant la feuille de nom, taper des lettres n'agit pas sur le tri ; un nom vide, déjà pris (casse ignorée, y compris par une collection intelligente) est refusé avec un message sous le champ.
- VoiceOver lit les lignes, le bloc et le message d'introuvables (à essayer à part si vous le souhaitez).

## Non essayé volontairement

- **Sélection multiple et glisser-déposer** : hors périmètre.
- **Rapprochement des fichiers déplacés ou renommés** : hors périmètre (chantier d'identité) ; un identifiant supprimé n'est jamais réutilisé (un fichier recréé n'hérite d'aucune appartenance), mais un fichier remplacé par une photo différente au même chemin, sans découverte entre les deux, **reste** membre (limite déclarée).
- Une **bibliothèque réelle** : aucun essai.
- De grandes collections et les performances : non mesurées.
