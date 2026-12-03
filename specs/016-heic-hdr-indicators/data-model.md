# Données : conversion d'analyse HEIC

Pas de table nouvelle. Pas de colonne sur les décisions. Les lectures restent dans `ai_technical`.

## DepthFact

Fait d'en-tête, déjà porté par `TechnicalAdmission.Depth`.

- `DepthFact.state` : `propertyAbsent`, `bits` ou `unreadable`.
- `DepthFact.bits` : entier strictement positif quand `state` est `bits`. Une clé absente n'est pas 8. Une valeur illisible n'est pas 8.
- `DepthFact.bits` supérieur à 8 ne remplit pas `DynamicRangeFact`.

## GainMapFact

Déjà porté par `TechnicalAdmission.GainMap`.

- `GainMapFact.state` : `notReported`, `present` ou `undetermined`.
- `notReported` exige une source complète et une liste d'auxiliaires lisible. Il ne prouve pas l'absence de HDR sur un fichier d'appareil.
- `present` est vrai pour une carte HDR connue, et pour une carte ISO seulement lorsque le système la connaît. La présence ne signifie pas que la carte est appliquée.

## DynamicRangeFact

- `DynamicRangeFact.state` : `standard`, `high` ou `undetermined`.
- `high` seulement si `GainMapFact.state` est `present`, ou si l'espace du bitmap décodé est en transfert Rec. 2100, PQ ou HLG.
- `DepthFact.bits` supérieur à 8 ne met pas `high`.
- Un large gamut, seul, ne met pas `high`.
- `undetermined` si la carte est indéterminée, ou si l'espace du bitmap n'a pas pu être lu alors qu'un décodage a été tenté.

## TypeIdentity

- Le type vient du décodeur, pas de l'extension.
- `TypeIdentity.verified` : `heic` si le type décodé est `public.heic` ; `heif` seulement si le décodeur annonce `public.heif` et que le fichier n'est pas un conteneur adapté.
- Un conteneur adapté, un HEIF d'encodeur non produit, et toute photo d'appareil non passée par le dossier de validation ultérieure restent `unverified`. Ils ne reçoivent pas le mot « vérifié ».

## AnalysisConversion

Rendu r2 branché de façon bornée. La sonde v1 reste un constat antérieur, et elle n'est pas appelée par l'application.

- `AnalysisConversion.formulaID` : `culling-swift/laplacian-interior-4/mean-shadow29-highlight225`. Inchangé.
- `AnalysisConversion.primaryIndex` : `CGImageSourceGetPrimaryImageIndex`. Une seule image peut être rendue. Plusieurs images n'entrent pas dans cette livraison, et ne sont pas appelées une séquence sans fait de groupe.
- `AnalysisConversion.output` : tampon sRGB 8 bits, fond blanc, grand côté 1 600, orientation déjà appliquée une fois. Sinon aucun nombre. Les nombres décrivent ce tampon.
- `AnalysisConversion.options` : demande SDR, flottants refusés, élargissement HDR non demandé, luminance demandée vraie quand la clé existe. La demande n'est pas la preuve de son effet. L'usage interne d'une carte n'est pas affirmé.

## ParameterIdentity

- `ParameterIdentity.value`, pour un rendu r2 accepté sur macOS 26.7.3, est `srgb8-white-matte-exif-long-edge-1600-imageio-thumb-decode-to-sdr-luma-on-cg-srgb8-heif-r2-macos-26.7.3`. Une autre version n'est pas déclarée compatible : elle refuse, avec le code `systemBranch`. Le build n'est pas dans l'identifiant.
- Les deux identifiants v1 restent ceux de la sonde antérieure, pas ceux du rendu r2 :
  - `srgb8-white-matte-exif-long-edge-1600-imageio-decode-to-sdr-heif-v1-luma-unavailable`
  - `srgb8-white-matte-exif-long-edge-1600-imageio-decode-to-sdr-heif-v1-luma-off`
- Ils ne sont pas interchangeables entre eux, ni avec r2.
- `ParameterIdentity.value` d'une lecture v1 n'est ni `srgb8-white-matte-exif-long-edge-1600-area`, ni `srgb8-white-matte-exif-long-edge-1600-imageio`, ni `srgb8-white-matte-exif-long-edge-1600-imageio-heif`.
- Ces trois identifiants anciens restent ceux des lectures déjà livrées. Un HEIC 8 bits déjà admis ne passe pas à un identifiant v1.

## LimitationMessage

- `LimitationMessage.code`, pour un refus nouveau : `analysisBitmap`, `multipleImages`, `hdrRange`, `systemBranch`. La carte présente n'est pas un code de refus. Les codes séparés `depth`, `depthAbsent`, `depthUnreadable`, `gainMapUndetermined` et `typeUndetermined` ne sont pas branchés : l'illisible reste `undetermined`.
- `LimitationMessage.text` : la phrase de [contracts/messages.md](contracts/messages.md) pour ce code. Elle nomme la cause. Elle ne dit pas que la photo est incorrecte, ni qu'une carte n'est pas appliquée, ni qu'un conteneur à plusieurs images est une séquence.
- Un ancien `deepColor` du même instantané est retenté une fois par la sélection automatique. La tentative remplace seulement la ligne de cette photo, après le calcul. Le nouveau code n'est plus `deepColor`, donc il n'est pas relancé. Les autres lignes restent. Une demande explicite reste possible.

## OriginalBytes

- `OriginalBytes.unchanged` : vrai après toute lecture ou sonde. Aucune écriture dans le dossier de la photo, aucun sidecar.

## Invalidation

Inchangée : taille et date, tolérance d'une seconde. Une condition v1 dont le fichier ne correspond plus n'affiche pas ses nombres. La tenue automatique d'un échec pour le même instantané reste celle de la slice 015.
