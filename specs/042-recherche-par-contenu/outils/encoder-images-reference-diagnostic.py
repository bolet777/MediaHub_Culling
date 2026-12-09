#!/usr/bin/env python3
"""Référence Python (POC) pour le diagnostic bibliothèque réelle — slice 042 T046.

Prétraitement : SiglipImageProcessor (transformers, checkpoint mSigLIP étape 1, même chaîne que le POC).
Encodeur image : Core ML `image-fp16` sous MEDIAHUB_SEMANTIC_MODEL_ROOT.
Encodeur texte : Core ML du manifeste texte du même paquet + tokenizer du dossier `tokenizer/`.

Entrée (fichier JSON, `--input`) :
  { "images": [{"rel": "...", "abs": "..."}], "queries": ["chien", ...] }

Sortie (stdout JSON) :
  { "image_embeddings": { "rel": "<base64 float32 dim>" },
    "query_rankings": { "query": ["rel1", ...] },
    "dependencies": { ... } }

Variables d'environnement :
  MEDIAHUB_SEMANTIC_MODEL_ROOT (obligatoire) — paquet importé (.mlmodelc image + texte + tokenizer).
  MEDIAHUB_POC_ETAPE1 (optionnel) — racine étape 1 avec `modeles/msiglip` pour le processeur (défaut POC local).
  MEDIAHUB_POC_PYTHON (optionnel) — interpréteur Python avec coremltools (défaut venv étape 2 du POC).
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import sys
from pathlib import Path

import numpy as np

DEFAULT_POC_ETAPE1 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1")
DEFAULT_POC_PYTHON = Path(
    "/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2/venv/bin/python"
)


def normaliser(v: np.ndarray) -> np.ndarray:
    x = v.astype(np.float64).reshape(-1)
    n = max(np.linalg.norm(x), 1e-12)
    return (x / n).astype(np.float32)


def image_processor_root() -> Path:
    custom = os.environ.get("MEDIAHUB_POC_ETAPE1", "").strip()
    return Path(custom) if custom else DEFAULT_POC_ETAPE1


def package_root() -> Path:
    raw = os.environ.get("MEDIAHUB_SEMANTIC_MODEL_ROOT", "").strip()
    if not raw:
        raise SystemExit("MEDIAHUB_SEMANTIC_MODEL_ROOT absent")
    return Path(raw)


POC_ETAPE2 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2")


def resolve_image_model(root: Path) -> Path:
    # coremltools Python ne charge pas un .mlmodelc compilé : on utilise le .mlpackage du POC
    # (mêmes poids que le paquet importé). Surcharge : MEDIAHUB_POC_IMAGE_MLPACKAGE.
    custom = os.environ.get("MEDIAHUB_POC_IMAGE_MLPACKAGE", "").strip()
    for candidate in ([Path(custom)] if custom else []) + [POC_ETAPE2 / "controle-image" / "image-fp16.mlpackage"]:
        if candidate.exists():
            return candidate
    for candidate in (root / "image-fp16.mlmodelc", root / "compile" / "image-fp16.mlmodelc"):
        if candidate.exists():
            return candidate
    raise SystemExit(f"image-fp16.mlmodelc introuvable sous {root}")


def load_text_manifest(root: Path) -> dict:
    path = root / "msiglip-text-fp16-bundle-manifest.json"
    if not path.is_file():
        raise SystemExit("manifeste texte absent dans le paquet")
    return json.loads(path.read_text())


def encode_images(paths_abs: list[Path], model_path: Path) -> np.ndarray:
    from PIL import Image, ImageOps
    from transformers import SiglipImageProcessor
    import coremltools as ct

    proc = SiglipImageProcessor.from_pretrained(
        image_processor_root() / "modeles" / "msiglip",
        local_files_only=True,
        use_fast=False,
    )
    model = ct.models.MLModel(str(model_path))
    embs: list[np.ndarray] = []
    for path in paths_abs:
        with Image.open(path) as photo:
            photo = ImageOps.exif_transpose(photo)
            px = proc(images=[photo.convert("RGB")], return_tensors="np")["pixel_values"][0]
        out = model.predict({"pixel_values": np.ascontiguousarray(px.astype(np.float32)[None, ...])})
        vec = np.array(out["embedding"], dtype=np.float32).reshape(-1)
        embs.append(normaliser(vec))
    return np.stack(embs, axis=0)


def encode_text_queries(queries: list[str], root: Path, manifest: dict) -> np.ndarray:
    from tokenizers import Tokenizer
    import coremltools as ct

    tok_dir = root / "tokenizer"
    tokenizer = Tokenizer.from_file(str(tok_dir / "tokenizer.json"))
    model_rel = manifest["compiledModelRelativePath"]
    model_path = root / model_rel
    custom_text = os.environ.get("MEDIAHUB_POC_TEXT_MLPACKAGE", "").strip()
    for candidate in ([Path(custom_text)] if custom_text else []) + [POC_ETAPE2 / "controle-texte" / "texte-fp16.mlpackage"]:
        if candidate.exists():
            model_path = candidate
            break
    model = ct.models.MLModel(str(model_path))
    max_tokens = int(manifest["maxTokens"])
    pad_id = int(manifest["padTokenID"])
    input_name = manifest["inputFeatureName"]
    output_name = manifest["outputFeatureName"]

    embs: list[np.ndarray] = []
    for text in queries:
        encoded = tokenizer.encode(text)
        ids = encoded.ids[:max_tokens]
        if len(ids) < max_tokens:
            ids = ids + [pad_id] * (max_tokens - len(ids))
        arr = np.array(ids, dtype=np.int32).reshape(1, max_tokens)
        out = model.predict({input_name: arr})
        raw = np.array(out[output_name], dtype=np.float32).reshape(-1)
        embs.append(normaliser(raw))
    return np.stack(embs, axis=0)


def rank_queries(query_embs: np.ndarray, image_embs: np.ndarray, rels: list[str], k: int = 10) -> dict:
    rankings: dict[str, list[str]] = {}
    for i, q in enumerate(query_embs):
        scores = image_embs @ q.astype(np.float32)
        order = np.argsort(-scores)[:k]
        rankings_key = str(i)
        rankings[rankings_key] = [rels[j] for j in order]
    return rankings


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True, help="JSON entrée")
    args = parser.parse_args()
    payload = json.loads(Path(args.input).read_text())
    images = payload.get("images", [])
    queries = payload.get("queries", [])
    rels = [str(item["rel"]) for item in images]
    paths = [Path(str(item["abs"])) for item in images]

    root = package_root()
    image_model = resolve_image_model(root)
    manifest = load_text_manifest(root)

    os.environ.setdefault("HF_HUB_OFFLINE", "1")
    os.environ.setdefault("TRANSFORMERS_OFFLINE", "1")

    image_embs = encode_images(paths, image_model)
    out_emb: dict[str, str] = {}
    for rel, vec in zip(rels, image_embs, strict=True):
        out_emb[rel] = base64.b64encode(vec.astype(np.float32).tobytes()).decode("ascii")

    query_rankings_rel: dict[str, list[str]] = {}
    if queries:
        text_embs = encode_text_queries(queries, root, manifest)
        order_map = rank_queries(text_embs, image_embs, rels, k=10)
        for idx, q in enumerate(queries):
            query_rankings_rel[q] = order_map[str(idx)]

    deps = {
        "processor": f"transformers SiglipImageProcessor @ {image_processor_root() / 'modeles' / 'msiglip'}",
        "image_model": str(image_model),
        "text_manifest": str(root / "msiglip-text-fp16-bundle-manifest.json"),
        "python": sys.executable,
        "packages": "PIL, numpy, transformers, coremltools, tokenizers",
        "poc_python_hint": str(DEFAULT_POC_PYTHON),
    }
    print(
        json.dumps(
            {"image_embeddings": out_emb, "query_rankings": query_rankings_rel, "dependencies": deps},
            ensure_ascii=False,
        )
    )


if __name__ == "__main__":
    main()