#!/usr/bin/env python3
"""Fidélité recherche corpus complet — mSigLIP Core ML vs référence étape 1."""

from __future__ import annotations

import importlib.util
import json
import os
import resource
import socket
import subprocess
import sys
import time
from pathlib import Path

import numpy as np

SCRIPT_DIR = Path(__file__).resolve().parent
RACINE = Path("/Volumes/Photos/_DevTools/MediaHub_Culling")
ETAPE1 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1")
ETAPE2 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2")
CACHE = ETAPE2 / "fidelite-corpus"
VENV1 = ETAPE1 / "venv" / "bin" / "python"
VENV2 = ETAPE2 / "venv" / "bin" / "python"

PAQUETS = {
    "image_fp16": ETAPE2 / "controle-image" / "image-fp16.mlpackage",
    "image_fp32": ETAPE2 / "controle-image" / "diagnostic-fp16-fp32" / "image-fp32-diag.mlpackage",
    "texte_fp16": ETAPE2 / "controle-texte" / "texte-fp16.mlpackage",
    "texte_fp32": ETAPE2 / "controle-texte" / "texte-fp32.mlpackage",
}

DEST_JSON = SCRIPT_DIR / "fidelite-corpus-msiglip.json"
DEST_MD = SCRIPT_DIR / "fidelite-corpus-msiglip-LISEZMOI.md"

# Critères figés avant les scores (étude + contrôles étape 2)
CRITERES = {
    "fige_avant_mesure": "2026-12-08",
    "cosinus_vecteurs_min_etude": 0.99,
    "recouvrement_top10_min_etude": 0.90,
    "seuil_ex_aequo_rappel": 1e-3,
    "classement": "cosinus décroissant, indice d'image croissant en cas d'égalité",
    "normalisation": "L2 float32 sur embedding brut (référence étape 1 déjà normalisée)",
    "bootstrap": {"rechantillonnages": 10_000, "graine": 20261208, "unite": "image appariée"},
    "unites_coreml": "CPU_ONLY",
    "masque": "input_ids seul à l'inférence (voir masque-attention-msiglip.md)",
}

VARIANTES = {
    "reference": ("ref", "ref"),
    "image_fp16_texte_fp16": ("image_fp16", "texte_fp16"),
    "image_fp32_texte_fp16": ("image_fp32", "texte_fp16"),
    "image_fp32_texte_fp32": ("image_fp32", "texte_fp32"),
}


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


def rss_octets() -> int:
    return int(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)


def taille_arbre(chemin: Path) -> int:
    if chemin.is_file():
        return chemin.stat().st_size
    return sum(taille_arbre(enfant) for enfant in chemin.rglob("*") if enfant.is_file())


def normaliser_lignes(vecteurs: np.ndarray) -> np.ndarray:
    valeurs = vecteurs.astype(np.float64, copy=False)
    normes = np.linalg.norm(valeurs, axis=1, keepdims=True)
    return (valeurs / np.maximum(normes, 1e-12)).astype(np.float32)


def premier_incomplet(chemin: Path, forme: tuple[int, int]) -> int:
    if not chemin.exists():
        return 0
    carte = np.load(chemin, mmap_mode="r+")
    if tuple(carte.shape) != forme:
        raise RuntimeError(f"{chemin} forme {carte.shape} attendue {forme}")
    normes = np.linalg.norm(carte, axis=1)
    trous = np.flatnonzero(normes < 0.5)
    return int(trous[0]) if trous.size else forme[0]


def ensure_texte_ids() -> None:
    for langue in ("fr", "en"):
        if not (CACHE / f"input_ids-{langue}.npy").exists():
            break
    else:
        return
    print("préparation input_ids corpus (venv étape 1)", flush=True)
    subprocess.run(
        [str(VENV1), str(SCRIPT_DIR / "preparer-corpus-texte.py"), "--sortie", str(CACHE)],
        check=True,
        env={**os.environ, "HF_HUB_OFFLINE": "1", "TRANSFORMERS_OFFLINE": "1"},
    )


def ensure_pixels(evaluer, ids: list[str]) -> np.ndarray:
    chemin = CACHE / "pixels.npy"
    if chemin.exists():
        pixels = np.load(chemin, mmap_mode="r")
        if pixels.shape == (len(ids), 3, 256, 256):
            return pixels
    from PIL import Image
    from transformers import SiglipImageProcessor

    dossier = ETAPE1 / "modeles" / "msiglip"
    processeur = SiglipImageProcessor.from_pretrained(dossier, local_files_only=True, use_fast=False)
    chemins = evaluer.chemins_images(ETAPE1, ids)
    pixels = np.lib.format.open_memmap(
        chemin, mode="w+", dtype=np.float32, shape=(len(ids), 3, 256, 256)
    )
    for indice, chemin_image in enumerate(chemins):
        with Image.open(chemin_image) as photo:
            lot = processeur(images=[photo.convert("RGB")], return_tensors="pt")["pixel_values"]
        pixels[indice] = lot.numpy().astype(np.float32)
        if indice % 200 == 0:
            print(f"  pixels {indice}/{len(ids)}", flush=True)
            pixels.flush()
    pixels.flush()
    return pixels


