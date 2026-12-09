#!/usr/bin/env python3
"""Ajoute msiglip-text-fp16-bundle-manifest.json à un paquet qui contient déjà l’image.

Ne modifie jamais le manifeste d’image (contrôle SHA-256 avant/après).
Utiliser seulement sur une COPIE du paquet.
"""

from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import socket
import sys
from pathlib import Path

import numpy as np

RACINE = Path("/Volumes/Photos/_DevTools/MediaHub_Culling")
ETAPE1 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1")
ETAPE2 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2")
IMAGE_MANIFEST = "msiglip-image-fp16-bundle-manifest.json"
TEXT_MANIFEST = "msiglip-text-fp16-bundle-manifest.json"
LONGUEUR = 64
DIMENSION = 768
MIN_COSINE = 0.99
# Espace image actif après la slice 043. Le manifeste d’image reste celui de la 041.
PAIRED_IMAGE_V2_ID = "msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768"
SELF_CHECK_PHRASES = (
    "Ça, c'est l'été ; non ?",
    "Une personne près d'un canoë rouge",
    "Hello, world!",
)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        while chunk := handle.read(1_048_576):
            digest.update(chunk)
    return digest.hexdigest()


def bloc_reseau() -> None:
    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    reel = socket.socket.connect

    def connect(self, address):
        if isinstance(address, tuple) and address and isinstance(address[0], str):
            raise RuntimeError(f"connexion refusée : {address}")
        return reel(self, address)

    socket.socket.connect = connect


