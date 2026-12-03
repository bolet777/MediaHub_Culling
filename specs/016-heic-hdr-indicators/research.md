# Recherche : conversion d'analyse pour les HEIC au-delà de 8 bits

**Date** : 2026-12-03. Documents seuls. Aucun fichier décodé pour cette note. Aucune photothèque, aucune copie, aucun téléchargement.

Cible de l'application : macOS 14 (`Package.swift`). En-têtes lus : SDK `MacOSX27.2`, ImageIO, Core Image et Core Graphics. La machine de rédaction est Darwin 25.6.0. Ce n'est pas un résultat de décodage.

## 1. Décision

**Conversion retenue, nommée v1 : demander le décodage SDR de l'image primaire, ne pas appliquer la carte de gain, puis réutiliser le dessin sRGB 8 bits déjà livré.** Les formules ne changent pas. Si le bitmap obtenu avant ce dessin n'est pas en 8 bits par composante, sans composante flottante et sans plage HDR, aucun nombre n'est calculé.

Cette conversion ne remplace pas la lecture HEIC déjà admise. Elle ne s'ouvre que pour une image fixe que la slice 014 refuse encore : profondeur annoncée supérieure à 8 bits, ou carte de gain présente, ou plage HDR reconnue. Une information absente ou illisible reste sans nombre.

Deux identifiants, jamais les anciens :

- `srgb8-white-matte-exif-long-edge-1600-imageio-decode-to-sdr-heif-v1-luma-unavailable` quand la clé de correction de luminance liée à la carte de gain n'existe pas (macOS 14) ;
- `srgb8-white-matte-exif-long-edge-1600-imageio-decode-to-sdr-heif-v1-luma-off` quand cette clé existe et qu'elle est explicitement mise à faux (macOS 15 et plus).

Ils ne sont pas équivalents. L'avertissement déjà livré s'applique entre eux, et entre chacun d'eux et `…-imageio-heif`, `…-area` ou `…-imageio`.

**Rationale** : les seuils 29 et 225 et la variance du laplacien sont définis sur l'image d'analyse 8 bits déjà dessinée. Un calcul direct en 10 bits ou en flottant changerait le sens des parts de tons. Le décodage SDR explicite est la demande la plus simple présente dès macOS 14. Nommer les options évite de dépendre d'un défaut qui change avec le système.

**Alternatives considérées** :

| Voie | Pourquoi elle n'est pas retenue pour v1 |
|---|---|
| Prendre le bitmap que le système rend sans option | Le chemin actuel ne pose pas de demande SDR. À partir de macOS 15, une correction de luminance fondée sur la carte de gain existe et vaut vrai par défaut. Le résultat ne serait pas le même d'un système à l'autre, et l'identifiant ne pourrait pas le dire. |
| Appliquer la carte de gain, puis un tone mapping | `imageByApplyingGainMap` et le filtre `CIToneMapHeadroom` commencent à macOS 15. La carte ISO aussi. Les appliquer reconstruit une plage HDR, puis demande une seconde conversion pour revenir aux formules. Ce n'est pas la voie la plus simple sur la cible macOS 14, et ce serait une autre condition. |
| Tone mapping Core Image `toneMapHDRtoSDR` | Disponible depuis macOS 11, mais l'en-tête dit qu'il n'agit que si l'espace est HDR, et que l'absence de l'option laisse l'image linéaire non bornée. Il ne traite pas la carte de gain d'une primaire SDR. L'empiler sur le décodage SDR mélangerait deux politiques. |
| Calculer à la profondeur native | Les parts sombres et claires cesseraient d'être les proportions déjà définies. Une nouvelle formule est hors de cette slice. |

## 2. Ce que les en-têtes établissent

Présent pour une application macOS 14 :

