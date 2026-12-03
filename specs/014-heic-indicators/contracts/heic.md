# Contrat : lecture HEIC

Complète le contrat de la slice 013. Ne le remplace pas pour JPEG et PNG.

## Admission

Image fixe, type `public.heic` ou `public.heif`, une seule image, profondeur d'en-tête égale à 8, carte de gain à l'état « non rapportée ». Puis la vignette et le bitmap sRGB 8 bits déjà utilisés. Orientation par la vignette, pas un second redressement.

La profondeur lue est uniquement `kCGImagePropertyDepth`. Aucun analyseur du conteneur ne la complète. Une clé absente ou une valeur illisible donnent `undetermined` et aucun nombre. Une clé absente n'est pas lue comme 8 bits. Une valeur supérieure à 8 donne `deepColor`.

## Refus chiffré

`deepColor` : profondeur supérieure à 8, ou carte de gain. Texte : « Cette photo dépasse le 8 bits sRGB. Ses indicateurs ne sont pas calculés. » Visible sans les détails. Pas un synonyme de `unsupported`.

`undetermined` : le type décodé, la profondeur, l'orientation ou la carte de gain n'ont pas pu être déterminés. La clé de profondeur absente entre dans ce cas. Texte : « La profondeur, le type ou la carte de gain HDR n'ont pas pu être déterminés. Aucun indicateur n'est calculé. » Visible sans les détails. Un `nil` d'ImageIO pour les cartes de gain connues n'est l'état « non rapportée » que si la source est complète et qu'aucune auxiliaire inconnue n'est listée. Cet état ne prouve pas qu'un fichier d'appareil est sans HDR. Une carte de gain détectée reste `deepColor`, même si la clé de profondeur est absente.

`unsupported` : séquence, AVIF, TIFF, RAW, et tout type qui n'est pas JPEG, PNG, ou un HEIC/HEIF admis.

## Identifiant

`srgb8-white-matte-exif-long-edge-1600-imageio-heif`

Les détails d'une lecture admise disent que l'image a été amenée en sRGB 8 bits et que ce n'est pas un JPEG sRGB. La formule affichée reste celle de la slice 013.

## Comparaison et invalidation

Identifiants différents : avertissement déjà livré, pas de comparaison des chiffres. Taille ou date différente : nombres retirés de l'affichage, ligne conservée, comme aujourd'hui.

## Ce que le contrat ne promet pas

Un fichier d'iPhone, un HEIF d'appareil, un 10 bits réel, une carte de gain réelle. Ces cas restent des réserves tant qu'une fixture temporaire ne les a pas produits, et une fixture adaptée ne les prouve pas.
