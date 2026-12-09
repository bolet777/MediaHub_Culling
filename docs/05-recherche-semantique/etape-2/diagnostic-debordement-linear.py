#!/usr/bin/env python3
"""Diagnostic du débordement RuntimeWarning dans linear.value_inference (FP16).

Réutilise controle-une-image.py. Ne valide pas la conversion.
"""

from __future__ import annotations

import importlib.util
import json
import sys
import time
import warnings
from pathlib import Path

import numpy as np

SCRIPT_DIR = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location("controle_une_image", SCRIPT_DIR / "controle-une-image.py")
controle = importlib.util.module_from_spec(SPEC)
sys.modules["controle_une_image"] = controle
SPEC.loader.exec_module(controle)

DEST = SCRIPT_DIR / "diagnostic-debordement-linear.json"
SORTIE = controle.SORTIE / "diagnostic-fp16-fp32"


def charger_preparation():
    controle.bloquer_reseau()
    import torch
    from PIL import Image
    from torch import nn
    from transformers import AutoModel, SiglipImageProcessor

    dossier = controle.ETAPE1 / "modeles" / "msiglip"
    revision = (
        dossier / ".cache/huggingface/download/model.safetensors.metadata"
    ).read_text().splitlines()[0].strip()
    sha = controle.empreinte(dossier / "model.safetensors")
    if revision != controle.REVISION or sha != controle.SHA256_POIDS:
        raise SystemExit("poids ou révision inattendus")
    if hasattr(torch.backends, "mha"):
        torch.backends.mha.set_fastpath_enabled(False)
    processeur = SiglipImageProcessor.from_pretrained(dossier, local_files_only=True, use_fast=False)
    modele = AutoModel.from_pretrained(
        dossier, local_files_only=True, torch_dtype=torch.float32, attn_implementation="eager"
    ).eval()
    chemin = controle.ETAPE1 / "corpus" / "images" / f"{controle.IMAGE_ID}.jpg"
    with Image.open(chemin) as photo:
        image = photo.convert("RGB")
    pixels = processeur(images=[image], return_tensors="pt")["pixel_values"].contiguous()
    with torch.inference_mode():
        brut_torch = modele.get_image_features(pixel_values=pixels).float().cpu().numpy().reshape(-1)

    class Encodeur(nn.Module):
        def __init__(self, vision):
            super().__init__()
            self.vision = vision

        def forward(self, pixel_values):
            return self.vision(pixel_values, interpolate_pos_encoding=False).pooler_output

    enveloppe = Encodeur(modele.vision_model).eval()
    with torch.inference_mode():
        trace = torch.jit.trace(enveloppe, pixels, strict=False, check_trace=False)
    return pixels, brut_torch, trace, revision, sha


def stats_tableau(valeurs: np.ndarray) -> dict:
    v = valeurs.astype(np.float64).reshape(-1)
    finis = np.isfinite(v)
    return {
        "elements": int(v.size),
        "finis": int(finis.sum()),
        "non_finis": int((~finis).sum()),
        "nan": int(np.isnan(v).sum()),
        "inf": int(np.isinf(v).sum()),
        "min": None if not finis.any() else float(np.min(v[finis])),
        "max": None if not finis.any() else float(np.max(v[finis])),
        "abs_max": None if not finis.any() else float(np.max(np.abs(v[finis]))),
    }


def scanner_poids(paquet: Path) -> dict:
    binaires = list(paquet.rglob("weight.bin"))
    if not binaires:
        return {"fichiers": [], "note": "aucun weight.bin"}
    resultats = []
    for fichier in binaires:
        brut = fichier.read_bytes()
        f16 = np.frombuffer(brut, dtype=np.float16)
        f32 = f16.astype(np.float32)
        resultats.append(
            {
                "chemin": str(fichier),
                "octets": len(brut),
                "comme_float16": stats_tableau(f16),
                "comme_float32_via_f16": stats_tableau(f32),
            }
        )
    agregat = {
        "non_finis_total_f16": sum(r["comme_float16"]["non_finis"] for r in resultats),
        "non_finis_total_f32": sum(r["comme_float32_via_f16"]["non_finis"] for r in resultats),
    }
    return {"fichiers": resultats, "agregat": agregat}


def installer_observateur_linear():
    from coremltools.converters.mil.mil.ops.defs.iOS15.linear import linear

    original = linear.value_inference
    evenements: list[dict] = []

    def observe(self):
        entree = {
            "nom": self.name,
            "op_type": self.op_type,
        }
        if getattr(self.x, "val", None) is not None:
            entree["x"] = stats_tableau(np.asarray(self.x.val))
        if getattr(self.weight, "val", None) is not None:
            entree["poids"] = stats_tableau(np.asarray(self.weight.val))
        if getattr(self, "bias", None) is not None and getattr(self.bias, "val", None) is not None:
            entree["biais"] = stats_tableau(np.asarray(self.bias.val))

        avec_avertissement = []
        with warnings.catch_warnings(record=True) as enregistres:
            warnings.simplefilter("always")
            sortie = original(self)
            for item in enregistres:
                if issubclass(item.category, RuntimeWarning):
                    avec_avertissement.append(
                        {
                            "message": str(item.message),
                            "fichier": item.filename,
                            "ligne": item.lineno,
                        }
                    )
        entree["avertissements"] = avec_avertissement
        if avec_avertissement:
            if getattr(self, "outputs", None):
                entree["sorties_noms"] = [v.name for v in self.outputs]
            evenements.append(entree)
        return sortie

    linear.value_inference = observe
    return original, evenements


