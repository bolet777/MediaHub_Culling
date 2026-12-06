# Plan — 030

Le HEIC visé a deux items Exif et deux items XMP. L'Exif qui décrit l'image principale porte `Rating` et `RatingPercent` en entiers courts dans l'entrée. L'autre Exif n'a pas de note. L'item XMP de l'image principale porte `xmp:Rating`, `MicrosoftPhoto:Rating` et `acdsee:rating`. L'autre item XMP décrit la seconde image et n'a pas de note. Les noms d'outils diffèrent ; ce ne sont pas les paquets.

L'écriture Exif remplace ces octets sur place, avant l'édition XMP déjà en place, et seulement dans les items dont le `cdsc` décrit l'image principale. Une note d'image auxiliaire est exclue de la lecture et laissée octet pour octet. La vérification accepte le changement des valeurs de note de l'image principale, et compare le reste, y compris une note auxiliaire, par égalité d'octets. Un entier Exif non signé ne reçoit jamais −1. Le reste du conteneur reste dans le budget d'octets existant.

La lecture du HEIC passe par cette réunion des occurrences dès que le conteneur est compris. Sinon, la lecture ImageIO reste utilisée.
