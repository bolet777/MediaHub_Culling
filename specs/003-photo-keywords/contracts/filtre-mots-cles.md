# Contrat : bloc de mots-clés, liste, barre de filtre, actualisation

Ce contrat fixe ce que la personne voit et ce qui arrive à son clavier. Il
complète le contrat de la slice 002 (`specs/002-photo-decisions/contracts/decisions-photo.md`),
qui reste valable pour les décisions, les pastilles et l'avance, sous réserve de
la règle d'ordre d'avance ci-dessous. L'emplacement exact des éléments suit
`Maquette/maquette2.png` ; il n'est pas une exigence.

## 1. Bloc « Mots-clés » (zone d'aperçu, sous « Votre décision »)

| État de la photo (contrat de lecture, section 8) | Contenu |
|---|---|
| Lue avec mots-clés | une ligne par mot-clé, **les mots-clés de l'image et du sidecar réunis**, chemin affiché « Lieux › Architecture », provenance en texte « image », « sidecar » ou « image et sidecar » (jamais par la couleur seule) ; un mot-clé présent dans les deux sources n'a qu'une ligne ; ordre alphabétique, casse ignorée. Un mot-clé retiré d'une source mais resté dans l'autre reste affiché, avec la provenance de celle qui le porte |
| Mots-clés de sources différentes | aucune ligne d'« écart » : tout est dans la liste, avec la provenance |
| Lue sans mot-clé | « Aucun mot-clé » |
| Non lue | « Mots-clés non lus » et la cause en une ligne |
| Lecture à venir ou en cours | « Lecture des mots-clés en cours… » |
| Sidecar illisible | ligne ajoutée : « Sidecar illisible : ses mots-clés ne sont pas pris en compte » (nom du fichier) |
| Sidecar ambigu | ligne ajoutée : « Sidecar `nom.xmp` non rattaché : plusieurs photos portent ce nom » |
| Sidecar écarté | ligne ajoutée : « Un autre sidecar, plus récent, est retenu » |
| Image non lue, sidecar lu | ligne ajoutée : « L'image n'a pas pu être lue : ses mots-clés éventuels ne sont pas affichés » |
| GIF, WebP | « Mots-clés intégrés non lus pour ce format » (le sidecar, lui, est lu) |

- Cliquer un mot-clé du bloc applique le filtre de ce chemin (section 3).
- Le bloc lit le catalogue ; il ne lit **jamais** un fichier lui-même.
- Aucune photo sélectionnée : le bloc est absent ou inactif, sans erreur.
- Libellé d'accessibilité de chaque ligne : « Mot-clé : Lieux › Architecture, provenance image et sidecar ».

## 2. Liste des mots-clés de la bibliothèque active

- S'ouvre depuis la barre de filtres au-dessus de la grille (bouton « Mots-clés »).
- Une ligne par chemin distinct (ancêtres compris) : indentation selon la profondeur, nom, nombre de photos. Le nombre d'un mot-clé inclut ses descendants.
- Ordre : alphabétique, casse ignorée, parents avant enfants. Orthographe : la plus fréquente de la bibliothèque ; à égalité, la comparaison binaire des octets UTF-8 (la forme avec majuscule initiale passe avant la minuscule).
- Un champ de saisie réduit la liste aux chemins dont un composant contient le texte (casse ignorée, **accents conservés**). Ce champ **ne filtre pas la grille**.
- Pendant la lecture : « Lecture des mots-clés : n sur N » ; la liste se met à jour avec les mots-clés déjà lus ; les nombres sont partiels.
- Bibliothèque sans aucun mot-clé : « Aucun mot-clé trouvé dans cette bibliothèque » (après la lecture, sinon « Lecture en cours »).
- Libellé d'accessibilité d'une ligne : « Mot-clé Lieux › Architecture, 3 photos ».

## 3. Filtre actif et barre

