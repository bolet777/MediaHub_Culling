#!/usr/bin/env python3
"""Références prétraitement image + fixtures synthétiques — Python étape 1."""

from __future__ import annotations

import json
import os
import struct
import subprocess
from pathlib import Path

import numpy as np

RACINE = Path("/Volumes/Photos/_DevTools/MediaHub_Culling")
ETAPE1 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1")
ETAPE2 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2")
ETAPE3 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3")
SORTIE = ETAPE3 / "donnees-image"
VENV1 = ETAPE1 / "venv" / "bin" / "python"
VENV2 = ETAPE2 / "venv" / "bin" / "python"


def pixels_officiels(chemins: list[Path]) -> np.ndarray:
    from PIL import Image
    from transformers import SiglipImageProcessor

    proc = SiglipImageProcessor.from_pretrained(
        ETAPE1 / "modeles" / "msiglip", local_files_only=True, use_fast=False
    )
    lots = []
    for chemin in chemins:
        with Image.open(chemin) as photo:
            lot = proc(images=[photo.convert("RGB")], return_tensors="np")["pixel_values"][0]
        lots.append(lot.astype(np.float32))
    return np.stack(lots, axis=0)


def infer_emb_fp16(pixels: np.ndarray) -> np.ndarray:
    code = """
import sys, numpy as np, coremltools as ct
px = np.fromfile(sys.argv[1], dtype=np.float32).reshape(1, 3, 256, 256)
m = ct.models.MLModel(sys.argv[2], compute_units=ct.ComputeUnit.CPU_ONLY)
o = m.predict({"pixel_values": np.ascontiguousarray(px)})
e = np.array(o["embedding"], dtype=np.float32).reshape(-1)
e.tofile(sys.argv[3])
"""
    tmp = SORTIE / "_px.bin"
    pixels.astype(np.float32).tofile(tmp)
    out = SORTIE / "_emb.bin"
    subprocess.run(
        [str(VENV2), "-c", code, str(tmp), str(ETAPE2 / "controle-image" / "image-fp16.mlpackage"), str(out)],
        check=True,
    )
    return np.fromfile(out, dtype=np.float32)


def ecrire_fixture(nom: str, chemin: Path, chemins_ref: list[Path]) -> None:
    px = pixels_officiels(chemins_ref)
    px.tofile(SORTIE / f"ref-fixture-{nom}-pixel_values.bin")
    emb = infer_emb_fp16(px[0])
    emb.tofile(SORTIE / f"ref-fixture-{nom}-embedding_fp16.bin")


def main() -> None:
    os.environ["HF_HUB_OFFLINE"] = "1"
    SORTIE.mkdir(parents=True, exist_ok=True)
    fixtures_dir = SORTIE / "fixtures"
    fixtures_dir.mkdir(exist_ok=True)

    from PIL import Image

    # Paysage type corpus
    paysage = fixtures_dir / "paysage_640x480.jpg"
    Image.new("RGB", (640, 480), (40, 120, 200)).save(paysage, quality=95)
    # Portrait
    portrait = fixtures_dir / "portrait_200x400.jpg"
    Image.new("RGB", (200, 400), (200, 80, 40)).save(portrait, quality=95)
    # Transparence (aplatie en RGB par convert)
    rgba = fixtures_dir / "alpha_png.png"
    im = Image.new("RGBA", (300, 300), (0, 0, 0, 0))
    for x in range(300):
        for y in range(300):
            im.putpixel((x, y), (255, 0, 0, 128) if x < 150 else (0, 255, 0, 255))
    im.save(rgba)
    # EXIF orientation 6 (90° CW) — JPEG minimal
    exif_path = fixtures_dir / "exif_orient6.jpg"
    base = Image.new("RGB", (320, 160), (255, 255, 0))
    try:
        import piexif

        exif = piexif.dump({"0th": {piexif.ImageIFD.Orientation: 6}})
        base.save(exif_path, quality=95, exif=exif)
    except ImportError:
        base.save(exif_path, quality=95)
    # Profil ICC sRGB embarqué (si dispo)
    icc_path = fixtures_dir / "icc_srgb.jpg"
    try:
        from PIL import ImageCms

        srgb = ImageCms.createProfile("sRGB")
        lab = Image.new("RGB", (128, 128), (100, 150, 50))
        ImageCms.profileToProfile(lab, srgb, srgb).save(icc_path, quality=95, icc_profile=ImageCms.ImageCmsProfile(srgb).tobytes())
    except Exception:
        Image.new("RGB", (128, 128), (100, 150, 50)).save(icc_path, quality=95)

    indices = json.loads((RACINE / "docs/05-recherche-semantique/etape-2/validation-32-images.json").read_text())[
        "indices"
    ]
    pixels_all = np.load(ETAPE2 / "fidelite-corpus" / "pixels.npy", mmap_mode="r")
    id_path = ETAPE1 / "corpus" / "ids.json"
    ids = json.loads(id_path.read_text())

    phrase_id = "000411001ff7dd4f"
    phrase_path = ETAPE1 / "corpus" / "images" / f"{phrase_id}.jpg"
    lot_paths = [ETAPE1 / "corpus" / "images" / f"{ids[i]}.jpg" for i in indices]

    phrase_px = pixels_all[0].astype(np.float32)
    lot_px = np.stack([pixels_all[i] for i in indices], axis=0).astype(np.float32)

    phrase_px.tofile(SORTIE / "ref-phrase-pixel_values.bin")
    lot_px.tofile(SORTIE / "ref-lot32-pixel_values.bin")

    emb_phrase = infer_emb_fp16(phrase_px)
    emb_phrase.tofile(SORTIE / "ref-phrase-embedding_fp16.bin")
    embs_lot = []
    for i in range(lot_px.shape[0]):
        embs_lot.append(infer_emb_fp16(lot_px[i]))
    np.stack(embs_lot).astype(np.float32).tofile(SORTIE / "ref-lot32-embedding_fp16.bin")

    for nom, path in [
        ("paysage", paysage),
        ("portrait", portrait),
        ("alpha_png", rgba),
        ("exif_orient6", exif_path),
        ("icc_srgb", icc_path),
    ]:
        ecrire_fixture(nom, path, [path])

    manifeste = {
        "phrase": {"id": phrase_id, "chemin": str(phrase_path)},
        "lot32": {"indices": indices, "chemins": [str(p) for p in lot_paths]},
        "fixtures": {
            "paysage": str(paysage),
            "portrait": str(portrait),
            "alpha_png": str(rgba),
            "exif_orient6": str(exif_path),
            "icc_srgb": str(icc_path),
            "note": "Synthétiques ; pas HEIC/DNG réels.",
        },
        "reference": "SiglipImageProcessor slow + PIL convert RGB",
        "corpus_ids": str(id_path),
        "pixels_cache": str(ETAPE2 / "fidelite-corpus" / "pixels.npy"),
        "embeddings_ref_fp16": str(ETAPE2 / "fidelite-corpus" / "embeddings" / "images_image_fp16.npy"),
    }
    (SORTIE / "manifeste.json").write_text(json.dumps(manifeste, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({"sortie": str(SORTIE)}, indent=2))


if __name__ == "__main__":
    main()