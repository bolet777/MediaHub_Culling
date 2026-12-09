#!/usr/bin/env python3
"""Prépare input_ids (et masques de traçabilité) via le processeur officiel — venv étape 1."""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import sys
from pathlib import Path

import numpy as np

SCRIPT_DIR = Path(__file__).resolve().parent
RACINE = Path("/Volumes/Photos/_DevTools/MediaHub_Culling")
ETAPE1 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1")
LONGUEUR = 64


def charger_evaluer():
    chemin = RACINE / "docs/05-recherche-semantique/etape-1/evaluer.py"
    spec = importlib.util.spec_from_file_location("evaluer_etape1", chemin)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def empreinte_tableau(tableau: np.ndarray) -> str:
    contenu = np.ascontiguousarray(tableau).tobytes()
    return hashlib.sha256(contenu).hexdigest()


def masque_tracabilite(jetoniseur, texte: str) -> np.ndarray:
    """Masque Hugging Face (non utilisé à l'inférence étape 1 si absent du paquet)."""
    entree = jetoniseur(
        texte,
        padding="max_length",
        truncation=True,
        max_length=LONGUEUR,
        return_tensors="np",
        return_attention_mask=True,
    )
    if "attention_mask" not in entree:
        raise RuntimeError("attention_mask indisponible sur le jetoniseur")
    return np.array(entree["attention_mask"], dtype=np.int32).reshape(-1)


def main() -> None:
    parseur = argparse.ArgumentParser()
    parseur.add_argument("--manifeste", type=Path, required=True, help="JSON liste des entrées texte")
    parseur.add_argument("--sortie", type=Path, required=True, help="Dossier de sortie")
    arguments = parseur.parse_args()

    import torch

    manifeste = json.loads(arguments.manifeste.read_text(encoding="utf-8"))
    strategie = json.loads(
        (ETAPE1 / "vecteurs" / "msiglip" / "textes-fr.strategie.json").read_text(encoding="utf-8")
    )
    import os

    evaluer = charger_evaluer()
    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    modele, processeur = evaluer.charger_modele(ETAPE1 / "modeles" / "msiglip", torch.device("cpu"))
    del modele
    jetoniseur = processeur.tokenizer

    entrees = manifeste["entrees"]
    ids_lot = []
    masques_lot = []
    meta = []
    for position, item in enumerate(entrees):
        texte = item["texte"]
        forme = evaluer.preparer_identifiants(
            processeur,
            [texte],
            strategie["eos_collant"],
            strategie["minuscules_avant"],
        )
        ids = forme["input_ids"].numpy().astype(np.int32).reshape(LONGUEUR)
        masque = masque_tracabilite(jetoniseur, texte)
        ent_direct = jetoniseur(
            texte,
            padding="max_length",
            truncation=True,
            max_length=LONGUEUR,
            return_tensors="np",
        )
        ids_direct = np.array(ent_direct["input_ids"], dtype=np.int32).reshape(LONGUEUR)
        if not np.array_equal(ids, ids_direct):
            raise RuntimeError(f"ids processeur ≠ tokenizer pour {item.get('cle', position)}")

        ids_lot.append(ids)
        masques_lot.append(masque)
        meta.append(
            {
                **item,
                "position": position,
                "shape_ids": list(ids.shape),
                "shape_masque": list(masque.shape),
                "sha256_input_ids": empreinte_tableau(ids),
                "sha256_attention_mask": empreinte_tableau(masque),
                "masque_transmis_au_modele_etape1": False,
            }
        )

    ids_np = np.stack(ids_lot, axis=0)
    masques_np = np.stack(masques_lot, axis=0)
    if ids_np.shape != (len(entrees), LONGUEUR):
        raise RuntimeError(f"forme ids {ids_np.shape}")

    arguments.sortie.mkdir(parents=True, exist_ok=True)
    np.save(arguments.sortie / "input_ids.npy", ids_np)
    np.save(arguments.sortie / "attention_mask.npy", masques_np)
    rapport = {
        "strategie_msiglip": strategie,
        "longueur": LONGUEUR,
        "processeur": type(processeur).__name__,
        "jetoniseur": type(jetoniseur).__name__,
        "n": len(entrees),
        "note_inférence": (
            "L'étape 1 n'envoie pas attention_mask au modèle (processeur sans ce champ). "
            "Les masques sont enregistrés pour traçabilité et parité fichier ; la fidélité repose sur input_ids."
        ),
        "entrees": meta,
    }
    (arguments.sortie / "entrees-texte.json").write_text(
        json.dumps(rapport, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    print(json.dumps({"n": len(entrees), "sortie": str(arguments.sortie)}, indent=2), flush=True)


if __name__ == "__main__":
    main()