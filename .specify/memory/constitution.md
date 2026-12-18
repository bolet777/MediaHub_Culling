# Constitution de MediaHubCulling

## Core Principles

### I. Trier et retrouver avant l'analyse

MediaHubCulling sert d'abord à trier et à retrouver des photos. Une fonction
d'analyse ou d'intelligence artificielle DOIT rester une aide facultative,
ajoutée seulement après qu'un parcours utile existe sans elle. Une slice DOIT
produire un usage que l'on peut essayer. Elle NE DOIT PAS se limiter à une
couche technique sans résultat visible.

**Rationale** : c'est l'objectif produit de l'étude (`docs/README.md`,
`docs/03-plan.md`).

### II. Application native et autonome

L'application DOIT être une application macOS native écrite en Swift. Le
partage entre SwiftUI et AppKit DOIT suivre `docs/02-architecture.md`,
section 5 : SwiftUI pour la structure, AppKit pour la grille, le zoom et le
clavier lorsque ces interactions existent. L'application DOIT rester
utilisable sans MediaHubUI, sans MediaHub_Timeline et sans Facet. Toute
intégration avec une autre application ou un moteur DOIT être facultative,
explicite, et son absence NE DOIT PAS empêcher le reste de fonctionner.

**Rationale** : le dépôt DOIT compiler et servir seul. L'étude écarte une
dépendance de compilation vers le paquet MediaHub.

### III. Originaux intacts et collections virtuelles

Par défaut, l'application NE DOIT PAS modifier, supprimer, renommer ni
réorganiser les originaux, les sidecars, ni les fichiers `.mediahub/`. Une
collection DOIT être virtuelle : elle référence des photos et NE DOIT PAS les
copier ni les déplacer. Une écriture dans un dossier de photos, y compris un
export, exige une décision explicite. Une slice de lecture NE DOIT PAS se
l'autoriser.

Exception limitée à la note, version 2.3.0. Elle s'ajoute aux phrases
ci-dessus, qui restent. Sur un geste explicite, distinct du fait de noter
dans Culling, l'application peut modifier un JPEG dont la structure est prise
en charge, et seulement la note demandée. La valeur écrite est `xmp:Rating`
de 1 à 5, ou l'absence d'étoile pour « Sans note ». L'absence n'est pas un
rejet. Les champs de note déjà présents et concordants, `MicrosoftPhoto:Rating`
et `acdsee:rating`, suivent cette valeur. Un champ de note absent n'est pas
créé. Un champ discordant, un `Rating` EXIF, un `RatingPercent`, ou une autre
famille de note bloque ce fichier. L'écriture ne modifie pas les pixels, le
contenu compressé du scan, les mots-clés, les personnes, l'orientation, la
couleur, ni les autres métadonnées. Un JPEG ou un HEIC dont la structure
n'est pas prise en charge est refusé.

Extension HEIC, version 2.4.0. Pour un HEIC dont la structure est prise en
charge, l'application peut écrire ou retirer la note dans l'item XMP de
l'image principale, y compris en le faisant grandir ou en le créant, à
condition que tous les autres octets du fichier soient conservés (aux seuls
décalages et tailles de conteneur près), que les données auxiliaires, la carte
de gain et les métadonnées hors note soient inchangées, et que le résultat soit
vérifié avant le remplacement du fichier. Jusqu'à la version 2.7.0, les champs
`Rating` et `RatingPercent` d'un item Exif ne sont pas modifiés et un fichier
qui en porte est refusé. La version 2.8.0 précise cette phrase pour le HEIC
seulement. Un champ Microsoft ou ACDSee absent n'est pas créé. Pour un JPEG,
la règle de la version 2.3.0 reste.