def restaurer_linear(original) -> None:
    from coremltools.converters.mil.mil.ops.defs.iOS15.linear import linear

    linear.value_inference = original


def convertir(trace, precision: str, paquet: Path):
    import coremltools as ct

    prec = ct.precision.FLOAT16 if precision == "fp16" else ct.precision.FLOAT32
    original, evenements = installer_observateur_linear()
    try:
        with warnings.catch_warnings(record=True) as globaux:
            warnings.simplefilter("always")
            import torch

            with torch.no_grad():
                modele = ct.convert(
                    trace,
                    source="pytorch",
                    convert_to="mlprogram",
                    compute_precision=prec,
                    minimum_deployment_target=ct.target.macOS14,
                    skip_model_load=True,
                    inputs=[
                        ct.TensorType(name="pixel_values", shape=(1, 3, 256, 256), dtype=np.float32)
                    ],
                    outputs=[ct.TensorType(name="embedding")],
                )
            autres = [
                {"message": str(w.message), "categorie": w.category.__name__}
                for w in globaux
                if issubclass(w.category, RuntimeWarning)
            ]
    finally:
        restaurer_linear(original)
    paquet.parent.mkdir(parents=True, exist_ok=True)
    modele.save(str(paquet))

    mil_lineaires = []
    for op in modele._mil_program.find_ops(op_type="linear"):
        bloc = {
            "nom": op.name,
            "sorties": [v.name for v in op.outputs],
        }
        if op.weight is not None and op.weight.val is not None:
            bloc["poids_constantes"] = stats_tableau(np.asarray(op.weight.val))
        if op.bias is not None and op.bias.val is not None:
            bloc["biais_constantes"] = stats_tableau(np.asarray(op.bias.val))
        mil_lineaires.append(bloc)

    return modele, evenements, autres, mil_lineaires


def inferer(paquet: Path, entree: np.ndarray) -> np.ndarray:
    import coremltools as ct

    charge = ct.models.MLModel(str(paquet), compute_units=ct.ComputeUnit.CPU_ONLY)
    sortie = charge.predict({"pixel_values": np.ascontiguousarray(entree.astype(np.float32))})
    return np.array(sortie["embedding"], dtype=np.float32).reshape(-1)


