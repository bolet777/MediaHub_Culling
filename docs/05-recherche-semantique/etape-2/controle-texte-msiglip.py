#!/usr/bin/env python3
"""Encodeur texte mSigLIP — contrôle FP32 (une phrase) puis FP16/FP32 sur 32 textes."""

from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import socket
import subprocess
import sys
import time
import warnings
from pathlib import Path

import numpy as np

SCRIPT_DIR = Path(__file__).resolve().parent
RACINE = Path("/Volumes/Photos/_DevTools/MediaHub_Culling")
ETAPE1 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1")
ETAPE2 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2")
SORTIE = ETAPE2 / "controle-texte"
VENV1 = ETAPE1 / "venv" / "bin" / "python"
VENV2 = ETAPE2 / "venv" / "bin" / "python"
PREPARER = SCRIPT_DIR / "preparer-entrees-texte.py"

REVISION = "8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6"
SHA256_POIDS = "00df88d823790b34a4d2d0047803ffabd47497ae724fd6659b1533dd793255be"
LONGUEUR = 64
DIMENSION = 768
SEUIL = 0.99
PHRASE_FR = "Ça, c'est l'été ; non ?"

SONDES = [
    ("sonde", "fr", "Une personne près d'un canoë rouge", None),
    ("sonde", "fr", "un vélo", None),
    ("sonde", "fr", "un vélo.", None),
    ("sonde", "fr", "BONJOUR", None),
    ("sonde", "fr", "bonjour", None),
    ("sonde", "fr", "d'un", None),
    ("sonde", "fr", "L'été, à Paris.", None),
    ("sonde", "en", "Hello, world!", None),
    ("sonde", "fr", "!!!", None),
    ("sonde", "en", "a", None),
    ("sonde", "fr", "mot " * 200, None),
    ("sonde", "fr", PHRASE_FR, None),
]

DEST_JSON = SCRIPT_DIR / "controle-texte-msiglip.json"
DEST_MD = SCRIPT_DIR / "controle-texte-msiglip-LISEZMOI.md"


