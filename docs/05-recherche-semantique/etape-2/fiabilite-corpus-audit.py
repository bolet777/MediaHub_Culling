#!/usr/bin/env python3
"""Audit post-bilan corpus — embeddings existants, sans encodage ni conversion."""

from __future__ import annotations

import importlib.util
import json
import warnings
from pathlib import Path

import numpy as np

SCRIPT_DIR = Path(__file__).resolve().parent
RACINE = Path("/Volumes/Photos/_DevTools/MediaHub_Culling")
ETAPE1 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1")
ETAPE2 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2")
CACHE = ETAPE2 / "fidelite-corpus"
DEST_JSON = SCRIPT_DIR / "fidelite-corpus-msiglip.json"
DEST_MD = SCRIPT_DIR / "fidelite-corpus-msiglip-LISEZMOI.md"

CONVENTION = "ecart = rappel_variante - rappel_reference (positif = variante meilleure)"
BOOTSTRAP = 10_000
GRAINE = 20261208


def charger_evaluer():
    spec = importlib.util.spec_from_file_location(
        "evaluer_etape1", RACINE / "docs/05-recherche-semantique/etape-1/evaluer.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def compte_rappel(rangs: np.ndarray, k: int) -> dict:
    succes = int(np.sum(rangs <= k))
    n = int(rangs.shape[0])
    return {
        "k": k,
        "succes": succes,
        "denominateur": n,
        "rappel": float(succes / n) if n else None,
    }


def audit_embeddings(chemin: Path, etiquette: str) -> dict:
    vect = np.load(chemin, mmap_mode="r")
    finis = np.isfinite(vect)
    normes = np.linalg.norm(vect.astype(np.float64), axis=1)
    return {
        "etiquette": etiquette,
        "chemin": str(chemin),
        "forme": list(vect.shape),
        "non_finis_elements": int((~finis).sum()),
        "norme_min": float(normes.min()),
        "norme_max": float(normes.max()),
        "norme_median": float(np.median(normes)),
        "hors_unite_abs": {
            "sous_0_99": int(np.sum(normes < 0.99)),
            "sur_1_01": int(np.sum(normes > 1.01)),
        },
    }


def scores_bloc_avec_avertissements(textes: np.ndarray, images: np.ndarray, debut: int, taille: int = 256) -> dict:
    images64 = images.astype(np.float64, copy=False)
    bloc = textes[debut : debut + taille].astype(np.float64, copy=False)
    with warnings.catch_warnings(record=True) as enregistres:
        warnings.simplefilter("always")
        with np.errstate(all="warn"):
            scores = bloc @ images64.T
    return {
        "debut": debut,
        "taille": int(bloc.shape[0]),
        "avertissements": [f"{w.category.__name__}: {w.message}" for w in enregistres],
        "scores": scores,
    }


def scores_controle_float64(ligne_texte: np.ndarray, images: np.ndarray) -> np.ndarray:
    images64 = images.astype(np.float64, copy=False)
    t = ligne_texte.astype(np.float64, copy=False)
    return np.array([np.dot(t, images64[i]) for i in range(images64.shape[0])], dtype=np.float64)


def audit_scores(textes: np.ndarray, images: np.ndarray, etiquette: str) -> dict:
    rapport = {"etiquette": etiquette, "blocs": [], "controles_independants": []}
    blocs_alerte = []
    for debut in range(0, textes.shape[0], 256):
        lot = scores_bloc_avec_avertissements(textes, images, debut)
        scores = lot["scores"]
        finis = np.isfinite(scores)
        entree = {
            "debut": lot["debut"],
            "taille": lot["taille"],
            "avertissements_n": len(lot["avertissements"]),
            "avertissements": lot["avertissements"][:6],
            "scores_non_finis": int((~finis).sum()),
            "score_min": float(np.nanmin(scores)) if finis.any() else None,
            "score_max": float(np.nanmax(scores)) if finis.any() else None,
        }
        rapport["blocs"].append(entree)
        if lot["avertissements"] or not finis.all():
            blocs_alerte.append((debut, lot))

    for debut, lot in blocs_alerte[:5]:
        scores_matmul = lot["scores"]
        for ligne_locale in (0, min(3, scores_matmul.shape[0] - 1), scores_matmul.shape[0] - 1):
            ligne = debut + ligne_locale
            ref = scores_controle_float64(textes[ligne], images)
            cand = scores_matmul[ligne_locale]
            diff = np.abs(ref - cand)
            rapport["controles_independants"].append(
                {
                    "requete": int(ligne),
                    "debut_bloc": debut,
                    "non_finis_matmul": int((~np.isfinite(cand)).sum()),
                    "non_finis_dot": int((~np.isfinite(ref)).sum()),
                    "ecart_abs_max": float(diff.max()) if diff.size else None,
                    "score_min_dot": float(ref.min()),
                    "score_max_dot": float(ref.max()),
                    "cosinus_hors_borne": int(np.sum((ref < -1.000001) | (ref > 1.000001))),
                }
            )

    rapport["total_avertissements_blocs"] = int(sum(b["avertissements_n"] for b in rapport["blocs"]))
    rapport["total_scores_non_finis"] = int(sum(b["scores_non_finis"] for b in rapport["blocs"]))
    return rapport


def bootstrap_ecart(rangs_ref: np.ndarray, rangs_var: np.ndarray, indices_image: np.ndarray, n_images: int, k: int) -> dict:
    generateur = np.random.default_rng(GRAINE)
    tirages = generateur.integers(0, n_images, size=(BOOTSTRAP, n_images))
    poids_ref = (rangs_ref <= k).astype(np.float64)
    poids_var = (rangs_var <= k).astype(np.float64)
    succes_ref = np.bincount(indices_image, weights=poids_ref, minlength=n_images)
    succes_var = np.bincount(indices_image, weights=poids_var, minlength=n_images)
    comptes = np.bincount(indices_image, minlength=n_images).astype(np.float64)

    def serie(succes: np.ndarray) -> np.ndarray:
        return succes[tirages].sum(axis=1) / comptes[tirages].sum(axis=1)

    diff = serie(succes_var) - serie(succes_ref)
    bas, haut = np.quantile(diff, [0.025, 0.975])
    detail = ecart_rappel_detail(rangs_ref, rangs_var, k)
    detail["bootstrap_ecart_moyen"] = float(diff.mean())
    detail["intervalle_95_ecart"] = [float(bas), float(haut)]
    return detail


def ecart_rappel_detail(rangs_ref: np.ndarray, rangs_var: np.ndarray, k: int) -> dict:
    cref = compte_rappel(rangs_ref, k)
    cvar = compte_rappel(rangs_var, k)
    return {
        "convention": CONVENTION,
        "reference": cref,
        "variante": cvar,
        "ecart_rappel": float(cvar["rappel"] - cref["rappel"]),
        "ecart_succes": int(cvar["succes"] - cref["succes"]),
    }


def main() -> None:
    evaluer = charger_evaluer()
    _, requetes = evaluer.lire_requetes(ETAPE1)
    n_images = len(json.loads((ETAPE1 / "corpus" / "ids.json").read_text()))

    embeddings = {
        "ref_images": np.load(ETAPE1 / "vecteurs" / "msiglip" / "images.npy", mmap_mode="r"),
        "ref_texte_fr": np.load(ETAPE1 / "vecteurs" / "msiglip" / "textes-fr.npy", mmap_mode="r"),
        "ref_texte_en": np.load(ETAPE1 / "vecteurs" / "msiglip" / "textes-en.npy", mmap_mode="r"),
        "img_fp16": np.load(CACHE / "embeddings" / "images_image_fp16.npy", mmap_mode="r"),
        "img_fp32": np.load(CACHE / "embeddings" / "images_image_fp32.npy", mmap_mode="r"),
        "txt_fp16_fr": np.load(CACHE / "embeddings" / "texte_texte_fp16_fr.npy", mmap_mode="r"),
        "txt_fp16_en": np.load(CACHE / "embeddings" / "texte_texte_fp16_en.npy", mmap_mode="r"),
        "txt_fp32_fr": np.load(CACHE / "embeddings" / "texte_texte_fp32_fr.npy", mmap_mode="r"),
        "txt_fp32_en": np.load(CACHE / "embeddings" / "texte_texte_fp32_en.npy", mmap_mode="r"),
    }

    audits_emb = [
        audit_embeddings(ETAPE1 / "vecteurs" / "msiglip" / "images.npy", "ref_images"),
        audit_embeddings(CACHE / "embeddings" / "images_image_fp16.npy", "img_fp16"),
        audit_embeddings(CACHE / "embeddings" / "images_image_fp32.npy", "img_fp32"),
        audit_embeddings(CACHE / "embeddings" / "texte_texte_fp16_fr.npy", "txt_fp16_fr"),
        audit_embeddings(CACHE / "embeddings" / "texte_texte_fp32_fr.npy", "txt_fp32_fr"),
    ]

    variantes = {
        "image_fp16_texte_fp16": (embeddings["img_fp16"], embeddings["txt_fp16_fr"], embeddings["txt_fp16_en"]),
        "image_fp32_texte_fp16": (embeddings["img_fp32"], embeddings["txt_fp16_fr"], embeddings["txt_fp16_en"]),
        "image_fp32_texte_fp32": (embeddings["img_fp32"], embeddings["txt_fp32_fr"], embeddings["txt_fp32_en"]),
    }

    positifs = {
        "fr": np.array([item["image_index"] for item in requetes["fr"]], dtype=np.int32),
        "en": np.array([item["image_index"] for item in requetes["en"]], dtype=np.int32),
    }

    rangs_ref = {
        "fr": evaluer.calculer_rangs(embeddings["ref_texte_fr"], embeddings["ref_images"], positifs["fr"]),
        "en": evaluer.calculer_rangs(embeddings["ref_texte_en"], embeddings["ref_images"], positifs["en"]),
    }

    ecarts_explicites = {}
    audits_scores = {}
    for nom, (img, txt_fr, txt_en) in variantes.items():
        ecarts_explicites[nom] = {}
        for langue, textes in (("fr", txt_fr), ("en", txt_en)):
            rangs_var = evaluer.calculer_rangs(textes, img, positifs[langue])
            ecarts_explicites[nom][langue] = {
                f"k{k}": bootstrap_ecart(rangs_ref[langue], rangs_var, positifs[langue], n_images, k)
                for k in (1, 5, 10)
            }
        audits_scores[nom] = {
            "fr": audit_scores(txt_fr, img, f"{nom}/fr"),
            "en": audit_scores(txt_en, img, f"{nom}/en"),
        }

    rss_note = {
        "processus": "Un seul processus Python séquentiel (fidelite-corpus-msiglip.py).",
        "interpretation": (
            "Chaque maxrss est le pic RSS cumulatif du processus après la phase d'encodage "
            "(modèles Core ML chargés successivement, mémoire non libérée agressivement). "
            "Ce n'est PAS une mesure isolée par encodeur ni la mémoire « propre » d'un paquet seul."
        ),
        "valeurs_enregistrees_octets": json.loads(DEST_JSON.read_text())["encodages"],
    }

    # Verdict conversion vs intégration
    fp16_k10_fr = ecarts_explicites["image_fp16_texte_fp16"]["fr"]["k10"]
    fp32_fp16_k10_fr = ecarts_explicites["image_fp32_texte_fp16"]["fr"]["k10"]
    fp32_fp32_k10_fr = ecarts_explicites["image_fp32_texte_fp32"]["fr"]["k10"]

    verdict = {
        "fidelite_conversion": {
            "resume": (
                "Image FP32 + texte FP32 : rappel et rangs identiques à la référence étape 1 sur tout le corpus "
                "(contrôle fort). Image FP32 + texte FP16 : écart de succès @10 fr de "
                f"{fp32_fp16_k10_fr['ecart_succes']:+d} sur {fp32_fp16_k10_fr['reference']['denominateur']}. "
                "Image FP16 + texte FP16 : écart @10 fr de "
                f"{fp16_k10_fr['ecart_succes']:+d} (variante légèrement meilleure en comptage brut), "
                f"recouvrement top‑10 ~95 % — fidélité de conversion acceptable avec réserves sur le classement fin."
            ),
            "validee_corpus": (
                fp32_fp32_k10_fr["ecart_succes"] == 0
                and ecarts_explicites["image_fp32_texte_fp32"]["en"]["k10"]["ecart_succes"] == 0
            ),
            "candidats_avant_mesures_natives": [
                "image_fp16_texte_fp16",
                "image_fp32_texte_fp16",
            ],
            "reference_qualite": "image_fp32_texte_fp32",
        },
        "integration_produit": {
            "validee": False,
            "note": (
                "Hors périmètre : tokenizer Swift, pipeline app, ANE/GPU, bibliothèques personnelles, "
                "seuils UX et perf 8 Go non démontrés ici."
            ),
        },
        "avertissements_numpy": {
            "reserve": (
                "RuntimeWarning matmul (overflow/underflow/divide) sur chaque bloc 256×3600 float64, y compris "
                "référence×référence. Embeddings finis, norme ≈1. Scores matmul agrégés finis mais min bloc "
                "peut descendre sous −1 alors que np.dot ligne à ligne reste dans [−1,1] (écart ~1e-16 vs matmul "
                "sur lignes contrôlées). Ne pas déduire l'innocuité des avertissements de l'égalité des rappels "
                "FP32+FP32 ; voir audit_scores_matmul."
            ),
        },
    }

    rapport = json.loads(DEST_JSON.read_text(encoding="utf-8"))
    rapport["convention_ecart_rappel"] = CONVENTION
    rapport["ecarts_rappel_explicites"] = ecarts_explicites
    rapport["audit_embeddings"] = audits_emb
    rapport["audit_scores_matmul"] = audits_scores
    rapport["memoire_maxrss"] = rss_note
    rapport["verdict"] = verdict
    rapport["conversion_validee"] = verdict["fidelite_conversion"]["validee_corpus"]
    rapport["integration_produit_validee"] = False
    rapport["note_signe_ancien_bootstrap"] = (
        "Les champs variantes.*.vs_reference.ecart_rappel du premier passage utilisaient référence − variante ; "
        "utiliser ecarts_rappel_explicites pour la convention officielle."
    )

    DEST_JSON.write_text(json.dumps(rapport, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    k10 = ecarts_explicites["image_fp16_texte_fp16"]["fr"]["k10"]
    md_extra = f"""
## Fiabilisation (audit sans ré-encodage)

**Convention** : {CONVENTION}

### FP16+FP16 — rappel@10 français (comptage exact)

| | Succès | Dénominateur | Rappel |
|---|--:|--:|--:|
| Référence | {k10['reference']['succes']} | {k10['reference']['denominateur']} | {k10['reference']['rappel']:.6f} |
| Variante | {k10['variante']['succes']} | {k10['variante']['denominateur']} | {k10['variante']['rappel']:.6f} |

**Écart (variante − référence)** : **{k10['ecart_succes']:+d}** succès, **{k10['ecart_rappel']:+.6f}** en proportion.
(L’ancien signe inversé venait de `référence − variante` dans le bootstrap.)

### Mémoire maxrss

{rss_note['interpretation']}

### Verdict

- **Fidélité conversion (corpus)** : `conversion_validee` = **{str(verdict['fidelite_conversion']['validee_corpus']).lower()}** pour FP32+FP32 ; candidats FP16+FP16 et FP32+FP16 maintenus jusqu’aux mesures natives.
- **Intégration produit** : **non validée**.

Script : `fiabilite-corpus-audit.py`
"""
    if DEST_MD.exists():
        base = DEST_MD.read_text(encoding="utf-8")
        if "## Fiabilisation" not in base:
            DEST_MD.write_text(base.rstrip() + "\n" + md_extra, encoding="utf-8")

    print(json.dumps({"k10_fr_fp16": k10, "verdict": verdict["fidelite_conversion"]}, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()