def encoder_images(cle: str, pixels: np.ndarray) -> tuple[np.ndarray, dict]:
    import coremltools as ct

    destination = CACHE / "embeddings" / f"images_{cle}.npy"
    destination.parent.mkdir(parents=True, exist_ok=True)
    forme = (pixels.shape[0], 768)
    debut = premier_incomplet(destination, forme)
    meta = {"paquet": str(PAQUETS[cle]), "unites": "CPU_ONLY"}
    if debut >= forme[0]:
        meta["reprise"] = "complet"
        return np.load(destination, mmap_mode="r"), meta

    modele = ct.models.MLModel(str(PAQUETS[cle]), compute_units=ct.ComputeUnit.CPU_ONLY)
    carte = np.lib.format.open_memmap(destination, mode="r+" if destination.exists() else "w+", dtype=np.float32, shape=forme)
    t0 = time.perf_counter()
    rss0 = rss_octets()
    non_finis = 0
    for indice in range(debut, forme[0]):
        entree = np.ascontiguousarray(pixels[indice : indice + 1].astype(np.float32))
        sortie = modele.predict({"pixel_values": entree})
        brut = np.array(sortie["embedding"], dtype=np.float32).reshape(-1)
        if not np.isfinite(brut).all():
            non_finis += 1
        carte[indice] = normaliser_lignes(brut.reshape(1, -1))[0]
        if indice % 100 == 0:
            carte.flush()
            print(f"  images_{cle} {indice}/{forme[0]}", flush=True)
    carte.flush()
    meta |= {
        "duree_inference_s": time.perf_counter() - t0,
        "repris_depuis": debut,
        "maxrss_octets": rss_octets(),
        "rss_debut_octets": rss0,
        "non_finis": non_finis,
        "n": forme[0],
    }
    return carte, meta


def encoder_textes(cle: str, langue: str) -> tuple[np.ndarray, dict]:
    import coremltools as ct

    ids = np.load(CACHE / f"input_ids-{langue}.npy", mmap_mode="r")
    destination = CACHE / "embeddings" / f"texte_{cle}_{langue}.npy"
    destination.parent.mkdir(parents=True, exist_ok=True)
    forme = (ids.shape[0], 768)
    debut = premier_incomplet(destination, forme)
    meta = {"paquet": str(PAQUETS[cle]), "unites": "CPU_ONLY", "langue": langue}
    if debut >= forme[0]:
        meta["reprise"] = "complet"
        return np.load(destination, mmap_mode="r"), meta

    modele = ct.models.MLModel(str(PAQUETS[cle]), compute_units=ct.ComputeUnit.CPU_ONLY)
    carte = np.lib.format.open_memmap(
        destination, mode="r+" if destination.exists() else "w+", dtype=np.float32, shape=forme
    )
    t0 = time.perf_counter()
    rss0 = rss_octets()
    non_finis = 0
    for indice in range(debut, forme[0]):
        entree = np.ascontiguousarray(ids[indice : indice + 1].astype(np.int32))
        sortie = modele.predict({"input_ids": entree})
        brut = np.array(sortie["embedding"], dtype=np.float32).reshape(-1)
        if not np.isfinite(brut).all():
            non_finis += 1
        carte[indice] = normaliser_lignes(brut.reshape(1, -1))[0]
        if indice % 500 == 0:
            carte.flush()
            print(f"  texte_{cle}_{langue} {indice}/{forme[0]}", flush=True)
    carte.flush()
    meta |= {
        "duree_inference_s": time.perf_counter() - t0,
        "repris_depuis": debut,
        "maxrss_octets": rss_octets(),
        "rss_debut_octets": rss0,
        "non_finis": non_finis,
        "n": forme[0],
    }
    return carte, meta


def top_k(textes: np.ndarray, images: np.ndarray, k: int = 10) -> np.ndarray:
    images64 = images.astype(np.float64, copy=False)
    sortie = np.empty((textes.shape[0], k), dtype=np.int32)
    for debut in range(0, textes.shape[0], 256):
        bloc = textes[debut : debut + 256].astype(np.float64, copy=False)
        scores = bloc @ images64.T
        sortie[debut : debut + bloc.shape[0]] = np.argsort(-scores, axis=1, kind="stable")[:, :k]
    return sortie


