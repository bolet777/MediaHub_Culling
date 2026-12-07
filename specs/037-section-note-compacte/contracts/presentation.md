# Contrat : présentation compacte

## Structure visuelle (une photo)

```text
┌ Note          ★★★★☆                    … ┐
│  ✓  Écrite dans le fichier            ⓘ  │
└──────────────────────────────────────────┘
```

- **Ligne 1** : titre « Note » (en-tête de section, pas « NOTE » majuscule filtre).
- **Ligne 1** (suite) : HStack étoiles + Spacer + bouton menu ellipsis.
- **Ligne 2** : HStack icône statut + texte court (lineLimit 2, multiline) + bouton ⓘ.
- Pas de carte cuivre pleine largeur pour la différence : le statut S12/S11 + menu Résoudre remplacent la carte.
- Pas de `FileWriteRow` visible : entrées déplacées dans le menu.

## États alternatifs (`Maquette/droite-compact.png`)

La planche montre **un seul** de ces états à la fois dans l’application :

| Annotation planche (hors UI) | Ligne statut | Menu « … » (exemple) | ⓘ / détail |
|------------------------------|--------------|------------------------|------------|
| « ÉCRITURE CONFIRMÉE » | icône coche + « Écrite dans le fichier » (S7) | « Annuler l’écriture » avec icône de retour (A3) | Détail optionnel derrière ⓘ |
| « FORMAT NON PRIS EN CHARGE » | icône info + « Dans Culling uniquement » (S2) | Entrées selon `actions.md` si pertinent | « Ce format ne permet pas encore l’écriture des notes. » (équivalent sémantique de `FileWriteCopy.refusedFormat`, accessible au clic/clavier, pas survol seul) |

Bandeau bas de planche « 2e clic → Retirer la note » : **annotation pédagogique uniquement** (parité `ThumbnailStarClick`).

Étoiles : une étoile pleine pêche/cuivre, les autres contour gris clair ; titre « Note » en gras ivoire, aligné à gauche sur la même ligne que les étoiles et le menu.

## Groupe (≥2 photos)

- Titre ou libellé groupe existant conservé au-dessus des étoiles dans `GroupActionPanel`.
- Pas de ligne statut fichier ni menu complet : étoiles + légende mixte/uniforme (S18/S19).
- Menu « … » optionnel minimal (ex. uniquement A6) ou absent si tout est sur les étoiles — **décision implémentation** : au minimum conserver `release` si `canReleaseGroupNote`.

## Séparateurs et thème

- Réutiliser `Theme.textPrimary`, `Theme.textSecondary`, `Theme.peach` / `Theme.copper` pour étoiles pleines.
- Séparateur discret au-dessus ou en dessous de la section Note : aligné sur l’inspecteur 035 (pas de nouvelle carte arrondie autour des étoiles en mode compact).

## ⓘ

- Type : `popover` ou `sheet` compacte ; contenu texte sélectionnable.
- Titre : « Détails de la note » ou équivalent.
- Corps : `selectedFileWriteCaption` + provenance (`selectedNoteCaption`) si utile, sans dupliquer le statut court.

## Focus

- Étoiles : `focusable(true)` pour cette slice (contraste avec `focusable(false)` actuel) OU groupe accessible dédié — le plan choisit sans retirer la navigation clavier.
- Menu et ⓘ : focusables ; Échap ferme et restaure le focus.