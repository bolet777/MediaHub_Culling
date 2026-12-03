# Validation : HEIC au-delà de 8 bits

**Date** : 2026-12-03. Slice close le même jour. Validation manuelle de l'utilisateur : les trois contrôles passent. Les HEIC auparavant refusés affichent les indicateurs. Ce retour est distinct des tests et ne donne pas un nombre de fichiers ni de variantes. Le seul lancement reste :

```bash
./Scripts/run-app.sh
```

Aucune variable d'environnement. Aucun autre bundle. Les trois contrôles ci-dessous ont été réalisés par l'utilisateur le 2026-12-03 :

1. Un HEIC auparavant refusé, celui dont l'ancienne phrase parlait de 8 bits sRGB alors qu'une carte de gain était présente. Les quatre nombres apparaissent. Dans « Détails du calcul », le texte décrit l'image d'analyse SDR sRGB en 8 bits et n'établit pas si la carte a participé. Le fichier n'est pas modifié.
2. Un HEIC dont le bitmap reste inéligible, ou un HEIC à plusieurs images. Le premier nomme la profondeur et le bitmap. Le second dit « Conteneur à plusieurs images non pris en charge pour cette analyse. », sans le mot « séquence ». Revenir sur la photo ne relance pas le calcul.
3. Un JPEG, ou un HEIC 8 bits déjà admis, garde sa condition précédente. Décisions et collections inchangées.

Ces contrôles ne valident pas un nombre de fichiers ni de variantes. Les résultats décrivent un rendu SDR d'analyse. Ils ne prouvent pas si une carte de gain a participé. Les bitmaps inéligibles et les conteneurs à plusieurs images restent refusés. La voie reste limitée à macOS 26.7.3. Avant diffusion ou mise à niveau du système, une politique d'extension de cette version exacte reste à écrire. Ce chantier n'est pas commencé. Ce passage ne remplace pas les tests.

