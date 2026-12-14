# Essai — en-tête compact (slice 056)

Distinct des tests automatisés. À faire dans l'application, après `./Scripts/run-app.sh`.

Anglais forcé (debug) : `CULLING_FORCE_LANGUAGE=en ./Scripts/run-app.sh`. Français : `CULLING_FORCE_LANGUAGE=fr ./Scripts/run-app.sh`.

## 1. Recherche par contenu, français

1. Ouvrir une bibliothèque qui a déjà une analyse.
2. Choisir une période (par exemple un mois).
3. Passer le champ en « Contenu », chercher `eau`.
4. Vérifier : une seule fois « Tout effacer », gris, à droite de « Détails », avec un filet entre les deux. La pastille « Contenu : eau » garde sa croix. Une coche discrète précède « Analyse terminée » quand l'analyse est finie.
5. Si le bandeau « Aucune photo ne ressort nettement… » apparaît : carte arrondie, loupe, titre gras, sous-titre gris, « Afficher quand même » en pastille à droite. Le clic affiche quand même, comme avant.
6. « Tout effacer » enlève la recherche et les filtres ; le mois reste affiché. La croix de la pastille n'enlève que la recherche.

## 2. Anglais

Relancer avec `CULLING_FORCE_LANGUAGE=en`. Même parcours. « Clear all », « Details », « Show anyway », « Whole library » restent dans leur carte ou leur bande, sans déborder.

## 3. Autres vues

Pour chacune : collection, collection manuelle, personne, note, mot-clé. La bande est une carte, avec une icône, le texte habituel sur une ligne, et le bouton de sortie (flèche, plus de croix). Sur une collection manuelle, retirer la photo sélectionnée fonctionne encore.

## 4. Fenêtre étroite

Réduire la fenêtre jusqu'au minimum habituel. Le bouton « Afficher quand même » / « Show anyway » passe sous le texte du bandeau. La fenêtre n'exige pas d'être plus large qu'avant. La bande de période ne déborde pas.

## 5. Échec de recherche

Si un échec de recherche s'affiche, son bandeau a encore l'action pour effacer la recherche (et réessayer). Ce n'est pas un second « Tout effacer » sur la rangée des pastilles.
