#!/usr/bin/env python3
"""OBSOLÈTE pour la slice 013 : la voie Python n'est pas retenue. Ne pas lancer.

Expérimentation isolée d'origine : netteté et exposition, fonctions Facet épinglées.

Refuse de démarrer sans CULLING_TECHNICAL_EXPERIMENT=1.
Charge technical.py, image_cache.py et histogram.py par chemin.
N'écrit que le rapport et, avec --generate, les images synthétiques du dossier demandé.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.metadata
import importlib.util
import json
import os
import sys
import time
import types
from pathlib import Path

FORBIDDEN = (
    "torch",
    "torchvision",
    "insightface",
    "mediapipe",
    "rawpy",
    "pyiqa",
    "open_clip",
    "onnxruntime",
    "hdbscan",
    "tifffile",
    "imagecodecs",
    "pillow_heif",
)
LONG_EDGE = 1600


def refuse_without_agreement() -> None:
    if os.environ.get("CULLING_TECHNICAL_EXPERIMENT") != "1":
        print("CULLING_TECHNICAL_EXPERIMENT=1 manquant", file=sys.stderr)
        raise SystemExit(2)


def parse_pin(path: Path) -> dict[str, str]:
    fields: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip() or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        fields[key.strip()] = value.strip()
    return fields


def real(path: Path) -> str:
    return os.path.realpath(path)


def strip_clone_from_path(clone: str) -> None:
    kept = []
    for entry in sys.path:
        if not entry:
            kept.append(entry)
            continue
        if real(Path(entry)) == clone or real(Path(entry)).startswith(clone + os.sep):
            continue
        kept.append(entry)
    sys.path = kept


def load_by_path(qualname: str, path: Path):
    spec = importlib.util.spec_from_file_location(qualname, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"chargement impossible : {path}")
    module = importlib.util.module_from_spec(spec)
    sys.modules[qualname] = module
    spec.loader.exec_module(module)
    return module


def install_namespace(name: str) -> None:
    module = types.ModuleType(name)
    module.__path__ = []
    module.__package__ = name
    sys.modules[name] = module


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def fingerprint(directory: Path) -> dict[str, str]:
    if not directory.exists():
        return {}
    return {
        path.name: sha256(path)
        for path in sorted(directory.iterdir())
        if path.is_file()
    }


def distribution_versions() -> dict[str, str]:
    found = {}
    for name in ("numpy", "opencv-python-headless", "opencv-python", "scipy", "pillow"):
        try:
            found[name] = importlib.metadata.version(name)
        except importlib.metadata.PackageNotFoundError:
            found[name] = ""
    return found


def module_report(extract: str, clone: str) -> dict:
    forbidden_loaded = sorted(
        name for name in sys.modules if name.split(".", 1)[0] in FORBIDDEN
    )
    under_clone = []
    under_extract = []
    elsewhere = []
    for name, module in sorted(sys.modules.items()):
        file_name = getattr(module, "__file__", None)
        if not file_name:
            continue
        location = real(Path(file_name))
        if location == clone or location.startswith(clone + os.sep):
            under_clone.append({"module": name, "file": location})
        elif location == extract or location.startswith(extract + os.sep):
            under_extract.append(name)
        elif "site-packages" in location and "." not in name:
            elsewhere.append({"module": name, "file": location})
    specs = {}
    for name in FORBIDDEN:
        specs[name] = importlib.util.find_spec(name) is not None
    return {
        "forbidden_loaded": forbidden_loaded,
        "forbidden_find_spec": specs,
        "loaded_from_clone": under_clone,
        "loaded_from_extract": under_extract,
        "site_packages_top_level": elsewhere,
    }


def resize_long_edge(image, edge: int):
    import cv2

    height, width = image.shape[:2]
    long_edge = max(height, width)
    if long_edge <= edge:
        return image, int(width), int(height), False
    if width >= height:
        new_width = edge
        new_height = max(1, int(round(height * edge / width)))
    else:
        new_height = edge
        new_width = max(1, int(round(width * edge / height)))
    resized = cv2.resize(image, (new_width, new_height), interpolation=cv2.INTER_AREA)
    return resized, new_width, new_height, True


def bgr_from_pil(pil_image):
    """Même conversion que Facet `pil_to_bgr` : RGB vers BGR, une fois le mode RGB assuré."""
    import cv2
    import numpy as np

    rgb = pil_image.convert("RGB")
    return cv2.cvtColor(np.array(rgb), cv2.COLOR_RGB2BGR)


def as_float(value):
    if value is None:
        return None
    if isinstance(value, (bytes, bytearray)):
        return {"bytes": len(value)}
    return float(value)


def measure(technical, bgr) -> dict:
    sharpness = technical.TechnicalAnalyzer.get_sharpness_data(bgr, cache=None)
    histogram = technical.TechnicalAnalyzer.get_histogram_data(
        bgr, shadow_threshold=0.15, highlight_threshold=0.10, cache=None
    )
    raw = float(sharpness["raw_variance"])
    normalized = float(sharpness["normalized"])
    derived = raw / 50.0
    exposure = float(histogram["exposure_score"])
    return {
        "sharpness_raw_variance": raw,
        "sharpness_normalized_function": normalized,
        "sharpness_variance_over_50": derived,
        "sharpness_function_sits_on_cap": normalized == 10.0 and derived > 10.0,
        "sharpness_outside_0_10": not (0.0 <= normalized <= 10.0),
        "exposure_score_function": exposure,
        "exposure_outside_0_10": not (0.0 <= exposure <= 10.0),
        "exposure_sits_on_bound": exposure in (0.0, 10.0),
        "mean_luminance": as_float(histogram["mean_luminance"]),
        "spread": as_float(histogram["spread"]),
        "bimodality": as_float(histogram["bimodality"]),
        "shadow_clipped": int(histogram["shadow_clipped"]),
        "highlight_clipped": int(histogram["highlight_clipped"]),
        "histogram_bytes": len(histogram["histogram_bytes"] or b""),
    }


def save_rgb(array, path: Path, orientation: int | None = None) -> None:
    from PIL import Image

    image = Image.fromarray(array, mode="RGB")
    if orientation is None:
        image.save(path)
        return
    exif = image.getexif()
    exif[274] = orientation
    image.save(path, exif=exif)


def generate(directory: Path) -> None:
    import numpy as np
    from PIL import Image, ImageFilter

    directory.mkdir(parents=True, exist_ok=True)

    gradient = np.tile(np.linspace(0, 36, 600, dtype=np.uint8)[:, None], (1, 800))
    save_rgb(np.stack([gradient, gradient, gradient], axis=-1), directory / "01-dark-gradient.jpg")

    save_rgb(np.full((400, 400, 3), 40, dtype=np.uint8), directory / "02-flat.jpg")

    edges = np.zeros((480, 640, 3), dtype=np.uint8)
    edges[:, ::8] = 255
    edges[::8, :] = 255
    save_rgb(edges, directory / "03-edges.png")

    soft = Image.fromarray(edges, mode="RGB").filter(ImageFilter.GaussianBlur(radius=8))
    soft.save(directory / "04-soft.jpg")

    oriented = np.zeros((80, 320, 3), dtype=np.uint8)
    oriented[:, :160] = (180, 20, 20)
    oriented[:, 160:] = (20, 40, 180)
    save_rgb(oriented, directory / "05-exif-orientation.jpg", orientation=6)

    large = np.zeros((1600, 2400, 3), dtype=np.uint8)
    large[:, ::12] = 255
    large[::12, :] = 255
    save_rgb(large, directory / "06-large-edges.jpg")

    small = np.zeros((200, 320, 3), dtype=np.uint8)
    small[:, ::4] = 255
    small[::4, :] = 255
    save_rgb(small, directory / "07-small-edges.png")

    halves = np.zeros((1000, 1000, 3), dtype=np.uint8)
    halves[:, 500:] = 255
    save_rgb(halves, directory / "08-halves.jpg")

    save_rgb(np.full((500, 500, 3), 128, dtype=np.uint8), directory / "09-midgray.jpg")

    noise = np.random.default_rng(0).integers(0, 256, size=(600, 600, 3), dtype=np.uint8)
    save_rgb(noise, directory / "10-noise.jpg")

    portrait = np.tile(np.linspace(0, 80, 3000, dtype=np.uint8)[:, None], (1, 2000))
    portrait_rgb = np.stack([portrait, portrait, portrait], axis=-1)
    portrait_rgb[:, ::40] = 255
    save_rgb(portrait_rgb, directory / "11-portrait-gradient.jpg")

    checker = np.zeros((16, 16, 3), dtype=np.uint8)
    checker[::2, ::2] = 255
    checker[1::2, 1::2] = 255
    save_rgb(checker, directory / "12-checker.png")


def decode(path: Path):
    from PIL import Image, ImageOps

    with Image.open(path) as image:
        image.load()
        tag = image.getexif().get(274)
        stored = image.size
        transposed = ImageOps.exif_transpose(image)
        applied = tag not in (None, 1)
        return transposed, stored, tag, applied


def main() -> None:
    refuse_without_agreement()
    parser = argparse.ArgumentParser()
    parser.add_argument("--extract", type=Path, required=True)
    parser.add_argument("--fixtures", type=Path, required=True)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--pin", type=Path, required=True)
    parser.add_argument("--facet-clone", type=Path, required=True)
    parser.add_argument("--pass", dest="pass_name", default="cold")
    parser.add_argument("--generate", action="store_true")
    args = parser.parse_args()

    clone = real(args.facet_clone)
    extract = real(args.extract)
    if extract == clone or extract.startswith(clone + os.sep):
        print("l'extrait est dans le clone Facet", file=sys.stderr)
        raise SystemExit(3)
    for key in ("HF_HOME", "TORCH_HOME", "FACET_MODELS_DIR", "PYTHONPATH"):
        value = os.environ.get(key, "")
        if value and (clone in value or "Application Support/Facet" in value):
            print(f"{key} pointe vers Facet", file=sys.stderr)
            raise SystemExit(3)

    pin = parse_pin(args.pin)
    strip_clone_from_path(clone)
    started = time.perf_counter()
    import_started = time.perf_counter()
    install_namespace("analyzers")
    install_namespace("utils")
    image_cache = load_by_path("analyzers.image_cache", args.extract / "analyzers" / "image_cache.py")
    histogram = load_by_path("utils.histogram", args.extract / "utils" / "histogram.py")
    technical = load_by_path("analyzers.technical", args.extract / "analyzers" / "technical.py")
    import_seconds = time.perf_counter() - import_started
    del image_cache, histogram

    if args.generate:
        generate(args.fixtures)
    before = fingerprint(args.fixtures)
    if len(before) != 12:
        print(f"{len(before)} images, 12 attendues", file=sys.stderr)
        raise SystemExit(4)

    rows = []
    compute_started = time.perf_counter()
    for name in sorted(before):
        path = args.fixtures / name
        image_started = time.perf_counter()
        pil_image, stored, tag, applied = decode(path)
        full = bgr_from_pil(pil_image)
        full_height, full_width = full.shape[:2]
        resized, analyzed_width, analyzed_height, did_resize = resize_long_edge(full, LONG_EDGE)
        full_measure = measure(technical, full)
        edge_measure = measure(technical, resized)
        rows.append(
            {
                "name": name,
                "bytes": path.stat().st_size,
                "stored_width": stored[0],
                "stored_height": stored[1],
                "orientation_tag": tag,
                "orientation_applied": bool(applied),
                "source_width": full_width,
                "source_height": full_height,
                "analyzed_width": analyzed_width,
                "analyzed_height": analyzed_height,
                "resized": did_resize,
                "full_frame": full_measure,
                "long_edge_1600": edge_measure,
                "seconds": time.perf_counter() - image_started,
            }
        )
    compute_seconds = time.perf_counter() - compute_started
    after = fingerprint(args.fixtures)

    import cv2
    import numpy
    import scipy
    from PIL import Image

    report = {
        "pass": args.pass_name,
        "pin": pin,
        "python": sys.version,
        "executable": sys.executable,
        "prefix": sys.prefix,
        "versions": distribution_versions(),
        "cv2_version": cv2.__version__,
        "cv2_file": real(Path(cv2.__file__)),
        "numpy_version": numpy.__version__,
        "scipy_version": scipy.__version__,
        "pillow_version": Image.__version__,
        "import_seconds": import_seconds,
        "compute_seconds": compute_seconds,
        "total_seconds": time.perf_counter() - started,
        "modules": module_report(extract, clone),
        "license_present": (args.extract / "LICENSE").is_file(),
        "fixtures_unchanged": before == after,
        "fixture_hashes": before,
        "images": rows,
    }
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"report {args.report} images {len(rows)} seconds {report['total_seconds']:.3f}")


if __name__ == "__main__":
    main()
