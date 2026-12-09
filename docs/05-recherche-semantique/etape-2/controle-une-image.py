#!/usr/bin/env python3
"""Une image publique, encodeur d'image mSigLIP seulement.

Ne convertit pas le texte et ne parcourt pas le corpus. Le seuil 0,99
s'applique à ce seul exemple : il ne valide pas la conversion.
"""

from __future__ import annotations

import hashlib
import json
import os
import socket
import subprocess
import time
from pathlib import Path

import numpy as np

ETAPE1 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1")
SORTIE = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2/controle-image")
REVISION = "8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6"
SHA256_POIDS = "00df88d823790b34a4d2d0047803ffabd47497ae724fd6659b1533dd793255be"
IMAGE_ID = "000411001ff7dd4f"
SEUIL = 0.99


def phase(nom: str) -> float:
    print(f"\n=== {nom} ===", flush=True)
    return time.perf_counter()


def bloquer_reseau() -> None:
    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    os.environ["HF_DATASETS_OFFLINE"] = "1"
    os.environ["HF_HUB_DISABLE_TELEMETRY"] = "1"
    reel = socket.socket.connect

    def connect(self, address):
        if isinstance(address, tuple) and address and isinstance(address[0], str):
            raise RuntimeError(f"connexion refusée : {address}")
        return reel(self, address)

    socket.socket.connect = connect
    socket.create_connection = lambda *_a, **_k: (_ for _ in ()).throw(RuntimeError("connexion refusée"))


def empreinte(chemin: Path) -> str:
    hachage = hashlib.sha256()
    with chemin.open("rb") as fichier:
        for morceau in iter(lambda: fichier.read(1024 * 1024), b""):
            hachage.update(morceau)
    return hachage.hexdigest()


def normaliser(vecteur: np.ndarray) -> np.ndarray:
    valeurs = vecteur.astype(np.float64).reshape(-1)
    return (valeurs / max(float(np.linalg.norm(valeurs)), 1e-12)).astype(np.float32)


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
        "seuil_tenu": bool(cos >= SEUIL and gauche.shape == droite.shape and np.isfinite(droite).all()),
    }


