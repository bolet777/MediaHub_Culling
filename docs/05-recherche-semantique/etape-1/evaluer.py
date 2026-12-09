#!/usr/bin/env python3
"""Étape 1 — qualité texte vers image, en français et en anglais.

Deux modèles, dans leur environnement Hugging Face, en float32, sans
conversion Core ML et sans quantification. Corpus : Crossmodal-3600,
légendes humaines brutes. Aucune photothèque personnelle.

Les poids, les images, l'environnement Python et les vecteurs restent
dans le dossier de travail, hors du dépôt. Ce script et les résultats
légers restent dans docs/05-recherche-semantique/etape-1/.
"""

from __future__ import annotations

import argparse
import gc
import hashlib
import json
import os
import platform
import resource
import socket
import subprocess
import sys
import tarfile
import time
import urllib.request
import zipfile
from pathlib import Path

import numpy as np

# --- Cadre fixé avant de voir les scores ------------------------------------

LONGUEUR_TEXTE = 64
DIMENSION_ATTENDUE = 768
TAILLE_IMAGE = 256
LOT_IMAGES = 16
LOT_TEXTES = 32
FUMEE_IMAGES = 128
FUMEE_RAPPEL_MIN = 0.20
BOOTSTRAP = 10_000
GRAINE = 20261208
ECART_MIN = 0.01
RAPPEL_INSUFFISANT = 0.50
K_LISTE = (1, 5, 10)
TOP_EXPLORATOIRE = 8

MODELES = (
    {
        "cle": "siglip2",
        "depot": "google/siglip2-base-patch16-256",
        "revision": "3f9f96cb90da5dbc758b01813f2f6f1aee24c1ab",
        "resample": 2,
        # Le texte est lu à la dernière position. L'entraînement SigLIP
        # remplit avec le jeton de fin (« sticky EOS »). Ici le jeton de
        # remplissage n'est pas celui de fin : on aligne les identifiants
        # avant l'inférence, puis on le vérifie.
        "eos_collant": True,
        "passer_masque": False,
        # tokenizer_config dit do_lower_case, mais GemmaTokenizerFast ne
        # l'applique pas. La mise en minuscules reste à l'appelant.
        "minuscules_avant": True,
    },
    {
        "cle": "msiglip",
        "depot": "google/siglip-base-patch16-256-multilingual",
        "revision": "8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6",
        "resample": 3,
        # Remplissage officiel déjà égal au jeton de fin. La fiche du
        # modèle transmet le masque produit par le processeur.
        "eos_collant": False,
        "passer_masque": True,
        # SiglipTokenizer met déjà en minuscules et retire la ponctuation.
        "minuscules_avant": False,
    },
)

COMMIT_CORPUS = "ad44c380c86cb1240666361caabaf5684507d0ef"
URL_LEGENDE = (
    "https://raw.githubusercontent.com/google/crossmodal-3600/"
    f"{COMMIT_CORPUS}/web-data/captions.zip"
)
URL_ATTRIBUTIONS = (
    "https://raw.githubusercontent.com/google/crossmodal-3600/"
    f"{COMMIT_CORPUS}/web-data/image_attributions.csv"
)
URL_IMAGES = "https://open-images-dataset.s3.amazonaws.com/crossmodal-3600/images.tgz"

REQUETES = (
    ("objets-scenes", "velo", "un vélo", "a bicycle"),
    ("objets-scenes", "parapluie", "un parapluie", "an umbrella"),
    ("objets-scenes", "rue-hiver", "une rue en hiver", "a street in winter"),
    ("objets-scenes", "montagnes-coucher", "des montagnes au coucher du soleil", "mountains at sunset"),
    ("attributs-couleurs", "voiture-jaune", "une voiture jaune", "a yellow car"),
    ("attributs-couleurs", "porte-bleue", "une porte bleue", "a blue door"),
    ("relations-actions", "canoe-rouge", "une personne près d'un canoë rouge", "a person near a red canoe"),
    ("relations-actions", "chien-plage", "un chien qui court sur une plage", "a dog running on a beach"),
    ("relations-actions", "enfant-chien", "un enfant à côté d'un chien", "a child next to a dog"),
    ("comptage-negation", "trois-chiens", "trois chiens", "three dogs"),
    ("comptage-negation", "rue-sans-voitures", "une rue sans voitures", "a street without cars"),
)

PHRASES_JETONS = (
    "Une personne près d'un canoë rouge",
    "un vélo",
    "BONJOUR",
    "bonjour",
    "d'un",
)


def bloquer_reseau() -> None:
    """Interdit les connexions IP. Les sockets locaux restent utilisables."""
    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    os.environ["HF_DATASETS_OFFLINE"] = "1"
    os.environ["HF_HUB_DISABLE_TELEMETRY"] = "1"
    os.environ["HF_HUB_DISABLE_XET"] = "1"
    os.environ["DO_NOT_TRACK"] = "1"

    reel = socket.socket.connect

    def connect(self, address):
        if isinstance(address, tuple) and address and isinstance(address[0], str):
            raise RuntimeError(f"connexion réseau refusée pendant la mesure : {address}")
        return reel(self, address)

    socket.socket.connect = connect

    def creer(*_args, **_kwargs):
        raise RuntimeError("connexion réseau refusée pendant la mesure")

    socket.create_connection = creer


def desactiver_telemetrie() -> None:
    os.environ["HF_HUB_DISABLE_TELEMETRY"] = "1"
    os.environ["HF_HUB_DISABLE_XET"] = "1"
    os.environ["HF_HUB_ENABLE_HF_TRANSFER"] = "0"
    os.environ["DO_NOT_TRACK"] = "1"
    os.environ["WANDB_DISABLED"] = "true"
    os.environ["TOKENIZERS_PARALLELISM"] = "false"


def json_propre(valeur):
    if isinstance(valeur, dict):
        return {str(k): json_propre(v) for k, v in valeur.items()}
    if isinstance(valeur, (list, tuple)):
        return [json_propre(v) for v in valeur]
    if isinstance(valeur, np.ndarray):
        return valeur.tolist()
    if isinstance(valeur, np.floating):
        return float(valeur)
    if isinstance(valeur, np.integer):
        return int(valeur)
    if isinstance(valeur, Path):
        return str(valeur)
    return valeur


