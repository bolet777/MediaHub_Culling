# Quickstart : Repères de décision et sélection

Essai dans la vraie fenêtre, après implémentation. Les tests automatisés et les captures ne le remplacent pas. `Maquette/decision.png` n’est pas une preuve de lisibilité : ses titres et sa légende ne sont pas dans l’application.

Lancer avec `./Scripts/run-app.sh`. Dossier de photos temporaire ou de démonstration, pas une bibliothèque personnelle à modifier. Cette slice ne doit rien écrire dans les fichiers.

## 1. Quatre décisions

Poser conserver, à revoir, rejeter, et laisser une photo sans décision.

- Coche sauge, horloge cuivre, croix terracotta, et rien pour la quatrième.
- Icônes à droite des étoiles, pas sur la photo.
- Aucun titre « Rejets atténués » ni légende de la planche.

## 2. Rejet

- La photo rejetée est un peu plus sombre que sa voisine de luminosité proche. Le nom, les étoiles, l’icône et, si elle est sélectionnée, le cadre cuivre ne le sont pas.
- Une photo sombre rejetée se reconnaît encore. Elle ne ressemble pas à une photo indisponible.
- Conserver, à revoir et sans décision ne sont pas assombris.
- Passer la rejetée à conserver, puis à sans décision : le voile part au premier changement, l’icône suit, la même photo reste affichée.

Si 20 % paraît trop fort ou trop faible, noter la valeur proposée. Elle doit rester entre 15 % et 25 %.

## 3. Sélection

- Sélectionner chaque décision : le cadre cuivre entoure l’image dans les quatre cas.
- Sélectionner les quatre ensemble : chacune garde son icône. La principale a le cadre épais. Les autres ont le cadre fin et la coche pêche, qui n’est pas le disque « conserver ».
- Aucune bordure verte ou rouge.
- Flèches : le focus ne recolore pas une décision.

## 4. Liste, petit et grand

- Passer en liste : mêmes icônes, voile seulement sur la petite vignette, sélection lisible comme une ligne sans teinte de décision.
- Rétrécir puis élargir la fenêtre en grille : le disque reste rond.

## 5. Ailleurs

Ouvrir l’aperçu, la vue agrandie et la comparaison d’une photo rejetée : l’image n’est pas assombrie par le voile des vignettes.

Dans l’inspecteur, les trois commandes sont bronze. Le bouton actif, le survol et un bouton inactif se distinguent. La ligne d’état suit la vignette.

## 6. Annonces

Avec VoiceOver, sur une photo rejetée non sélectionnée puis sur la photo principale d’un groupe sans décision : la décision et la sélection sont dites séparément.

## 7. Ce qui ne doit pas bouger

Clic, ⌘-clic, ⇧-clic, ⌘A, étoiles, filtres, tri, glisser vers une collection, ouverture, raccourcis P, R, X, U. Aucun fichier du dossier de photos modifié.

## Captures hors écran

Ce ne sont pas l’essai ci-dessus. Elles écrivent des PNG dans un dossier choisi, et le test est ignoré sans la variable :

```bash
CULLING_DECISION_MARK_SNAPSHOT=<dossier> swift test --filter DecisionMarkSnapshotTests
```

Fichiers attendus : `grille-decisions.png`, `grille-selection-mixte.png`, `grille-claire-sombre.png`, `liste-rejet.png`, `grille-etroite.png`, `grille-large.png`.

Les tests ciblés, sans capture :

```bash
swift test --filter DecisionMark
swift test --filter DecisionVeil
swift test --filter DecisionSelectionChrome
swift test --filter DecisionCommandBronze
swift test --filter DecisionAccessibility
```

Une passe `swift test` et un `swift build` ferment l’implémentation. Ils ne cochent pas les sections 1 à 7.
