# Recherche — En-tête compact de la grille

Décisions de réalisation pour [spec.md](spec.md). Aucune question de la spécification ne reste ouverte.

## 1. Panneau dans la fenêtre, pas un popover système

**Decision**: Le panneau « Filtrer les photos » est une surface de la même fenêtre, ancrée sous le bouton « Filtres », au-dessus de la grille. Il ne fait pas partie de la pile verticale. Sa hauteur est bornée par l’espace restant sous le bouton ; le contenu défile. Un voile couvre la grille et la barre latérale, pas la rangée de pastilles, pas la recherche et pas « Tout effacer ».

**Rationale**: La spécification exige que l’ouverture ne déplace pas la grille, que le panneau reste dans la fenêtre, et qu’un clic sur une pastille ou « Tout effacer » exécute l’action en même temps qu’il ferme le panneau. Un `popover` macOS vit dans une autre fenêtre : le clic qui le ferme n’est pas livré à la vue d’en dessous. La pastille ne partirait qu’au second clic. Le voile limité à la zone sous l’en-tête laisse ces contrôles recevoir le clic.

**Alternatives considered**: `popover` SwiftUI ancré au bouton, rejeté pour le clic perdu et pour la difficulté à le garder dans la fenêtre. Liste des mots-clés toujours dans la pile, rejetée : elle réduit la grille aujourd’hui (`KeywordLayoutTests`), ce que la spécification interdit pour le panneau.

## 2. Brouillon dans le modèle

**Decision**: Le brouillon vit dans `AppModel`, à côté de `filters`. Il contient les décisions, les étoiles, le mot-clé et les formats. Il ne contient pas le nom de fichier. `filters` reste les critères appliqués. La comparaison « différent » porte sur ces quatre champs.

**Rationale**: « Enregistrer les critères appliqués », puis annuler la feuille, doit retrouver le même brouillon. Une feuille modale ferme une surface locale. Un `@State` du panneau serait perdu. Les transitions deviennent des fonctions pures, testables sans fenêtre.

**Alternatives considered**: Brouillon local à la vue, rejeté pour la feuille d’enregistrement. Copier aussi le nom dans le brouillon, rejeté : la recherche reste immédiate (FR-003) et « Appliquer » ne doit pas l’écraser.

## 3. Fermeture du panneau et politique d’abandon

**Decision**: Trois issues explicites, jamais un simple booléen inversé.

- Appliquer : écrire les quatre champs dans `filters`, garder le nom, vider le brouillon, fermer.
- Abandonner : vider le brouillon, fermer, ne pas écrire.
- Tenir : la surface visuelle peut disparaître (feuille, vue agrandie) sans vider le brouillon.

Ouvrir le dialogue ou la feuille passe en « tenir » avant que la surface du panneau disparaisse. Un voile ou Échap pendant « tenir » ne s’applique pas : Échap appartient au dialogue ou à la feuille.

**Rationale**: Sinon la disparition du panneau sous la feuille serait lue comme un clic extérieur et abandonnerait le brouillon, ce que FR-016 interdit.

**Alternatives considered**: Fermer le panneau en abandonnant dès le clic sur Enregistrer, rejeté. Appliquer en silence pour pouvoir enregistrer, rejeté.

## 4. Résolution du mot-clé au moment d’appliquer

**Decision**: Choisir un mot-clé dans le panneau ne fait qu’écrire le chemin dans le brouillon. À « Appliquer », si le chemin a changé, la résolution actuelle (`photoIDs` du catalogue, puis l’observation) a lieu avant de remplacer `filters`. Un échec laisse `filters` et le brouillon intacts et montre l’erreur non modale déjà utilisée. Aucune catégorie du brouillon n’est écrite à moitié.

**Rationale**: Aujourd’hui `setKeywordCriterion` refuse un filtre à moitié appliqué. Le brouillon ne doit pas affaiblir cette règle.

**Alternatives considered**: Résoudre le mot-clé dès le clic dans la liste, rejeté : cela filtrerait la grille avant « Appliquer ».

## 5. Dialogue puis feuille, jamais les deux ensemble

**Decision**: `filterSavePrompt` est un état distinct de `collectionDraft`. Les deux boutons appellent la même demande. Brouillon absent ou identique : `beginSavingCollection()` comme aujourd’hui. Brouillon différent : le dialogue. « Appliquer puis enregistrer » applique, ferme le dialogue, puis ouvre la feuille seulement si `combinationToSave` existe encore. « Enregistrer les critères appliqués » ouvre la feuille sans toucher à `filters` ni au brouillon. « Annuler » ferme le dialogue. Un enregistrement réussi passe par `discardFilters` et, en plus, vide le brouillon pour qu’il ne réapplique pas les pastilles effacées.

**Rationale**: SwiftUI ne présente qu’une feuille à la fois sur la même vue. La feuille de nom et les règles de création restent celles de `CollectionNameSheet`.

**Alternatives considered**: Troisième mode dans `CollectionDraft`, rejeté : la feuille de nom n’est pas le dialogue de choix, et un échec de nom ne doit pas mélanger les deux textes.

## 6. Pas de tri ni d’affichage

**Decision**: Aucun bouton « Trier » ou « Affichage ». L’ordre reste `rel_path`. La densité reste `GridMetrics`. Les raccourcis existants restent sur leurs cibles.

**Rationale**: Inspection du 2026-12-05, consignée dans la spécification. Les ajouter vides inventerait une commande.

**Alternatives considered**: Boutons désactivés pour coller à la maquette, rejetés : ils suggèrent des choix qui n’existent pas.

## 7. En-tête et liste des mots-clés

**Decision**: Le titre, le compteur, les messages d’état, la recherche, « Filtres » et l’enregistrement forment un seul bloc d’en-tête. Les barres de vue (collection, personne, période, note latérale, mot-clé ordinaire), les membres introuvables et l’avertissement IPTC restent dessous, hors des pastilles. La liste des mots-clés quitte cette pile et devient la section du panneau. L’ouvrir ne change pas le cadre de la grille.

**Rationale**: `KeywordLayoutTests` et `ViewerLayoutTests` mesurent aujourd’hui que la liste agrandit `keyword-filter-bar` et réduit la grille. Cette mesure décrit l’ancienne règle. La nouvelle règle est le contraire pour le panneau. Les assertions de hauteur de liste seront réécrites et la raison sera notée dans la vérification de la slice. Les assertions sur les décisions, les fichiers et la taille minimale 1 020 × 640 ne sont pas assouplies.

**Alternatives considered**: Garder un bouton « Mots-clés » dans la barre en plus de la section, rejeté : FR-021 interdit le double.

## 8. Focus et raccourcis

**Decision**: `requestGridFocus` ne vole pas le clavier tant que le panneau, le dialogue de choix ou la feuille de nom est ouvert. Les contrôles du panneau prennent le focus. Échap dans le panneau abandonne et rend le focus à « Filtres ». « Appliquer » rend le focus à la grille. La vue agrandie masque l’en-tête sans vider le brouillon ; au retour, le panneau se montre de nouveau s’il était ouvert.

**Rationale**: Le retour au premier plan appelle déjà `requestGridFocus`. Sans garde, il sortirait du panneau. La vue agrandie cache déjà l’en-tête tout en gardant `isKeywordListOpen` : le brouillon suit la même idée, sinon ouvrir une photo perdrait une préparation.

**Alternatives considered**: Abandonner le brouillon à l’ouverture de la vue agrandie, rejeté : la spécification dit que les critères restent en mémoire, et l’abandon n’a pas été demandé.
