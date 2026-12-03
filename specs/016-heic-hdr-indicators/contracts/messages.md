# Contrat : messages de limite

Chaque phrase nouvelle remplace, pour sa cause, « Cette photo dépasse le 8 bits sRGB. Ses indicateurs ne sont pas calculés. » Aucune ne dit que la photo est ratée, floue, mal exposée, à garder ou à rejeter. Aucune ne dit qu'une carte de gain « n'est pas appliquée ».

Ces phrases sont branchées. Une ligne déjà enregistrée avec le code `deepColor` garde l'ancienne phrase jusqu'à la tentative unique, puis la ligne de cette photo est remplacée par le nouveau résultat. Les autres photos ne sont pas effacées.

| Code stocké | Phrase visible |
|---|---|
| `analysisBitmap` | Le fichier annonce N bits. Le bitmap obtenu n'est pas l'image d'analyse sRGB 8 bits. Aucun nombre n'est calculé. |
| `multipleImages` | Conteneur à plusieurs images non pris en charge pour cette analyse. |
| `hdrRange` | Le bitmap obtenu reste en Rec. 2100. Aucun nombre n'est calculé. |
| `systemBranch` | Ce rendu d'analyse n'a pas été vérifié sur cette version du système. Aucun nombre n'est calculé. |

`N` est l'entier annoncé. S'il manque, la phrase `analysisBitmap` commence au bitmap. `multipleImages` n'emploie pas le mot « séquence ».

Si une carte de gain est connue au moment du refus `analysisBitmap` ou `hdrRange`, la phrase ajoute : « Une carte de gain est aussi présente. Sa présence n'est pas, à elle seule, le refus. » Cette phrase ne démontre pas que la carte a participé au rendu.

Quand le rendu r2 aboutit, le détail ajoute, sans affirmer qu'une carte est présente : « Les indicateurs décrivent l'image d'analyse SDR sRGB en 8 bits, pas une scène HDR. Ils n'établissent pas si une carte de gain a participé au rendu. » La phrase déjà livrée « Ce n'est pas un JPEG sRGB. » reste. L'avertissement « Conditions de calcul différentes : ces indicateurs ne se comparent pas. » reste celui de deux conditions différentes.

Une profondeur, un type ou une carte illisibles gardent la phrase `undetermined` déjà livrée. Ils ne sont pas devenus des codes séparés. Une ligne `deepColor` déjà stockée affiche encore l'ancienne phrase tant qu'elle n'a pas été remplacée.