def ecrire_json(chemin: Path, contenu) -> None:
    chemin.parent.mkdir(parents=True, exist_ok=True)
    chemin.write_text(
        json.dumps(json_propre(contenu), ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def empreinte(chemin: Path, bloc: int = 1024 * 1024) -> str:
    hachage = hashlib.sha256()
    with chemin.open("rb") as fichier:
        while True:
            morceau = fichier.read(bloc)
            if not morceau:
                break
            hachage.update(morceau)
    return hachage.hexdigest()


def taille_arbre(chemin: Path) -> int:
    if not chemin.exists():
        return 0
    if chemin.is_file():
        return chemin.stat().st_size
    total = 0
    for enfant in chemin.rglob("*"):
        if enfant.is_file():
            total += enfant.stat().st_size
    return total


def telecharger(url: str, destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists() and destination.stat().st_size > 0:
        print(f"déjà présent : {destination.name}", flush=True)
        return
    partiel = destination.with_suffix(destination.suffix + ".partiel")
    print(f"téléchargement : {url}", flush=True)
    requete = urllib.request.Request(url, headers={"User-Agent": "MediaHubCulling-etape1/1.0"})
    with urllib.request.urlopen(requete, timeout=120) as reponse, partiel.open("wb") as sortie:
        total = 0
        while True:
            morceau = reponse.read(1024 * 1024)
            if not morceau:
                break
            sortie.write(morceau)
            total += len(morceau)
            if total % (50 * 1024 * 1024) < 1024 * 1024:
                print(f"  {destination.name} : {total / 1e6:.0f} Mo", flush=True)
    partiel.replace(destination)
    print(f"  terminé : {destination.stat().st_size} octets", flush=True)


def extraire_sans_echappement(archive: tarfile.TarFile, dossier: Path) -> None:
    dossier.mkdir(parents=True, exist_ok=True)
    for membre in archive.getmembers():
        if membre.issym() or membre.islnk():
            raise RuntimeError(f"lien refusé dans l'archive : {membre.name}")
        cible = (dossier / membre.name).resolve()
        if dossier.resolve() not in cible.parents and cible != dossier.resolve():
            raise RuntimeError(f"chemin hors dossier refusé : {membre.name}")
    archive.extractall(dossier)


def preparer_corpus(travail: Path) -> dict:
    from PIL import Image, UnidentifiedImageError

    corpus = travail / "corpus"
    corpus.mkdir(parents=True, exist_ok=True)
    zip_legendes = corpus / "captions.zip"
    jsonl = corpus / "captions.jsonl"
    attributions = corpus / "image_attributions.csv"
    archive_images = corpus / "images.tgz"
    dossier_images = corpus / "images"
    telecharger(URL_LEGENDE, zip_legendes)
    telecharger(URL_ATTRIBUTIONS, attributions)
    if not jsonl.exists():
        with zipfile.ZipFile(zip_legendes) as archive:
            noms = archive.namelist()
            if noms != ["captions.jsonl"]:
                raise RuntimeError(f"contenu inattendu de captions.zip : {noms}")
            archive.extract("captions.jsonl", corpus)
    telecharger(URL_IMAGES, archive_images)
    dossier_images.mkdir(parents=True, exist_ok=True)
    if not any(dossier_images.glob("*.jpg")):
        with tarfile.open(archive_images, "r:gz") as archive:
            extraire_sans_echappement(archive, dossier_images)
    jpeg = {p.stem: p for p in dossier_images.rglob("*.jpg")}
    if (dossier_images / "images").is_dir() and not (dossier_images / next(iter(jpeg))).exists():
        pass
    lignes = jsonl.read_text(encoding="utf-8").splitlines()
    ids = []
    comptes = {"en": {}, "fr": {}}
    chaines = {"en": {}, "fr": {}}
    manquantes = []
    illisibles = []
    orientations = {}
    for ligne in lignes:
        objet = json.loads(ligne)
        identifiant = objet["image/key"]
        ids.append(identifiant)
        chemin = jpeg.get(identifiant)
        if chemin is None:
            manquantes.append(identifiant)
            continue
        try:
            with Image.open(chemin) as image:
                image.verify()
            with Image.open(chemin) as image:
                orientation = int(image.getexif().get(274, 1))
        except (UnidentifiedImageError, OSError) as erreur:
            illisibles.append({"id": identifiant, "erreur": str(erreur)})
            continue
        orientations[str(orientation)] = orientations.get(str(orientation), 0) + 1
        for langue in ("en", "fr"):
            legendes = [c for c in objet[langue]["caption"] if isinstance(c, str) and c.strip()]
            comptes[langue][len(legendes)] = comptes[langue].get(len(legendes), 0) + 1
            for legende in legendes:
                chaines[langue].setdefault(legende, set()).add(identifiant)
    doublons = {
        langue: sum(1 for images in table.values() if len(images) > 1)
        for langue, table in chaines.items()
    }
    manifeste = {
        "commit": COMMIT_CORPUS,
        "page": "https://google.github.io/crossmodal-3600/",
        "article": "Thapliyal, Pont-Tuset, Chen, Soricut. EMNLP 2022. ACL Anthology 2022.emnlp-main.45.",
        "licence_annotations": "CC BY 4.0, Google LLC, indiquée sur la page du corpus",
        "licence_images": "CC BY 2.0 pour les 3600 images du fichier d'attributions",
        "urls": {"legendes": URL_LEGENDE, "images": URL_IMAGES, "attributions": URL_ATTRIBUTIONS},
        "sha256_captions_jsonl": empreinte(jsonl),
        "sha256_attributions": empreinte(attributions),
        "sha256_images_tgz": empreinte(archive_images),
        "octets_captions_zip": zip_legendes.stat().st_size,
        "octets_images_tgz": archive_images.stat().st_size,
        "octets_images": taille_arbre(dossier_images),
        "images_jpeg": len(jpeg),
        "lignes_legendes": len(lignes),
        "ids": ids,
        "manquantes": manquantes,
        "illisibles": illisibles,
        "orientations_exif": orientations,
        "legendes_par_image": {langue: {str(k): v for k, v in sorted(table.items())} for langue, table in comptes.items()},
        "chaines_identiques_sur_plusieurs_images": doublons,
        "exif": "Le décodage de référence (CLIP_benchmark, big_vision) n'applique pas l'orientation EXIF. Ce script non plus.",
        "champ_legende": "caption, texte humain brut. Pas caption/tokenized.",
    }
    ecrire_json(corpus / "manifeste.json", {k: v for k, v in manifeste.items() if k != "ids"} | {"nombre_ids": len(ids)})
    (corpus / "ids.json").write_text(json.dumps(ids), encoding="utf-8")
    if manquantes or illisibles:
        print(f"exclusions : {len(manquantes)} absentes, {len(illisibles)} illisibles", flush=True)
    else:
        print(f"corpus complet : {len(ids)} images, orientations EXIF {orientations}", flush=True)
    return manifeste


def preparer_modeles(travail: Path) -> dict:
    from huggingface_hub import snapshot_download

    racine = travail / "modeles"
    racine.mkdir(parents=True, exist_ok=True)
    rapport = {}
    for modele in MODELES:
        dossier = racine / modele["cle"]
        snapshot_download(
            repo_id=modele["depot"],
            revision=modele["revision"],
            local_dir=dossier,
            allow_patterns=[
                "*.json",
                "*.safetensors",
                "*.model",
                "*.md",
                "tokenizer.model",
                "spiece.model",
            ],
        )
        poids = dossier / "model.safetensors"
        rapport[modele["cle"]] = {
            "depot": modele["depot"],
            "revision": modele["revision"],
            "octets_safetensors": poids.stat().st_size,
            "sha256_safetensors": empreinte(poids),
            "octets_dossier": taille_arbre(dossier),
            "fichiers": sorted(p.name for p in dossier.iterdir() if p.is_file()),
        }
        print(f"{modele['cle']} : {poids.stat().st_size} octets", flush=True)
    ecrire_json(racine / "empreintes.json", rapport)
    return rapport


def calculer_rangs(textes: np.ndarray, images: np.ndarray, positifs: np.ndarray, lot: int = 512) -> np.ndarray:
    """Rang 1-based. Score décroissant, puis indice d'image croissant."""
    if textes.ndim != 2 or images.ndim != 2 or textes.shape[1] != images.shape[1]:
        raise ValueError("dimensions de vecteurs incompatibles")
    nombre = images.shape[0]
    indices = np.arange(nombre)
    rangs = np.empty(textes.shape[0], dtype=np.int32)
    images64 = images.astype(np.float64, copy=False)
    for debut in range(0, textes.shape[0], lot):
        bloc = textes[debut : debut + lot].astype(np.float64, copy=False)
        scores = bloc @ images64.T
        cibles = positifs[debut : debut + bloc.shape[0]]
        score_cible = scores[np.arange(bloc.shape[0]), cibles]
        meilleurs = np.sum(scores > score_cible[:, None], axis=1)
        egalites = (scores == score_cible[:, None]) & (indices[None, :] < cibles[:, None])
        rangs[debut : debut + bloc.shape[0]] = 1 + meilleurs + np.sum(egalites, axis=1)
    return rangs


def rappel(rangs: np.ndarray, k: int) -> float:
    return float(np.mean(rangs <= k))


def verifier_metriques() -> None:
    images = np.eye(3, dtype=np.float64)
    textes = np.array(
        [[1.0, 0.0, 0.0], [0.9, 0.1, 0.0], [0.0, 0.0, 1.0], [0.0, 1.0, 0.0]],
        dtype=np.float64,
    )
    textes /= np.linalg.norm(textes, axis=1, keepdims=True)
    rangs = calculer_rangs(textes, images, np.array([0, 0, 2, 1]))
    if rangs.tolist() != [1, 1, 1, 1]:
        raise AssertionError(rangs.tolist())
    second = np.array([[0.2, 0.9, 0.1]], dtype=np.float64)
    second /= np.linalg.norm(second)
    if int(calculer_rangs(second, images, np.array([0]))[0]) != 2:
        raise AssertionError("le positif de second rang n'est pas au rang 2")
    egal = np.array([[1.0, 1.0, 0.0]], dtype=np.float64)
    egal /= np.linalg.norm(egal)
    if int(calculer_rangs(egal, images, np.array([1]))[0]) != 2:
        raise AssertionError("l'égalité doit garder le plus petit indice devant")
    if int(calculer_rangs(egal, images, np.array([0]))[0]) != 1:
        raise AssertionError("l'égalité doit classer l'indice 0 en premier")
    print("contrôles du classement : passés", flush=True)


def lire_requetes(travail: Path) -> tuple[list[str], dict[str, list[dict]]]:
    corpus = travail / "corpus"
    ids = json.loads((corpus / "ids.json").read_text(encoding="utf-8"))
    jpeg = {p.stem: p for p in (corpus / "images").rglob("*.jpg")}
    gardes = []
    requetes = {"en": [], "fr": []}
    with (corpus / "captions.jsonl").open(encoding="utf-8") as fichier:
        for ligne in fichier:
            objet = json.loads(ligne)
            identifiant = objet["image/key"]
            if identifiant not in jpeg:
                continue
            presentes = {}
            for langue in ("en", "fr"):
                legendes = [c for c in objet[langue]["caption"] if isinstance(c, str) and c.strip()]
                if legendes:
                    presentes[langue] = legendes
            if set(presentes) != {"en", "fr"}:
                continue
            index = len(gardes)
            gardes.append(identifiant)
            for langue, legendes in presentes.items():
                for position, legende in enumerate(legendes):
                    requetes[langue].append(
                        {
                            "image_index": index,
                            "image_id": identifiant,
                            "position": position,
                            "texte": legende,
                        }
                    )
    return gardes, requetes


def memoire_rss() -> int:
    return int(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)


def memoire_courante() -> int:
    try:
        sortie = subprocess.check_output(["ps", "-o", "rss=", "-p", str(os.getpid())], text=True)
        return int(sortie.strip()) * 1024
    except (subprocess.CalledProcessError, ValueError):
        return memoire_rss()


def charger_memmap(chemin: Path, forme: tuple[int, int]) -> np.memmap:
    if chemin.exists():
        carte = np.lib.format.open_memmap(chemin, mode="r+")
        if tuple(carte.shape) != forme or carte.dtype != np.float32:
            raise RuntimeError(f"vecteurs incompatibles : {chemin} {carte.shape} {carte.dtype}")
        return carte
    chemin.parent.mkdir(parents=True, exist_ok=True)
    return np.lib.format.open_memmap(chemin, mode="w+", dtype=np.float32, shape=forme)


def premier_incomplet(carte: np.ndarray) -> int:
    normes = np.linalg.norm(carte, axis=1)
    trous = np.flatnonzero(normes < 0.5)
    if trous.size == 0:
        return int(carte.shape[0])
    return int(trous[0])


def sortie_vecteur(sortie):
    if hasattr(sortie, "pooler_output") and sortie.pooler_output is not None:
        return sortie.pooler_output
    if isinstance(sortie, tuple):
        return sortie[0]
    return sortie


def normaliser(tenseur):
    tenseur = sortie_vecteur(tenseur).float()
    return tenseur / tenseur.norm(p=2, dim=-1, keepdim=True).clamp_min(1e-12)


def chemins_images(travail: Path, ids: list[str]) -> list[Path]:
    jpeg = {p.stem: p for p in (travail / "corpus" / "images").rglob("*.jpg")}
    return [jpeg[identifiant] for identifiant in ids]


def preparer_identifiants(processeur, textes: list[str], eos_collant: bool, minuscules_avant: bool = False):
    import torch

    if minuscules_avant:
        textes = [texte.lower() for texte in textes]
    jetoniseur = processeur.tokenizer
    entrees = processeur(
        text=textes,
        padding="max_length",
        truncation=True,
        max_length=LONGUEUR_TEXTE,
        return_tensors="pt",
    )
    identifiants = entrees["input_ids"]
    if identifiants.shape[1] != LONGUEUR_TEXTE:
        raise RuntimeError(f"longueur {identifiants.shape[1]} au lieu de {LONGUEUR_TEXTE}")
    fin = int(jetoniseur.eos_token_id)
    remplissage = int(jetoniseur.pad_token_id)
    if eos_collant and remplissage != fin:
        identifiants = identifiants.clone()
        identifiants[identifiants == remplissage] = fin
        entrees["input_ids"] = identifiants
    if not torch.all(identifiants[:, -1] == fin):
        raise RuntimeError("la dernière position n'est pas le jeton de fin")
    return entrees


def vers_texte(entrees, appareil, passer_masque: bool) -> dict:
    import torch

    paquet = {"input_ids": entrees["input_ids"].to(appareil)}
    if passer_masque and "attention_mask" in entrees:
        paquet["attention_mask"] = entrees["attention_mask"].to(appareil)
    return paquet


def encoder_images(modele, processeur, chemins: list[Path], carte: np.memmap, appareil) -> dict:
    import torch
    from PIL import Image

    debut = premier_incomplet(carte)
    duree_lecture = 0.0
    duree_pretraitement = 0.0
    duree_modele = 0.0
    if debut < len(chemins):
        print(f"images : reprise à {debut} / {len(chemins)}", flush=True)
    with torch.inference_mode():
        for origine in range(debut, len(chemins), LOT_IMAGES):
            lot = chemins[origine : origine + LOT_IMAGES]
            instant = time.perf_counter()
            images = []
            for chemin in lot:
                with Image.open(chemin) as image:
                    images.append(image.convert("RGB"))
            duree_lecture += time.perf_counter() - instant
            instant = time.perf_counter()
            pixels = processeur(images=images, return_tensors="pt")["pixel_values"]
            duree_pretraitement += time.perf_counter() - instant
            if pixels.shape[-2:] != (TAILLE_IMAGE, TAILLE_IMAGE):
                raise RuntimeError(f"taille d'image {tuple(pixels.shape)}")
            instant = time.perf_counter()
            vecteurs = modele.get_image_features(pixel_values=pixels.to(appareil))
            vecteurs = normaliser(vecteurs).cpu().numpy().astype(np.float32)
            duree_modele += time.perf_counter() - instant
            carte[origine : origine + len(lot)] = vecteurs
            if origine % (LOT_IMAGES * 20) == 0:
                carte.flush()
                print(f"  images {origine + len(lot)} / {len(chemins)}", flush=True)
    carte.flush()
    normes = np.linalg.norm(carte, axis=1)
    if float(normes.min()) < 0.99 or float(normes.max()) > 1.01:
        raise RuntimeError(f"vecteurs d'image non normalisés : {normes.min()} {normes.max()}")
    return {
        "lecture_s": duree_lecture,
        "pretraitement_s": duree_pretraitement,
        "modele_s": duree_modele,
        "images": len(chemins),
        "repris_depuis": debut,
    }


def encoder_textes(modele, processeur, textes: list[str], carte: np.memmap, appareil, strategie: dict) -> dict:
    import torch

    debut = premier_incomplet(carte)
    duree_pretraitement = 0.0
    duree_modele = 0.0
    if debut:
        print(f"textes : reprise à {debut} / {len(textes)}", flush=True)
    with torch.inference_mode():
        for origine in range(debut, len(textes), LOT_TEXTES):
            lot = textes[origine : origine + LOT_TEXTES]
            instant = time.perf_counter()
            entrees = preparer_identifiants(processeur, lot, strategie["eos_collant"], strategie["minuscules_avant"])
            paquet = vers_texte(entrees, appareil, strategie["passer_masque"])
            duree_pretraitement += time.perf_counter() - instant
            instant = time.perf_counter()
            vecteurs = modele.get_text_features(**paquet)
            vecteurs = normaliser(vecteurs).cpu().numpy().astype(np.float32)
            duree_modele += time.perf_counter() - instant
            carte[origine : origine + len(lot)] = vecteurs
    carte.flush()
    normes = np.linalg.norm(carte, axis=1)
    if float(normes.min()) < 0.99 or float(normes.max()) > 1.01:
        raise RuntimeError(f"vecteurs de texte non normalisés : {normes.min()} {normes.max()}")
    return {"pretraitement_s": duree_pretraitement, "modele_s": duree_modele, "textes": len(textes), "repris_depuis": debut}


def sonde_jetons(processeur, strategie: dict) -> dict:
    jetoniseur = processeur.tokenizer
    exemples = {}
    for phrase in PHRASES_JETONS:
        entrees = preparer_identifiants(processeur, [phrase], strategie["eos_collant"], strategie["minuscules_avant"])
        identifiants = entrees["input_ids"][0].tolist()
        fin = int(jetoniseur.eos_token_id)
        contenu = list(identifiants)
        while contenu and contenu[-1] == fin:
            contenu.pop()
        exemples[phrase] = {
            "ids_avant_remplissage": contenu,
            "longueur_utile_avec_fin": LONGUEUR_TEXTE - identifiants.count(fin) + 1,
            "dernier": identifiants[-1],
        }
    bonjour = preparer_identifiants(processeur, ["BONJOUR", "bonjour"], strategie["eos_collant"], strategie["minuscules_avant"])["input_ids"]
    longue = preparer_identifiants(processeur, ["mot " * 200], strategie["eos_collant"], strategie["minuscules_avant"])["input_ids"][0]
    if not torch_egal(bonjour[0], bonjour[1]):
        raise RuntimeError("BONJOUR et bonjour ne produisent pas les mêmes jetons")
    return {
        "classe": type(jetoniseur).__name__,
        "do_lower_case": bool(getattr(jetoniseur, "do_lower_case", False)),
        "padding_side": getattr(jetoniseur, "padding_side", None),
        "eos_token_id": int(jetoniseur.eos_token_id),
        "pad_token_id": int(jetoniseur.pad_token_id),
        "bos_token_id": None if jetoniseur.bos_token_id is None else int(jetoniseur.bos_token_id),
        "minuscules_avant": strategie["minuscules_avant"],
        "minuscules_identiques": bool(torch_egal(bonjour[0], bonjour[1])),
        "texte_long_termine_par_eos": int(longue[-1]) == int(jetoniseur.eos_token_id),
        "exemples": exemples,
    }


def torch_egal(gauche, droite) -> bool:
    import torch

    return bool(torch.equal(gauche, droite))


def sonde_image(processeur, resample_attendu: int) -> dict:
    from PIL import Image

    imageur = processeur.image_processor
    blanc = Image.new("RGB", (32, 48), (255, 255, 255))
    noir = Image.new("RGB", (32, 48), (0, 0, 0))
    rouge = Image.new("RGB", (32, 48), (255, 0, 0))
    pixels = processeur(images=[blanc, noir, rouge], return_tensors="pt")["pixel_values"]
    resample = int(imageur.resample)
    if resample != resample_attendu:
        raise RuntimeError(f"interpolation {resample}, attendue {resample_attendu}")
    if tuple(pixels.shape) != (3, 3, TAILLE_IMAGE, TAILLE_IMAGE):
        raise RuntimeError(f"forme pixels {tuple(pixels.shape)}")
    moyenne_blanc = float(pixels[0].mean())
    moyenne_noir = float(pixels[1].mean())
    if moyenne_blanc < 0.9 or moyenne_noir > -0.9:
        raise RuntimeError(f"normalisation inattendue : blanc {moyenne_blanc}, noir {moyenne_noir}")
    if float(pixels[2, 0].mean()) <= float(pixels[2, 2].mean()):
        raise RuntimeError("le canal rouge n'est pas le plus fort sur une image rouge")
    return {
        "classe": type(imageur).__name__,
        "resample": resample,
        "resample_nom": {0: "plus_proche", 1: "lanczos", 2: "bilineaire", 3: "bicubique"}.get(resample, str(resample)),
        "image_mean": list(map(float, imageur.image_mean)),
        "image_std": list(map(float, imageur.image_std)),
        "do_rescale": bool(imageur.do_rescale),
        "do_normalize": bool(imageur.do_normalize),
        "do_resize": bool(imageur.do_resize),
        "size": dict(imageur.size),
        "moyenne_blanc": moyenne_blanc,
        "moyenne_noir": moyenne_noir,
        "forme": list(pixels.shape),
    }


def ecart_cpu(modele, processeur, chemin: Path, appareil, eos_collant: bool, passer_masque: bool) -> dict:
    import torch
    from PIL import Image

    if appareil.type != "mps":
        return {"moteur": "cpu", "repli": False}
    with Image.open(chemin) as image:
        photo = image.convert("RGB")
    with torch.inference_mode():
        pixels = processeur(images=[photo], return_tensors="pt")["pixel_values"]
        texte = vers_texte(preparer_identifiants(processeur, ["un vélo"], eos_collant, False), appareil, passer_masque)
        image_mps = normaliser(modele.get_image_features(pixel_values=pixels.to(appareil))).cpu()
        texte_mps = normaliser(modele.get_text_features(**texte)).cpu()
        modele_cpu = modele.to("cpu")
        image_cpu = normaliser(modele_cpu.get_image_features(pixel_values=pixels))
        texte_cpu = normaliser(
            modele_cpu.get_text_features(**vers_texte(preparer_identifiants(processeur, ["un vélo"], eos_collant, False), torch.device("cpu"), passer_masque))
        )
        ecart_image = float((image_mps - image_cpu).abs().max())
        ecart_texte = float((texte_mps - texte_cpu).abs().max())
        ecart = max(ecart_image, ecart_texte)
        repli = ecart > 1e-3
        if not repli:
            modele.to(appareil)
        return {
            "moteur": "cpu" if repli else "mps",
            "repli": repli,
            "ecart_absolu_max_image": ecart_image,
            "ecart_absolu_max_texte": ecart_texte,
            "precision": "float32",
            "attention": "eager",
        }


def fumee(images: np.ndarray, textes: np.ndarray, positifs: np.ndarray) -> float:
    return rappel(calculer_rangs(textes, images, positifs), 1)


def choisir_strategie(modele, processeur, images: np.ndarray, requetes: dict, appareil, prevu: dict) -> dict:
    essais = []
    strategies = [prevu]
    autre = {
        "eos_collant": not prevu["eos_collant"],
        "passer_masque": not prevu["passer_masque"],
        "minuscules_avant": prevu["minuscules_avant"],
    }
    strategies.append(autre)
    retenu = None
    for strategie in strategies:
        scores = {}
        correct = True
        try:
            for langue in ("fr", "en"):
                lot = [item for item in requetes[langue] if item["image_index"] < FUMEE_IMAGES]
                vecteurs = encoder_lot_texte(modele, processeur, [item["texte"] for item in lot], appareil, strategie)
                score = fumee(
                    images[:FUMEE_IMAGES],
                    vecteurs,
                    np.array([item["image_index"] for item in lot], dtype=np.int32),
                )
                scores[langue] = score
                if score < FUMEE_RAPPEL_MIN:
                    correct = False
        except RuntimeError as erreur:
            essais.append({"strategie": strategie, "erreur": str(erreur)})
            continue
        essai = {
            "eos_collant": strategie["eos_collant"],
            "passer_masque": strategie["passer_masque"],
            "minuscules_avant": strategie["minuscules_avant"],
            "rappel_1": scores,
        }
        essais.append(essai)
        if correct and retenu is None:
            retenu = strategie
            # La stratégie prévue est essayée la première. On ne cherche un
            # repli que si elle ne dépasse pas le plancher.
            if strategie is prevu:
                break
    if retenu is None:
        raise RuntimeError(f"aucune stratégie de texte ne passe la fumée : {essais}")
    return {
        "retenue": {
            "eos_collant": retenu["eos_collant"],
            "passer_masque": retenu["passer_masque"],
            "minuscules_avant": retenu["minuscules_avant"],
        },
        "essais": essais,
    }


def encoder_lot_texte(modele, processeur, textes: list[str], appareil, strategie) -> np.ndarray:
    import torch

    morceaux = []
    with torch.inference_mode():
        for origine in range(0, len(textes), LOT_TEXTES):
            lot = textes[origine : origine + LOT_TEXTES]
            entrees = preparer_identifiants(
                processeur, lot, strategie["eos_collant"], strategie["minuscules_avant"]
            )
            paquet = vers_texte(entrees, appareil, strategie["passer_masque"])
            morceaux.append(normaliser(modele.get_text_features(**paquet)).cpu().numpy())
    return np.concatenate(morceaux, axis=0).astype(np.float32)


def charger_modele(dossier: Path, appareil):
    import torch
    from transformers import AutoModel, AutoProcessor

    processeur = AutoProcessor.from_pretrained(dossier, local_files_only=True, trust_remote_code=False)
    modele = AutoModel.from_pretrained(
        dossier,
        local_files_only=True,
        trust_remote_code=False,
        torch_dtype=torch.float32,
        attn_implementation="eager",
    )
    types = {tenseur.dtype for tenseur in modele.parameters()}
    if types != {torch.float32}:
        modele = modele.float()
    modele.eval()
    modele.to(appareil)
    return modele, processeur


def compter_parametres(modele) -> dict:
    texte = vision = autre = 0
    for nom, tenseur in modele.named_parameters():
        nombre = int(tenseur.numel())
        if nom.startswith("text_model") or ".text_model." in nom or nom.startswith("text_"):
            texte += nombre
        elif nom.startswith("vision_model") or ".vision_model." in nom or nom.startswith("vision_"):
            vision += nombre
        else:
            autre += nombre
    return {"texte": texte, "vision": vision, "autres": autre, "total": texte + vision + autre}


def agregat(rangs: np.ndarray, indices: np.ndarray, positions: np.ndarray, nombre_images: int) -> dict:
    resultat = {"requetes": int(rangs.shape[0]), "images": int(nombre_images)}
    for k in K_LISTE:
        resultat[f"rappel_{k}"] = rappel(rangs, k)
    premier = positions == 0
    for k in K_LISTE:
        resultat[f"rappel_{k}_premiere_legende"] = rappel(rangs[premier], k)
    resultat["requetes_premiere_legende"] = int(premier.sum())
    taux = []
    for image in range(nombre_images):
        masque = indices == image
        taux.append(float(np.mean(rangs[masque] <= 1)))
    resultat["rappel_1_macro_image"] = float(np.mean(taux))
    return resultat


def bootstrap_apparie(rangs_par_serie: dict[str, np.ndarray], indices: dict[str, np.ndarray], nombre_images: int) -> dict:
    generateur = np.random.default_rng(GRAINE)
    tirages = generateur.integers(0, nombre_images, size=(BOOTSTRAP, nombre_images))
    coups = {}
    comptes = {}
    for nom, rangs in rangs_par_serie.items():
        for k in K_LISTE:
            reussites = np.bincount(indices[nom], weights=(rangs <= k).astype(np.float64), minlength=nombre_images)
            nombres = np.bincount(indices[nom], minlength=nombre_images).astype(np.float64)
            coups[(nom, k)] = reussites
            comptes[(nom, k)] = nombres

    def serie(nom: str, k: int) -> np.ndarray:
        return coups[(nom, k)][tirages].sum(axis=1) / comptes[(nom, k)][tirages].sum(axis=1)

    comparaisons = {}
    paires = (
        ("siglip2_fr_moins_msiglip_fr", "siglip2.fr", "msiglip.fr"),
        ("siglip2_en_moins_msiglip_en", "siglip2.en", "msiglip.en"),
        ("siglip2_fr_moins_en", "siglip2.fr", "siglip2.en"),
        ("msiglip_fr_moins_en", "msiglip.fr", "msiglip.en"),
    )
    for k in K_LISTE:
        comparaisons[f"k_{k}"] = {}
        for nom, gauche, droite in paires:
            difference = serie(gauche, k) - serie(droite, k)
            bas, haut = np.quantile(difference, [0.025, 0.975])
            comparaisons[f"k_{k}"][nom] = {
                "difference": float(difference.mean()),
                "intervalle_95": [float(bas), float(haut)],
                "part_positive": float(np.mean(difference > 0)),
                "part_negative": float(np.mean(difference < 0)),
            }
    return {
        "unite": "image, avec toutes ses légendes",
        "rechantillonnages": BOOTSTRAP,
        "graine": GRAINE,
        "quantile": "linéaire, percentiles 2,5 et 97,5",
        "note": "La différence ponctuelle rapportée avec l'intervalle est la moyenne des différences rééchantillonnées. Le tableau principal donne la différence sur le corpus entier.",
        "comparaisons": comparaisons,
    }


def decide(metriques: dict, ecarts: dict, tailles: dict, durees: dict) -> dict:
    """Règle fixée avant les scores. +1 : SigLIP 2 devant. -1 : mSigLIP devant."""

    def point(modele: str, langue: str, k: int) -> float:
        return metriques[modele][langue][f"rappel_{k}"]

    def sens(nom: str, langue: str, k: int) -> int:
        bas, haut = ecarts["comparaisons"][f"k_{k}"][nom]["intervalle_95"]
        difference = point("siglip2", langue, k) - point("msiglip", langue, k)
        if abs(difference) < ECART_MIN or bas <= 0 <= haut:
            return 0
        if bas > 0 and difference > 0:
            return 1
        if haut < 0 and difference < 0:
            return -1
        return 0

    def gagnant(direction: int) -> str:
        return "siglip2" if direction > 0 else "msiglip"

    motif = []
    if max(point("siglip2", "fr", 10), point("msiglip", "fr", 10)) < RAPPEL_INSUFFISANT:
        return {
            "issue": "qualite_insuffisante",
            "motif": "Le rappel à 10 en français reste sous 0,50 pour les deux modèles.",
        }

    direction = sens("siglip2_fr_moins_msiglip_fr", "fr", 1)
    if direction:
        motif.append("Le rappel à 1 en français sépare les modèles : l'intervalle exclut 0 et l'écart atteint au moins un point.")
        return {"issue": "candidat", "candidat": gagnant(direction), "motif": " ".join(motif)}

    direction5 = sens("siglip2_fr_moins_msiglip_fr", "fr", 5)
    direction10 = sens("siglip2_fr_moins_msiglip_fr", "fr", 10)
    if direction5 and direction5 == direction10:
        motif.append("Le rappel à 1 en français ne tranche pas. Les rappels à 5 et à 10 en français vont dans le même sens.")
        return {"issue": "candidat", "candidat": gagnant(direction5), "motif": " ".join(motif)}

    motif.append("Le français ne sépare pas les modèles au seuil fixé.")
    direction = sens("siglip2_en_moins_msiglip_en", "en", 1)
    if direction:
        motif.append("L'anglais, au rappel à 1, départage.")
        return {"issue": "candidat", "candidat": gagnant(direction), "motif": " ".join(motif)}
    direction5 = sens("siglip2_en_moins_msiglip_en", "en", 5)
    direction10 = sens("siglip2_en_moins_msiglip_en", "en", 10)
    if direction5 and direction5 == direction10:
        motif.append("L'anglais, aux rappels à 5 et à 10, départage.")
        return {"issue": "candidat", "candidat": gagnant(direction5), "motif": " ".join(motif)}

    motif.append("L'anglais ne départage pas non plus.")
    octets = {cle: tailles[cle]["octets_safetensors"] for cle in ("siglip2", "msiglip")}
    rapport_taille = abs(octets["siglip2"] - octets["msiglip"]) / max(octets.values())
    if rapport_taille >= 0.05:
        plus_petit = min(octets, key=octets.get)
        motif.append("La taille des poids départage, l'écart relatif atteint 5 %.")
        return {"issue": "candidat", "candidat": plus_petit, "motif": " ".join(motif)}

    temps = {
        cle: durees[cle]["images"]["modele_s"] + durees[cle]["images"]["pretraitement_s"]
        for cle in ("siglip2", "msiglip")
    }
    repris = any(durees[cle]["images"]["repris_depuis"] > 0 for cle in temps)
    if not repris and max(temps.values()) > 0:
        rapport_temps = abs(temps["siglip2"] - temps["msiglip"]) / max(temps.values())
        if rapport_temps >= 0.05:
            plus_rapide = min(temps, key=temps.get)
            motif.append("À taille comparable, la durée d'encodage des images départage.")
            return {"issue": "candidat", "candidat": plus_rapide, "motif": " ".join(motif)}
    motif.append("Taille et durée d'encodage ne départagent pas. Égalité non départagée.")
    return {"issue": "egalite", "motif": " ".join(motif)}


def top_ids(vecteur: np.ndarray, images: np.ndarray, ids: list[str], k: int) -> list[dict]:
    scores = images.astype(np.float64) @ vecteur.astype(np.float64)
    ordre = np.lexsort((np.arange(len(ids)), -scores))[:k]
    return [{"rang": position + 1, "image_id": ids[int(indice)], "cosinus": float(scores[int(indice)])} for position, indice in enumerate(ordre)]


def planche(travail: Path, dossier: Path, ids: list[str], exploratoire: list[dict]) -> None:
    from PIL import Image, ImageDraw

    jpeg = {identifiant: chemin for identifiant, chemin in zip(ids, chemins_images(travail, ids))}
    dossier.mkdir(parents=True, exist_ok=True)
    cote = 144
    for requete in exploratoire:
        largeur = 90 + TOP_EXPLORATOIRE * cote
        hauteur = 36 + 2 * (cote + 28)
        feuille = Image.new("RGB", (largeur, hauteur), (248, 246, 242))
        dessin = ImageDraw.Draw(feuille)
        dessin.text((8, 8), f"{requete['famille']} · {requete['cle']} · {requete['langue']}", fill=(20, 20, 20))
        for ligne, cle in enumerate(("siglip2", "msiglip")):
            y = 36 + ligne * (cote + 28)
            dessin.text((8, y + cote // 2), cle, fill=(20, 20, 20))
            for colonne, item in enumerate(requete["modeles"][cle]):
                x = 90 + colonne * cote
                with Image.open(jpeg[item["image_id"]]) as photo:
                    vignette = photo.convert("RGB")
                    vignette.thumbnail((cote - 8, cote - 18))
                    feuille.paste(vignette, (x + 4, y))
                dessin.text((x + 4, y + cote - 16), item["image_id"][:10], fill=(40, 40, 40))
        feuille.save(dossier / f"{requete['cle']}-{requete['langue']}.jpg", quality=85)
    print(f"planches : {dossier}", flush=True)


def mesurer(travail: Path, sortie: Path) -> None:
    import torch

    verifier_metriques()
    desactiver_telemetrie()
    torch.set_grad_enabled(False)
    torch.set_float32_matmul_precision("highest")
    appareil = torch.device("mps" if torch.backends.mps.is_available() else "cpu")
    print(f"appareil initial : {appareil}", flush=True)
    ids, requetes = lire_requetes(travail)
    if len(ids) != 3600:
        print(f"sous-ensemble : {len(ids)} images, les deux modèles et les deux langues utiliseront exactement celles-ci", flush=True)
    chemins = chemins_images(travail, ids)
    vecteurs = travail / "vecteurs"
    resultats_modeles = {}
    durees = {}
    sondes = {}
    memoire = {"debut_octets": memoire_courante(), "maxrss_debut": memoire_rss()}
    exploratoire_par_modele = {}

    for description in MODELES:
        cle = description["cle"]
        print(f"=== {cle} ===", flush=True)
        avant = memoire_courante()
        modele, processeur = charger_modele(travail / "modeles" / cle, appareil)
        strategie = {
            "eos_collant": description["eos_collant"],
            "passer_masque": description["passer_masque"],
            "minuscules_avant": description["minuscules_avant"],
        }
        sonde_jetons(processeur, strategie)
        image = sonde_image(processeur, description["resample"])
        moteur = ecart_cpu(modele, processeur, chemins[0], appareil, strategie["eos_collant"], strategie["passer_masque"])
        if moteur.get("repli"):
            appareil_modele = torch.device("cpu")
            modele.to(appareil_modele)
        else:
            appareil_modele = torch.device(moteur["moteur"])
            modele.to(appareil_modele)
        carte_images = charger_memmap(vecteurs / cle / "images.npy", (len(ids), DIMENSION_ATTENDUE))
        instant = time.perf_counter()
        duree_images = encoder_images(modele, processeur, chemins, carte_images, appareil_modele)
        duree_images["mur_s"] = time.perf_counter() - instant
        sidecar_images = vecteurs / cle / "images.duree.json"
        if duree_images["repris_depuis"] == len(chemins) and sidecar_images.exists():
            duree_images = json.loads(sidecar_images.read_text(encoding="utf-8"))
            duree_images["reprise_sans_recalcul"] = True
        elif duree_images["repris_depuis"] == 0:
            ecrire_json(sidecar_images, duree_images)
        images_np = np.array(carte_images, copy=True)
        if images_np.shape[1] != DIMENSION_ATTENDUE:
            raise RuntimeError("dimension inattendue")
        choix = choisir_strategie(modele, processeur, images_np, requetes, appareil_modele, strategie)
        retenue = choix["retenue"]
        duree_langues = {}
        textes_np = {}
        for langue in ("fr", "en"):
            liste = requetes[langue]
            carte = charger_memmap(vecteurs / cle / f"textes-{langue}.npy", (len(liste), DIMENSION_ATTENDUE))
            # Une stratégie différente de celle d'un encodage précédent invalide le fichier.
            marque = vecteurs / cle / f"textes-{langue}.strategie.json"
            marque_ancienne = json.loads(marque.read_text()) if marque.exists() else None
            if marque_ancienne != retenue and premier_incomplet(carte) > 0:
                carte[:] = 0
                carte.flush()
            instant = time.perf_counter()
            duree = encoder_textes(
                modele,
                processeur,
                [item["texte"] for item in liste],
                carte,
                appareil_modele,
                retenue,
            )
            duree["mur_s"] = time.perf_counter() - instant
            ecrire_json(marque, retenue)
            duree_langues[langue] = duree
            textes_np[langue] = np.array(carte, copy=True)
        explorations = []
        for langue, colonne in (("fr", 2), ("en", 3)):
            phrases = [requete[colonne] for requete in REQUETES]
            vecteurs_requetes = encoder_lot_texte(modele, processeur, phrases, appareil_modele, retenue)
            for requete, vecteur in zip(REQUETES, vecteurs_requetes):
                explorations.append(
                    {
                        "famille": requete[0],
                        "cle": requete[1],
                        "langue": langue,
                        "texte": requete[colonne],
                        "resultats": top_ids(vecteur, images_np, ids, TOP_EXPLORATOIRE),
                    }
                )
        exploratoire_par_modele[cle] = explorations
        parametres = compter_parametres(modele)
        if parametres["texte"] < 1_000_000 or parametres["vision"] < 1_000_000:
            raise RuntimeError(f"encodeur manquant : {parametres}")
        if int(modele.config.vision_config.hidden_size) != DIMENSION_ATTENDUE:
            raise RuntimeError("dimension de vision inattendue")
        if int(modele.config.text_config.hidden_size) != int(modele.config.vision_config.hidden_size):
            raise RuntimeError("les encodeurs texte et image n'ont pas la même largeur")
        echelles = {
            "logit_scale": float(modele.logit_scale.detach().cpu().reshape(-1)[0]),
            "logit_bias": float(modele.logit_bias.detach().cpu().reshape(-1)[0]),
        }
        apres = memoire_courante()
        resultats_modeles[cle] = {
            "parametres": parametres,
            "echelles_non_utilisees_pour_le_rang": echelles,
            "memoire_courante_avant_octets": avant,
            "memoire_courante_apres_octets": apres,
            "maxrss_octets": memoire_rss(),
        }
        durees[cle] = {"images": duree_images, "textes": duree_langues}
        sondes[cle] = {
            "jetons": sonde_jetons(processeur, retenue),
            "image": image,
            "moteur": moteur,
            "strategie": choix,
            "appareil": str(appareil_modele),
            "couches_vision": int(modele.config.vision_config.num_hidden_layers),
            "couches_texte": int(modele.config.text_config.num_hidden_layers),
            "vocabulaire": int(modele.config.text_config.vocab_size),
            "largeur": int(modele.config.vision_config.hidden_size),
        }
        del modele, processeur, images_np, textes_np
        gc.collect()
        if torch.backends.mps.is_available():
            torch.mps.empty_cache()
        # Les vecteurs restent sur disque. On les relit pour les métriques,
        # après avoir libéré le modèle, afin de ne pas tenir les deux.
        print(f"{cle} encodé", flush=True)

    series = {}
    indices = {}
    positions = {}
    metriques = {}
    rangs_sauves = {}
    for cle in ("siglip2", "msiglip"):
        metriques[cle] = {}
        images_np = np.array(np.load(vecteurs / cle / "images.npy"))
        for langue in ("fr", "en"):
            textes_np = np.array(np.load(vecteurs / cle / f"textes-{langue}.npy"))
            if textes_np.shape[1] != images_np.shape[1]:
                raise RuntimeError(f"espaces mélangés ou dimensions différentes pour {cle} {langue}")
            cibles = np.array([item["image_index"] for item in requetes[langue]], dtype=np.int32)
            places = np.array([item["position"] for item in requetes[langue]], dtype=np.int32)
            rangs = calculer_rangs(textes_np, images_np, cibles)
            nom = f"{cle}.{langue}"
            series[nom] = rangs
            indices[nom] = cibles
            positions[nom] = places
            metriques[cle][langue] = agregat(rangs, cibles, places, len(ids))
            rangs_sauves[f"{cle}_{langue}"] = rangs
            rangs_sauves[f"{cle}_{langue}_image"] = cibles
            rangs_sauves[f"{cle}_{langue}_position"] = places
            del textes_np
        del images_np
    ecarts = bootstrap_apparie(series, indices, len(ids))
    for cle in ("siglip2", "msiglip"):
        for k in K_LISTE:
            ecarts["comparaisons"][f"k_{k}"][f"difference_observee_{cle}_fr_moins_en"] = (
                metriques[cle]["fr"][f"rappel_{k}"] - metriques[cle]["en"][f"rappel_{k}"]
            )
        ecarts["comparaisons_observees"] = {
            f"k_{k}": {
                "siglip2_moins_msiglip_fr": metriques["siglip2"]["fr"][f"rappel_{k}"] - metriques["msiglip"]["fr"][f"rappel_{k}"],
                "siglip2_moins_msiglip_en": metriques["siglip2"]["en"][f"rappel_{k}"] - metriques["msiglip"]["en"][f"rappel_{k}"],
            }
            for k in K_LISTE
        }
    empreintes = json.loads((travail / "modeles" / "empreintes.json").read_text(encoding="utf-8"))
    decision = decide(metriques, ecarts, empreintes, durees)
    exploratoire = []
    for requete in REQUETES:
        for langue in ("fr", "en"):
            bloc = {"famille": requete[0], "cle": requete[1], "langue": langue, "texte": requete[2] if langue == "fr" else requete[3], "modeles": {}}
            for cle in ("siglip2", "msiglip"):
                trouve = next(
                    item
                    for item in exploratoire_par_modele[cle]
                    if item["cle"] == requete[1] and item["langue"] == langue
                )
                bloc["modeles"][cle] = trouve["resultats"]
            exploratoire.append(bloc)
    planche(travail, travail / "planches", ids, exploratoire)
    # Les planches restent dans le dossier de travail : elles contiennent
    # les images du corpus. Le dépôt ne reçoit que les identifiants.
    sortie.mkdir(parents=True, exist_ok=True)
    np.savez_compressed(sortie / "rangs.npz", image_ids=np.array(ids), **rangs_sauves)
    manifeste = json.loads((travail / "corpus" / "manifeste.json").read_text(encoding="utf-8"))
    rapport = {
        "etape": 1,
        "date": "2026-12-08",
        "portee": "Crossmodal-3600, français et anglais, deux modèles float32. Pas de photothèque personnelle. Pas de Core ML.",
        "protocole": {
            "direction": "texte vers image",
            "verite": "Chaque légende a été écrite pour une seule image, celle de sa ligne. Une image a plusieurs légendes. Aucune légende n'est annotée comme pertinente pour une autre image, même si la même chaîne décrit deux images.",
            "rappel": "Part des légendes dont l'image source est dans les K premiers. Classement exact : cosinus décroissant, indice d'image croissant.",
            "normalisation": "Vecteurs L2. Le rang par cosinus est le même que le rang par sigmoïde(exp(logit_scale) × cosinus + logit_bias), l'échelle étant un scalaire.",
            "macro": "Rappel à 1 moyen des légendes d'une image, puis moyenne des images. Indicateur seulement.",
            "premiere_legende": "Même calcul en ne gardant que la première légende de chaque image. C'est le découpage de CLIP_benchmark, pas la mesure principale.",
            "intervalle": "10 000 rééchantillonnages des images. Toutes les légendes d'une image tirée suivent l'image.",
            "decision": "Français d'abord, sur toutes les légendes. Un point de rappel et un intervalle à 95 % qui exclut zéro. Sinon l'anglais. Sinon la taille, puis la durée d'encodage, si l'écart relatif atteint 5 %. En dessous : égalité.",
            "fumee": f"{FUMEE_IMAGES} premières images. Plancher de rappel à 1 à {FUMEE_RAPPEL_MIN}, contrôle de chaîne, pas une mesure publiée.",
            "exif": manifeste.get("exif"),
        },
        "corpus": {k: v for k, v in manifeste.items()},
        "images_evaluees": len(ids),
        "modeles": resultats_modeles,
        "sondes": sondes,
        "durees_s": durees,
        "metriques": metriques,
        "stabilite": ecarts,
        "decision": decision,
        "exploratoire": exploratoire,
        "memoire": memoire | {"maxrss_fin_octets": memoire_rss(), "courante_fin_octets": memoire_courante()},
        "limites": [
            "Mesures d'un script Python, pas de Core ML, pas de Swift, pas de MediaHub.",
            "Les scores bruts des deux modèles ne se comparent pas entre eux.",
            "Aucun seuil « aucun résultat » n'est fixé sur ce corpus.",
            "Les requêtes exploratoires n'ont pas de jugement humain.",
            "Les 34 autres langues ne sont pas mesurées.",
            "La copie personnelle de photos n'a pas été constituée.",
        ],
    }
    ecrire_json(sortie / "resultats.json", rapport)
    ecrire_json(travail / "resultats.json", rapport)
    print(json.dumps(json_propre({"metriques": metriques, "decision": decision}), ensure_ascii=False, indent=2), flush=True)


def inventaire(travail: Path, sortie: Path) -> dict:
    entrees = {
        "travail": str(travail),
        "venv": taille_arbre(travail / "venv"),
        "pip_cache": taille_arbre(travail.parent / "pip-cache"),
        "corpus": taille_arbre(travail / "corpus"),
        "modeles": taille_arbre(travail / "modeles"),
        "vecteurs": taille_arbre(travail / "vecteurs"),
        "planches": taille_arbre(travail / "planches"),
        "sortie_depot": taille_arbre(sortie),
    }
    ecrire_json(sortie / "inventaire.json", entrees)
    return entrees


def environnement(travail: Path, sortie: Path) -> str:
    gel = subprocess.check_output([sys.executable, "-m", "pip", "freeze"], text=True)
    try:
        import torch
        import transformers

        versions = f"torch {torch.__version__}\ntransformers {transformers.__version__}\nnumpy {np.__version__}\n"
    except Exception as erreur:
        versions = f"import incomplet : {erreur}\n"
    texte = "\n".join(
        [
            f"date 2026-12-08",
            f"python {sys.version}",
            f"executable {sys.executable}",
            f"plateforme {platform.platform()}",
            versions.rstrip(),
            f"machine {subprocess.check_output(['sysctl', '-n', 'hw.model'], text=True).strip()}",
            f"memoire {subprocess.check_output(['sysctl', '-n', 'hw.memsize'], text=True).strip()}",
            f"cpu {subprocess.check_output(['sysctl', '-n', 'machdep.cpu.brand_string'], text=True).strip()}",
            "",
            "pip freeze",
            gel,
        ]
    )
    (sortie / "environnement.txt").write_text(texte, encoding="utf-8")
    (travail / "environnement.txt").write_text(texte, encoding="utf-8")
    return texte


def main() -> None:
    analyseur = argparse.ArgumentParser()
    analyseur.add_argument("commande", choices=("preparer", "mesurer"))
    analyseur.add_argument("--travail", required=True, type=Path)
    analyseur.add_argument("--sortie", required=True, type=Path)
    arguments = analyseur.parse_args()
    desactiver_telemetrie()
    if arguments.commande == "mesurer":
        bloquer_reseau()
    arguments.travail.mkdir(parents=True, exist_ok=True)
    arguments.sortie.mkdir(parents=True, exist_ok=True)
    if arguments.commande == "preparer":
        preparer_corpus(arguments.travail)
        preparer_modeles(arguments.travail)
        inventaire(arguments.travail, arguments.sortie)
        environnement(arguments.travail, arguments.sortie)
        return
    mesurer(arguments.travail, arguments.sortie)
    inventaire(arguments.travail, arguments.sortie)
    environnement(arguments.travail, arguments.sortie)


if __name__ == "__main__":
    main()
