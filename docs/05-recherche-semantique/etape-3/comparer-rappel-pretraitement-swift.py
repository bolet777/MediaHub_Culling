#!/usr/bin/env python3
"""Rappel fr/en : embeddings image Swift prétraitement vs cache FP16 (informatif)."""

from __future__ import annotations

import importlib.util
import json
from pathlib import Path

import numpy as np

ETAPE1 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1")
ETAPE2 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2")
ETAPE3 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3")
EMB_SWIFT = ETAPE3 / "donnees-image" / "embeddings-swift-pretraitement-fp16.bin"
EMB_REF = ETAPE2 / "fidelite-corpus" / "embeddings" / "images_image_fp16.npy"
TEXTE_FR = ETAPE2 / "fidelite-corpus" / "embeddings" / "texte_texte_fp16_fr.npy"
TEXTE_EN = ETAPE2 / "fidelite-corpus" / "embeddings" / "texte_texte_fp16_en.npy"


def charger_evaluer():
    spec = importlib.util.spec_from_file_location(
        "evaluer", Path("/Volumes/Photos/_DevTools/MediaHub_Culling/docs/05-recherche-semantique/etape-1/evaluer.py")
    )
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def normaliser_lignes(x: np.ndarray) -> np.ndarray:
    n = np.linalg.norm(x, axis=1, keepdims=True)
    return (x / np.maximum(n, 1e-12)).astype(np.float32)


def top_k(textes: np.ndarray, images: np.ndarray, k: int = 10) -> np.ndarray:
    images64 = images.astype(np.float64, copy=False)
    sortie = np.empty((textes.shape[0], k), dtype=np.int32)
    for debut in range(0, textes.shape[0], 256):
        bloc = textes[debut : debut + 256].astype(np.float64, copy=False)
        scores = bloc @ images64.T
        sortie[debut : debut + bloc.shape[0]] = np.argsort(-scores, axis=1, kind="stable")[:, :k]
    return sortie


def recouvrement_top10(tops_ref: np.ndarray, tops_cand: np.ndarray) -> float:
    parts = [len(set(a.tolist()) & set(b.tolist())) / 10 for a, b in zip(tops_ref, tops_cand)]
    return float(np.mean(parts))


def main() -> None:
    evaluer = charger_evaluer()
    ids, requetes = evaluer.lire_requetes(ETAPE1)
    n = len(ids)
    swift = np.fromfile(EMB_SWIFT, dtype=np.float32).reshape(n, 768)
    ref = normaliser_lignes(np.array(np.load(EMB_REF, mmap_mode="r")))
    swift = normaliser_lignes(swift)
    rapport = {}
    for langue, textes in ("fr", np.load(TEXTE_FR, mmap_mode="r")), ("en", np.load(TEXTE_EN, mmap_mode="r")):
        textes = normaliser_lignes(np.array(textes))
        positifs = np.array([item["image_index"] for item in requetes[langue]], dtype=np.int32)
        positions = np.array([item["position"] for item in requetes[langue]])
        rangs_swift = evaluer.calculer_rangs(textes, swift, positifs)
        rangs_ref = evaluer.calculer_rangs(textes, ref, positifs)
        agg_sw = evaluer.agregat(rangs_swift, positifs, positions, n)
        agg_ref = evaluer.agregat(rangs_ref, positifs, positions, n)
        rapport[langue] = {
            "rappel_swift_pretraitement": {f"rappel_{k}": agg_sw[f"rappel_{k}"] for k in (1, 5, 10)},
            "rappel_ref_cache_fp16": {f"rappel_{k}": agg_ref[f"rappel_{k}"] for k in (1, 5, 10)},
            "ecart_swift_moins_ref": {
                f"rappel_{k}": float(agg_sw[f"rappel_{k}"] - agg_ref[f"rappel_{k}"]) for k in (1, 5, 10)
            },
            "recouvrement_top10_moyen": recouvrement_top10(top_k(textes, ref, 10), top_k(textes, swift, 10)),
        }
    dest = ETAPE3 / "resultats-image" / "rappel-pretraitement-swift.json"
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(json.dumps(rapport, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps(rapport, indent=2))


if __name__ == "__main__":
    main()