def charger_evaluer():
    spec = importlib.util.spec_from_file_location(
        "evaluer_etape1", RACINE / "docs/05-recherche-semantique/etape-1/evaluer.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def ids_pour_phrase(processeur, strategie: dict, texte: str) -> np.ndarray:
    evaluer = charger_evaluer()
    entrees = evaluer.preparer_identifiants(
        processeur, [texte], strategie["eos_collant"], strategie["minuscules_avant"]
    )
    return entrees["input_ids"].numpy().astype(np.int32).reshape(LONGUEUR)


def modele_inference_source(racine: Path, rel_compiled: str) -> Path:
    """Core ML Python charge un .mlpackage ; le paquet livré contient le .mlmodelc compilé."""
    for rel in (
        "texte-fp16.mlpackage",
        "text/texte-fp16.mlpackage",
        "text-fp16.mlpackage",
    ):
        candidate = racine / rel
        if candidate.exists():
            return candidate
    poc = ETAPE2 / "controle-texte" / "texte-fp16.mlpackage"
    if poc.is_dir():
        return poc
    raise RuntimeError(
        "aucun texte-fp16.mlpackage pour l’inférence de référence ; "
        "placer une copie du paquet POC étape 2 ou compiler depuis le même artefact que le .mlmodelc"
    )


def infer_cm(venv_python: Path, modele_path: Path, ids: np.ndarray) -> tuple[np.ndarray, str, str]:
    import subprocess
    import tempfile

    code = """
import json, sys, numpy as np, coremltools as ct
ids = np.load(sys.argv[1])
modele = ct.models.MLModel(sys.argv[2], compute_units=ct.ComputeUnit.CPU_ONLY)
entree = np.ascontiguousarray(ids.reshape(1, 64).astype(np.int32))
sortie = modele.predict({"input_ids": entree})
keys = list(sortie.keys())
if "embedding_normalise" in sortie:
    norm = np.array(sortie["embedding_normalise"], dtype=np.float32).reshape(-1)
    out_name = "embedding_normalise"
elif "embedding" in sortie:
    raw = np.array(sortie["embedding"], dtype=np.float32).reshape(-1)
    norm = raw / max(float(np.linalg.norm(raw)), 1e-12)
    out_name = "embedding"
else:
    raise RuntimeError(f"sortie inattendue: {keys}")
norm.tofile(sys.argv[3])
print(json.dumps({"input": "input_ids", "output": out_name, "dim": int(norm.shape[0])}))
"""
    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        np.save(tmp_path / "ids.npy", ids)
        norm_path = tmp_path / "norm.bin"
        proc = subprocess.run(
            [str(venv_python), "-c", code, str(tmp_path / "ids.npy"), str(modele_path), str(norm_path)],
            check=True,
            capture_output=True,
            text=True,
        )
        meta = json.loads(proc.stdout.strip())
        norm = np.fromfile(norm_path, dtype=np.float32)
        if meta["dim"] != DIMENSION:
            raise RuntimeError(f"dimension {meta['dim']} ≠ {DIMENSION}")
        return norm, meta["input"], meta["output"]


def lister_fichiers_mlmodelc(racine: Path, rel_compiled: str) -> list[tuple[str, str]]:
    compiled = racine / rel_compiled
    if not compiled.is_dir():
        raise RuntimeError(f"dossier .mlmodelc absent : {rel_compiled}")
    artefacts: list[tuple[str, str]] = []
    for path in sorted(compiled.rglob("*")):
        if path.is_file():
            rel = path.relative_to(racine).as_posix()
            artefacts.append((rel, sha256_file(path)))
    if not artefacts:
        raise RuntimeError(f"arbre .mlmodelc vide : {rel_compiled}")
    return artefacts


def localiser_texte(racine: Path) -> tuple[Path, str]:
    candidats = [
        "text/text-fp16.mlmodelc",
        "text-fp16.mlmodelc",
        "texte-fp16.mlmodelc",
        "text/msiglip-text-fp16.mlmodelc",
        "text/texte-fp16.mlmodelc",
    ]
    for rel in candidats:
        if (racine / rel).is_dir():
            return racine / rel, rel
    raise RuntimeError(
        "modèle de texte compilé introuvable ; attendu l’un de : "
        + ", ".join(candidats)
        + " (compiler la tour texte FP16 du POC étape 2 avec sortie embedding_normalise)"
    )


def localiser_tokenizer(racine: Path) -> list[tuple[str, str]]:
    """Artefacts tokenizer sous `tokenizer/` uniquement (jamais à la racine du paquet)."""
    tok_dir = racine / "tokenizer"
    tok_json = tok_dir / "tokenizer.json"
    tok_cfg = tok_dir / "tokenizer_config.json"
    if not tok_json.is_file():
        etape1_json = ETAPE1 / "modeles/msiglip/tokenizer.json"
        raise RuntimeError(
            "tokenizer/tokenizer.json absent ; "
            f"copier {etape1_json} vers tokenizer/tokenizer.json dans le paquet (pas à la racine)"
        )
    if not tok_cfg.is_file():
        etape1_cfg = ETAPE1 / "modeles/msiglip/tokenizer_config.json"
        if not etape1_cfg.is_file():
            raise RuntimeError("tokenizer/tokenizer_config.json absent du paquet et du dépôt étape-1")
        import shutil

        shutil.copy2(etape1_cfg, tok_cfg)
        print(f"ajouté {tok_cfg} depuis le dépôt étape-1", file=sys.stderr)
    return [
        ("tokenizer/tokenizer.json", sha256_file(tok_json)),
        ("tokenizer/tokenizer_config.json", sha256_file(tok_cfg)),
    ]


def charger_strategie() -> dict:
    path = ETAPE1 / "vecteurs" / "msiglip" / "textes-fr.strategie.json"
    if not path.is_file():
        raise RuntimeError(f"stratégie de tokenisation introuvable : {path}")
    return json.loads(path.read_text(encoding="utf-8"))


def ids_via_venv(venv_python: Path, strategie: dict, texte: str) -> np.ndarray:
    import subprocess
    import tempfile

    code = """
import json, sys, numpy as np, torch, importlib.util
from pathlib import Path
RACINE, ETAPE1, texte = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
strategie = json.loads(sys.argv[4])
spec = importlib.util.spec_from_file_location(
    "evaluer_etape1", RACINE / "docs/05-recherche-semantique/etape-1/evaluer.py"
)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
_, processeur = mod.charger_modele(ETAPE1 / "modeles" / "msiglip", torch.device("cpu"))
entrees = mod.preparer_identifiants(
    processeur, [texte], strategie["eos_collant"], strategie["minuscules_avant"]
)
ids = entrees["input_ids"].numpy().astype(np.int32).reshape(64)
np.save(sys.argv[5], ids)
"""
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / "ids.npy"
        subprocess.run(
            [
                str(venv_python),
                "-c",
                code,
                str(RACINE),
                str(ETAPE1),
                texte,
                json.dumps(strategie),
                str(out),
            ],
            check=True,
        )
        return np.load(out)


def main() -> int:
    if len(sys.argv) != 2:
        print(f"usage: {sys.argv[0]} /chemin/du/paquet", file=sys.stderr)
        return 2
    racine = Path(sys.argv[1]).resolve()
    if "_poc-recherche-semantique" in str(racine):
        print("refus : cet outil n’écrit pas sur le paquet POC d’origine", file=sys.stderr)
        return 2
    if not racine.is_dir():
        print("dossier paquet introuvable", file=sys.stderr)
        return 2

    image_manifest_path = racine / IMAGE_MANIFEST
    if not image_manifest_path.is_file():
        print(f"manifeste d’image manquant : {IMAGE_MANIFEST}", file=sys.stderr)
        return 1
    image_hash_before = sha256_file(image_manifest_path)
    image_manifest = json.loads(image_manifest_path.read_text(encoding="utf-8"))
    vs = image_manifest.get("vectorSpace") or {}
    required = ("id", "modelRevision", "dimension", "normalization")
    for key in required:
        if key not in vs:
            print(f"manifeste d’image : vectorSpace.{key} absent", file=sys.stderr)
            return 1
    if vs.get("weightPrecision") != "fp16":
        print("manifeste d’image : weightPrecision doit être fp16", file=sys.stderr)
        return 1

    _, rel_compiled = localiser_texte(racine)
    tokenizer_artefacts = localiser_tokenizer(racine)
    tokenizer_hash = next(d for rel, d in tokenizer_artefacts if rel.endswith("tokenizer.json"))

    venv1 = ETAPE1 / "venv" / "bin" / "python"
    venv2 = ETAPE2 / "venv" / "bin" / "python"
    if not venv1.exists():
        print("venv étape 1 requis pour la tokenisation de référence", file=sys.stderr)
        return 1
    if not venv2.exists():
        print("venv étape 2 requis pour l’inférence de référence Core ML texte", file=sys.stderr)
        return 1

    bloc_reseau()
    strategie = charger_strategie()

    modele_coreml = racine / rel_compiled
    if not any(modele_coreml.iterdir()):
        print(f"modèle compilé vide : {rel_compiled}", file=sys.stderr)
        return 1
    inference_source = modele_inference_source(racine, rel_compiled)

    sample_ids = ids_via_venv(venv1, strategie, SELF_CHECK_PHRASES[0])
    _, input_name, output_name = infer_cm(venv2, inference_source, sample_ids)

    self_check = []
    for phrase in SELF_CHECK_PHRASES:
        ids = ids_via_venv(venv1, strategie, phrase)
        norm, _, _ = infer_cm(venv2, inference_source, ids)
        self_check.append(
            {
                "text": phrase,
                "expectedEmbedding": [float(x) for x in norm.tolist()],
                "minCosine": MIN_COSINE,
            }
        )

    artefacts = lister_fichiers_mlmodelc(racine, rel_compiled)
    manifest = {
        "manifestVersion": 1,
        "pairedImageVectorSpaceID": PAIRED_IMAGE_V2_ID,
        "modelRevision": vs["modelRevision"],
        "dimension": vs["dimension"],
        "normalization": vs["normalization"],
        "weightPrecision": "fp16",
        "tokenizerRevision": f"sha256:{tokenizer_hash}",
        "maxTokens": LONGUEUR,
        "padTokenID": 1,
        "eosTokenID": 1,
        "compiledModelRelativePath": rel_compiled,
        "inputFeatureName": input_name,
        "outputFeatureName": output_name,
        "tokenizerArtifacts": [
            {"relativePath": rel, "sha256": digest, "role": role}
            for rel, digest in tokenizer_artefacts
            for role in (
                ["tokenizer-json"] if rel.endswith("tokenizer.json") else ["tokenizer-config"]
            )
        ],
        "artifacts": [{"relativePath": rel, "sha256": digest} for rel, digest in artefacts],
        "selfCheck": self_check,
    }

    sortie = racine / TEXT_MANIFEST
    sortie.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    image_hash_after = sha256_file(image_manifest_path)
    if image_hash_before != image_hash_after:
        print("ERREUR : le manifeste d’image a changé — opération annulée côté intégrité", file=sys.stderr)
        sortie.unlink(missing_ok=True)
        return 1

    print(
        json.dumps(
            {
                "paquet": str(racine),
                "text_manifest": TEXT_MANIFEST,
                "image_manifest_sha256": image_hash_after,
                "pairedImageVectorSpaceID": PAIRED_IMAGE_V2_ID,
                "phrases_controle": len(self_check),
                "artefacts_texte": len(artefacts),
            },
            indent=2,
            ensure_ascii=False,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())