def recouvrement_top10(tops_ref: np.ndarray, tops_cand: np.ndarray) -> dict:
    parts = np.array(
        [len(set(a.tolist()) & set(b.tolist())) / 10 for a, b in zip(tops_ref, tops_cand)],
        dtype=np.float64,
    )
    return {
        "moyen": float(parts.mean()),
        "minimum": float(parts.min()),
        "sous_0_9": int(np.sum(parts < 0.9)),
        "incomplet": int(np.sum(parts < 1.0)),
    }


def bootstrap_ecart_rappel(
    rangs_ref: np.ndarray,
    rangs_var: np.ndarray,
    indices_image: np.ndarray,
    nombre_images: int,
    k: int,
) -> dict:
    generateur = np.random.default_rng(CRITERES["bootstrap"]["graine"])
    tirages = generateur.integers(0, nombre_images, size=(CRITERES["bootstrap"]["rechantillonnages"], nombre_images))
    poids_ref = (rangs_ref <= k).astype(np.float64)
    poids_var = (rangs_var <= k).astype(np.float64)
    succes_ref = np.bincount(indices_image, weights=poids_ref, minlength=nombre_images)
    succes_var = np.bincount(indices_image, weights=poids_var, minlength=nombre_images)
    comptes = np.bincount(indices_image, minlength=nombre_images).astype(np.float64)

    def serie(succes: np.ndarray) -> np.ndarray:
        return succes[tirages].sum(axis=1) / comptes[tirages].sum(axis=1)

    r_ref = serie(succes_ref)
    r_var = serie(succes_var)
    diff = r_ref - r_var
    bas, haut = np.quantile(diff, [0.025, 0.975])
    return {
        "k": k,
        "rappel_reference": float(poids_ref.mean()),
        "rappel_variante": float(poids_var.mean()),
        "ecart_rappel": float(poids_ref.mean() - poids_var.mean()),
        "bootstrap_ecart_moyen": float(diff.mean()),
        "intervalle_95_ecart": [float(bas), float(haut)],
    }


def baisse_ex_aequo(evaluer, rangs_ref, rangs_var, textes_ref, images_ref, positifs, k: int) -> dict:
    scores = textes_ref.astype(np.float64) @ images_ref.astype(np.float64).T
    dedans_ref = rangs_ref <= k
    dedans_var = rangs_var <= k
    change = dedans_ref != dedans_var
    ecarts = np.zeros(rangs_ref.shape[0], dtype=np.float64)
    for indice in np.flatnonzero(change):
        score_pos = scores[indice, positifs[indice]]
        ordre = np.argsort(-scores[indice], kind="stable")
        score_seuil = scores[indice, ordre[k - 1]]
        ecarts[indice] = abs(float(score_pos - score_seuil))
    presque = change & (ecarts <= CRITERES["seuil_ex_aequo_rappel"]) & (ecarts > 0)
    ajuste = dedans_var.copy()
    ajuste[presque] = dedans_ref[presque]
    return {
        "requetes_changees": int(change.sum()),
        "requetes_ex_aequo": int(presque.sum()),
        "baisse_hors_ex_aequo": float(dedans_ref.mean() - ajuste.mean()),
    }