Précision HEIC, version 2.8.0, resserrée par la version 2.9.0. Elle ne change
pas les règles JPEG 2.3.0 ni PNG et TIFF 2.6.0, qui refusent toujours une
note Exif. L'image principale est l'item `pitm`. Une métadonnée la décrit
lorsque son `cdsc` vise cet item, et au plus les vues du même groupe `altr`.
L'identité d'un paquet est cet item et ces références, pas son ordre ni
l'outil producteur. La lecture et l'écriture n'utilisent que ces métadonnées.
Une note d'image auxiliaire ne participe pas à la concordance et n'est pas
modifiée. Un `cdsc` qui vise aussi une image hors du groupe, ou une note sans
`cdsc`, refuse l'écriture : le rattachement est ambigu.

`xmp:Rating` est un entier en texte : −1 rejet, 0 sans note, 1 à 5 étoiles.
`acdsee:rating` est un entier qui doit égaler `xmp:Rating` s'il est présent ;
il n'a pas d'échelle de rejet propre. `MicrosoftPhoto:Rating` est un
pourcentage : 0 sans note, puis 1, 25, 50, 75 et 99. Ce pourcentage ne
représente pas un rejet : un champ Microsoft présent en même temps qu'un
rejet XMP est une divergence. Exif `Rating` (0x4746) et `RatingPercent`
(0x4749) sont des SHORT ou LONG non signés, de compte 1, tenus dans
l'entrée. `Rating` vaut 0 ou 1 à 5. `RatingPercent` vaut 0, 1, 25, 50, 75 ou
99. Ni l'un ni l'autre ne représente un rejet. Une autre valeur, y compris
65535, est invalide. Elle n'est pas lue comme −1, et −1 n'est jamais écrit
dans ces entiers. L'absence d'un champ n'est pas une contradiction. Un zéro
explicite et une étoile le sont. Si les occurrences de l'image principale
concordent, cette note est lue. Sinon, rien n'est choisi ni adopté.

Une modification explicite met à jour chaque champ de note déjà présent dans
chaque item qui décrit l'image principale, et chaque balise Exif déjà
présente de ces items, dans chaque IFD de ces items. Elle ne crée pas de
balise Exif, ni Microsoft, ni ACDSee. Elle peut ajouter `xmp:Rating` à chaque
item XMP qui décrit l'image principale lorsqu'il manque. Les paquets d'une
autre image restent intacts, même s'ils portent une note. Aucun paquet n'est
fusionné ni supprimé, et les références ne changent pas. « Sans note » retire
les champs XMP de note de l'image principale et écrit 0 dans ses balises Exif
déjà présentes. `digiKam:PickLabel` n'est pas une note : cette écriture ne le
lit ni ne le modifie. Une valeur Exif qui n'est pas un entier non signé
modifiable sur place refuse le fichier avant toute écriture. La même
conversion Microsoft vaut pour la lecture déjà partagée. L'écriture JPEG
2.3.0 ne change pas.

Extension PNG et TIFF, version 2.6.0. Sur le même geste explicite, l'application
peut écrire ou retirer la note dans un PNG ou un TIFF classique dont la
structure est prise en charge. La valeur écrite est `xmp:Rating` de 1 à 5, ou
l'absence d'étoile pour « Sans note ». Les champs `MicrosoftPhoto:Rating` et
`acdsee:rating` déjà présents et concordants suivent cette valeur. Un champ de
note absent, autre que `xmp:Rating`, n'est pas créé. Un champ discordant, un
`Rating` EXIF, un `RatingPercent`, ou une autre famille de note bloque ce
fichier. L'écriture ne réencode pas l'image. Elle ne modifie pas les pixels,
les données compressées, les profils de couleur, l'orientation, ni les autres
métadonnées. Un BigTIFF, un DNG, un GIF, un WebP, un RAW propriétaire, ou une
structure non comprise est refusé avant toute écriture. Aucun sidecar n'est
créé. Un échec remet le fichier d'origine lorsque cette remise est encore sûre.

