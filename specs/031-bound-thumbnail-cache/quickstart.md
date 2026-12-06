# Quickstart : cache de vignettes borné

Validation après implémentation. Rien ici n’est à lancer pour préparer la slice : les mesures d’avant sont déjà dans [measures.md](measures.md).

## Automatique

Données temporaires seulement. Le dossier de cache du test est injecté. Il ne pointe pas vers `~/Library/Caches/MediaHubCulling/thumbnails` de la session, et le test ne le vide pas s’il ne l’a pas créé.

```bash
swift test --filter ThumbnailCacheBudgetTests
swift test --filter ThumbnailLoaderTests
```

Attendu : budgets, éviction, écritures simultanées, interruption, lien symbolique et fichier extérieur. Aucune assertion sur la photothèque personnelle.

La comparaison d’occupation, elle, reste hors de la suite ordinaire. Elle reprend les formes et les effectifs de measures.md, sections 5 et 6, sur un dossier temporaire, et elle n’est lancée que sur demande. Les seuils sont ceux de measures.md, section 8.

## À la main, après les tests

1. Ouvrir une bibliothèque de démonstration, pas la photothèque personnelle.
2. Défiler assez pour remplir plus d’un écran, revenir en arrière : les vignettes récentes réapparaissent sans à-coup visible.
3. Quitter, relancer : le dossier de vignettes n’a pas été vidé d’un coup, et les premières cellules reviennent.
4. Contrôler que le dossier des photos n’a pas de nouveau fichier.

Ce contrôle ne remplace pas SC-006 : l’intégrité des fichiers extérieurs est un test automatique.

## Hors de cette validation

Pas de `./Scripts/run-app.sh` sur un catalogue personnel. Pas d’installation dans `/Applications`. Pas de purge manuelle du cache existant de la session.
