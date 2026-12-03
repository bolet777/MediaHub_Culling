# Recherche : chips lisibles pour les indicateurs déjà calculés

**Date** : 2026-12-03. Décisions de présentation, prises avant le code. Aucune image personnelle ouverte. Slice close le même jour : [verification.md](verification.md).

Les décisions ci-dessous sont prises. Aucune question produit ne reste ouverte pour commencer l'implémentation. Changer un mot ou une coupure avant ce travail, c'est réviser `chips-v1` dans [data-model.md](data-model.md) et [spec.md](spec.md).

## 1. Netteté : pas de qualification

**Decision**: la chip dit « Non évaluée » dès que la variance est finie et supérieure ou égale à 0, y compris à 0. Elle dit « Indisponible » quand la variance est absente, négative ou non finie. Le détail d'une variance utilisable contient « Indice technique disponible ; qualification de netteté non disponible dans cette version ». Le nombre reste à côté. Aucune bande « excellente / bonne / faible ».

Le 2026-12-03, ce libellé remplace « Selon le contenu ». Les autres mots et les coupures 0,40, 0,60, 0,05 et 0,20 sont validés comme conventions descriptives, pas comme des seuils de qualité photographique.

**Rationale**: la valeur enregistrée est la variance de population du laplacien à 4 voisins, sur les pixels intérieurs d'un gris 8 bits, après réduction éventuelle au grand côté de 1 600. Cette variance monte avec les contours, et aussi avec le bruit, le grain, les artefacts et le contenu texturé. Elle descend pour un sujet lisse, un ciel, une peau, une brume, même si la mise au point est bonne. La taille d'analyse change l'indice : les identifiants de paramètres déjà livrés disent que des conditions différentes ne se comparent pas. Aucune seconde mesure (contraste local, bruit, densité de contours) n'est stockée pour rapporter l'indice au sujet. Un seuil unique ajouterait une certitude que le nombre ne porte pas.

La slice 013 a déjà refusé l'affichage Facet `min(10, variance / 50)`. Le réintroduire sous un mot « Excellente » recréerait une note sur 10.

**Alternatives considered**:

| Voie | Pourquoi elle n'est pas retenue |
|---|---|
| Bandes sur la variance brute (« contours peu marqués », « très marqués ») | Le mot resterait lu comme un jugement de mise au point. Le sujet lisse et le flou produisent le même ordre de grandeur. |
| Reprendre `variance / 50` plafonné à 10 | Note déjà écartée. Elle ne retire ni l'effet du sujet ni celui de la taille. |
| Comparer les photos d'une rafale entre elles | Il n'y a pas de séries. Ce serait une autre analyse, pas un habillage. |
| Nouvelle formule normalisée par le contenu | Seule voie crédible pour une qualification future. Elle aurait son `formula_id`. Elle est hors de cette slice. |

L'alternative compréhensible est donc de montrer que l'indice existe et qu'il dépend du contenu, puis de laisser le nombre à qui compare deux lectures en connaissance de cause.

## 2. Luminosité : trois mots sur l'échelle du nombre

**Decision**: nom de chip « Luminosité ». « Plutôt sombre » si la moyenne est strictement inférieure à 0,40. « Intermédiaire » de 0,40 à 0,60 inclus. « Plutôt claire » si elle est strictement supérieure à 0,60. Le détail garde « Luminance moyenne » et la phrase déjà livrée : ce n'est pas une preuve de bonne exposition.

**Rationale**: la moyenne enregistrée est la moyenne des codes de gris 8 bits, divisée par 255. Le gris vient des poids déjà livrés (77, 150, 29). Ce n'est pas une luminance de scène, ni un L* perceptuel. Le milieu de cette échelle de codes est 0,50. Le gris à 18 % encodé en sRGB tombe près de 0,46, donc dans la bande centrale, mais la bande n'est pas définie comme « bien exposé » : une scène de neige juste exposée peut dépasser 0,60, une scène de nuit juste exposée peut passer sous 0,40.

La largeur retenue est 0,20 autour de 0,50, soit un cinquième de l'échelle de part et d'autre du milieu. Elle est assez large pour qu'un petit écart de code ne fasse pas changer le mot, et assez étroite pour qu'une moyenne franchement basse ou haute ne soit pas dite intermédiaire. 0,40 est le code 102. 0,60 est le code 153. Les frontières inclusives sont dans la bande du milieu, pour qu'un test sur la valeur exacte ait un seul mot.

**Alternatives considered**:

| Voie | Pourquoi elle n'est pas retenue |
|---|---|
| Tertiles 0,333 et 0,667 | Une moyenne de 0,34, encore sombre à l'œil sur cette échelle, deviendrait « Intermédiaire » seulement parce qu'elle a passé un tiers arithmétique. |
| Pénalité Facet `abs(moyenne − 0,5) × 8` | Cela fabrique une note. La slice 013 l'a laissée de côté. |
| Étalonner sur des photos | Interdit sans périmètre explicite. Des fixtures synthétiques appliqueraient la coupure ; elles ne diraient pas si le mot est juste. |

## 3. Tons sombres et tons clairs : une quantité, le même vocabulaire

**Decision**: les deux lignes partagent les mots « Aucun », « Peu », « Modérés », « Nombreux ». La première rédaction disait « Une part » et « Une grande part ». Le 2026-12-03, après lecture du panneau, ces deux mots sont remplacés avant la clôture. Les coupures ne changent pas. Le pourcentage n'entre pas dans la chip.

| Part des pixels | Mot |
|---|---|
| égale à 0 | Aucun |
| supérieure à 0 et strictement inférieure à 0,05 | Peu |
| de 0,05 à 0,20 inclus | Modérés |
| strictement supérieure à 0,20 | Nombreux |

