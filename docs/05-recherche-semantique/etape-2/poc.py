#!/usr/bin/env python3
"""Étape 2 — conversion Core ML de mSigLIP et fidélité contre l'étape 1.

mSigLIP seulement : google/siglip-base-patch16-256-multilingual,
révision 8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6.
Pas de SigLIP 2, pas de quantification au-delà du 16 bits admis par Core ML,
pas de tokenizer Swift. Les vecteurs de l'étape 1 ne sont pas réécrits.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
import platform
import socket
import subprocess
import sys
import time
import warnings
from collections import Counter
from pathlib import Path

import numpy as np

RACINE = Path("/Volumes/Photos/_DevTools/MediaHub_Culling")
ETAPE1 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-1")
ETAPE2 = Path("/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2")
SORTIE = RACINE / "docs/05-recherche-semantique/etape-2"

REVISION = "8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6"
SHA256_POIDS = "00df88d823790b34a4d2d0047803ffabd47497ae724fd6659b1533dd793255be"
DEPOT = "google/siglip-base-patch16-256-multilingual"
DIMENSION = 768
TAILLE = 256
LONGUEUR = 64
PAS_IMAGES = 75
EXTREMES = 8
SEUIL_EXAEQUO = 1e-3
COSINUS_MIN_VALIDE = 0.99
RECOUVREMENT_MIN = 0.90
COSINUS_MIN_VECTEUR_LIMITE = 0.95
COSINUS_MIN_VECTEUR_ECHEC = 0.90
BAISSE_RAPPEL_LIMITE = 0.005
BAISSE_RAPPEL_ECHEC = 0.01

REGLE = {
    "figee_avant_les_scores": True,
    "cosinus_moyen_minimum": COSINUS_MIN_VALIDE,
    "recouvrement_top10_minimum": RECOUVREMENT_MIN,
    "seuil_ex_aequo": SEUIL_EXAEQUO,
    "vecteur_compare": "sortie brute Core ML, puis norme L2 float64 identique à la formule de référence, contre les vecteurs normalisés déjà enregistrés à l'étape 1",
    "validée": "Les deux critères de l'étude tiennent sur le corpus complet, pour l'image et le texte, et pour les trois classements. Le cosinus minimal est au moins 0,95. Aucune baisse de rappel à 1, 5 ou 10, en français ou en anglais, n'atteint 0,5 point une fois retirés les échanges dont l'écart de score Python est inférieur ou égal à 0,001. La normalisation interne du modèle tient aussi le cosinus moyen de 0,99.",
    "validée_avec_limites": "Les deux critères de l'étude tiennent, mais le cosinus minimal est entre 0,90 et 0,95, ou une baisse de rappel inexpliquée par un ex æquo est entre 0,5 et 1 point, ou seule la normalisation externe tient le cosinus moyen.",
    "non_validée": "Un critère de l'étude manque, ou le cosinus minimal est sous 0,90, ou une baisse de rappel inexpliquée atteint 1 point.",
}

SONDES = (
    "Une personne près d'un canoë rouge",
    "un vélo",
    "un vélo.",
    "BONJOUR",
    "bonjour",
    "d'un",
    "L'été, à Paris.",
    "Hello, world!",
    "!!!",
    "a",
    "mot " * 200,
    "Ça, c'est l'été ; non ?",
)


def evaluer():
    chemin = RACINE / "docs/05-recherche-semantique/etape-1/evaluer.py"
    spec = importlib.util.spec_from_file_location("evaluer_etape1", chemin)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def bloquer_reseau() -> None:
    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    os.environ["HF_DATASETS_OFFLINE"] = "1"
    os.environ["HF_HUB_DISABLE_TELEMETRY"] = "1"
    os.environ["HF_HUB_DISABLE_XET"] = "1"
    reel = socket.socket.connect

    def connect(self, address):
        if isinstance(address, tuple) and address and isinstance(address[0], str):
            raise RuntimeError(f"connexion réseau refusée : {address}")
        return reel(self, address)

    socket.socket.connect = connect

    def creer(*_a, **_k):
        raise RuntimeError("connexion réseau refusée")

    socket.create_connection = creer


def ecrire_json(chemin: Path, contenu) -> None:
    chemin.parent.mkdir(parents=True, exist_ok=True)
    chemin.write_text(json.dumps(contenu, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def empreinte(chemin: Path) -> str:
    hachage = hashlib.sha256()
    with chemin.open("rb") as fichier:
        while True:
            morceau = fichier.read(1024 * 1024)
            if not morceau:
                break
            hachage.update(morceau)
    return hachage.hexdigest()


def taille_arbre(chemin: Path) -> int:
    if not chemin.exists():
        return 0
    if chemin.is_file():
        return chemin.stat().st_size
    return sum(enfant.stat().st_size for enfant in chemin.rglob("*") if enfant.is_file())


def verifier_poids() -> dict:
    dossier = ETAPE1 / "modeles" / "msiglip"
    if "siglip2" in str(dossier):
        raise RuntimeError("refus de lire SigLIP 2")
    poids = dossier / "model.safetensors"
    sha = empreinte(poids)
    if sha != SHA256_POIDS:
        raise RuntimeError(f"empreinte inattendue : {sha}")
    meta = (dossier / ".cache/huggingface/download/model.safetensors.metadata").read_text(encoding="utf-8")
    revision = meta.splitlines()[0].strip()
    if revision != REVISION:
        raise RuntimeError(f"révision inattendue : {revision}")
    return {"dossier": str(dossier), "revision": revision, "sha256": sha, "octets": poids.stat().st_size}


def machine() -> dict:
    def sysctl(cle: str) -> str:
        try:
            return subprocess.check_output(["sysctl", "-n", cle], text=True).strip()
        except subprocess.CalledProcessError:
            return ""

    return {
        "modele": sysctl("hw.model"),
        "puce": sysctl("machdep.cpu.brand_string"),
        "memoire_octets": int(sysctl("hw.memsize") or 0),
        "coeurs_physiques": sysctl("hw.physicalcpu"),
        "coeurs_logiques": sysctl("hw.logicalcpu"),
        "macos": platform.mac_ver()[0],
        "noyau": platform.release(),
        "python": sys.version.split()[0],
        "executable": sys.executable,
    }


def percentilles(valeurs: np.ndarray) -> dict:
    seuils = (0, 1, 5, 50, 95, 99, 100)
    return {f"p{seuil}": float(np.percentile(valeurs, seuil)) for seuil in seuils}


def normaliser_lignes(vecteurs: np.ndarray) -> np.ndarray:
    valeurs = vecteurs.astype(np.float64, copy=False)
    normes = np.linalg.norm(valeurs, axis=1, keepdims=True)
    return (valeurs / np.maximum(normes, 1e-12)).astype(np.float32)


def cosinus_lignes(gauche: np.ndarray, droite: np.ndarray) -> np.ndarray:
    a = normaliser_lignes(gauche).astype(np.float64)
    b = normaliser_lignes(droite).astype(np.float64)
    return np.sum(a * b, axis=1)


def resume_vecteurs(reference: np.ndarray, candidat: np.ndarray) -> dict:
    cos = cosinus_lignes(reference, candidat)
    diff = np.abs(reference.astype(np.float64) - candidat.astype(np.float64))
    pire = diff.max(axis=1)
    return {
        "n": int(cos.shape[0]),
        "cosinus_moyen": float(cos.mean()),
        "cosinus_min": float(cos.min()),
        "cosinus_percentiles": percentilles(cos),
        "ecart_un_moins_cosinus_moyen": float((1.0 - cos).mean()),
        "ecart_un_moins_cosinus_max": float((1.0 - cos).max()),
        "erreur_absolue_max_moyenne": float(pire.mean()),
        "erreur_absolue_max_pire": float(pire.max()),
        "erreur_absolue_moyenne": float(diff.mean()),
    }


def top_k(textes: np.ndarray, images: np.ndarray, k: int = 10) -> np.ndarray:
    images64 = images.astype(np.float64, copy=False)
    sortie = np.empty((textes.shape[0], k), dtype=np.int32)
    for debut in range(0, textes.shape[0], 256):
        bloc = textes[debut : debut + 256].astype(np.float64, copy=False)
        scores = bloc @ images64.T
        sortie[debut : debut + bloc.shape[0]] = np.argsort(-scores, axis=1, kind="stable")[:, :k]
    return sortie


def verifier_departage() -> None:
    scores = np.array([[0.2, 0.9, 0.9, 0.1]], dtype=np.float64)
    if top_k(np.array([[1.0, 0.0, 0.0, 0.0]]), scores, 2).tolist() != [[1, 2]]:
        raise AssertionError("le départage stable ne garde pas le plus petit indice")
    eval_ = evaluer()
    eval_.verifier_metriques()


def indices_sous_ensemble(ids: list[str], chemins: list[Path]) -> dict:
    réguliers = [i for i in range(len(ids)) if i % PAS_IMAGES == 0]
    ratios = []
    for indice, chemin in enumerate(chemins):
        from PIL import Image

        with Image.open(chemin) as image:
            largeur, hauteur = image.size
        ratios.append((largeur / hauteur, indice, largeur, hauteur))
    plus_larges = [item[1] for item in sorted(ratios, reverse=True)[:EXTREMES]]
    plus_hautes = [item[1] for item in sorted(ratios)[:EXTREMES]]
    vus = []
    for indice in réguliers + plus_larges + plus_hautes:
        if indice not in vus:
            vus.append(indice)
    return {
        "regle": (
            f"Indices multiples de {PAS_IMAGES}, plus les {EXTREMES} images les plus larges "
            f"et les {EXTREMES} les plus hautes selon le rapport largeur/hauteur de l'en-tête JPEG. "
            "Règle écrite avant toute comparaison Core ML."
        ),
        "indices": vus,
        "images": [
            {
                "index": indice,
                "id": ids[indice],
                "largeur": ratios[indice][2],
                "hauteur": ratios[indice][3],
            }
            for indice in vus
        ],
    }


def encoder_images_brut(eval_, modele, processeur, chemins: list[Path], appareil, lot: int = 8):
    import torch
    from PIL import Image

    bruts = []
    normes = []
    with torch.inference_mode():
        for debut in range(0, len(chemins), lot):
            images = []
            for chemin in chemins[debut : debut + lot]:
                with Image.open(chemin) as image:
                    images.append(image.convert("RGB"))
            pixels = processeur(images=images, return_tensors="pt")["pixel_values"]
            sortie = modele.get_image_features(pixel_values=pixels.to(appareil))
            brut = eval_.sortie_vecteur(sortie).float()
            norme = eval_.normaliser(sortie)
            bruts.append(brut.cpu().numpy().astype(np.float32))
            normes.append(norme.cpu().numpy().astype(np.float32))
            print(f"  images référence {min(debut + lot, len(chemins))} / {len(chemins)}", flush=True)
    return np.concatenate(bruts), np.concatenate(normes)


def encoder_textes_brut(eval_, modele, processeur, textes: list[str], appareil, lot: int = 32):
    import torch

    bruts = []
    normes = []
    identifiants = []
    masques = []
    with torch.inference_mode():
        for debut in range(0, len(textes), lot):
            bloc = textes[debut : debut + lot]
            entrees = eval_.preparer_identifiants(processeur, bloc, False, False)
            identifiants.append(entrees["input_ids"].cpu().numpy().astype(np.int32))
            masques.append(entrees["attention_mask"].cpu().numpy().astype(np.int32))
            paquet = eval_.vers_texte(entrees, appareil, True)
            sortie = modele.get_text_features(**paquet)
            brut = eval_.sortie_vecteur(sortie).float()
            norme = eval_.normaliser(sortie)
            bruts.append(brut.cpu().numpy().astype(np.float32))
            normes.append(norme.cpu().numpy().astype(np.float32))
    return (
        np.concatenate(identifiants),
        np.concatenate(masques),
        np.concatenate(bruts),
        np.concatenate(normes),
    )


def controler_jetons(eval_, processeur) -> dict:
    import torch

    details = {}
    for phrase in SONDES:
        entrees = eval_.preparer_identifiants(processeur, [phrase], False, False)
        ids = entrees["input_ids"][0].tolist()
        masque = entrees["attention_mask"][0].tolist()
        details[phrase[:80]] = {
            "ids": ids,
            "masque": masque,
            "dernier": ids[-1],
            "longueur_masque": int(sum(masque)),
        }
    bonjour = details["BONJOUR"]["ids"]
    minuscules = details["bonjour"]["ids"]
    velo = details["un vélo"]["ids"]
    velo_point = details["un vélo."]["ids"]
    longue = details[("mot " * 200)[:80]]
    jetoniseur = processeur.tokenizer
    controles = {
        "classe": type(jetoniseur).__name__,
        "eos": int(jetoniseur.eos_token_id),
        "pad": int(jetoniseur.pad_token_id),
        "bos": None if jetoniseur.bos_token_id is None else int(jetoniseur.bos_token_id),
        "do_lower_case": bool(getattr(jetoniseur, "do_lower_case", False)),
        "minuscules_identiques": bonjour == minuscules,
        "ponctuation_finale_sans_effet": velo == velo_point,
        "longueur": all(len(item["ids"]) == LONGUEUR for item in details.values()),
        "dernier_est_eos": all(item["dernier"] == int(jetoniseur.eos_token_id) for item in details.values()),
        "pad_egal_eos": int(jetoniseur.pad_token_id) == int(jetoniseur.eos_token_id) == 1,
        "troncature_longueur_64": longue["longueur_masque"] == LONGUEUR and longue["dernier"] == 1,
        "remplissage_court": details["a"]["longueur_masque"] < LONGUEUR and details["a"]["masque"][-1] == 0,
        "apostrophe_presente_dans_la_phrase": "d'un" in details,
    }
    if not all(controles[cle] for cle in (
        "minuscules_identiques",
        "ponctuation_finale_sans_effet",
        "longueur",
        "dernier_est_eos",
        "pad_egal_eos",
        "troncature_longueur_64",
        "remplissage_court",
    )):
        raise RuntimeError(f"le processeur de référence ne tient pas le contrat mSigLIP : {controles}")
    return {"controles": controles, "exemples": {cle: valeur for cle, valeur in details.items()}}


def choisir_appareil(eval_, modele, processeur, chemins, stockes):
    import torch

    essais = []
    for nom in ("cpu", "mps"):
        if nom == "mps" and not torch.backends.mps.is_available():
            continue
        appareil = torch.device(nom)
        modele.to(appareil)
        _, normes = encoder_images_brut(eval_, modele, processeur, chemins[:8], appareil, lot=8)
        ecart = float(np.max(np.abs(normes - stockes[:8])))
        essais.append({"appareil": nom, "ecart_absolu_max_8": ecart})
        print(f"concordance {nom} : {ecart:.3e}", flush=True)
        if ecart <= 1e-4:
            return appareil, essais
    raise RuntimeError(f"la référence relancée ne retrouve pas les vecteurs de l'étape 1 : {essais}")


def cmd_reference(args) -> None:
    import torch

    bloquer_reseau()
    verifier_departage()
    info = verifier_poids()
    eval_ = evaluer()
    torch.set_grad_enabled(False)
    ids, requetes = eval_.lire_requetes(ETAPE1)
    chemins = eval_.chemins_images(ETAPE1, ids)
    stockes = np.load(ETAPE1 / "vecteurs" / "msiglip" / "images.npy")
    if stockes.shape != (len(ids), DIMENSION):
        raise RuntimeError(f"vecteurs image inattendus : {stockes.shape}")
    modele, processeur = eval_.charger_modele(Path(info["dossier"]), torch.device("cpu"))
    sondes = controler_jetons(eval_, processeur)
    appareil, essais = choisir_appareil(eval_, modele, processeur, chemins, stockes)
    destination = ETAPE2 / "reference"
    destination.mkdir(parents=True, exist_ok=True)
    ecrire_json(destination / "sondes.json", sondes)
    ids_s, masque_s, bruts_s, normes_s = encoder_textes_brut(eval_, modele, processeur, list(SONDES), appareil, lot=4)
    np.save(destination / "sondes-ids.npy", ids_s)
    np.save(destination / "sondes-masque.npy", masque_s)
    np.save(destination / "sondes-bruts.npy", bruts_s)
    ecrire_json(destination / "concordance-appareil.json", {"essais": essais, "retenu": str(appareil)})

    if args.portee == "sous-ensemble":
        choix = indices_sous_ensemble(ids, chemins)
        ecrire_json(destination / "sous-ensemble.json", choix)
        retenus = [chemins[i] for i in choix["indices"]]
        from PIL import Image

        pixels = []
        for chemin in retenus:
            with Image.open(chemin) as image:
                photo = image.convert("RGB")
            pixels.append(processeur(images=[photo], return_tensors="pt")["pixel_values"][0].numpy())
        np.save(destination / "pixels-sous.npy", np.stack(pixels).astype(np.float32))
        bruts, normes = encoder_images_brut(eval_, modele, processeur, retenus, appareil)
        np.save(destination / "images-brutes-sous.npy", bruts)
        ecart = float(np.max(np.abs(normes - stockes[choix["indices"]])))
        ecrire_json(destination / "concordance-sous.json", {"ecart_absolu_max": ecart, "n": len(choix["indices"])})
        if ecart > 1e-4:
            raise RuntimeError(f"sous-ensemble non concordant : {ecart}")
        for langue in ("fr", "en"):
            liste = [item for item in requetes[langue] if item["image_index"] in set(choix["indices"])]
            textes = [item["texte"] for item in liste]
            identifiants, masques, bruts_t, normes_t = encoder_textes_brut(eval_, modele, processeur, textes, appareil)
            np.save(destination / f"textes-{langue}-sous-ids.npy", identifiants)
            np.save(destination / f"textes-{langue}-sous-masque.npy", masques)
            np.save(destination / f"textes-{langue}-sous-bruts.npy", bruts_t)
            stockes_t = np.load(ETAPE1 / "vecteurs" / "msiglip" / f"textes-{langue}.npy")
            positions = [i for i, item in enumerate(requetes[langue]) if item["image_index"] in set(choix["indices"])]
            ecart_t = float(np.max(np.abs(normes_t - stockes_t[positions])))
            ecrire_json(
                destination / f"textes-{langue}-sous.json",
                {"positions": positions, "ecart_absolu_max": ecart_t, "n": len(positions)},
            )
            if ecart_t > 1e-4:
                raise RuntimeError(f"textes {langue} non concordants : {ecart_t}")
        print("référence sous-ensemble écrite", flush=True)
        return

    bruts, normes = encoder_images_brut(eval_, modele, processeur, chemins, appareil)
    np.save(destination / "images-brutes.npy", bruts)
    ecart = float(np.max(np.abs(normes - stockes)))
    ecrire_json(destination / "concordance-images.json", {"ecart_absolu_max": ecart, "n": len(ids)})
    if ecart > 1e-4:
        raise RuntimeError(f"images complètes non concordantes : {ecart}")
    for langue in ("fr", "en"):
        textes = [item["texte"] for item in requetes[langue]]
        identifiants, masques, bruts_t, normes_t = encoder_textes_brut(eval_, modele, processeur, textes, appareil)
        np.save(destination / f"textes-{langue}-ids.npy", identifiants)
        np.save(destination / f"textes-{langue}-masque.npy", masques)
        np.save(destination / f"textes-{langue}-bruts.npy", bruts_t)
        stockes_t = np.load(ETAPE1 / "vecteurs" / "msiglip" / f"textes-{langue}.npy")
        ecart_t = float(np.max(np.abs(normes_t - stockes_t)))
        ecrire_json(destination / f"concordance-textes-{langue}.json", {"ecart_absolu_max": ecart_t, "n": len(textes)})
        if ecart_t > 1e-4:
            raise RuntimeError(f"textes {langue} complets non concordants : {ecart_t}")
        print(f"textes {langue} : écart {ecart_t:.3e}", flush=True)
    print("référence complète écrite", flush=True)


class Collecte:
    def __init__(self):
        import logging

        self.lignes = []
        self.handler = logging.Handler()
        self.handler.emit = lambda record: self.lignes.append(logging.Formatter("%(levelname)s %(name)s: %(message)s").format(record))


def compter_operations(programme) -> dict:
    compte = Counter()

    def marcher(operations):
        for operation in operations:
            compte[operation.op_type] += 1
            for bloc in getattr(operation, "blocks", None) or []:
                marcher(bloc.operations)

    marcher(programme.functions["main"].operations)
    suspects = [nom for nom in compte if any(mot in nom.lower() for mot in ("quant", "palette", "compress", "lut"))]
    return {"operations": dict(sorted(compte.items())), "operations_quantification": suspects}


def convertir_module(module, exemple, entrees, precision: str, destination: Path, description: str) -> dict:
    import coremltools as ct
    import logging
    import torch

    destination.parent.mkdir(parents=True, exist_ok=True)
    journal = destination.with_suffix(".log")
    cibles = [nom for nom in dir(ct.target) if nom.startswith("macOS")]
    nom_cible = max(cibles, key=lambda nom: int("".join(ch for ch in nom if ch.isdigit()) or "0"))
    cible = getattr(ct.target, nom_cible)
    prec = ct.precision.FLOAT16 if precision == "fp16" else ct.precision.FLOAT32
    collecte = Collecte()
    logger = logging.getLogger("coremltools")
    logger.addHandler(collecte.handler)
    logger.setLevel(logging.INFO)
    avertissements = []
    debut = time.perf_counter()
    with warnings.catch_warnings(record=True) as enregistres:
        warnings.simplefilter("always")
        with torch.no_grad():
            trace = torch.jit.trace(module, exemple, strict=False, check_trace=False)
        modele = ct.convert(
            trace,
            convert_to="mlprogram",
            compute_precision=prec,
            minimum_deployment_target=cible,
            inputs=entrees,
            outputs=[
                ct.TensorType(name="embedding"),
                ct.TensorType(name="embedding_normalise"),
            ],
        )
        for item in enregistres:
            avertissements.append(f"{item.category.__name__}: {item.message}")
    duree = time.perf_counter() - debut
    modele.short_description = description
    modele.author = "Google, conversion locale MediaHub étape 2"
    modele.license = "Apache-2.0"
    modele.user_defined_metadata = {
        "depot": DEPOT,
        "revision": REVISION,
        "sha256_safetensors": SHA256_POIDS,
        "precision": precision,
        "quantification_supplementaire": "aucune",
        "lot": "1",
    }
    modele.save(str(destination))
    ops = compter_operations(modele._mil_program)
    poids = list(destination.rglob("weight.bin"))
    journal.write_text("\n".join(collecte.lignes + avertissements), encoding="utf-8")
    logger.removeHandler(collecte.handler)
    return {
        "paquet": str(destination),
        "precision": precision,
        "cible": nom_cible,
        "cibles_disponibles": cibles,
        "conversion_s": duree,
        "octets_paquet": taille_arbre(destination),
        "octets_poids": poids[0].stat().st_size if poids else None,
        "sha256_poids": empreinte(poids[0]) if poids else None,
        "avertissements": avertissements,
        "journal_lignes": len(collecte.lignes),
        **ops,
    }


def emballer_image(vision):
    import torch
    from torch import nn

    class Encodeur(nn.Module):
        def __init__(self, tour):
            super().__init__()
            self.vision = tour

        def forward(self, pixel_values):
            brut = self.vision(pixel_values, interpolate_pos_encoding=False).pooler_output
            brut = brut.float()
            return brut, brut / brut.norm(p=2, dim=-1, keepdim=True).clamp_min(1e-12)

    return Encodeur(vision).eval()


def tete_explicite(head):
    import torch
    from torch import nn

    class Tete(nn.Module):
        def __init__(self, origine):
            super().__init__()
            attention = origine.attention
            self.probe = nn.Parameter(origine.probe.detach().clone())
            self.layernorm = origine.layernorm
            self.mlp = origine.mlp
            self.num_heads = attention.num_heads
            self.in_proj_weight = nn.Parameter(attention.in_proj_weight.detach().clone())
            self.in_proj_bias = nn.Parameter(attention.in_proj_bias.detach().clone())
            self.out_proj = nn.Linear(attention.embed_dim, attention.embed_dim, bias=True)
            with torch.no_grad():
                self.out_proj.weight.copy_(attention.out_proj.weight)
                self.out_proj.bias.copy_(attention.out_proj.bias)

        def forward(self, hidden_state):
            lot, longueur, largeur = hidden_state.shape
            tetes = self.num_heads
            dimension = largeur // tetes
            sonde = self.probe.repeat(lot, 1, 1)
            poids = self.in_proj_weight
            biais = self.in_proj_bias
            requete = nn.functional.linear(sonde, poids[:largeur], biais[:largeur])
            cle = nn.functional.linear(hidden_state, poids[largeur : 2 * largeur], biais[largeur : 2 * largeur])
            valeur = nn.functional.linear(hidden_state, poids[2 * largeur :], biais[2 * largeur :])

            def forme(tenseur, positions):
                return tenseur.view(lot, positions, tetes, dimension).transpose(1, 2)

            requete = forme(requete, 1)
            cle = forme(cle, longueur)
            valeur = forme(valeur, longueur)
            attention = torch.matmul(requete, cle.transpose(-2, -1)) * (dimension ** -0.5)
            attention = torch.softmax(attention, dim=-1)
            sortie = torch.matmul(attention, valeur).transpose(1, 2).contiguous().view(lot, 1, largeur)
            sortie = self.out_proj(sortie)
            sortie = sortie + self.mlp(self.layernorm(sortie))
            return sortie[:, 0]

    return Tete(head).eval()


def emballer_texte(texte):
    import torch
    from torch import nn

    class Encodeur(nn.Module):
        def __init__(self, tour):
            super().__init__()
            self.texte = tour

        def forward(self, input_ids, attention_mask):
            brut = self.texte(
                input_ids=input_ids.to(dtype=torch.long),
                attention_mask=attention_mask.to(dtype=torch.long),
            ).pooler_output
            brut = brut.float()
            return brut, brut / brut.norm(p=2, dim=-1, keepdim=True).clamp_min(1e-12)

    return Encodeur(texte).eval()


def fumer_image(mlmodel, module, pixels: np.ndarray) -> float:
    import torch

    with torch.no_grad():
        attendu = module(torch.from_numpy(pixels))[0].cpu().numpy()
    obtenu = mlmodel.predict({"pixel_values": pixels})
    return float(cosinus_lignes(attendu, np.array(obtenu["embedding"], dtype=np.float32).reshape(1, -1))[0])


def cmd_convertir(args) -> None:
    import coremltools as ct
    import torch
    from PIL import Image

    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    info = verifier_poids()
    eval_ = evaluer()
    if hasattr(torch.backends, "mha"):
        torch.backends.mha.set_fastpath_enabled(False)
    torch.set_grad_enabled(False)
    print("chargement du modèle PyTorch", flush=True)
    modele, processeur = eval_.charger_modele(Path(info["dossier"]), torch.device("cpu"))
    if modele.config.model_type != "siglip":
        raise RuntimeError(modele.config.model_type)
    if int(modele.config.text_config.vocab_size) != 250000:
        raise RuntimeError("vocabulaire inattendu, possible mélange avec SigLIP 2")
    if int(modele.config.vision_config.image_size) != 256:
        raise RuntimeError("taille d'image inattendue")
    if int(processeur.image_processor.resample) != 3:
        raise RuntimeError("l'interpolation n'est pas bicubique")
    dossier = ETAPE2 / "modeles"
    dossier.mkdir(parents=True, exist_ok=True)
    manifeste = {
        "info_poids": info,
        "versions": {
            "torch": torch.__version__,
            "transformers": __import__("transformers").__version__,
            "coremltools": ct.__version__,
            "numpy": np.__version__,
        },
        "machine": machine(),
        "exclus": ["logit_scale", "logit_bias", "classification", "probabilite sigmoide"],
        "fastpath_mha": False,
        "encodeurs": {},
    }
    ids, _ = eval_.lire_requetes(ETAPE1)
    chemin = eval_.chemins_images(ETAPE1, ids)[0]
    with Image.open(chemin) as photo:
        pixels = processeur(images=[photo.convert("RGB")], return_tensors="pt")["pixel_values"].numpy().astype(np.float32)

    if args.encodeur in ("image", "tous"):
        vision = modele.vision_model
        enveloppe = emballer_image(vision)
        print("conversion image", flush=True)
        rapport = convertir_module(
            enveloppe,
            (torch.from_numpy(pixels),),
            [ct.TensorType(name="pixel_values", shape=(1, 3, TAILLE, TAILLE), dtype=np.float32)],
            args.precision,
            dossier / f"image-{args.precision}.mlpackage",
            "Encodeur d'image mSigLIP, lot 1, sans logit.",
        )
        charge = ct.models.MLModel(str(dossier / f"image-{args.precision}.mlpackage"))
        rapport["fumee_cosinus_contre_eager"] = fumer_image(charge, enveloppe, pixels)
        print(f"fumée image {rapport['fumee_cosinus_contre_eager']:.6f}", flush=True)
        if rapport["fumee_cosinus_contre_eager"] < 0.98 and args.precision == "fp16":
            print("fumée basse, essai avec tête d'attention explicite", flush=True)
            entree_tete = torch.randn(1, 256, 768)
            origine_tete = vision.head
            with torch.no_grad():
                avant = origine_tete(entree_tete)
                nouvelle_tete = tete_explicite(origine_tete)
                apres = nouvelle_tete(entree_tete)
            ecart_tete = float((avant - apres).abs().max())
            rapport["ecart_tete_explicite"] = ecart_tete
            if ecart_tete < 1e-4:
                vision.head = nouvelle_tete
                enveloppe = emballer_image(vision)
                rapport_tete = convertir_module(
                    enveloppe,
                    (torch.from_numpy(pixels),),
                    [ct.TensorType(name="pixel_values", shape=(1, 3, TAILLE, TAILLE), dtype=np.float32)],
                    args.precision,
                    dossier / f"image-{args.precision}-tete.mlpackage",
                    "Encodeur d'image mSigLIP, tête d'attention réécrite à l'identique.",
                )
                charge = ct.models.MLModel(str(dossier / f"image-{args.precision}-tete.mlpackage"))
                rapport_tete["fumee_cosinus_contre_eager"] = fumer_image(charge, enveloppe, pixels)
                rapport["essai_tete"] = rapport_tete
                if rapport_tete["fumee_cosinus_contre_eager"] > rapport["fumee_cosinus_contre_eager"]:
                    manifeste["encodeurs"]["image"] = rapport_tete
                    manifeste["image_retenu"] = str(dossier / f"image-{args.precision}-tete.mlpackage")
                else:
                    manifeste["encodeurs"]["image"] = rapport
                    manifeste["image_retenu"] = str(dossier / f"image-{args.precision}.mlpackage")
            else:
                manifeste["encodeurs"]["image"] = rapport
                manifeste["image_retenu"] = str(dossier / f"image-{args.precision}.mlpackage")
        else:
            manifeste["encodeurs"]["image"] = rapport
            manifeste["image_retenu"] = str(dossier / f"image-{args.precision}.mlpackage")
        del charge

    if args.encodeur in ("texte", "tous"):
        print("conversion texte", flush=True)
        entrees = eval_.preparer_identifiants(processeur, ["un vélo"], False, False)
        ids_np = entrees["input_ids"].numpy().astype(np.int32)
        masque_np = entrees["attention_mask"].numpy().astype(np.int32)
        enveloppe = emballer_texte(modele.text_model)
        rapport = convertir_module(
            enveloppe,
            (torch.from_numpy(ids_np), torch.from_numpy(masque_np)),
            [
                ct.TensorType(name="input_ids", shape=(1, LONGUEUR), dtype=np.int32),
                ct.TensorType(name="attention_mask", shape=(1, LONGUEUR), dtype=np.int32),
            ],
            args.precision,
            dossier / f"texte-{args.precision}.mlpackage",
            "Encodeur de texte mSigLIP, lot 1, masque compris, sans logit.",
        )
        charge = ct.models.MLModel(str(dossier / f"texte-{args.precision}.mlpackage"))
        with torch.no_grad():
            attendu = enveloppe(torch.from_numpy(ids_np), torch.from_numpy(masque_np))[0].numpy()
        obtenu = np.array(charge.predict({"input_ids": ids_np, "attention_mask": masque_np})["embedding"], dtype=np.float32)
        rapport["fumee_cosinus_contre_eager"] = float(cosinus_lignes(attendu, obtenu.reshape(1, -1))[0])
        print(f"fumée texte {rapport['fumee_cosinus_contre_eager']:.6f}", flush=True)
        manifeste["encodeurs"]["texte"] = rapport
        manifeste["texte_retenu"] = str(dossier / f"texte-{args.precision}.mlpackage")
    ecrire_json(dossier / f"manifeste-{args.precision}.json", manifeste)
    print(f"manifeste écrit : {dossier / f'manifeste-{args.precision}.json'}", flush=True)


def lire_vecteur_sortie(sortie, nom: str) -> np.ndarray:
    return np.array(sortie[nom], dtype=np.float32).reshape(-1)


def predire_image(modele, pixels: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    bruts = np.empty((pixels.shape[0], DIMENSION), dtype=np.float32)
    normes = np.empty_like(bruts)
    for indice in range(pixels.shape[0]):
        lot = np.ascontiguousarray(pixels[indice : indice + 1])
        sortie = modele.predict({"pixel_values": lot})
        bruts[indice] = lire_vecteur_sortie(sortie, "embedding")
        normes[indice] = lire_vecteur_sortie(sortie, "embedding_normalise")
        if indice % 100 == 0:
            print(f"  coreml images {indice} / {pixels.shape[0]}", flush=True)
    return bruts, normes


def predire_texte(modele, identifiants: np.ndarray, masque: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    bruts = np.empty((identifiants.shape[0], DIMENSION), dtype=np.float32)
    normes = np.empty_like(bruts)
    for indice in range(identifiants.shape[0]):
        sortie = modele.predict({
            "input_ids": np.ascontiguousarray(identifiants[indice : indice + 1]),
            "attention_mask": np.ascontiguousarray(masque[indice : indice + 1]),
        })
        bruts[indice] = lire_vecteur_sortie(sortie, "embedding")
        normes[indice] = lire_vecteur_sortie(sortie, "embedding_normalise")
        if indice % 200 == 0:
            print(f"  coreml textes {indice} / {identifiants.shape[0]}", flush=True)
    return bruts, normes


def rappel_par_k(eval_, textes, images, positifs) -> dict:
    rangs = eval_.calculer_rangs(textes, images, positifs)
    return {f"rappel_{k}": eval_.rappel(rangs, k) for k in (1, 5, 10)} | {"rangs": rangs}


def baisse_inexpliquee(rangs_py, rangs_cm, scores_py, positifs, k: int) -> dict:
    dedans_py = rangs_py <= k
    dedans_cm = rangs_cm <= k
    change = dedans_py != dedans_cm
    ecarts = np.zeros(rangs_py.shape[0], dtype=np.float64)
    for indice in np.flatnonzero(change):
        score_pos = scores_py[indice, positifs[indice]]
        ordre = np.argsort(-scores_py[indice], kind="stable")
        score_seuil = scores_py[indice, ordre[k - 1]]
        ecarts[indice] = abs(float(score_pos - score_seuil))
    reel = change & (ecarts > SEUIL_EXAEQUO)
    presque = change & (ecarts <= SEUIL_EXAEQUO) & (ecarts > 0)
    ajuste = dedans_cm.copy()
    ajuste[presque] = dedans_py[presque]
    return {
        "k": k,
        "rappel_python": float(dedans_py.mean()),
        "rappel_coreml": float(dedans_cm.mean()),
        "baisse": float(dedans_py.mean() - dedans_cm.mean()),
        "baisse_hors_ex_aequo": float(dedans_py.mean() - ajuste.mean()),
        "requetes_changees": int(change.sum()),
        "requetes_ex_aequo": int(presque.sum()),
        "requetes_ecart_reel": int(reel.sum()),
    }


def combinaisons(eval_, images_py, textes_py, images_cm, textes_cm, positifs) -> dict:
    plans = {
        "python": (textes_py, images_py),
        "image_coreml_texte_python": (textes_py, images_cm),
        "image_python_texte_coreml": (textes_cm, images_py),
        "coreml": (textes_cm, images_cm),
    }
    rappels = {}
    rangs = {}
    for nom, (textes, images) in plans.items():
        detail = rappel_par_k(eval_, textes, images, positifs)
        rangs[nom] = detail.pop("rangs")
        rappels[nom] = detail
    tops_py = top_k(textes_py, images_py)
    recouvrements = {}
    for nom in ("image_coreml_texte_python", "image_python_texte_coreml", "coreml"):
        textes, images = plans[nom]
        tops = top_k(textes, images)
        parts = np.array([len(set(a.tolist()) & set(b.tolist())) / 10 for a, b in zip(tops_py, tops)], dtype=np.float64)
        recouvrements[nom] = {
            "moyen": float(parts.mean()),
            "minimum": float(parts.min()),
            "percentiles": percentilles(parts),
            "requetes_sous_0_9": int(np.sum(parts < 0.9)),
            "requetes_incompletes": int(np.sum(parts < 1)),
        }
    scores_py = textes_py.astype(np.float64) @ images_py.astype(np.float64).T
    frontieres = {
        nom: [baisse_inexpliquee(rangs["python"], rangs[nom], scores_py, positifs, k) for k in (1, 5, 10)]
        for nom in ("image_coreml_texte_python", "image_python_texte_coreml", "coreml")
    }
    return {"rappels": rappels, "recouvrement_top10": recouvrements, "frontieres": frontieres}


def pires(cos: np.ndarray, meta: list[dict], n: int = 8) -> list[dict]:
    ordre = np.argsort(cos)[:n]
    return [meta[int(i)] | {"cosinus": float(cos[int(i)])} for i in ordre]


def cmd_fidelite(args) -> None:
    import coremltools as ct

    bloquer_reseau()
    verifier_departage()
    eval_ = evaluer()
    manifeste = json.loads((ETAPE2 / "modeles" / f"manifeste-{args.precision}.json").read_text(encoding="utf-8"))
    reference = ETAPE2 / "reference"
    ids, requetes = eval_.lire_requetes(ETAPE1)
    stockes_images = np.load(ETAPE1 / "vecteurs" / "msiglip" / "images.npy")
    if args.portee == "sous-ensemble":
        choix = json.loads((reference / "sous-ensemble.json").read_text(encoding="utf-8"))
        indices = np.array(choix["indices"], dtype=np.int32)
        pixels = np.load(reference / "pixels-sous.npy")
        bruts_py = np.load(reference / "images-brutes-sous.npy")
        images_stockees = stockes_images[indices]
        textes = {}
        for langue in ("fr", "en"):
            meta = json.loads((reference / f"textes-{langue}-sous.json").read_text(encoding="utf-8"))
            textes[langue] = {
                "ids": np.load(reference / f"textes-{langue}-sous-ids.npy"),
                "masque": np.load(reference / f"textes-{langue}-sous-masque.npy"),
                "bruts": np.load(reference / f"textes-{langue}-sous-bruts.npy"),
                "stockes": np.load(ETAPE1 / "vecteurs" / "msiglip" / f"textes-{langue}.npy")[meta["positions"]],
                "positions": meta["positions"],
                "requetes": [requetes[langue][i] for i in meta["positions"]],
            }
        correspondance = {int(indice): position for position, indice in enumerate(indices.tolist())}
    else:
        indices = np.arange(len(ids))
        from PIL import Image

        chemins = eval_.chemins_images(ETAPE1, ids)
        modele_py, processeur = None, None
        # Les pixels du corpus complet sont recalculés ici seulement après
        # avoir vérifié qu'ils reproduisent le sous-ensemble enregistré.
        sys.path.insert(0, str(SORTIE))
        import transformers
        from transformers import AutoProcessor

        processeur = AutoProcessor.from_pretrained(ETAPE1 / "modeles" / "msiglip", local_files_only=True)
        pixels_controle = np.load(reference / "pixels-sous.npy")
        choix = json.loads((reference / "sous-ensemble.json").read_text(encoding="utf-8"))
        recalcules = []
        for indice in choix["indices"][:8]:
            with Image.open(eval_.chemins_images(ETAPE1, ids)[indice]) as photo:
                recalcules.append(processeur(images=[photo.convert("RGB")], return_tensors="pt")["pixel_values"][0].numpy())
        ecart_pixels = float(np.max(np.abs(np.stack(recalcules) - pixels_controle[:8])))
        if ecart_pixels != 0:
            raise RuntimeError(f"le processeur de l'étape 2 ne reproduit pas les pixels : {ecart_pixels}")
        pixels = np.empty((len(ids), 3, TAILLE, TAILLE), dtype=np.float32)
        for indice, chemin in enumerate(chemins):
            with Image.open(chemin) as photo:
                pixels[indice] = processeur(images=[photo.convert("RGB")], return_tensors="pt")["pixel_values"][0].numpy()
            if indice % 400 == 0:
                print(f"  pixels {indice}", flush=True)
        bruts_py = np.load(reference / "images-brutes.npy")
        images_stockees = stockes_images
        textes = {}
        for langue in ("fr", "en"):
            textes[langue] = {
                "ids": np.load(reference / f"textes-{langue}-ids.npy"),
                "masque": np.load(reference / f"textes-{langue}-masque.npy"),
                "bruts": np.load(reference / f"textes-{langue}-bruts.npy"),
                "stockes": np.load(ETAPE1 / "vecteurs" / "msiglip" / f"textes-{langue}.npy"),
                "requetes": requetes[langue],
            }
        correspondance = {indice: indice for indice in range(len(ids))}
        del modele_py

    print("chargement Core ML image", flush=True)
    image_ml = ct.models.MLModel(manifeste["image_retenu"])
    bruts_cm, normes_modele = predire_image(image_ml, pixels)
    del image_ml
    images_cm = normaliser_lignes(bruts_cm)
    print("chargement Core ML texte", flush=True)
    texte_ml = ct.models.MLModel(manifeste["texte_retenu"])
    resultat = {
        "portee": args.portee,
        "precision": args.precision,
        "regle": REGLE,
        "image": {
            "avant_normalisation": resume_vecteurs(bruts_py, bruts_cm),
            "apres_normalisation_externe": resume_vecteurs(images_stockees, images_cm),
            "normalisation_interne": resume_vecteurs(images_stockees, normes_modele),
        },
        "texte": {},
        "langues": {},
    }
    for langue, bloc in textes.items():
        bruts_t, normes_t = predire_texte(texte_ml, bloc["ids"], bloc["masque"])
        textes_cm = normaliser_lignes(bruts_t)
        positifs = np.array([correspondance[item["image_index"]] for item in bloc["requetes"]], dtype=np.int32)
        resultat["texte"][langue] = {
            "avant_normalisation": resume_vecteurs(bloc["bruts"], bruts_t),
            "apres_normalisation_externe": resume_vecteurs(bloc["stockes"], textes_cm),
            "normalisation_interne": resume_vecteurs(bloc["stockes"], normes_t),
        }
        resultat["langues"][langue] = combinaisons(eval_, images_stockees, bloc["stockes"], images_cm, textes_cm, positifs)
        cos = cosinus_lignes(bloc["stockes"], textes_cm)
        resultat["texte"][langue]["pires"] = pires(
            cos,
            [
                {
                    "langue": langue,
                    "image_id": item["image_id"],
                    "texte": item["texte"][:180],
                }
                for item in bloc["requetes"]
            ],
        )
    del texte_ml
    cos_images = cosinus_lignes(images_stockees, images_cm)
    resultat["image"]["pires"] = pires(
        cos_images,
        [{"index": int(indices[i]), "id": ids[int(indices[i])]} for i in range(len(indices))],
    )
    if args.portee == "complet":
        resultat["verdict"] = decider(resultat)
        ecrire_json(SORTIE / "resultats.json", resultat)
    ecrire_json(ETAPE2 / f"fidelite-{args.portee}.json", resultat)
    image = resultat["image"]["apres_normalisation_externe"]
    print(
        f"{args.portee} image cosinus moyen {image['cosinus_moyen']:.6f} min {image['cosinus_min']:.6f}",
        flush=True,
    )
    if args.portee == "complet":
        print(f"verdict : {resultat['verdict']['issue']}", flush=True)


def decider(resultat: dict) -> dict:
    motifs = []
    echec = False
    limites = False

    def tenir_cosinus(nom, bloc):
        nonlocal echec, limites
        moyen = bloc["cosinus_moyen"]
        minimal = bloc["cosinus_min"]
        if moyen < COSINUS_MIN_VALIDE or minimal < COSINUS_MIN_VECTEUR_ECHEC:
            echec = True
            motifs.append(f"{nom} : cosinus moyen {moyen:.4f}, minimum {minimal:.4f}.")
        elif minimal < COSINUS_MIN_VECTEUR_LIMITE:
            limites = True
            motifs.append(f"{nom} : cosinus minimum {minimal:.4f}, sous 0,95.")

    for langue in ("fr", "en"):
        tenir_cosinus(f"texte {langue}", resultat["texte"][langue]["apres_normalisation_externe"])
        interne = resultat["texte"][langue]["normalisation_interne"]["cosinus_moyen"]
        if interne < COSINUS_MIN_VALIDE:
            limites = True
            motifs.append(f"normalisation interne du texte {langue} : {interne:.4f}.")
    tenir_cosinus("image", resultat["image"]["apres_normalisation_externe"])
    if resultat["image"]["normalisation_interne"]["cosinus_moyen"] < COSINUS_MIN_VALIDE:
        limites = True
        motifs.append("normalisation interne de l'image sous 0,99.")
    for langue, bloc in resultat["langues"].items():
        for nom, recouvrement in bloc["recouvrement_top10"].items():
            if recouvrement["moyen"] < RECOUVREMENT_MIN:
                echec = True
                motifs.append(f"{langue} {nom} : recouvrement {recouvrement['moyen']:.3f}.")
        for frontiere in bloc["frontieres"]["coreml"]:
            baisse = frontiere["baisse_hors_ex_aequo"]
            if baisse >= BAISSE_RAPPEL_ECHEC:
                echec = True
                motifs.append(f"{langue} rappel {frontiere['k']} : baisse hors ex æquo {baisse:.4f}.")
            elif baisse >= BAISSE_RAPPEL_LIMITE:
                limites = True
                motifs.append(f"{langue} rappel {frontiere['k']} : baisse hors ex æquo {baisse:.4f}.")
    if echec:
        issue = "non_validée"
    elif limites:
        issue = "validée_avec_limites"
    else:
        issue = "validée"
    return {"issue": issue, "motifs": motifs or ["Les critères figés sont tenus, sans baisse de rappel notable."]}


def cmd_controles(_args) -> None:
    verifier_departage()
    print("contrôles de départage : passés", flush=True)


def main() -> None:
    analyseur = argparse.ArgumentParser()
    sous = analyseur.add_subparsers(dest="commande", required=True)
    controles = sous.add_parser("controles")
    controles.set_defaults(fonction=cmd_controles)
    reference = sous.add_parser("reference")
    reference.add_argument("--portee", choices=("sous-ensemble", "complet"), required=True)
    reference.set_defaults(fonction=cmd_reference)
    convertir = sous.add_parser("convertir")
    convertir.add_argument("--precision", choices=("fp16", "fp32"), default="fp16")
    convertir.add_argument("--encodeur", choices=("image", "texte", "tous"), default="tous")
    convertir.set_defaults(fonction=cmd_convertir)
    fidelite = sous.add_parser("fidelite")
    fidelite.add_argument("--portee", choices=("sous-ensemble", "complet"), required=True)
    fidelite.add_argument("--precision", choices=("fp16", "fp32"), default="fp16")
    fidelite.set_defaults(fonction=cmd_fidelite)
    args = analyseur.parse_args()
    args.fonction(args)


if __name__ == "__main__":
    main()
