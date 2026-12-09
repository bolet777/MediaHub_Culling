# Diagnostic débordement `linear` (FP16) — image unique

Date : 2026-12-08. Image `000411001ff7dd4f`. Poids mSigLIP révision `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6`.

```bash
export PYTHONUNBUFFERED=1 HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 HF_DATASETS_OFFLINE=1
/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2/venv/bin/python \
  docs/05-recherche-semantique/etape-2/diagnostic-debordement-linear.py
```

Fichiers :

| Fichier | Rôle |
|---|---|
| `diagnostic-debordement-linear.json` | Mesures complètes |
| `controle-une-image.json` | Contrôle FP16 antérieur (référence) |
| `_poc-recherche-semantique/etape-2/controle-image/diagnostic-fp16-fp32/*.mlpackage` | Paquets FP16/FP32 de diagnostic |

## Verdict

**Opération identifiée ; cause numérique inconnue.** Un seul repli `linear` MIL (`linear_72`, matrice 768×768 + biais 768) émet les trois avertissements `divide by zero`, `overflow` et `invalid value` dans `linear.py:91` pendant `value_inference`. Au moment du hook, les tenseurs `x`, `W` et le biais observés sont finis et de petite amplitude — cela n’explique pas à lui seul l’origine de l’avertissement. Le même repli apparaît en conversion FP16 et FP32.

**Constantes :** une lecture uniforme du blob `weight.bin` en float32 (tout le fichier) **ne prouve pas** l’absence de constantes non finies (types, décalages et blocs MIL peuvent différer). L’audit fiable passe par les valeurs exposées dans le graphe MIL (`Var.val` par opération, rôle weight/bias) — voir `validation-32-images.json` → `audit_constantes`, ou le script `validation-32-images.py`. Tant qu’une cause numérique n’est pas isolée, conserver cette réserve.

## Conséquences sur la sortie (même tenseur d’entrée)

| | Cosinus vs PyTorch | Erreur abs. max (brut) |
|---|---:|---:|
| Inférence FP16 | 0,99894 | 0,206 |
| Inférence FP32 | 1,00000 | 2,2×10⁻⁷ |
| FP16 vs FP32 | 0,99894 | 0,206 |

Le seuil 0,99 est tenu par FP16 sur cette image seule ; **cela ne valide pas la conversion** (voir `controle-une-image.json`, champ `porte`).

## Correction minimale éventuelle

- Passer `compute_precision=FLOAT32` pour gagner en fidélité sur cet exemple ; l’avertissement de repli sur `linear_72` **persiste**.
- Aucun changement applicatif requis pour traiter l’avertissement comme preuve d’un modèle inutilisable.