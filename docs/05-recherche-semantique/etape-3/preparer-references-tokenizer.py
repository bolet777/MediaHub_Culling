#!/usr/bin/env python3
"""Références input_ids pour contrôle tokenizer Swift — chemin evaluer étape 1."""

from __future__ import annotations

import importlib.util
import json
import os
from pathlib import Path

import numpy as np

RACINE = Path("/Volumes/Photos/_DevTools/MediaHub_Culling")
ETAPE1 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1")
ETAPE2 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2")
ETAPE3 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3")
SORTIE = ETAPE3 / "donnees-tokenizer"
LONGUEUR = 64


def charger_evaluer():
    spec = importlib.util.spec_from_file_location(
        "evaluer_etape1", RACINE / "docs/05-recherche-semantique/etape-1/evaluer.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def ids_pour_textes(processeur, strategie: dict, textes: list[str]) -> np.ndarray:
    import torch

    evaluer = charger_evaluer()
    morceaux = []
    for debut in range(0, len(textes), 32):
        bloc = textes[debut : debut + 32]
        entrees = evaluer.preparer_identifiants(
            processeur, bloc, strategie["eos_collant"], strategie["minuscules_avant"]
        )
        morceaux.append(entrees["input_ids"].numpy().astype(np.int32))
    return np.concatenate(morceaux, axis=0)


def cas_cibles() -> list[dict]:
  corps_limit = "lim " * 80
  return [
      {"cle": "phrase_controle", "texte": "Ça, c'est l'été ; non ?", "note": "ponctuation française"},
      {"cle": "accent_compose", "texte": "café", "note": "é précomposé"},
      {"cle": "accent_decompose", "texte": "cafe\u0301", "note": "é NFC vs NFD"},
      {"cle": "apostrophe", "texte": "d'un canoë rouge", "note": "apostrophe conservée en contenu"},
      {"cle": "casse", "texte": "BONJOUR", "note": "do_lower_case interne"},
      {"cle": "espaces", "texte": "  trois   chiens  ", "note": "strip + collapse"},
      {"cle": "retour_ligne", "texte": "ligne un\nligne deux", "note": "newline → espace"},
      {"cle": "emoji", "texte": "chat 😀 dehors", "note": "unicode emoji"},
      {"cle": "vide", "texte": "", "note": "séquence eos padding seul"},
      {"cle": "nombres", "texte": "12345 voitures", "note": "chiffres"},
      {"cle": "limite_troncature", "texte": corps_limit, "note": ">64 jetons utiles"},
      {"cle": "ponctuation_seule", "texte": "!!! ???", "note": "vide après ponctuation"},
  ]


def main() -> None:
    import gc
    import torch

    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    evaluer = charger_evaluer()
    strategie = json.loads(
        (ETAPE1 / "vecteurs" / "msiglip" / "textes-fr.strategie.json").read_text(encoding="utf-8")
    )
    _, processeur = evaluer.charger_modele(ETAPE1 / "modeles" / "msiglip", torch.device("cpu"))
    del _
    gc.collect()

    SORTIE.mkdir(parents=True, exist_ok=True)
    manifeste = {
        "revision": "8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6",
        "chemin_reference": "evaluer.preparer_identifiants(processeur, …)",
        "strategie": strategie,
        "longueur": LONGUEUR,
        "dossier_modele": str(ETAPE1 / "modeles" / "msiglip"),
    }

    # Lot 32 existant
    lot_meta = json.loads((ETAPE2 / "controle-texte" / "lot32" / "entrees-texte.json").read_text(encoding="utf-8"))
    textes_lot32 = [e["texte"] for e in lot_meta["entrees"]]
    ids_lot32 = ids_pour_textes(processeur, strategie, textes_lot32)
    ref_lot = np.load(ETAPE2 / "controle-texte" / "lot32" / "input_ids.npy")
    if not np.array_equal(ids_lot32, ref_lot):
        raise RuntimeError("lot32 ≠ fichier input_ids.npy existant")
    np.save(SORTIE / "ref-lot32-input_ids.npy", ids_lot32)
    ids_lot32.tofile(SORTIE / "ref-lot32-input_ids.bin")
    manifeste["lot32"] = {"n": len(textes_lot32), "textes": textes_lot32}

    cibles = cas_cibles()
    textes_cibles = [c["texte"] for c in cibles]
    ids_cibles = ids_pour_textes(processeur, strategie, textes_cibles)
    np.save(SORTIE / "ref-cibles-input_ids.npy", ids_cibles)
    ids_cibles.tofile(SORTIE / "ref-cibles-input_ids.bin")
    manifeste["cibles"] = cibles

    _, requetes = evaluer.lire_requetes(ETAPE1)
    for langue in ("fr", "en"):
        textes = [item["texte"] for item in requetes[langue]]
        ids = ids_pour_textes(processeur, strategie, textes)
        ref_path = ETAPE2 / "fidelite-corpus" / f"input_ids-{langue}.npy"
        if ref_path.exists():
            ref = np.load(ref_path)
            if not np.array_equal(ids, ref):
                raise RuntimeError(f"corpus {langue} ≠ {ref_path}")
        np.save(SORTIE / f"ref-corpus-{langue}-input_ids.npy", ids)
        ids.tofile(SORTIE / f"ref-corpus-{langue}-input_ids.bin")
        (SORTIE / f"textes-corpus-{langue}.json").write_text(
            json.dumps(textes, ensure_ascii=False) + "\n", encoding="utf-8"
        )
        manifeste[f"corpus_{langue}"] = {"n": len(textes)}

    echantillon = ["Ça, c'est l'été ; non ?", "d'un", "", "bonjour", textes_lot32[0]]
    manifeste["echantillon_coreml"] = echantillon
    venv2 = ETAPE2 / "venv" / "bin" / "python"
    if not venv2.exists():
        raise RuntimeError("venv étape 2 requis pour refs Core ML échantillon")
    import subprocess

    def infer_cm(ids: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        code = """
import sys, numpy as np, coremltools as ct
ids = np.load(sys.argv[1])
paquet = sys.argv[2]
m = ct.models.MLModel(paquet, compute_units=ct.ComputeUnit.CPU_ONLY)
entree = np.ascontiguousarray(ids.reshape(1, 64).astype(np.int32))
o = m.predict({"input_ids": entree})
brut = np.array(o["embedding"], dtype=np.float32).reshape(-1)
norm = np.array(o["embedding_normalise"], dtype=np.float32).reshape(-1)
brut.tofile(sys.argv[3]); norm.tofile(sys.argv[4])
"""
        tmp = SORTIE / "_tmp_ids.npy"
        np.save(tmp, ids)
        brut_path = SORTIE / "_tmp_brut.bin"
        norm_path = SORTIE / "_tmp_norm.bin"
        subprocess.run(
            [str(venv2), "-c", code, str(tmp), str(ETAPE2 / "controle-texte" / "texte-fp16.mlpackage"), str(brut_path), str(norm_path)],
            check=True,
        )
        return np.fromfile(brut_path, dtype=np.float32), np.fromfile(norm_path, dtype=np.float32)

    paquet = ETAPE2 / "controle-texte" / "texte-fp16.mlpackage"
    refs_coreml = []
    for i, texte in enumerate(echantillon):
        ids = ids_pour_textes(processeur, strategie, [texte])[0]
        np.save(SORTIE / f"ref-echantillon-{i}-input_ids.npy", ids)
        brut, norm = infer_cm(ids)
        brut.tofile(SORTIE / f"ref-echantillon-{i}-brut.bin")
        norm.tofile(SORTIE / f"ref-echantillon-{i}-norm.bin")
        refs_coreml.append({"index": i, "texte": texte})
    manifeste["echantillon_coreml_refs"] = refs_coreml

    (SORTIE / "manifeste.json").write_text(
        json.dumps(manifeste, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )

    exporter_fixtures_golden_versionne(
        processeur,
        strategie,
        cibles,
        textes_lot32,
        requetes,
        ids_cibles,
        ids_lot32,
    )
    print(json.dumps({"sortie": str(SORTIE), "ok": True}, indent=2))


def exporter_fixtures_golden_versionne(
    processeur,
    strategie: dict,
    cibles: list[dict],
    textes_lot32: list[str],
    requetes: dict,
    ids_cibles: np.ndarray,
    ids_lot32: np.ndarray,
) -> None:
    """Jeux versionnés (< 200 Ko texte) pour la slice 042 — sans poids."""
    sortie = RACINE / "specs/042-recherche-par-contenu/fixtures/tokenizer-golden.json"
    sortie.parent.mkdir(parents=True, exist_ok=True)

    cas: list[dict] = []
    for meta, row in zip(cibles, ids_cibles, strict=True):
        cas.append(
            {
                "key": meta["cle"],
                "text": meta["texte"],
                "note": meta.get("note"),
                "ids": row.tolist(),
            }
        )
    for i, texte in enumerate(textes_lot32):
        cas.append({"key": f"lot32_{i:02d}", "text": texte, "ids": ids_lot32[i].tolist()})

    extras: list[tuple[str, str]] = [
        ("slash_chevrons", "path / to <item> page"),
        ("mot_300_lettres", "x" * 300),
        ("hors_vocab", "\u2060zzq\u2060"),
    ]
    for cle, texte in extras:
        ids = ids_pour_textes(processeur, strategie, [texte])[0]
        cas.append({"key": cle, "text": texte, "ids": ids.tolist()})

    # Échantillon équilibré FR/EN (budget < 200 Ko pour le dépôt).
    objectif = 220
    reste = max(0, objectif - len(cas))
    par_langue = reste // 2
    for langue in ("fr", "en"):
        textes = [item["texte"] for item in requetes[langue]]
        pas = max(1, len(textes) // par_langue)
        indices = list(range(0, len(textes), pas))[:par_langue]
        ids_bloc = ids_pour_textes(processeur, strategie, [textes[j] for j in indices])
        for j, idx in enumerate(indices):
            cas.append(
                {
                    "key": f"corpus_{langue}_{idx}",
                    "text": textes[idx],
                    "ids": ids_bloc[j].tolist(),
                }
            )

    payload = {
        "revision": "8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6",
        "maxLength": LONGUEUR,
        "eosTokenID": 1,
        "caseCount": len(cas),
        "cases": cas,
    }
    brut = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
    taille = len(brut.encode("utf-8"))
    if taille >= 200_000:
        raise RuntimeError(f"tokenizer-golden.json trop volumineux ({taille} octets)")
    sortie.write_text(brut + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()