Exception limitée à la décision digiKam, version 2.5.0. Elle s'ajoute aux
phrases ci-dessus. Quand la personne a activé l'écriture des décisions pour
cette bibliothèque, et qu'un signet d'écriture utilisable existe, l'application
peut modifier un JPEG `.jpg` ou `.jpeg` qui contient
au plus un paquet XMP standard (`http://ns.adobe.com/xap/1.0/\0`), et
seulement `digiKam:PickLabel` du namespace `http://www.digikam.org/ns/1.0/`.
Les valeurs écrites sont `0` (sans décision), `1` (rejeter), `2` (à revoir)
et `3` (conserver). « Sans décision » écrit `0` ; le champ n'est pas retiré.
Un second paquet XMP standard, un XMP étendu, ou tout autre format (HEIC,
PNG, TIFF, GIF, WebP, RAW, DNG) n'est pas modifié et ne reçoit pas de
sidecar. L'écriture ne modifie pas les pixels, le scan compressé, les
étoiles, les mots-clés, les personnes, ni les autres métadonnées. La valeur
est relue après remplacement ; un écart restaure la copie et n'est pas
présenté comme une décision écrite dans le fichier.

Exception limitée aux mots-clés, version 2.10.0, slice 036. Elle s'ajoute
aux phrases ci-dessus. Les exceptions de note et de décision ne changent pas :
elles ne modifient toujours pas les mots-clés, et activer l'une n'active pas
les autres. Quand la personne a activé l'écriture des mots-clés pour cette
bibliothèque, par un choix mémorisé à part de celui des notes et de celui des
décisions, et qu'un signet d'écriture utilisable existe, l'application peut
modifier un fichier dont la structure est prise en charge par cette slice, et
seulement pour y ajouter les champs de mots-clés que cette slice définit.
L'écriture ajoute. Elle ne retire pas en silence un mot-clé déjà présent.
Aucun sidecar n'est créé ni modifié. L'écriture ne modifie pas les pixels, le
contenu compressé, les profils, l'orientation, les étoiles, les décisions, les
personnes, les métadonnées des images auxiliaires, ni les autres métadonnées
hors de ces champs. Avant le remplacement, un changement externe est détecté :
un mot-clé apparu ailleurs est conservé ; un mot-clé retiré ailleurs depuis le
dernier état commun n'est pas réintroduit en silence. Le succès n'est annoncé
qu'après une relecture qui confirme les ajouts demandés et la conservation des
mots-clés préexistants non retirés ailleurs. Un écart remet l'original lorsque
cette remise est encore sûre. Un refus, un échec ou un conflit laisse
l'association enregistrée dans Culling. Cette association et l'état du fichier
restent deux faits.

Aucun sidecar n'est créé ni réécrit. Le catalogue digiKam n'est pas ouvert. Un échec, un accès
refusé ou une relecture différente n'est pas présenté comme une note écrite
dans le fichier. La note enregistrée dans Culling et l'état d'écriture du
fichier restent deux faits distincts. Toute autre écriture dans un dossier de
photos reste interdite sans une décision explicite nouvelle.

**Rationale** : les dossiers de photos restent sous la responsabilité de
MediaHub et de la personne qui les possède (`docs/02-architecture.md`,
sections 3 et 4).

### IV. Catalogue propre et données non confondues

Le catalogue et les caches de Culling DOIVENT lui appartenir. Ils DOIVENT
rester séparés des données de MediaHub, de Timeline, de Facet et de digiKam.
Une donnée lue dans un fichier, une décision manuelle et un résultat
d'analyse DOIVENT rester distincts. Une relecture de fichier ne remplace pas
une note posée dans Culling ni un effacement explicite de cette note. L'état
d'écriture du fichier ne change pas cette note. Une actualisation, un import
ou une analyse NE DOIT PAS écraser une décision manuelle.

Exception limitée à `digiKam:PickLabel`, version 4.0.0. Elle suit la règle de
la note : le dernier changement gagne, et Culling n'écrit jamais sur une version
plus récente. Une relecture change la décision de Culling quand l'étiquette du
fichier est passée à `0`, `1`, `2` ou `3` depuis la dernière valeur connue,
même si une décision locale attendait d'être écrite. À la première lecture,
une décision déjà posée dans Culling reste et attend d'être écrite ; la valeur
lue devient la valeur connue. Une écriture de décision relit le fichier juste
avant de le remplacer : s'il porte une autre valeur `0` à `3` que la valeur
connue, rien n'est écrit et cette valeur devient la décision de Culling, sans
échec ni choix. L'absence du champ ne l'efface pas. Une valeur hors `0`…`3`
n'est pas une décision et ne remplace pas la décision locale.