def main() -> None:
    bloquer_reseau()
    SORTIE.mkdir(parents=True, exist_ok=True)
    debut = phase("PREPARATION")
    import torch
    from PIL import Image
    from torch import nn
    from transformers import AutoModel, SiglipImageProcessor

    dossier = ETAPE1 / "modeles" / "msiglip"
    poids = dossier / "model.safetensors"
    revision = (dossier / ".cache/huggingface/download/model.safetensors.metadata").read_text().splitlines()[0].strip()
    sha = empreinte(poids)
    if revision != REVISION or sha != SHA256_POIDS:
        raise SystemExit(f"poids inattendus revision={revision} sha={sha}")
    if hasattr(torch.backends, "mha"):
        torch.backends.mha.set_fastpath_enabled(False)
    # Le tokenizer tire SentencePiece, incompatible avec le Protobuf de
    # coremltools. Cette image n'utilise que le processeur d'image officiel.
    processeur = SiglipImageProcessor.from_pretrained(dossier, local_files_only=True, use_fast=False)
    if int(processeur.resample) != 3:
        raise SystemExit(f"interpolation {processeur.resample}, bicubique attendu")
    modele = AutoModel.from_pretrained(
        dossier, local_files_only=True, torch_dtype=torch.float32, attn_implementation="eager"
    ).eval()
    if modele.config.model_type != "siglip" or int(modele.config.text_config.vocab_size) != 250000:
        raise SystemExit("ce n'est pas mSigLIP")
    chemin = ETAPE1 / "corpus" / "images" / f"{IMAGE_ID}.jpg"
    with Image.open(chemin) as photo:
        image = photo.convert("RGB")
        taille_jpeg = photo.size
    pixels = processeur(images=[image], return_tensors="pt")["pixel_values"]
    if tuple(pixels.shape) != (1, 3, 256, 256):
        raise SystemExit(f"forme {tuple(pixels.shape)}")
    with torch.inference_mode():
        brut_torch = modele.get_image_features(pixel_values=pixels).float().cpu().numpy().reshape(-1)
    norme_torch = normaliser(brut_torch)
    print(
        f"préparation {time.perf_counter() - debut:.1f} s, image {IMAGE_ID} {taille_jpeg}, "
        f"tenseur {tuple(pixels.shape)}",
        flush=True,
    )

    class Encodeur(nn.Module):
        def __init__(self, vision):
            super().__init__()
            self.vision = vision

        def forward(self, pixel_values):
            return self.vision(pixel_values, interpolate_pos_encoding=False).pooler_output

    enveloppe = Encodeur(modele.vision_model).eval()
    exemple = pixels.contiguous()
    with torch.inference_mode():
        controle = enveloppe(exemple).float().cpu().numpy().reshape(-1)
    ecart_enveloppe = float(np.max(np.abs(controle - brut_torch)))
    if ecart_enveloppe > 1e-5:
        raise SystemExit(f"l'enveloppe ne reproduit pas get_image_features : {ecart_enveloppe}")

    debut = phase("CONVERSION")
    import coremltools as ct

    with torch.inference_mode():
        trace = torch.jit.trace(enveloppe, exemple, strict=False, check_trace=False)
    try:
        converti = ct.convert(
            trace,
            source="pytorch",
            convert_to="mlprogram",
            compute_precision=ct.precision.FLOAT16,
            minimum_deployment_target=ct.target.macOS14,
            skip_model_load=True,
            inputs=[ct.TensorType(name="pixel_values", shape=(1, 3, 256, 256), dtype=np.float32)],
            outputs=[ct.TensorType(name="embedding")],
        )
    except Exception as erreur:
        journal = SORTIE / "conversion-echec.log"
        journal.write_text(f"{type(erreur).__name__}: {erreur}\n", encoding="utf-8")
        print(f"échec de conversion : {type(erreur).__name__}: {erreur}", flush=True)
        print("nouvel essai avec le journal des opérations", flush=True)
        try:
            ct.convert(
                trace,
                source="pytorch",
                convert_to="mlprogram",
                compute_precision=ct.precision.FLOAT16,
                minimum_deployment_target=ct.target.macOS14,
                skip_model_load=True,
                debug=True,
                inputs=[ct.TensorType(name="pixel_values", shape=(1, 3, 256, 256), dtype=np.float32)],
                outputs=[ct.TensorType(name="embedding")],
            )
        except Exception as detail:
            with journal.open("a", encoding="utf-8") as fichier:
                fichier.write(f"\nDEBUG {type(detail).__name__}: {detail}\n")
            print(f"opération ou erreur : {detail}", flush=True)
        raise SystemExit(1)
    paquet = SORTIE / "image-fp16.mlpackage"
    converti.save(str(paquet))
    print(f"conversion {time.perf_counter() - debut:.1f} s, paquet {paquet}", flush=True)

    debut = phase("COMPILATION")
    compile_dir = SORTIE / "compile"
    compile_dir.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["xcrun", "coremlcompiler", "compile", str(paquet), str(compile_dir)],
        check=True,
    )
    compile_path = compile_dir / "image-fp16.mlmodelc"
    print(f"compilation {time.perf_counter() - debut:.1f} s, {compile_path}", flush=True)

    debut = phase("INFERENCE")
    try:
        charge = ct.models.MLModel(str(compile_path), compute_units=ct.ComputeUnit.CPU_ONLY)
        source_inference = str(compile_path)
    except Exception as erreur_compile:
        print(f"le mlmodelc n'est pas rechargé par coremltools 9.0 : {erreur_compile}", flush=True)
        charge = ct.models.MLModel(str(paquet), compute_units=ct.ComputeUnit.CPU_ONLY)
        source_inference = str(paquet)
    entree = np.ascontiguousarray(pixels.numpy().astype(np.float32))
    sortie = charge.predict({"pixel_values": entree})
    brut_coreml = np.array(sortie["embedding"], dtype=np.float32).reshape(-1)
    print(
        f"inférence {time.perf_counter() - debut:.1f} s, unités demandées CPU_ONLY, source {source_inference}",
        flush=True,
    )

    debut = phase("COMPARAISON")
    norme_coreml = normaliser(brut_coreml)
    rapport = {
        "image_id": IMAGE_ID,
        "chemin": str(chemin),
        "revision": revision,
        "sha256_poids": sha,
        "processeur": type(processeur).__name__,
        "interpolation": "bicubique",
        "tenseur": list(entree.shape),
        "ecart_enveloppe_max": ecart_enveloppe,
        "unites_demandees": "cpuOnly",
        "source_inference": source_inference,
        "precision_conversion": "float16",
        "quantification_supplementaire": False,
        "avant_normalisation": mesures(brut_torch, brut_coreml),
        "apres_normalisation": mesures(norme_torch, norme_coreml),
        "norme_l2_torch": float(np.linalg.norm(brut_torch.astype(np.float64))),
        "norme_l2_coreml": float(np.linalg.norm(brut_coreml.astype(np.float64))),
        "norme_apres_torch": float(np.linalg.norm(norme_torch.astype(np.float64))),
        "norme_apres_coreml": float(np.linalg.norm(norme_coreml.astype(np.float64))),
        "porte": "ce seul exemple ne valide pas la conversion",
        "duree_comparaison_s": time.perf_counter() - debut,
    }
    stockes = np.load(ETAPE1 / "vecteurs" / "msiglip" / "images.npy", mmap_mode="r")
    ids = json.loads((ETAPE1 / "corpus" / "ids.json").read_text())
    rapport["cosinus_torch_avec_vecteur_etape1"] = float(
        np.dot(norme_torch, stockes[ids.index(IMAGE_ID)].astype(np.float64))
    )
    destination = Path("/Volumes/Photos/_DevTools/MediaHub_Culling/docs/05-recherche-semantique/etape-2/controle-une-image.json")
    destination.write_text(json.dumps(rapport, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(rapport, indent=2), flush=True)


if __name__ == "__main__":
    main()
