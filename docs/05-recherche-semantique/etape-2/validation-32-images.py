#!/usr/bin/env python3
"""32 images publiques — encodeur image mSigLIP, FP16 et FP32 vs PyTorch.

Règle des indices figée avant mesure. Réutilise les paquets convertis existants.
"""

from __future__ import annotations

import importlib.util
import json
import sys
import time
from pathlib import Path

import numpy as np

SCRIPT_DIR = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location("controle_une_image", SCRIPT_DIR / "controle-une-image.py")
controle = importlib.util.module_from_spec(SPEC)
sys.modules["controle_une_image"] = controle
SPEC.loader.exec_module(controle)

DEST_JSON = SCRIPT_DIR / "validation-32-images.json"
DEST_MD = SCRIPT_DIR / "validation-32-images-LISEZMOI.md"
NB_IMAGES = 32
SEUIL = controle.SEUIL
PAQUET_FP16 = controle.SORTIE / "image-fp16.mlpackage"
PAQUET_FP32 = controle.SORTIE / "diagnostic-fp16-fp32" / "image-fp32-diag.mlpackage"
RACINE = Path("/Volumes/Photos/_DevTools/MediaHub_Culling")


def charger_evaluer():
    chemin = RACINE / "docs/05-recherche-semantique/etape-1/evaluer.py"
    spec = importlib.util.spec_from_file_location("evaluer_etape1", chemin)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def indices_reproductibles(n: int, total: int) -> list[int]:
    """32 positions uniformes sur [0, total-1], ordre ids.json étape 1."""
    if n < 2:
        return [0]
    return [int(round(i * (total - 1) / (n - 1))) for i in range(n)]


def cosinus(a: np.ndarray, b: np.ndarray) -> float:
    x = a.astype(np.float64).reshape(-1)
    y = b.astype(np.float64).reshape(-1)
    return float(np.dot(x, y) / max(np.linalg.norm(x) * np.linalg.norm(y), 1e-12))


def normaliser(v: np.ndarray) -> np.ndarray:
    x = v.astype(np.float64).reshape(-1)
    return (x / max(np.linalg.norm(x), 1e-12)).astype(np.float32)


def resumer(cosinus_liste: list[float], erreurs_max: list[float], non_finis: int) -> dict:
    c = np.array(cosinus_liste, dtype=np.float64)
    e = np.array(erreurs_max, dtype=np.float64)
    sous = int(np.sum(c < SEUIL))
    return {
        "n": int(c.size),
        "cosinus_moyen": float(c.mean()),
        "cosinus_median": float(np.median(c)),
        "cosinus_min": float(c.min()),
        "cosinus_max": float(c.max()),
        "erreur_absolue_max_moyenne": float(e.mean()),
        "erreur_absolue_max_mediane": float(np.median(e)),
        "erreur_absolue_max_pire": float(e.max()),
        "sorties_non_finies": int(non_finis),
        "sous_seuil_0_99": sous,
        "seuil": SEUIL,
    }


def pires(cas: list[dict], k: int = 8) -> list[dict]:
    return sorted(cas, key=lambda item: item["cosinus"])[:k]