- La barre de filtres est visible dès qu'une bibliothèque est affichée ; **sans filtre** elle ne montre que le bouton « Mots-clés » (et la progression de lecture si elle est en cours).
- **Un seul** filtre à la fois : en choisir un second remplace le premier.
- La grille montre les photos qui portent le chemin ou l'un de ses **descendants**, dans l'ordre normal de la grille (chemin relatif, casse ignorée).
- Barre, filtre actif : « Filtre : Lieux › Architecture · 8 photos sur 29 » et un bouton « Retirer le filtre ».
- Pendant la lecture : « … · résultat partiel, lecture en cours ».
- **Résultats potentiellement incomplets** : si la bibliothèque compte au moins une photo dont l'IPTC n'est pas lu (`keywordReadLimits(inLibrary:).isPotentiallyIncomplete`, `lecture-mots-cles.md`, section 8 bis), la barre d'un filtre actif le dit, en texte et distinct de la mention « lecture en cours » : par exemple « Résultat potentiellement incomplet : les mots-clés IPTC de N photos ne sont pas lus. ». Le nombre N est celui de la **bibliothèque**, pas celui des photos affichées. Sans limite connue, rien n'est ajouté. **Branché (story 2)**, texte retenu : « Résultat potentiellement incomplet : les mots-clés IPTC de N photos ne sont pas lus. » (à valider par l'utilisateur à l'essai). La liste porte la même limite, sous ses nombres : « Nombres potentiellement incomplets : … », parce que ses compteurs sont concernés autant que le filtre.
- Quand aucune photo ne correspond (après actualisation) : la barre reste, la grille montre « Aucune photo ne porte plus ce mot-clé. » et « Retirer le filtre ». Le filtre n'est pas retiré seul.
- Retirer le filtre rend la bibliothèque entière ; la sélection est conservée si la photo est visible.
- **Sélection** : si la photo sélectionnée n'est pas dans la grille filtrée, la sélection est vidée. Elle ne passe jamais à une autre photo d'elle-même.
- **Portée** : le filtre ne vaut que pour la bibliothèque affichée. Changer de bibliothèque le retire pour la nouvelle ; il n'est pas conservé au retour, ni après un relancement.
- **Ce que le filtre ne fait pas** : il ne tient compte ni des décisions, ni de l'état de la photo (illisible, indisponible), ni de l'IA.

## 4. Clavier et focus

- Tout choix de mot-clé, retrait du filtre, clic dans le bloc ou ouverture de la liste rend le clavier à la grille (`requestGridFocus`).
- Dans le champ de saisie de la liste, les touches sont du texte : `P`, `R`, `X`, `U` n'y décident rien (la garde de la slice 002 s'applique : la grille doit être le premier répondeur). Fermer la liste rend le clavier à la grille.
- **Précisé en story 2** : l'ouverture de la liste rend le clavier à la grille (le champ n'est pas pris d'office : on y entre par un clic) ; **tant que la liste est ouverte, `requestGridFocus()` ne fait rien**, pour que le retour dans la fenêtre ou une décision par bouton ne reprenne pas le focus au champ pendant la saisie. L'ouverture et la fermeture, elles, forcent le retour à la grille.
- Les flèches parcourent les photos **affichées**. Elles ne sortent pas de la grille filtrée.
- ⌘R déclenche « Actualiser » (section 6). ⌘R n'entre pas en conflit avec une touche existante (`⌘O` seul est défini).

## 5. Interaction avec les décisions (slice 002)

- Décider, pastille, aperçu : inchangés, sur la photo sélectionnée au moment de l'action.
- **Avance** : « la photo suivante » est la suivante dans la grille **affichée**. En fin de grille filtrée : décision enregistrée, sélection en place. Jamais une photo masquée.
- Le filtre ne retire jamais une photo après une décision.
- Les écritures de décision et la lecture des mots-clés n'interfèrent pas : une décision enregistrée pendant la lecture n'est ni retardée ni modifiée.

## 5 bis. Choix de la story 2 sur les cas que le contrat laissait ouverts

Aucun n'ajoute de règle : chacun est le comportement le plus simple.