Exception limitée à la note, version 3.0.0. Le dernier changement gagne, et
Culling n'écrit jamais sur une version plus récente. Une relecture change la
note de Culling quand la note du fichier est passée, depuis la dernière lecture,
à une note lisible de 1 à 5 ou à l'absence d'une telle note, même si une note
locale attendait d'être écrite. Une écriture de note relit le fichier juste
avant de le remplacer : si le fichier a changé depuis le geste et que sa note
n'est plus celle que Culling connaissait au geste, rien n'est écrit et cette
note devient celle de Culling, sans échec ni choix. Une valeur illisible,
contradictoire ou non prise en charge ne remplace pas la note locale. La note
d'une photo est celle de l'image ; un fichier annexe ne la donne pas. Cette
relecture n'écrit pas dans le fichier.

Exception limitée aux mots-clés, version 2.10.0. Une relecture de fichier ne
remplace pas une association de mot-clé enregistrée dans Culling. Un refus, un
échec d'écriture ou un conflit la conserve. Un mot-clé vérifié dans le fichier
puis retiré ailleurs n'est pas réécrit en silence : les deux états restent
visibles et aucun n'est choisi à la place de la personne.

Les mots-clés, les
personnes et les résultats d'analyse DOIVENT conserver leur provenance
lorsqu'ils sont enregistrés. L'instantané facultatif du catalogue digiKam,
prévu par l'étude, suit la même séparation. Une slice NE DOIT créer que les
tables et les caches qu'elle utilise.

Fichiers annexes, version 3.1.0. Les mots-clés et les personnes d'une photo
sont ceux de son image, comme sa note. Culling NE DOIT lire aucun fichier
`.xmp`, ni pour les mots-clés, ni pour les personnes, ni pour la note. Une
valeur déjà enregistrée qui venait d'un `.xmp` disparaît à la relecture
suivante de la photo ; une association posée dans Culling reste.

**Rationale** : familles `src_`, `dk_`, `ai_` et `cull_` de
`docs/02-architecture.md`, section 6.

### V. Lectures externes et interface réactive

L'accès à MediaHub et aux autres sources externes DOIT être en lecture seule.
Le geste d'écriture de note n'est pas une création de fichier. Il modifie le
JPEG, le HEIC, le PNG ou le TIFF déjà présent, dans la slice qui l'autorise,
après un droit d'écriture distinct. Le même signet couvre `digiKam:PickLabel` sur un JPEG
pris en charge, après une activation propre aux décisions, distincte de celle des notes. Le même signet couvre les champs de mots-clés de la slice 036, après une activation propre aux mots-clés, distincte de celle des notes et de celle des décisions. Activer les notes ou les décisions n'autorise pas l'écriture des mots-clés. Un format refusé ne crée aucun fichier à côté de la photo.

Activation commune, version 3.2.0, slice 091. Elle précise les phrases ci-dessus et celles des exceptions de note, de décision et de mots-clés du principe III. Les trois choix (notes, décisions, mots-clés) restent mémorisés à part et se désactivent séparément. La case cochée à l'ajout de la bibliothèque les active ensemble ; elle est décochée par défaut, et « originaux immuables par défaut » ne change pas. La commande « Autoriser l'écriture dans les fichiers » du menu de la bibliothèque n'active que les types jamais accordés. Activer un type par son menu, ou par l'avis de ce type, n'active pas les autres. Aucun geste de notation, de décision ou de mot-clé n'ouvre de demande d'accès : l'accès manquant est signalé dans l'inspecteur, sauf pour un type que la personne a désactivé, et la personne l'accorde quand elle le choisit.
L'application NE DOIT PAS créer de fichier de façon implicite à côté de ces
sources, ni lire le conteneur privé d'une autre application. Le travail lourd,
y compris un accès disque bloquant, DOIT rester hors du thread d'interface.
Un chargement long DOIT montrer sa progression et DOIT pouvoir être annulé
lorsque l'utilisateur quitte le contexte ou ferme l'application.