La part reste celle déjà calculée : pixels de code inférieur ou égal à 29, ou supérieur ou égal à 225. Ces seuils ne bougent pas. 29 n'est pas 0. 225 n'est pas 255. Le mot ne dit donc pas que les tons sont bouchés ou brûlés.

**Rationale**: 0 est un fait, distinct d'une poignée de pixels : « Aucun ». 0,05 est un vingtième de l'image. En dessous, la zone de codes est petite : « Peu ». De 0,05 à 0,20 inclus, elle occupe au plus un cinquième de l'image : « Modérés ». Au-dessus, elle dépasse ce cinquième : « Nombreux ». « Une part » ne disait pas cette quantité. Les deux lignes utilisent les mêmes coupures pour que le mot veuille dire la même quantité. Les deux peuvent être « Nombreux » ensemble. « Nombreux » compte des pixels. Il ne dit pas qu'il y en a trop, et aucune phrase ne transforme ce couple en défaut.

**Alternatives considered**:

| Voie | Pourquoi elle n'est pas retenue |
|---|---|
| Seuils Facet 15 % d'ombres et 10 % de hautes lumières | Ce sont des déclencheurs de pénalité. Les réutiliser ferait lire « Nombreux » comme un défaut, et avec deux seuils différents pour un même mot. |
| « Présents » entre « Peu » et « Nombreux » | « Peu » est déjà une présence. Le mot du milieu doit dire une quantité. |
| « Une part » et « Une grande part » | Première rédaction. « Une part » restait opaque à la lecture. Remplacés par « Modérés » et « Nombreux » le 2026-12-03, avant clôture. |
| « Beaucoup » | Non choisi. « Nombreux » est le mot de la bande au-dessus de 0,20. |
| Pourcentage dans la chip | Le nombre reste dans « Détails du calcul ». La chip garde un seul mot. |
| Appeler la zone « bouchée » ou « brûlée » dès un pourcentage | Les codes 29 et 225 ne sont pas les extrêmes 0 et 255. Le pourcentage ne prouve pas l'écrêtage. |

## 4. Version d'affichage, mesures conservées

**Decision**: la règle s'appelle `chips-v1`. Elle vit dans le code de présentation. Le détail affiche « Affichage chips-v1. » Elle n'est pas écrite dans `ai_technical`. Elle ne participe pas à la comparaison des conditions (`formula_id`, `parameter_id`). Changer les mots plus tard, ce sera `chips-v2`, sans marquer les lignes existantes périmées et sans relancer un calcul.

**Rationale**: les nombres restent vrais sous la formule déjà livrée. Seul l'habillage change. Invalider les mesures obligerait un recalcul qui ne lirait pas des pixels différents.

**Alternatives considered**: stocker la version dans une colonne. Inutile : la règle s'applique à la lecture de l'écran. Une colonne nouvelle serait une migration pour un libellé.

## 5. Pas d'expérimentation

**Decision**: aucune sonde sur images pour cette slice. Les tests de frontières passent les littéraux 0, 0,39, 0,40, 0,60, 0,61, 1 et 0, 0,04, 0,05, 0,20, 0,21, 1 à la fonction pure, plus une variance absente et une variance 0.

**Rationale**: les mots sont définis sur les nombres déjà stockés. Une image synthétique ne ferait que réappliquer les formules, qui sont hors périmètre. Elle ne dirait rien de la justesse photographique des mots. Le compte rendu ne doit pas écrire que la pertinence est établie.

**Alternatives considered**: générer un dégradé, un aplat noir et une mire bruitée pour « voir » les chips. Utile comme démonstration manuelle plus tard, pas comme preuve, et pas nécessaire pour coder la règle. Le quickstart ne demande pas ces fichiers : la personne regarde une photo déjà ouverte par `./Scripts/run-app.sh`.

## 6. Couleur et maquette

**Decision**: icône cuivre déjà utilisée (`scope`, `sun.min`, `circle.lefthalf.filled`, `circle.righthalf.filled`), toutes teintées cuivre. Chip en lavage de cuivre, texte principal, même dessin pour les quatre lignes. La pêche reste celle des alertes et de la lecture périmée déjà livrées. Pas de vert, pas de rouge, pas de teinte qui changerait avec le mot.

**Rationale**: la maquette (`Maquette/maquette2.png`) fixe le style sombre, cuivre et pêche, et des badges compacts. Elle montre aussi des badges verts « Excellente » et « Équilibrée », des étoiles, des notes sous les vignettes et une ligne Doublons. La constitution dit que la maquette fixe l'apparence et n'ajoute pas de fonction. Le vert de la maquette est un verdict. Le reprendre contredirait le mot.

**Alternatives considered**: badge pêche plein, comme la pastille « Active » de la comparaison. La pêche est déjà le signal d'alerte du panneau. Un badge pêche sur chaque caractéristique ressemblerait à un avertissement permanent.

## 7. Ce qui ne bouge pas

Le calcul, l'admission, l'automatisme, le bouton de groupe, l'avertissement « Conditions de calcul différentes », les messages d'échec et de limite, le titre « Indicateurs techniques », le libellé « Détails du calcul ». La comparaison affiche déjà `summary` : ce texte devient « Netteté : Non évaluée » ou « Netteté : Indisponible », et le message d'état quand il n'y a pas de chips.

L'export explicite des décisions reste l'étape 6 de `docs/03-plan.md`. Il n'est pas spécifié. Il demanderait une écriture, donc une décision explicite au sens de la constitution.
