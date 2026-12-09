#!/usr/bin/env python3
"""Prépare input_ids pour toutes les légendes fr/en (ordre lire_requetes) — venv étape 1."""

from __future__ import annotations

import importlib.util
import json
import os
from pathlib import Path

import numpy as np

RACINE = Path("/Volumes/Photos/_DevTools/MediaHub_Culling")
ETAPE1 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1")
SORTIE_DEFAUT = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2/fidelite-corpus")
LONGUEUR = 64


def charger_evaluer():
    spec = importlib.util.spec_from_file_location(
        "evaluer_etape1", RACINE / "docs/05-recherche-semantique/etape-1/evaluer.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main() -> None:
    import argparse
    import torch

    parseur = argparse.ArgumentParser()
    parseur.add_argument("--sortie", type=Path, default=SORTIE_DEFAUT)
    arguments = parseur.parse_args()

    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    evaluer = charger_evaluer()
    _, requetes = evaluer.lire_requetes(ETAPE1)
    strategie = json.loads(
        (ETAPE1 / "vecteurs" / "msiglip" / "textes-fr.strategie.json").read_text(encoding="utf-8")
    )
    modele, processeur = evaluer.charger_modele(ETAPE1 / "modeles" / "msiglip", torch.device("cpu"))
    del modele
    import gc

    gc.collect()

    arguments.sortie.mkdir(parents=True, exist_ok=True)
    for langue in ("fr", "en"):
        textes = [item["texte"] for item in requetes[langue]]
        morceaux = []
        lot = 64
        for debut in range(0, len(textes), lot):
            bloc = textes[debut : debut + lot]
            entrees = evaluer.preparer_identifiants(
                processeur, bloc, strategie["eos_collant"], strategie["minuscules_avant"]
            )
            morceaux.append(entrees["input_ids"].numpy().astype(np.int32))
            if debut % 512 == 0:
                print(f"{langue} {debut}/{len(textes)}", flush=True)
        ids = np.concatenate(morceaux, axis=0)
        if ids.shape != (len(textes), LONGUEUR):
            raise RuntimeError(f"{langue} forme {ids.shape}")
        np.save(arguments.sortie / f"input_ids-{langue}.npy", ids)
        meta = {
            "n": len(textes),
            "langue": langue,
            "longueur": LONGUEUR,
            "strategie": strategie,
            "note": "même ordre que evaluer.lire_requetes ; inférence référence sans attention_mask",
        }
        (arguments.sortie / f"input_ids-{langue}.json").write_text(
            json.dumps(meta, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
        )
        print(f"{langue} écrit {ids.shape}", flush=True)


if __name__ == "__main__":
    main()