**Rationale** : une lecture ne doit ni adopter un dossier ni figer la fenêtre
(`docs/02-architecture.md`, sections 4 et 5).

### VI. Essais proportionnés sur données temporaires

Les tests automatisés DOIVENT utiliser des données synthétiques ou un dossier
temporaire créé pour le test. Ils NE DOIVENT PAS ouvrir les bibliothèques, les
images, les sidecars ni le catalogue digiKam réels. Un test DOIT vérifier un
comportement attendu ou un risque identifié. Il NE DOIT PAS recopier
l'implémentation, ni figer un découpage interne de fichiers ou de types, ni
être ajouté sans nouveau risque. L'essai manuel d'une
slice et les futurs essais à grande échelle DOIVENT rester distingués.

La stratégie est **proportionnée aux risques** : elle réduit les délais sans
affaiblir les garanties.

- Pendant le développement, les tests **ciblés** sur les comportements modifiés
  et leurs dépendances. À la fin, **une** passe complète et **une** compilation,
  répétées seulement si une modification ou un échec le justifie. Une clôture
  uniquement documentaire réutilise les résultats verts existants.
- Pas de campagne systématique de mutations. Quelques mutations **ciblées**
  sont réservées aux protections critiques : conservation des décisions,
  absence d'écriture sur les originaux, transactions, conflits, migrations.
  Elles s'appliquent à une **copie jetable** du dépôt (jamais au checkout de
  travail), avec restauration garantie et contrôle d'intégrité (somme SHA-256).
  Les autres comportements sont couverts par des tests qui observent le
  résultat attendu, avec des assertions précises.
- Les tests existants NE DOIVENT PAS être affaiblis pour accélérer une
  livraison. Une assertion change seulement parce que la règle a changé, et
  le changement est consigné dans la vérification de la slice.
- Toute attente asynchrone est **bornée** et produit un **échec explicite** ;
  aucune pause arbitraire. Les suites lourdes ne tournent pas en parallèle
  si elles se perturbent.
- Les comptes rendus distinguent trois choses : tests automatisés, essais
  graphiques (faits par une personne), limites non vérifiées. Les essais
  manuels sont des démonstrations simples et des checklists courtes, centrées
  sur ce que les tests ne peuvent pas vérifier.
- Une campagne exceptionnellement coûteuse n'est lancée qu'après avoir dit le
  risque couvert et proposé le périmètre minimal.

**Rationale** : `docs/03-plan.md`, sections 3 et 4. Aucune mesure à grande
échelle n'a encore été faite. Une campagne de mutations sur le checkout de
travail s'est avérée lente et fragile (slice 008) : elle ne doit pas devenir
une habitude.

### VII. Textes visibles et localisation

Tout texte affiché à l'utilisateur dans l'application DOIT provenir du
catalogue de localisation (`Localizable.xcstrings` ou successeur déclaré
dans le plan de slice), lu via le point d'accès unique de l'application
(`L10n` ou équivalent). Les littéraux français dans le code source de
l'interface NE DOIVENT PAS être ajoutés ni réintroduits après migration.

Les cibles `CullingCore` et `CullingMedia` NE DOIVENT PAS produire de texte
visible : elles exposent des codes, enums ou valeurs structurées ; seule la
couche application traduit.

Les formats de nombres, dates et tailles affichés DOIVENT passer par
`AppLocale` (ou successeur central), jamais par une locale écrite en dur.

La logique métier NE DOIT PAS dépendre du contenu linguistique d'un texte
affiché (comparaisons sur libellés, mots interdits sur chaînes rendues,
etc.) : elle utilise des codes stables ou des règles indépendantes de la
langue.