| Symbole | Depuis | Rôle pour cette slice |
|---|---|---|
| `kCGImageSourceDecodeRequest`, `kCGImageSourceDecodeToSDR`, `kCGImageSourceDecodeToHDR` | macOS 14 | Demande explicite. v1 utilise `DecodeToSDR`. `DecodeToHDR` n'est pas utilisé. |
| `kCGImageSourceShouldAllowFloat` | macOS 10.4 | Défaut faux. v1 le pose à faux. Un flottant qui arriverait quand même est refusé. |
| `kCGImageAuxiliaryDataTypeHDRGainMap` | macOS 11 | Carte de gain déjà lue par la slice 014, sans décoder l'image entière. |
| `kCIImageToneMapHDRtoSDR` | macOS 11 | Voir l'alternative écartée. |
| `kCIImageExpandToHDR` | macOS 14 | v1 ne le pose pas. L'en-tête dit qu'absent ou faux, l'image n'est pas élargie vers le HDR. |
| `CGImageSourceGetPrimaryImageIndex` | macOS 10.14 | v1 décode cet index. Une séquence reste refusée. |
| `CGColorSpaceUsesITUR_2100TF`, `CGColorSpaceIsPQBased`, `CGColorSpaceIsHLGBased` | macOS 11 et 12 | Plage HDR reconnue sur le bitmap, distincte de la profondeur. |
| `CGColorSpaceIsWideGamutRGB` | macOS 10.12 | Large gamut, par exemple Display P3. Ce n'est pas du HDR. |
| `kCGImagePropertyDepth` | macOS 10.4 | Seule source de la profondeur annoncée. Clé absente : indéterminée, pas 8. |

Absent de la cible macOS 14, présent plus tard :

| Symbole | Depuis | Conséquence |
|---|---|---|
| `kCGImageSourceGenerateImageSpecificLumaScaling` | macOS 15 | L'en-tête dit : correction globale fondée sur la carte de gain, défaut vrai. v1 la pose à faux quand le symbole existe. |
| `kCGImageAuxiliaryDataTypeISOGainMap` | macOS 15 | Déjà consultée par la slice 014 seulement si le système est assez récent. v1 ne l'applique pas. |
| `CIImage.imageByApplyingGainMap` | macOS 15 | Non utilisé. |
| `CIToneMapHeadroom` | macOS 15 | Non utilisé. |
| `CISystemToneMap` | macOS 26 | Non utilisé. |

Le défaut vrai de la correction de luminance signifie qu'un même fichier peut changer de rendu entre macOS 14 et un système plus récent si l'option n'est pas nommée. Les deux identifiants v1 existent pour que ce changement reste visible.

Objectif ajusté ensuite : le rendu r2 demande cette luminance à vrai, puis un dessin sRGB 8 bits, et il enregistre la version de macOS dans l'identifiant. Deux passages identiques sur une machine ne sont pas une équivalence entre versions. `CISystemToneMap` a été comparé sur macOS 26.7.3 et n'est pas retenu : il n'existe pas avant cette version, et l'écart observé n'a pas été séparé d'un second passage couleur. Cette voie est dans l'application, limitée à macOS 26.7.3, et la slice est close le 2026-12-03. Étendre cette version exacte avant une diffusion ou une mise à niveau du système reste un suivi, non commencé. Le compte rendu est [verification.md](verification.md).

## 3. Faits à ne pas confondre

- **Profondeur supérieure à 8 bits.** Fait d'en-tête. Un 10 bits peut être une primaire SDR en large gamut. Ce n'est pas, à lui seul, du HDR.
- **Carte de gain.** Donnée auxiliaire. La primaire peut rester une image SDR. « Non rapportée » sur une source complète n'est pas une preuve d'absence sur un fichier d'appareil. La slice 014 le dit déjà.
- **Plage HDR.** Espace du bitmap en transfert Rec. 2100, PQ ou HLG. Une carte de gain peut exister sans que la primaire ait cet espace.
- **Large gamut.** Display P3 et les espaces étendus linéaires ne sont pas classés HDR par la seule largeur de gamut.
- **Information absente.** Clé de profondeur manquante, type absent, carte illisible, auxiliaire inconnue, orientation hors 1…8 : aucun nombre, message dédié. Aucune de ces absences n'est relue comme 8 bits ou comme « pas de HDR ».

La slice 014 a déjà observé, sur l'encodeur de la machine du 2026-12-03, qu'un bitmap demandé en 16 bits revenait avec une profondeur annoncée de 10 bits, et que l'écriture d'une carte de gain échouait. Ces constats restent des constats d'encodeur. Cette note ne les refait pas et ne les traite pas comme des fichiers d'appareil.

## 4. Couleur, plage et parts de tons

v1 ne définit pas de tone mapping supplémentaire. La seule conversion après le décodage SDR est le dessin sRGB 8 bits déjà utilisé : fond blanc, grand côté 1 600, orientation déjà appliquée par la vignette, une seule fois.

Les parts sombres et claires restent interprétables dans ce cadre : proportion des pixels de l'image d'analyse dont la luminance 8 bits est au plus 29, ou au moins 225. Elles ne décrivent pas la scène HDR, ni une primaire 10 bits avant conversion. Le détail doit le dire lorsque la profondeur dépasse 8 bits ou qu'une carte de gain est présente.