def charger_evaluer():
    spec = importlib.util.spec_from_file_location(
        "evaluer_etape1", RACINE / "docs/05-recherche-semantique/etape-1/evaluer.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def bloquer_reseau() -> None:
    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    os.environ["HF_DATASETS_OFFLINE"] = "1"
    reel = socket.socket.connect

    def connect(self, address):
        if isinstance(address, tuple) and address and isinstance(address[0], str):
            raise RuntimeError(f"connexion refusée : {address}")
        return reel(self, address)

    socket.socket.connect = connect


def indices_uniformes(n: int, total: int) -> list[int]:
    if n < 2:
        return [0]
    return [int(round(i * (total - 1) / (n - 1))) for i in range(n)]


def manifeste_lot_32() -> dict:
    evaluer = charger_evaluer()
    _, requetes = evaluer.lire_requetes(ETAPE1)
    idx_fr = indices_uniformes(10, len(requetes["fr"]))
    idx_en = indices_uniformes(10, len(requetes["en"]))
    entrees = []
    for categorie, langue, texte, ref in SONDES:
        entrees.append({"cle": f"{categorie}-{len(entrees)}", "categorie": categorie, "langue": langue, "texte": texte, "ref_etape1": ref})
    for position, indice in enumerate(idx_fr):
        item = requetes["fr"][indice]
        entrees.append(
            {
                "cle": f"corpus-fr-{position}",
                "categorie": "corpus",
                "langue": "fr",
                "texte": item["texte"],
                "ref_etape1": {"langue": "fr", "index": indice},
            }
        )
    for position, indice in enumerate(idx_en):
        item = requetes["en"][indice]
        entrees.append(
            {
                "cle": f"corpus-en-{position}",
                "categorie": "corpus",
                "langue": "en",
                "texte": item["texte"],
                "ref_etape1": {"langue": "en", "index": indice},
            }
        )
    if len(entrees) != 32:
        raise RuntimeError(f"lot attendu 32, obtenu {len(entrees)}")
    return {
        "regle": {
            "phrase_unique": PHRASE_FR,
            "sondes": len(SONDES),
            "corpus_fr": f"10 indices uniformes sur {len(requetes['fr'])} requêtes fr",
            "corpus_en": f"10 indices uniformes sur {len(requetes['en'])} requêtes en",
            "indices_fr": idx_fr,
            "indices_en": idx_en,
        },
        "entrees": entrees,
    }


def manifeste_phrase() -> dict:
    return {
        "regle": "une phrase française de contrôle",
        "entrees": [
            {
                "cle": "phrase-controle",
                "categorie": "phrase",
                "langue": "fr",
                "texte": PHRASE_FR,
                "ref_etape1": None,
            }
        ],
    }


def preparer_entrees(manifeste: dict, dossier: Path) -> Path:
    dossier.mkdir(parents=True, exist_ok=True)
    manifeste_path = dossier / "manifeste.json"
    manifeste_path.write_text(json.dumps(manifeste, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    commande = [str(VENV1), str(PREPARER), "--manifeste", str(manifeste_path), "--sortie", str(dossier)]
    subprocess.run(commande, check=True, env={**os.environ, "HF_HUB_OFFLINE": "1", "TRANSFORMERS_OFFLINE": "1"})
    return dossier


def empreinte(chemin: Path) -> str:
    hachage = hashlib.sha256()
    with chemin.open("rb") as fichier:
        for morceau in iter(lambda: fichier.read(1024 * 1024), b""):
            hachage.update(morceau)
    return hachage.hexdigest()


def normaliser(v: np.ndarray) -> np.ndarray:
    x = v.astype(np.float64).reshape(-1)
    return (x / max(np.linalg.norm(x), 1e-12)).astype(np.float32)


def mesures(reference: np.ndarray, candidat: np.ndarray) -> dict:
    gauche = reference.astype(np.float64).reshape(-1)
    droite = candidat.astype(np.float64).reshape(-1)
    diff = np.abs(gauche - droite)
    cos = float(np.dot(gauche, droite) / max(np.linalg.norm(gauche) * np.linalg.norm(droite), 1e-12))
    return {
        "dimension_reference": int(gauche.shape[0]),
        "dimension_coreml": int(droite.shape[0]),
        "dimensions_egales": bool(gauche.shape == droite.shape),
        "finis_reference": bool(np.isfinite(gauche).all()),
        "finis_coreml": bool(np.isfinite(droite).all()),
        "erreur_absolue_max": float(diff.max()) if diff.size else None,
        "erreur_absolue_moyenne": float(diff.mean()) if diff.size else None,
        "cosinus": cos,
        "seuil": SEUIL,
        "sous_seuil": bool(cos < SEUIL),
    }


def emballer_texte(tour):
    import torch
    from torch import nn

    class Encodeur(nn.Module):
        def __init__(self, texte):
            super().__init__()
            self.texte = texte

        def forward(self, input_ids):
            brut = self.texte(input_ids=input_ids.to(dtype=torch.long)).pooler_output.float()
            norme = brut / brut.norm(p=2, dim=-1, keepdim=True).clamp_min(1e-12)
            return brut, norme

    return Encodeur(tour).eval()


def convertir(enveloppe, ids_exemple: np.ndarray, precision: str, destination: Path) -> dict:
    import coremltools as ct
    import logging
    import torch

    destination.parent.mkdir(parents=True, exist_ok=True)
    prec = ct.precision.FLOAT16 if precision == "fp16" else ct.precision.FLOAT32
    collecte = []
    handler = logging.Handler()
    handler.emit = lambda record: collecte.append(record.getMessage())
    journal = logging.getLogger("coremltools")
    journal.addHandler(handler)
    journal.setLevel(logging.INFO)
    avertissements = []
    debut = time.perf_counter()
    exemple = torch.from_numpy(ids_exemple.reshape(1, LONGUEUR))
    with warnings.catch_warnings(record=True) as enregistres:
        warnings.simplefilter("always")
        with torch.no_grad():
            trace = torch.jit.trace(enveloppe, exemple, strict=False, check_trace=False)
        modele = ct.convert(
            trace,
            convert_to="mlprogram",
            compute_precision=prec,
            minimum_deployment_target=ct.target.macOS14,
            inputs=[ct.TensorType(name="input_ids", shape=(1, LONGUEUR), dtype=np.int32)],
            outputs=[
                ct.TensorType(name="embedding"),
                ct.TensorType(name="embedding_normalise"),
            ],
        )
        for item in enregistres:
            avertissements.append(f"{item.category.__name__}: {item.message}")
    duree = time.perf_counter() - debut
    modele.short_description = f"Encodeur texte mSigLIP, {precision}, input_ids seul (comme étape 1)"
    modele.save(str(destination))
    journal.removeHandler(handler)
    return {
        "paquet": str(destination),
        "precision": precision,
        "conversion_s": duree,
        "avertissements": avertissements[:20],
        "journal_lignes": len(collecte),
    }


def reference_torch(enveloppe, ids: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    import torch

    with torch.inference_mode():
        brut, norme = enveloppe(torch.from_numpy(ids.reshape(1, LONGUEUR)))
    return brut.numpy().reshape(-1), norme.numpy().reshape(-1)


def inferer_coreml(modele, ids: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    entree = np.ascontiguousarray(ids.reshape(1, LONGUEUR).astype(np.int32))
    sortie = modele.predict({"input_ids": entree})
    brut = np.array(sortie["embedding"], dtype=np.float32).reshape(-1)
    norme = np.array(sortie["embedding_normalise"], dtype=np.float32).reshape(-1)
    return brut, norme


def resumer_lot(resultats: list[dict]) -> dict:
    cosinus = np.array([item["apres_normalisation"]["cosinus"] for item in resultats], dtype=np.float64)
    err_avant = np.array([item["avant_normalisation"]["erreur_absolue_max"] for item in resultats], dtype=np.float64)
    err_apres = np.array([item["apres_normalisation"]["erreur_absolue_max"] for item in resultats], dtype=np.float64)
    non_finis = sum(1 for item in resultats if not item["avant_normalisation"]["finis_coreml"])
    sous = [item for item in resultats if item["apres_normalisation"]["cosinus"] < SEUIL]
    return {
        "n": len(resultats),
        "cosinus_moyen": float(cosinus.mean()),
        "cosinus_median": float(np.median(cosinus)),
        "cosinus_min": float(cosinus.min()),
        "cosinus_max": float(cosinus.max()),
        "erreur_absolue_max_avant_moyenne": float(err_avant.mean()),
        "erreur_absolue_max_avant_mediane": float(np.median(err_avant)),
        "erreur_absolue_max_avant_pire": float(err_avant.max()),
        "erreur_absolue_max_apres_moyenne": float(err_apres.mean()),
        "erreur_absolue_max_apres_mediane": float(np.median(err_apres)),
        "erreur_absolue_max_apres_pire": float(err_apres.max()),
        "sorties_non_finies": int(non_finis),
        "sous_seuil_0_99": int(np.sum(cosinus < SEUIL)),
        "echecs": sous,
        "seuil": SEUIL,
    }


def evaluer_ids(enveloppe, coreml, ids: np.ndarray, meta: dict, vecteur_etape1: np.ndarray | None) -> dict:
    ref_brut, ref_norme = reference_torch(enveloppe, ids)
    cand_brut, cand_norme = inferer_coreml(coreml, ids)
    rapport = {
        **meta,
        "avant_normalisation": mesures(ref_brut, cand_brut),
        "apres_normalisation": mesures(ref_norme, cand_norme),
    }
    if vecteur_etape1 is not None:
        rapport["cosinus_torch_avec_vecteur_etape1"] = float(
            np.dot(ref_norme.astype(np.float64), vecteur_etape1.astype(np.float64))
        )
    return rapport


def main() -> None:
    bloquer_reseau()
    import coremltools as ct
    import torch
    from transformers import AutoModel

    SORTIE.mkdir(parents=True, exist_ok=True)
    dossier = ETAPE1 / "modeles" / "msiglip"
    poids = dossier / "model.safetensors"
    revision = (dossier / ".cache/huggingface/download/model.safetensors.metadata").read_text().splitlines()[0].strip()
    sha = empreinte(poids)
    if revision != REVISION or sha != SHA256_POIDS:
        raise SystemExit(f"poids inattendus revision={revision} sha={sha[:16]}…")

    if hasattr(torch.backends, "mha"):
        torch.backends.mha.set_fastpath_enabled(False)
    modele = AutoModel.from_pretrained(
        dossier, local_files_only=True, torch_dtype=torch.float32, attn_implementation="eager"
    ).eval()
    enveloppe = emballer_texte(modele.text_model)

    print("=== PREPARATION PHRASE (venv étape 1) ===", flush=True)
    prep_phrase = preparer_entrees(manifeste_phrase(), SORTIE / "phrase")
    ids_phrase = np.load(prep_phrase / "input_ids.npy")[0]
    masque_phrase = np.load(prep_phrase / "attention_mask.npy")[0]

    paquet_fp32 = SORTIE / "texte-fp32.mlpackage"
    print("=== CONVERSION FP32 ===", flush=True)
    info_fp32 = convertir(enveloppe, ids_phrase, "fp32", paquet_fp32)
    ml_fp32 = ct.models.MLModel(str(paquet_fp32), compute_units=ct.ComputeUnit.CPU_ONLY)

    print("=== CONTROLE PHRASE FR ===", flush=True)
    controle_phrase = evaluer_ids(
        enveloppe,
        ml_fp32,
        ids_phrase,
        {
            "texte": PHRASE_FR,
            "input_ids_shape": list(ids_phrase.shape),
            "attention_mask_shape": list(masque_phrase.shape),
            "note": "inférence PyTorch/Core ML : input_ids seul, aligné étape 1",
        },
        None,
    )
    phrase_ok = controle_phrase["apres_normalisation"]["cosinus"] >= SEUIL and controle_phrase["apres_normalisation"]["finis_coreml"]

    rapport = {
        "revision": revision,
        "sha256_poids": sha,
        "seuil": SEUIL,
        "phrase_controle": PHRASE_FR,
        "environnements": {
            "jetonisation": str(VENV1),
            "conversion_inference": str(VENV2),
            "protobuf": "AutoProcessor refusé en étape 2 ; jetons préparés en étape 1",
        },
        "entree_modele": "input_ids seul (attention_mask enregistré à côté, non transmis — comme étape 1)",
        "controle_phrase_fp32": controle_phrase,
        "phrase_fp32_ok": phrase_ok,
        "conversion_fp32": info_fp32,
        "lot_32": None,
        "conversion_validee": False,
        "limites": [
            "Une phrase + 32 textes seulement",
            "Pas d'intégration Swift ni corpus complet",
            "Masque HF stocké mais non consommé par le graphe (fidélité vecteurs étape 1)",
        ],
    }

    if not phrase_ok:
        rapport["note"] = "Lot 32 non exécuté : phrase de contrôle sous le seuil ou sortie non finie."
        DEST_JSON.write_text(json.dumps(rapport, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(json.dumps(rapport, indent=2, ensure_ascii=False), flush=True)
        raise SystemExit(1)

    print("=== PREPARATION LOT 32 (venv étape 1) ===", flush=True)
    manif_lot = manifeste_lot_32()
    prep_lot = preparer_entrees(manif_lot, SORTIE / "lot32")
    ids_lot = np.load(prep_lot / "input_ids.npy")
    masques_lot = np.load(prep_lot / "attention_mask.npy")
    meta_lot = json.loads((prep_lot / "entrees-texte.json").read_text())["entrees"]
    vecteurs_fr = np.load(ETAPE1 / "vecteurs" / "msiglip" / "textes-fr.npy", mmap_mode="r")
    vecteurs_en = np.load(ETAPE1 / "vecteurs" / "msiglip" / "textes-en.npy", mmap_mode="r")

    paquet_fp16 = SORTIE / "texte-fp16.mlpackage"
    print("=== CONVERSION FP16 ===", flush=True)
    info_fp16 = convertir(enveloppe, ids_lot[0], "fp16", paquet_fp16)
    ml_fp16 = ct.models.MLModel(str(paquet_fp16), compute_units=ct.ComputeUnit.CPU_ONLY)

    def vecteur_ref(meta: dict) -> np.ndarray | None:
        ref = meta.get("ref_etape1")
        if not ref:
            return None
        if ref["langue"] == "fr":
            return np.array(vecteurs_fr[ref["index"]], dtype=np.float32)
        return np.array(vecteurs_en[ref["index"]], dtype=np.float32)

    resultats_fp32 = []
    resultats_fp16 = []
    for position in range(ids_lot.shape[0]):
        ref_e1 = vecteur_ref(meta_lot[position])
        resultats_fp32.append(
            evaluer_ids(enveloppe, ml_fp32, ids_lot[position], meta_lot[position], ref_e1)
        )
        resultats_fp16.append(
            evaluer_ids(enveloppe, ml_fp16, ids_lot[position], meta_lot[position], ref_e1)
        )

    resume_fp32 = resumer_lot(resultats_fp32)
    resume_fp16 = resumer_lot(resultats_fp16)
    recommandation = ""
    if resume_fp32["sous_seuil_0_99"] == 0 and resume_fp16["sous_seuil_0_99"] > 0:
        recommandation = "Provisoire : FP32 seulement sur ce lot (FP16 sous le seuil sur au moins un texte)."
    elif resume_fp16["sous_seuil_0_99"] == 0 and resume_fp16["cosinus_min"] < resume_fp32["cosinus_min"] - 1e-4:
        recommandation = (
            "Provisoire : les deux tiennent 0,99 sur 32 textes, mais FP32 est plus fidèle "
            f"(cosinus min {resume_fp32['cosinus_min']:.8f} vs {resume_fp16['cosinus_min']:.6f})."
        )
    elif resume_fp16["sous_seuil_0_99"] == 0:
        recommandation = "Provisoire : FP16 acceptable sur ce lot (tous ≥ 0,99), FP32 reste la référence numérique."
    else:
        recommandation = "Provisoire : au moins une précision échoue sur le lot — voir echecs."

    rapport["lot_32"] = {
        "regle": manif_lot["regle"],
        "empreintes_fichiers": {
            "input_ids": json.loads((prep_lot / "entrees-texte.json").read_text())["entrees"][0]["sha256_input_ids"],
        },
        "fp32": {"resume": resume_fp32, "conversion": info_fp32, "detail": resultats_fp32},
        "fp16": {"resume": resume_fp16, "conversion": info_fp16, "detail": resultats_fp16},
        "recommandation_provisoire": recommandation,
    }
    rapport["paquets"] = {"fp32": str(paquet_fp32), "fp16": str(paquet_fp16)}
    DEST_JSON.write_text(json.dumps(rapport, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    md = f"""# Contrôle encodeur texte mSigLIP

```bash
export PYTHONUNBUFFERED=1 HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 HF_DATASETS_OFFLINE=1
{VENV2} docs/05-recherche-semantique/etape-2/controle-texte-msiglip.py
```

Jetons : `{VENV1} preparer-entrees-texte.py` (appelé automatiquement).

## Phrase française ({PHRASE_FR!r})

- FP32 cosinus (normalisé) : {controle_phrase['apres_normalisation']['cosinus']:.6f}
- Avant normalisation : err. max {controle_phrase['avant_normalisation']['erreur_absolue_max']:.4g}

## Lot 32 (FP32 vs FP16, cosinus après normalisation vs PyTorch)

| | Moyenne | Médiane | Min | Sous 0,99 |
|---|---:|---:|---:|---:|
| FP32 | {resume_fp32['cosinus_moyen']:.6f} | {resume_fp32['cosinus_median']:.6f} | {resume_fp32['cosinus_min']:.6f} | {resume_fp32['sous_seuil_0_99']} |
| FP16 | {resume_fp16['cosinus_moyen']:.6f} | {resume_fp16['cosinus_median']:.6f} | {resume_fp16['cosinus_min']:.6f} | {resume_fp16['sous_seuil_0_99']} |

{recommandation}

JSON : `{DEST_JSON.name}`
"""
    DEST_MD.write_text(md, encoding="utf-8")
    print("\n=== SYNTHESE ===", flush=True)
    print(
        json.dumps(
            {
                "phrase_ok": phrase_ok,
                "fp32_lot": resume_fp32,
                "fp16_lot": resume_fp16,
                "recommandation_provisoire": recommandation,
            },
            indent=2,
            ensure_ascii=False,
        ),
        flush=True,
    )


if __name__ == "__main__":
    main()