Les pluriels et accords DOIVENT utiliser les variations du catalogue, pas la
concaténation de fragments traduits.

Les langues livrées sont exactement celles de `AppLanguage.shippedLanguages`.
Un texte de catalogue NE DOIT PAS en viser une autre. Ajouter ou retirer une
langue livrée met à jour cette liste, le catalogue et les garde-fous existants.

Les messages des scripts shell d'assemblage ou d'installation restent hors
du périmètre de ce principe.

**Rationale** : préparer l'anglais et les locales suivantes sans changer le
français source, garder les tests déterministes et éviter les régressions de
tri ou de filtre liées à la langue (`specs/049-fondations-localisation/`).

### VIII. Évolution progressive du code

Ces règles valent pour les changements à venir. Elles NE DOIVENT PAS
déclencher une remise en conformité du dépôt. Un fichier ou un type déjà
hors seuil est une dette : le changement la signale et NE DOIT PAS
l'aggraver sans une justification écrite. DOIT et NE DOIT PAS sont des
obligations. DEVRAIT est une recommandation : s'en écarter exige une raison
dans le changement.

Les principes I à VII restent la règle sur le produit, les originaux, les
données, l'interface, les tests et les textes. Ce principe ne les réécrit pas.

**Taille et cohésion.** Les seuils sont des alertes, pas des quotas. Ils
visent les fichiers sources écrits à la main. Ils NE S'APPLIQUENT PAS aux
fichiers générés ni aux catalogues de ressources, dont
`Localizable.xcstrings`. Un fichier concerné DEVRAIT rester sous 500 lignes.
Une fonction DEVRAIT rester courte et lisible, et n'être coupée que pour une
responsabilité distincte. Un type DEVRAIT n'avoir qu'une responsabilité
principale. Au-delà de 800 lignes, le changement DOIT signaler le hotspot et
justifier son maintien ou proposer un découpage par responsabilité. Il NE
DOIT PAS découper seulement pour atteindre un chiffre. Une responsabilité
indépendante NE DOIT PAS être ajoutée, sans justification écrite, à un
fichier de plus de 800 lignes ni à un type qui en cumule déjà plusieurs.
`docs/06-audit-complexite-et-slices.md` liste ceux constatés au 2026-12-14.
Il n'est pas une règle et n'ouvre aucune remise en conformité.

**Frontières.** Le code nouveau DOIT rester dans la cible du rôle, selon
`Package.swift` : `CullingCore` pour le modèle, le catalogue, les règles et
les dossiers choisis ; `CullingMedia` et `CullingMediaBlas` pour les
fichiers, les images, les métadonnées, les écritures contrôlées et le calcul
média ; `MediaHubCulling` pour la présentation et la coordination. Le
partage SwiftUI / AppKit reste le principe II et `docs/02-architecture.md`,
section 5. Un écart entre ce tableau et les cibles se signale. Il NE DOIT
PAS être effacé en silence. Une vue, SwiftUI ou AppKit, transmet une
intention et affiche un état déjà préparé. Elle NE DOIT PAS décider une
règle, écrire le catalogue ni traiter un média. `AppModel` NE DOIT PAS
recevoir une responsabilité indépendante supplémentaire sans justification.
Un composant cohérent, avec un usage présent, DEVRAIT être préféré à une
abstraction spéculative.

**Concurrence et performances.** Le principe V reste la règle du thread
d'interface, de l'accès disque bloquant et de l'annulation d'un chargement
long. Un état ou une opération qui appartient à l'acteur principal utilise
`MainActor`. Ce marquage NE DOIT PAS y ramener un travail lourd. Toute tâche
a un propriétaire, une durée de vie et une annulation. Un résultat arrivé
après annulation, changement de contexte ou remplacement de génération NE
DOIT PAS modifier le nouvel état. Un changement NE DOIT PAS ajouter une
publication observable, un recalcul ou un rechargement sans besoin établi.
Un cache nouveau ou étendu DOIT avoir un plafond et une éviction. Un
changement NE DOIT PAS être présenté comme une optimisation sans mesure
avant et après. Un contournement du contrôle de concurrence
(`nonisolated(unsafe)`, `@unchecked Sendable`, ou équivalent) DOIT être
justifié au point d'usage.