def main() -> None:
    bloquer_reseau()
    CACHE.mkdir(parents=True, exist_ok=True)
    (CACHE / "criteres.json").write_text(json.dumps(CRITERES, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    evaluer = charger_evaluer()
    ids, requetes = evaluer.lire_requetes(ETAPE1)
    n_images = len(ids)

    for cle, paquet in PAQUETS.items():
        if not paquet.exists():
            raise SystemExit(f"paquet manquant : {paquet}")

    ensure_texte_ids()
    pixels = ensure_pixels(evaluer, ids)

    ref_images = np.load(ETAPE1 / "vecteurs" / "msiglip" / "images.npy", mmap_mode="r")
    ref_textes = {
        langue: np.load(ETAPE1 / "vecteurs" / "msiglip" / f"textes-{langue}.npy", mmap_mode="r")
        for langue in ("fr", "en")
    }

    encodages = {"reference": {"images": {"source": "etape-1 vecteurs/msiglip/images.npy"}, "texte": {}}}
    embeddings = {"ref": {"images": ref_images, "texte_fr": ref_textes["fr"], "texte_en": ref_textes["en"]}}
    encodages["images"] = {}
    encodages["texte"] = {}

    for cle in ("image_fp16", "image_fp32"):
        vect, meta = encoder_images(cle, pixels)
        embeddings[cle] = {"images": vect}
        encodages["images"][cle] = meta

    for cle in ("texte_fp16", "texte_fp32"):
        encodages["texte"][cle] = {}
        for langue in ("fr", "en"):
            vect, meta = encoder_textes(cle, langue)
            embeddings.setdefault(cle, {})[f"texte_{langue}"] = vect
            encodages["texte"][cle][langue] = meta

    tailles_paquets = {nom: taille_arbre(path) for nom, path in PAQUETS.items()}

    resultats_variantes = {}
    for nom_variante, (cle_img, cle_txt) in VARIANTES.items():
        if cle_img == "ref":
            images = embeddings["ref"]["images"]
        else:
            images = embeddings[cle_img]["images"]
        detail_langues = {}
        for langue in ("fr", "en"):
            if cle_txt == "ref":
                textes = embeddings["ref"][f"texte_{langue}"]
            else:
                textes = embeddings[cle_txt][f"texte_{langue}"]
            positifs = np.array([item["image_index"] for item in requetes[langue]], dtype=np.int32)
            indices_image = positifs
            rangs = evaluer.calculer_rangs(textes, images, positifs)
            agg = evaluer.agregat(rangs, indices_image, np.array([item["position"] for item in requetes[langue]]), n_images)
            non_finis_t = int(np.sum(~np.isfinite(textes))) if not np.isfinite(textes).all() else 0
            non_finis_i = int(np.sum(~np.isfinite(images))) if not np.isfinite(images).all() else 0
            bloc = {
                "rappel": {f"rappel_{k}": agg[f"rappel_{k}"] for k in (1, 5, 10)},
                "non_finis_texte": non_finis_t,
                "non_finis_images": non_finis_i,
                "n_requetes": int(rangs.shape[0]),
            }
            if nom_variante != "reference":
                rangs_ref = evaluer.calculer_rangs(
                    embeddings["ref"][f"texte_{langue}"], embeddings["ref"]["images"], positifs
                )
                tops_ref = top_k(embeddings["ref"][f"texte_{langue}"], embeddings["ref"]["images"], 10)
                tops_var = top_k(textes, images, 10)
                bloc["vs_reference"] = {
                    "ecart_rappel": {
                        f"k{k}": bootstrap_ecart_rappel(rangs_ref, rangs, indices_image, n_images, k)
                        for k in (1, 5, 10)
                    },
                    "recouvrement_top10": recouvrement_top10(tops_ref, tops_var),
                    "baisse_hors_ex_aequo": {
                        f"k{k}": baisse_ex_aequo(
                            evaluer,
                            rangs_ref,
                            rangs,
                            embeddings["ref"][f"texte_{langue}"],
                            embeddings["ref"]["images"],
                            positifs,
                            k,
                        )
                        for k in (1, 5, 10)
                    },
                }
            detail_langues[langue] = bloc
        resultats_variantes[nom_variante] = {
            "composition": {"image": cle_img, "texte": cle_txt},
            "langues": detail_langues,
        }

    # Recommandation provisoire
    def rappel10(variante: str, langue: str) -> float:
        return resultats_variantes[variante]["langues"][langue]["rappel"]["rappel_10"]

    ecart_img16 = rappel10("reference", "fr") - rappel10("image_fp16_texte_fp16", "fr")
    ecart_full32 = rappel10("reference", "fr") - rappel10("image_fp32_texte_fp32", "fr")
    if abs(ecart_full32) < abs(ecart_img16) and ecart_full32 <= 0.005:
        reco = "FP32 image + FP32 texte : contrôle le plus fidèle au rappel référence ; coût taille/latence plus élevé."
    elif ecart_img16 <= 0.01:
        reco = "FP16 image + FP16 texte : compromis acceptable sur rappel@10 fr si les écarts bootstrap restent faibles."
    else:
        reco = "Privilégier FP32 sur au moins l’encodeur image ou le texte selon les écarts par langue (voir JSON)."

    rapport = {
        "masque": "Voir masque-attention-msiglip.md — référence étape 1 cohérente, input_ids seul.",
        "criteres": CRITERES,
        "corpus": {"images": n_images, "requetes_fr": len(requetes["fr"]), "requetes_en": len(requetes["en"])},
        "cache": str(CACHE),
        "paquets": {k: str(v) for k, v in PAQUETS.items()},
        "tailles_octets": tailles_paquets,
        "encodages": encodages,
        "variantes": resultats_variantes,
        "recommandation_provisoire": reco,
        "conversion_validee": False,
        "note": "Bilan corpus ; critères d’étude (cosinus, top10) sur échantillons déjà mesurés ailleurs.",
    }

    DEST_JSON.write_text(json.dumps(rapport, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    DEST_MD.write_text(
        f"# Fidélité corpus mSigLIP Core ML\n\n"
        f"Commande : `{VENV2} docs/05-recherche-semantique/etape-2/fidelite-corpus-msiglip.py`\n\n"
        f"Masque : [masque-attention-msiglip.md](masque-attention-msiglip.md)\n\n"
        f"{reco}\n\nDétail : `{DEST_JSON.name}`\n",
        encoding="utf-8",
    )
    print(json.dumps({"recommandation": reco, "variantes": list(resultats_variantes)}, indent=2), flush=True)


if __name__ == "__main__":
    main()