def auditer_constantes_mil(paquet: Path) -> dict:
    """Constantes selon emplacement MIL (Var.val), pas lecture brute uniforme de weight.bin."""
    import coremltools as ct
    from coremltools.converters.mil.frontend.milproto.load import load as load_mil

    spec = ct.models.MLModel(str(paquet)).get_spec()
    poids_dir = paquet / "Data/com.apple.CoreML/weights"
    programme = load_mil(spec, spec.specificationVersion, file_weights_dir=str(poids_dir))
    if programme is None:
        return {
            "statut": "indisponible",
            "reserve": "Chargement milproto impossible.",
        }
    entrees = []
    total_elements = 0
    total_non_finis = 0

    def visiter(valeur, nom: str, op_nom: str, role: str) -> None:
        nonlocal total_elements, total_non_finis
        if valeur is None:
            return
        arr = np.asarray(valeur)
        if not np.issubdtype(arr.dtype, np.number):
            return
        plat = arr.astype(np.float64).reshape(-1)
        total_elements += plat.size
        masque = np.isfinite(plat)
        n_bad = int((~masque).sum())
        total_non_finis += n_bad
        if n_bad:
            entrees.append(
                {
                    "operation": op_nom,
                    "role": role,
                    "nom": nom,
                    "forme": list(arr.shape),
                    "dtype": str(arr.dtype),
                    "non_finis": n_bad,
                    "elements": int(plat.size),
                }
            )

    for fonction in programme.functions.values():
        for op in fonction.operations:
            for cle, entree in op.inputs.items():
                if hasattr(entree, "val"):
                    visiter(entree.val, cle, op.name, f"input.{cle}")
            if hasattr(op, "weight") and op.weight is not None and hasattr(op.weight, "val"):
                visiter(op.weight.val, "weight", op.name, "weight")
            if hasattr(op, "bias") and op.bias is not None and hasattr(op.bias, "val"):
                visiter(op.bias.val, "bias", op.name, "bias")
            for idx, sortie in enumerate(getattr(op, "outputs", []) or []):
                if hasattr(sortie, "val") and sortie.val is not None:
                    visiter(sortie.val, sortie.name, op.name, f"output[{idx}]")

    return {
        "statut": "audit_mil",
        "elements_comptes": int(total_elements),
        "non_finis_total": int(total_non_finis),
        "operations_avec_non_finis": entrees[:50],
        "reserve": (
            "Couvre les Var.val exposés dans le graphe MIL chargé. Ne couvre pas "
            "d'éventuels blobs non reliés à une Var, ni un encodage propriétaire non décodé."
        ),
    }