**Encapsulation.** Le niveau d'accès est le plus étroit qui suffit. Une
extraction NE DOIT PAS élargir en bloc des membres `private` ou `internal`.
Le changement NE DOIT PAS ajouter de dépendance circulaire ni d'état global
mutable : un état partagé a un propriétaire. Le code de production NE DOIT
PAS utiliser `try!`, un déballage forcé (`!`, `as!`) ni ignorer une erreur
(`try?` jeté, `catch` vide). L'exception nécessaire est locale et commentée :
elle dit pourquoi l'échec est impossible, ou pourquoi l'erreur est traitée
sans être propagée. Les principes III et
IV restent la règle des originaux, des identités stables, des transactions
et des décisions. Un changement NE DOIT PAS les affaiblir.

**Interface native.** Un changement qui touche la sélection, le focus
clavier, la navigation, le défilement ou l'accessibilité NE DOIT PAS les
altérer hors d'un comportement demandé, couvert par le principe VI. Le
calcul ou le dessin d'une vue NE DOIT PAS écrire d'état, lancer une tâche
ni toucher au disque. Ces effets passent par une intention.

**Périmètre.** Le principe VI reste la règle des tests, des données
temporaires et des assertions. Un même changement NE DOIT PAS mêler un
refactoring structurel et une évolution fonctionnelle indépendante. Le
principe I n'exige pas d'ajouter une fonction pour découper : le
comportement déjà essayable reste le critère, et le découpage NE DOIT PAS
le changer en passant.

**Rationale** : l'audit `docs/06-audit-complexite-et-slices.md` et la
slice 061. La taille seule ne mesure pas la complexité. Les seuils
empêchent d'aggraver les carrefours sans lancer de réécriture générale.

## Contraintes techniques et hypothèses ouvertes

Décisions acquises. Elles s'appliquent tant qu'un constat ne les contredit
pas :

- macOS, Swift, ImageIO et SQLite forment le socle (`docs/03-plan.md`, section 10).
- La version minimale visée est macOS 14, défaut déjà retenu par l'étude (`docs/03-plan.md`, section 8).
- Le catalogue est un fichier SQLite privé, dans le dossier Application Support de l'application. L'application en est le seul écrivain (`docs/02-architecture.md`, section 6).
- L'application est sandboxée. Les dossiers de photos sont ceux que l'utilisateur choisit. Le signet de parcours reste en lecture seule. Au même choix, le droit `com.apple.security.files.user-selected.read-write` permet un second signet, créé sans l'option de lecture seule et conservé à part. Ce signet est une capacité : il n'est utilisé qu'après l'activation explicite de la catégorie concernée, notes, décisions ou mots-clés. Ces trois choix sont mémorisés à part du signet et les uns des autres ; depuis la version 3.2.0, la case cochée à l'ajout peut les activer ensemble. Une bibliothèque qui n'a que le signet de lecture, ou dont le signet d'écriture ne se résout plus après le renouvellement prévu par macOS, ne demande plus le dossier au geste : l'avis de l'inspecteur ou le menu de la bibliothèque mène au message préalable, puis au sélecteur placé sur le dossier parent (`docs/02-architecture.md`, section 4).
- La référence visuelle validée est `Maquette/maquette2.png` : style Mac sombre, accents cuivre et pêche, interface épurée. Elle fixe l'apparence ; elle n'ajoute aucune fonction. Le périmètre fonctionnel reste celui des slices, et les ajustements structurels restent ceux de `docs/02-architecture.md`, section 5, établis d'abord d'après `Maquette/maquette1.png`, la première maquette, qui n'est plus la référence visuelle.