Si le décodage SDR rend un flottant, plus de 8 bits par composante, ou une plage Rec. 2100, le dessin 8 bits serait un écrêtage non nommé. v1 s'arrête avant les formules.

Le dessin vers sRGB change les couleurs d'une primaire Display P3. L'identifiant dit `srgb8`. Il ne dit pas que la source était un JPEG sRGB.

## 5. Comparaison et invalidation

- JPEG et PNG gardent `srgb8-white-matte-exif-long-edge-1600-area` et `…-imageio`.
- HEIC ou HEIF fixe déjà admis (8 bits annoncés, carte non rapportée, pas de plage HDR) garde `…-imageio-heif`. Son chemin ne reçoit pas `DecodeToSDR`.
- Toute lecture v1 porte l'un des deux identifiants nouveaux. Le choix dépend seulement de la présence de la clé de luminance, pas de la profondeur ni de la carte.
- Formule inchangée : `culling-swift/laplacian-interior-4/mean-shadow29-highlight225`.
- Taille ou date différentes : la lecture n'est plus actuelle, comme aujourd'hui.
- Un échec `deepColor` ou `undetermined` déjà enregistré pour le même instantané de fichier reste tenu par la slice 015. L'automatisme ne le relance pas. « Recalculer les indicateurs » est la demande qui peut le remplacer. v1 ne modifie pas cette tenue.
- Un numéro de système différent, ou une option différente, n'autorise pas à réutiliser un identifiant. Le compte rendu de l'expérimentation inscrit le système et le dictionnaire d'options à côté du résultat.

## 6. Expérimentation bornée, avant migration et avant interface

Pas maintenant. Pas de changement de `TechnicalAdmission` tant que les critères ne sont pas tous vrais. La sonde n'écrit pas dans `ai_technical`, ne lance pas l'application et ne touche pas un dossier personnel.

Critères de poursuite, tous exigés :

1. Deux passages sur la même fixture synthétique acceptée donnent les quatre mêmes nombres.
2. Le bitmap avant le dessin sRGB est en 8 bits par composante, sans flottant, et son espace n'est pas Rec. 2100.
3. Les octets de la fixture sont identiques après la sonde.
4. Si une carte de gain a pu être écrite, elle est encore auxiliaire après le décodage SDR. Si l'encodeur ne peut pas l'écrire, cette classe n'est pas ouverte : le message prévu reste, sans nombre.
5. Une profondeur synthétique supérieure à 8 bits qui ne satisfait pas le critère 2 ne produit aucun nombre. Le constat d'encodeur de la slice 014 ne suffit pas à l'ouvrir.
6. JPEG, PNG et HEIC 8 bits déjà admis gardent leurs identifiants et, sur les fixtures déjà stables, leurs nombres.
7. Une orientation qui échange les côtés ne le fait qu'une fois.
8. Le plafond de 100 000 000 pixels pondérés s'applique avant le décodage. Le poids de profondeur déjà utilisé reste.
9. Une lecture dont la taille ou la date ne correspond plus ne montre pas ses nombres.
10. Le compte rendu dit « synthétique ». Il ne dit pas qu'un HEIC ou un HEIF d'appareil est vérifié.

Un seul critère faux arrête la suite : pas d'écran, pas de migration, pas d'élargissement de l'admission. Les messages plus précis peuvent quand même remplacer l'ancienne phrase qui confond les causes, parce qu'ils ne calculent aucun nombre. Cette séparation est écrite dans les tâches : les messages ne dépendent pas de l'ouverture de la conversion.

## 7. Validation ultérieure, non lancée

Les fixtures ne prouvent pas les HEIC d'appareil. Après une implémentation qui aura passé la section 6, la personne pourra copier elle-même quelques fichiers représentatifs dans un dossier de test séparé, qu'elle choisit. Personne ne les cherche ni ne les copie à sa place. Le lancement reste `./Scripts/run-app.sh`. Le détail de ce passage est dans `quickstart.md`. Il ne couvre pas toutes les variantes.

## 8. Messages

La phrase « Cette photo dépasse le 8 bits sRGB. Ses indicateurs ne sont pas calculés. » confond la photo, la profondeur et le HDR. Les phrases de remplacement sont dans `contracts/messages.md`. Aucune ne dit que la photo est incorrecte. Les mots déjà interdits des indicateurs restent interdits.