- **Sens des nombres** : « n photos sur N » : n = photos de la grille (celles qui portent le chemin ou un descendant), N = **toutes** les photos de la bibliothèque, filtre ou pas (jamais les seules photos lues). Le nombre d'une ligne de la liste = photos de la bibliothèque qui portent ce mot-clé ou un descendant : c'est exactement le n de la barre une fois le filtre choisi (testé). La liste dit sa règle en une phrase.
- **Lecture en cours** : liste et filtre se mettent à jour d'eux-mêmes (observation du catalogue) ; la barre dit « résultat partiel, lecture en cours » tant que la découverte ou la lecture tourne ; les nombres de la liste sont dits partiels.
- **Liste** : lue au moment de l'ouverture puis tenue à jour tant qu'elle est ouverte ; fermée, elle ne coûte rien. Fermer efface le texte de recherche. Pendant une recherche, chaque ligne montre le chemin entier et n'est plus indentée (un parent peut manquer, « Architecture » seul serait ambigu).
- **Choisir un mot-clé** ferme la liste. Choisir le mot-clé déjà actif ne change rien.
- **Même bibliothèque relancée** (`Réessayer`, nouveau choix du même dossier) : le filtre est conservé (c'est le comportement dont la story 3 aura besoin) ; la sélection, elle, est vidée comme avant. Une **autre** bibliothèque : filtre, liste, recherche et limites sont remis à zéro.
- **Filtre dont le mot-clé n'est plus porté par aucune photo** : la barre reste, la grille dit « Aucune photo ne porte plus ce mot-clé. » avec « Retirer le filtre » ; le filtre n'est pas retiré seul.
- **Lecture du filtre qui échoue** (catalogue illisible au moment du choix) : le filtre n'est pas appliqué, la grille reste telle quelle, le message non modal de lecture des mots-clés est affiché.
- **Photos pas encore lues** (lecture jamais lancée ou interrompue) : elles ne portent aucun mot-clé pour le filtre ; seule la mention « lecture en cours » ou la reprise de la lecture les ramène. Pas d'indicateur propre à ce cas.

## 6. Actualiser

*Implémenté en story 3 (2026-12-01).*

- Menu « Fichier » : « Actualiser » (⌘R), actif seulement si une bibliothèque est affichée et qu'aucune découverte ni lecture n'est en cours.
- Relance la découverte et la lecture de la bibliothèque active, **sans** remettre à zéro photos, sélection ni filtre. Relit les mots-clés des images et des sidecars (ajouts, modifications, suppressions), recalcule provenances et avertissements. Les fichiers non changés ne sont pas relus (contrat de lecture, section 9) ; les photos dont un fichier était illisible sont **retentées** à chaque actualisation (pas à l'ouverture). Les décisions de tri ne sont ni lues ni écrites.
- **Ne vide pas la grille**, même un instant.
- **Filtre actif** : il reste, ses résultats et ses compteurs suivent les fichiers (« n photos sur N »). Un filtre qui ne trouve plus rien reste actif (section 3). **Sélection** : conservée tant que sa photo reste dans les résultats ; si elle en sort, la sélection et l'aperçu sont vidés et **aucune autre photo n'est sélectionnée**. Sans filtre, la sélection reste.
- **Avancement** : une ligne dans l'en-tête de la bibliothèque, « Actualisation : recherche des photos, N photos vues » puis « Actualisation : lecture des mots-clés, n sur N » ; elle ne bloque rien.
- **Bilan** à la fin d'une actualisation demandée (pas à l'ouverture), fermable : « Actualisation terminée : N photos relues. » ou « …: aucune photo relue, rien n'a changé. », suivi, s'il y en a, de « n photos ont un fichier illisible (image ou sidecar)… ». Annoncé à VoiceOver.
- **Une seule actualisation à la fois** : une demande pendant la découverte ou la lecture (ouverture comprise) est ignorée, le menu est grisé ; aucune tâche concurrente n'est lancée. Changer de bibliothèque arrête la lecture en cours ; son résultat tardif est ignoré.
- **Ordre des lectures** : une lecture ne peut pas écraser le résultat d'une lecture plus récente de la même photo. `src_meta.read_at` est l'instant où la lecture de la photo a **commencé** ; le catalogue refuse (`stale`) l'écriture d'une lecture plus ancienne que celle qu'il détient.
- **Données anciennes** (jamais silencieuses) : si le dossier est introuvable, si le parcours échoue, si la lecture est arrêtée par une erreur du catalogue ou si des fichiers n'ont pas pu être relus (disparus entre la découverte et la lecture), une ligne d'état le dit (« Données anciennes : … » ou « Données en partie anciennes : … »). Les mots-clés déjà lus restent affichés et filtrables. Une lecture impossible n'est **jamais** présentée comme « Aucun mot-clé » : la photo est « non lue ».
- Bibliothèque absente ou inaccessible : « Actualiser » rend l'état de la bibliothèque (comme la nouvelle tentative de la slice 001), les mots-clés déjà lus restent.
- **Identité inchangée** : une photo reste son chemin ; une photo **vue absente** par une découverte complète puis recréée est une nouvelle photo sans décision (limite documentée, `research.md`, section 3).

## 7. Erreurs

- Échec d'écriture dans le catalogue pendant la lecture (ouverture ou actualisation) : bannière non modale (celle de la slice 002), texte « La lecture des mots-clés n'a pas pu être enregistrée : … », et ligne d'état « Données anciennes » pour une actualisation. Les photos déjà lues restent ; la grille et les décisions ne changent pas.
- Aucune alerte modale n'est utilisée par cette slice.

## 8. Accessibilité

- Chaque élément cliquable (ligne de la liste, mot-clé du bloc, bouton « Retirer le filtre », bouton « Mots-clés ») a un libellé lu par VoiceOver et n'est pas défini par la couleur seule.
- La barre de filtre est annoncée quand le filtre change (annonce `NSAccessibility`, comme la bannière d'erreur de la slice 002).
- Le rendu réel et VoiceOver ne se vérifient pas par test hors écran : ils sont des essais manuels distincts (`quickstart.md`).