Hypothèses encore ouvertes. Elles NE DOIVENT PAS être traitées comme des
décisions, et elles NE DOIVENT PAS bloquer une slice qui n'en dépend pas :

- Moteur Facet : révision à épingler, profil de modèles, et accord préalable pour une installation Python temporaire (`docs/03-plan.md`, sections 7 et 8).
- Licences des modèles : conditions d'usage et de diffusion rapportées par Facet. L'étude ne constitue pas un avis juridique.
- Formats des métadonnées de personnes : la présence de noms et de zones dans les fichiers réels n'est pas établie. Régions MWG, régions Microsoft, branche de mots-clés ou instantané digiKam restent des voies conditionnelles (`docs/02-architecture.md`, section 6 ; `docs/03-plan.md`, section 5).
- Lecture ImageIO des structures XMP imbriquées, empreinte d'image et seuils de performance : hypothèses à trancher par des essais ultérieurs.

Le choix entre GRDB et le module SQLite du système reste un choix
d'implémentation. L'étude recommande GRDB. Il se tranche dans le plan de la
slice qui ouvre le catalogue.

## Méthode de travail

Spec Kit est le cadre léger des agents. `docs/` conserve l'étude
d'architecture et ses justifications. Cette constitution contient les règles
durables. Les documents sous `specs/` décrivent les slices. `Maquette/` contient
les maquettes ; la référence visuelle est `maquette2.png`. Ces documents se référencent. Ils NE DOIVENT PAS être
recopiés au point de former une seconde étude. `.cursor/rules/` amorce les
agents : il se limite à un renvoi vers cette constitution et NE DOIT PAS
en recopier les règles.

Pour chaque slice :

1. décrire l'usage attendu et ses limites ;
2. définir des critères de réussite observables ;
3. préparer un plan et des tâches proportionnés à cet usage ;
4. réaliser le travail et les tests adaptés ;
5. présenter un résultat concret à essayer.

L'agent DOIT trancher les choix d'implémentation courants et avancer jusqu'aux
critères de réussite. Une question NE DOIT porter que sur une décision produit
réellement bloquante.

Une correction mineure NE DOIT PAS imposer un cycle documentaire complet. Une
évolution importante DOIT garder une spécification, un plan et une validation
traçables.

**Commit par slice.** Chaque slice terminée, testée et validée manuellement DOIT
faire l'objet d'un commit local dédié avant de passer à la suivante. Le commit
n'est créé qu'après la validation de la personne qui essaie la slice ; une slice
encore en cours n'est pas commitée. Les builds, caches, catalogues et données
personnelles NE DOIVENT PAS y entrer (`.gitignore`). Aucun push sans demande
explicite.

Les étapes de `docs/03-plan.md` peuvent être livrées en plusieurs slices.
Découper une étape ne retire pas une décision d'architecture. Le report DOIT
être écrit dans la slice, avec la référence à l'étude.

## Governance

Cette constitution l'emporte sur les habitudes de travail pour les règles
qu'elle énonce. Elle ne remplace pas l'étude. Un écart entre une slice et
`docs/` DOIT être signalé, avec une résolution proposée. Il NE DOIT PAS être
transformé en silence en nouvelle décision.

Un amendement se fait dans ce fichier, en version semver. MAJOR si une règle
change de sens, MINOR si une règle est ajoutée, PATCH pour une clarification.
La date d'amendement est le jour du changement. Le rapport de synchronisation
en tête de fichier aide la relecture. Il est retiré avant un commit de cette
constitution.

Chaque plan de slice DOIT montrer comment il respecte les principes
applicables. `/speckit-analyze` contrôle la cohérence avant une
implémentation importante. Les commandes s'invoquent dans le chat de Cursor :
`/speckit-specify`, `/speckit-plan`, `/speckit-tasks`, `/speckit-implement`.

L'ordre indicatif des slices n'est pas une règle de cette constitution. Il est
tenu dans `specs/README.md` et peut changer selon les résultats.

**Version**: 4.0.0 | **Ratified**: 2026-12-01 | **Last Amended**: 2026-12-18
