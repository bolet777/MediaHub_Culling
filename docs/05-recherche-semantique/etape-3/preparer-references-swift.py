#!/usr/bin/env python3
"""Prépare tenseurs + références Core ML Python (CPU) pour le contrôle Swift — fichiers neufs."""

from __future__ import annotations

import json
import struct
from pathlib import Path

import numpy as np

ETAPE2 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2")
ETAPE3 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3")
DOSSIER = ETAPE3 / "donnees"
RACINE = Path("/Volumes/Photos/_DevTools/MediaHub_Culling")

PAQUETS = {
    "image_fp16": ETAPE2 / "controle-image" / "image-fp16.mlpackage",
    "image_fp32": ETAPE2 / "controle-image" / "diagnostic-fp16-fp32" / "image-fp32-diag.mlpackage",
    "texte_fp16": ETAPE2 / "controle-texte" / "texte-fp16.mlpackage",
    "texte_fp32": ETAPE2 / "controle-texte" / "texte-fp32.mlpackage",
}


def normaliser(v: np.ndarray) -> np.ndarray:
    x = v.astype(np.float64).reshape(-1)
    return (x / max(np.linalg.norm(x), 1e-12)).astype(np.float32)


def ecrire_bin(chemin: Path, tableau: np.ndarray) -> None:
    chemin.write_bytes(np.ascontiguousarray(tableau).tobytes())


def inferer_image(paquet: Path, pixels: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    import coremltools as ct

    modele = ct.models.MLModel(str(paquet), compute_units=ct.ComputeUnit.CPU_ONLY)
    entree = np.ascontiguousarray(pixels.reshape(1, 3, 256, 256).astype(np.float32))
    brut = np.array(modele.predict({"pixel_values": entree})["embedding"], dtype=np.float32).reshape(-1)
    return brut, normaliser(brut)


def inferer_texte(paquet: Path, ids: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    import coremltools as ct

    modele = ct.models.MLModel(str(paquet), compute_units=ct.ComputeUnit.CPU_ONLY)
    entree = np.ascontiguousarray(ids.reshape(1, 64).astype(np.int32))
    sortie = modele.predict({"input_ids": entree})
    brut = np.array(sortie["embedding"], dtype=np.float32).reshape(-1)
    if "embedding_normalise" in sortie:
        norme = np.array(sortie["embedding_normalise"], dtype=np.float32).reshape(-1)
    else:
        norme = normaliser(brut)
    return brut, norme


def mesures(ref: np.ndarray, cand: np.ndarray) -> dict:
    a = ref.astype(np.float64)
    b = cand.astype(np.float64)
    cos = float(np.dot(a, b) / max(np.linalg.norm(a) * np.linalg.norm(b), 1e-12))
    return {
        "cosinus": cos,
        "erreur_absolue_max": float(np.max(np.abs(a - b))),
        "finis": bool(np.isfinite(cand).all()),
        "dimension": int(cand.size),
    }


def main() -> None:
    DOSSIER.mkdir(parents=True, exist_ok=True)
    indices = json.loads((RACINE / "docs/05-recherche-semantique/etape-2/validation-32-images.json").read_text())[
        "indices"
    ]
    pixels_all = np.load(ETAPE2 / "fidelite-corpus" / "pixels.npy", mmap_mode="r")
    lot_pixels = np.stack([pixels_all[i] for i in indices], axis=0).astype(np.float32)

    phrase_pixels = pixels_all[0].astype(np.float32)
    phrase_ids = np.load(ETAPE2 / "controle-texte" / "phrase" / "input_ids.npy")[0]
    lot_ids = np.load(ETAPE2 / "controle-texte" / "lot32" / "input_ids.npy")

    ecrire_bin(DOSSIER / "phrase-pixel_values.bin", phrase_pixels)
    ecrire_bin(DOSSIER / "phrase-input_ids.bin", phrase_ids.astype(np.int32))
    ecrire_bin(DOSSIER / "lot32-pixel_values.bin", lot_pixels)
    ecrire_bin(DOSSIER / "lot32-input_ids.bin", lot_ids.astype(np.int32))

    manifeste = {
        "phrase": {
            "image_id": "000411001ff7dd4f",
            "pixel_values_shape": [1, 3, 256, 256],
            "input_ids_shape": [1, 64],
            "texte": "Ça, c'est l'été ; non ?",
        },
        "lot32": {
            "n": 32,
            "indices_corpus": indices,
            "regle": "validation-32-images.json",
        },
        "paquets": {k: str(v) for k, v in PAQUETS.items()},
        "reference": "coremltools MLModel.predict CPU_ONLY",
        "texte_entree": "input_ids seul",
    }

    references = {"phrase": {"image": {}, "texte": {}}, "lot32": {"image": {}, "texte": {}}}
    for cle_img in ("image_fp16", "image_fp32"):
        b, n = inferer_image(PAQUETS[cle_img], phrase_pixels)
        ecrire_bin(DOSSIER / f"ref-phrase-{cle_img}-brut.bin", b)
        ecrire_bin(DOSSIER / f"ref-phrase-{cle_img}-norm.bin", n)
        references["phrase"]["image"][cle_img] = {"dimension": 768}
        bruts = []
        norms = []
        for i in range(lot_pixels.shape[0]):
            bi, ni = inferer_image(PAQUETS[cle_img], lot_pixels[i])
            bruts.append(bi)
            norms.append(ni)
        bruts = np.stack(bruts)
        norms = np.stack(norms)
        ecrire_bin(DOSSIER / f"ref-lot32-{cle_img}-brut.bin", bruts)
        ecrire_bin(DOSSIER / f"ref-lot32-{cle_img}-norm.bin", norms)
        references["lot32"]["image"][cle_img] = {"n": 32, "dimension": 768}

    for cle_txt in ("texte_fp16", "texte_fp32"):
        b, n = inferer_texte(PAQUETS[cle_txt], phrase_ids)
        ecrire_bin(DOSSIER / f"ref-phrase-{cle_txt}-brut.bin", b)
        ecrire_bin(DOSSIER / f"ref-phrase-{cle_txt}-norm.bin", n)
        references["phrase"]["texte"][cle_txt] = {"dimension": 768}
        bruts = []
        norms = []
        for i in range(lot_ids.shape[0]):
            bi, ni = inferer_texte(PAQUETS[cle_txt], lot_ids[i])
            bruts.append(bi)
            norms.append(ni)
        bruts = np.stack(bruts)
        norms = np.stack(norms)
        ecrire_bin(DOSSIER / f"ref-lot32-{cle_txt}-brut.bin", bruts)
        ecrire_bin(DOSSIER / f"ref-lot32-{cle_txt}-norm.bin", norms)
        references["lot32"]["texte"][cle_txt] = {"n": 32, "dimension": 768}

    manifeste["references"] = references
    manifeste["combinaisons_candidats"] = [
        {"nom": "fp16_fp16", "image": "image_fp16", "texte": "texte_fp16"},
        {"nom": "fp32img_fp16txt", "image": "image_fp32", "texte": "texte_fp16"},
    ]
    (DOSSIER / "manifeste.json").write_text(json.dumps(manifeste, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({"sortie": str(DOSSIER), "ok": True}, indent=2))


if __name__ == "__main__":
    main()