def main() -> None:
    print("=== PREPARATION ===", flush=True)
    pixels, brut_torch, trace, revision, sha = charger_preparation()
    entree = pixels.numpy().astype(np.float32)

    existant = SCRIPT_DIR / "controle-une-image.json"
    ref_existant = json.loads(existant.read_text()) if existant.exists() else None

    rapport = {
        "image_id": controle.IMAGE_ID,
        "revision": revision,
        "sha256_poids": sha,
        "seuil_cosinus_etude": controle.SEUIL,
        "reference_controle_une_image_fp16": ref_existant,
        "avertissement_cible": "RuntimeWarning dans coremltools ... linear.py value_inference np.matmul (repli constant)",
        "conversion_validee": False,
        "note": "Ce diagnostic ne valide pas la conversion, même si le cosinus dépasse 0,99 sur cette image.",
    }

    conversions = {}
    for precision, nom_paquet in (("fp16", "image-fp16-diag.mlpackage"), ("fp32", "image-fp32-diag.mlpackage")):
        print(f"\n=== CONVERSION {precision.upper()} ===", flush=True)
        debut = time.perf_counter()
        paquet = SORTIE / nom_paquet
        _, evenements, globaux, mil_lineaires = convertir(trace, precision, paquet)
        brut = inferer(paquet, entree)
        conversions[precision] = {
            "paquet": str(paquet),
            "duree_conversion_s": time.perf_counter() - debut,
            "replis_linear_avec_avertissement": evenements,
            "nombre_replis_avec_avertissement": len(evenements),
            "avertissements_runtime_globaux": globaux,
            "lineaires_mil_avec_poids_constants": mil_lineaires,
            "poids_fichier": scanner_poids(paquet),
            "sortie": controle.mesures(brut_torch, brut),
            "sortie_apres_norme": controle.mesures(controle.normaliser(brut_torch), controle.normaliser(brut)),
        }
        print(
            f"{precision} : {len(evenements)} linear en repli avec avertissement, "
            f"cosinus {conversions[precision]['sortie']['cosinus']:.6f}, "
            f"non_finis poids {conversions[precision]['poids_fichier']['agregat']['non_finis_total_f16']}",
            flush=True,
        )

    fp16_events = conversions["fp16"]["replis_linear_avec_avertissement"]
    fp32_events = conversions["fp32"]["replis_linear_avec_avertissement"]
    cause = {
        "statut": "inconnue",
        "hypothese": None,
        "operations": [],
        "valeurs": {},
    }
    if fp16_events:
        cause["statut"] = "demontree_partiellement"
        premiere = fp16_events[0]
        cause["operations"] = [
            {
                "nom_mil": e["nom"],
                "sorties": e.get("sorties_noms", []),
                "avertissement": e["avertissements"][0]["message"] if e["avertissements"] else None,
            }
            for e in fp16_events[:12]
        ]
        cause["valeurs"] = {
            "exemple_premier_repli": {
                "entree_x": premiere.get("x"),
                "poids": premiere.get("poids"),
                "biais": premiere.get("biais"),
            },
            "interpretation": (
                "Pendant la propagation de constantes (value_inference), coremltools évalue matmul(x, W^T) "
                "en float64 sur des tenseurs déjà énormes. overflow/invalid dans matmul ne signifie pas que "
                "le paquet final contient des poids non finis."
            ),
        }
        if fp32_events:
            cause["statut"] = "demontree"
            cause["valeurs"]["fp32_meme_repli"] = fp32_events[0].get("x")
        elif not fp32_events:
            cause["valeurs"]["fp32_sans_avertissement_repli"] = True
            cause["hypothese"] = (
                "Le repli constant FP16 propage des constantes intermédiaires hors plage finie "
                "lors du matmul de vérification ; FP32 ne déclenche pas le même avertissement."
            )

    rapport["comparaisons"] = conversions
    rapport["cause"] = cause
    emb16 = inferer(SORTIE / "image-fp16-diag.mlpackage", entree)
    emb32 = inferer(SORTIE / "image-fp32-diag.mlpackage", entree)
    g16 = controle.normaliser(emb16).astype(np.float64)
    g32 = controle.normaliser(emb32).astype(np.float64)
    rapport["comparaison_fp16_fp32"] = controle.mesures(emb16, emb32) | {
        "cosinus_apres_norme": float(np.dot(g16, g32)),
        "delta_cosinus_torch_fp16": conversions["fp16"]["sortie"]["cosinus"] - 1.0,
        "delta_cosinus_torch_fp32": conversions["fp32"]["sortie"]["cosinus"] - 1.0,
    }

    correction = []
    if conversions["fp32"]["nombre_replis_avec_avertissement"] == 0 and conversions["fp16"]["nombre_replis_avec_avertissement"] > 0:
        correction.append(
            "Pour supprimer l'avertissement de repli : compute_precision=FLOAT32 à la conversion "
            "(coût mémoire/taille, à mesurer séparément)."
        )
    if conversions["fp16"]["poids_fichier"]["agregat"]["non_finis_total_f16"] == 0:
        correction.append(
            "Aucune constante non finie dans weight.bin FP16 : ne pas traiter l'avertissement comme preuve "
            "d'un modèle corrompu ; l'inférence sur cette image reste finie."
        )
    if (
        conversions["fp32"]["sortie"]["cosinus"] > conversions["fp16"]["sortie"]["cosinus"]
        and conversions["fp16"]["sortie"]["cosinus"] >= controle.SEUIL
    ):
        correction.append(
            "FP32 rapproche un peu plus de PyTorch sur cette image, mais FP16 reste au-dessus du seuil "
            "0,99 — insuffisant pour valider l'encodeur."
        )
    rapport["correction_minimale_eventuelle"] = correction or ["Aucun changement requis pour ce seul symptôme si les sorties restent finies."]

    rapport["verdict_diagnostic"] = (
        "cause demontree"
        if cause["statut"] == "demontree"
        else "cause partiellement demontree"
        if cause["statut"] == "demontree_partiellement"
        else "cause inconnue"
    )

    DEST.write_text(json.dumps(rapport, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("\n=== SYNTHESE ===", flush=True)
    print(json.dumps(
        {
            "verdict_diagnostic": rapport["verdict_diagnostic"],
            "replis_fp16": conversions["fp16"]["nombre_replis_avec_avertissement"],
            "replis_fp32": conversions["fp32"]["nombre_replis_avec_avertissement"],
            "cosinus_torch_fp16": conversions["fp16"]["sortie"]["cosinus"],
            "cosinus_torch_fp32": conversions["fp32"]["sortie"]["cosinus"],
            "non_finis_poids_fp16": conversions["fp16"]["poids_fichier"]["agregat"]["non_finis_total_f16"],
            "premiere_operation": cause["operations"][0] if cause["operations"] else None,
            "fichier": str(DEST),
        },
        indent=2,
        ensure_ascii=False,
    ), flush=True)


if __name__ == "__main__":
    main()