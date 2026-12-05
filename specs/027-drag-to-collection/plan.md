# Plan

Le calcul des photos transportées est pur (`PhotoDrag`, à côté de `SelectionRules`). La grille AppKit démarre la session seulement après un déplacement, sans bouton modificateur. Le modèle fige la charge utile et appelle `Catalog.addPhotos`, déjà atomique. La barre SwiftUI reçoit le dépôt par une surface AppKit qui laisse passer les clics hors glissement, surligne la ligne et fait défiler le `NSScrollView` de la barre.

Aucune table nouvelle. Aucun fichier de photo. Les scripts de lancement et d'installation ne changent pas.

Principes : tri visible (I), SwiftUI et AppKit selon l'architecture (II), collection virtuelle (III), appartenance `cull_` distincte des fichiers (IV), pas de travail lourd sur le fil d'interface (V), essais sur catalogue et images temporaires (VI).