def main() -> None:
    controle.bloquer_reseau()
    import torch
    from PIL import Image
    from torch import nn
    from transformers import AutoModel, SiglipImageProcessor
    import coremltools as ct

    ids = json.loads((controle.ETAPE1 / "corpus" / "ids.json").read_text())
    indices = indices_reproductibles(NB_IMAGES, len(ids))
    if len(set(indices)) != NB_IMAGES:
        raise SystemExit(f"indices non uniques : {indices}")

    for paquet in (PAQUET_FP16, PAQUET_FP32):
        if not paquet.exists():
            raise SystemExit(f"paquet manquant : {paquet}")

    dossier = controle.ETAPE1 / "modeles" / "msiglip"
    revision = (
        dossier / ".cache/huggingface/download/model.safetensors.metadata"
    ).read_text().splitlines()[0].strip()
    vecteurs_etape1 = np.load(controle.ETAPE1 / "vecteurs" / "msiglip" / "images.npy", mmap_mode="r")

    if hasattr(torch.backends, "mha"):
        torch.backends.mha.set_fastpath_enabled(False)
    processeur = SiglipImageProcessor.from_pretrained(dossier, local_files_only=True, use_fast=False)
    modele = AutoModel.from_pretrained(
        dossier, local_files_only=True, torch_dtype=torch.float32, attn_implementation="eager"
    ).eval()

    class Encodeur(nn.Module):
        def __init__(self, vision):
            super().__init__()
            self.vision = vision

        def forward(self, pixel_values):
            return self.vision(pixel_values, interpolate_pos_encoding=False).pooler_output

    enveloppe = Encodeur(modele.vision_model).eval()

    print("=== PREPARATION TENSEURS ===", flush=True)
    eval_mod = charger_evaluer()
    chemins = eval_mod.chemins_images(controle.ETAPE1, ids)
    tenseurs = []
    references_torch = []
    references_etape1 = []
    ecart_etape1_max = 0.0

    for indice in indices:
        chemin = chemins[indice]
        with Image.open(chemin) as photo:
            image = photo.convert("RGB")
        pixels = processeur(images=[image], return_tensors="pt")["pixel_values"].contiguous()
        entree = np.ascontiguousarray(pixels.numpy().astype(np.float32))
        with torch.inference_mode():
            brut = enveloppe(pixels).float().cpu().numpy().reshape(-1)
        ref_t = normaliser(brut)
        ref_e1 = np.array(vecteurs_etape1[indice], dtype=np.float32)
        ecart_etape1_max = max(ecart_etape1_max, float(np.max(np.abs(ref_t - ref_e1))))
        tenseurs.append(entree)
        references_torch.append(ref_t)
        references_etape1.append(ref_e1)
    print(f"{len(indices)} tenseurs préparés, écart max torch vs étape1 {ecart_etape1_max:.3e}", flush=True)

    print("=== AUDIT CONSTANTES MIL ===", flush=True)
    audit = {
        "fp16": auditer_constantes_mil(PAQUET_FP16),
        "fp32": auditer_constantes_mil(PAQUET_FP32),
        "note_blob_brut": (
            "Une lecture uniforme de weight.bin n'a pas été utilisée comme preuve. "
            "Réserve du diagnostic linear : cause numérique des avertissements de repli toujours inconnue."
        ),
    }

    def evaluer_paquet(nom: str, paquet: Path) -> dict:
        print(f"=== INFERENCE {nom} ===", flush=True)
        charge = ct.models.MLModel(str(paquet), compute_units=ct.ComputeUnit.CPU_ONLY)
        debut = time.perf_counter()
        cos_liste = []
        err_liste = []
        non_finis = 0
        cas = []
        bruts = []
        for position, indice in enumerate(indices):
            sortie = charge.predict({"pixel_values": tenseurs[position]})
            brut = np.array(sortie["embedding"], dtype=np.float32).reshape(-1)
            if not np.isfinite(brut).all():
                non_finis += 1
            cand = normaliser(brut)
            ref = references_torch[position]
            cos = cosinus(ref, cand)
            err = float(np.max(np.abs(ref.astype(np.float64) - cand.astype(np.float64))))
            cos_liste.append(cos)
            err_liste.append(err)
            bruts.append(brut)
            cas.append(
                {
                    "index": indice,
                    "image_id": ids[indice],
                    "cosinus": cos,
                    "erreur_absolue_max": err,
                    "sortie_finie": bool(np.isfinite(brut).all()),
                }
            )
        duree = time.perf_counter() - debut
        return {
            "paquet": str(paquet),
            "duree_inference_s": duree,
            "resume": resumer(cos_liste, err_liste, non_finis),
            "pires": pires(cas),
            "detail": cas,
        }

    resultats_fp16 = evaluer_paquet("FP16", PAQUET_FP16)
    resultats_fp32 = evaluer_paquet("FP32", PAQUET_FP32)

    # PyTorch = référence (même tenseurs)
    cos_torch_etape1 = [cosinus(references_torch[i], references_etape1[i]) for i in range(NB_IMAGES)]

    recommandation = ""
    f16 = resultats_fp16["resume"]
    f32 = resultats_fp32["resume"]
    if f32["cosinus_min"] > f16["cosinus_min"] and f32["sous_seuil_0_99"] <= f16["sous_seuil_0_99"]:
        recommandation = (
            "Provisoire : préférer compute_precision=FLOAT32 pour l'encodeur image sur ce lot "
            f"(cosinus min {f32['cosinus_min']:.12f} vs {f16['cosinus_min']:.6f}, "
            f"moyenne {f32['cosinus_moyen']:.12f} vs {f16['cosinus_moyen']:.6f}, "
            f"sous 0,99 : {f32['sous_seuil_0_99']} vs {f16['sous_seuil_0_99']} images). "
            "FP16 tient le seuil ici mais avec écart vectoriel net (~0,01 en abs max typique). "
            "Coût taille/latence non mesuré. Ne valide pas MediaHub ni le corpus complet."
        )
    elif f16["sous_seuil_0_99"] == 0:
        recommandation = (
            "Provisoire : FP16 acceptable sur ce lot de 32 images (aucune sous 0,99), "
            "mais FP32 reste plus fidèle si le budget le permet. Validation partielle seulement."
        )
    else:
        recommandation = (
            "Provisoire : FP16 insuffisant sur ce lot ; orienter vers FP32 ou investigation "
            "des images sous seuil avant intégration."
        )

    rapport = {
        "nb_images": NB_IMAGES,
        "regle_indices": (
            f"indices = round(i * {len(ids)-1} / {NB_IMAGES-1}), i = 0..{NB_IMAGES-1}, "
            "sur l'ordre de corpus/ids.json (étape 1)."
        ),
        "indices": indices,
        "image_ids": [ids[i] for i in indices],
        "revision": revision,
        "reference": "PyTorch float32, même SiglipImageProcessor et tenseurs pixel_values que Core ML",
        "accord_torch_etape1": {
            "cosinus_min": float(min(cos_torch_etape1)),
            "cosinus_moyen": float(np.mean(cos_torch_etape1)),
            "ecart_absolu_max_vecteur": ecart_etape1_max,
        },
        "paquets": {"fp16": str(PAQUET_FP16), "fp32": str(PAQUET_FP32)},
        "audit_constantes": audit,
        "fp16": resultats_fp16,
        "fp32": resultats_fp32,
        "pytorch_reference": {
            "n": NB_IMAGES,
            "note": "Référence = sortie PyTorch normalisée sur les tenseurs préparés (mêmes entités pixel_values).",
        },
        "recommandation_provisoire": recommandation,
        "conversion_validee": False,
        "note": "Lot de 32 images seulement ; seuil 0,99 non requalifié.",
    }

    DEST_JSON.write_text(json.dumps(rapport, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    md = f"""# Validation 32 images — encodeur image mSigLIP

```bash
export PYTHONUNBUFFERED=1 HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 HF_DATASETS_OFFLINE=1
/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2/venv/bin/python \\
  docs/05-recherche-semantique/etape-2/validation-32-images.py
```

## Règle ({NB_IMAGES} images)

{rapport['regle_indices']}

## Résumé FP16 vs FP32 (cosinus vs PyTorch, même tenseur)

| | Moyenne | Médiane | Min | Sous 0,99 | Non finis |
|---|---:|---:|---:|---:|---:|
| FP16 | {f16['cosinus_moyen']:.5f} | {f16['cosinus_median']:.5f} | {f16['cosinus_min']:.5f} | {f16['sous_seuil_0_99']} | {f16['sorties_non_finies']} |
| FP32 | {f32['cosinus_moyen']:.5f} | {f32['cosinus_median']:.5f} | {f32['cosinus_min']:.5f} | {f32['sous_seuil_0_99']} | {f32['sorties_non_finies']} |

## Recommandation provisoire

{recommandation}

## Constantes / diagnostic linear

- Audit MIL : voir `audit_constantes` dans `{DEST_JSON.name}`.
- Les avertissements `linear_72` au repli : **opération identifiée**, **cause numérique inconnue**.
- Lecture uniforme de `weight.bin` : **non utilisée comme preuve** d'absence de non-finis.

Détail JSON : `{DEST_JSON.name}`
"""
    DEST_MD.write_text(md, encoding="utf-8")
    print("\n=== SYNTHESE ===", flush=True)
    print(json.dumps(
        {
            "fp16": f16,
            "fp32": f32,
            "audit": {k: {kk: audit[k][kk] for kk in ("statut", "non_finis_total", "reserve") if kk in audit[k]} for k in ("fp16", "fp32")},
            "recommandation_provisoire": recommandation,
        },
        indent=2,
        ensure_ascii=False,
    ), flush=True)


if __name__ == "__main__":
    main()