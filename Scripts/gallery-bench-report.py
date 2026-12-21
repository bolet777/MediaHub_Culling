#!/usr/bin/env python3
"""Slice 099 — agrège les sorties JSONL du banc de fluidité (GalleryFluidityMeasureTests).

Usage : Scripts/gallery-bench-report.py DOSSIER_OU_FICHIER...

Pour chaque (taille, phase, instrumentation) : médiane [min – max] de chaque indicateur sur tous les passages
(plusieurs exécutions × plusieurs passages par phase). Sortie Markdown sur la sortie standard.
"""
import json
import pathlib
import statistics
import sys
from collections import defaultdict

PHASES = [
    "name-cold", "name-warm", "content-cold", "content-warm", "content-disk", "name-disk",
    "name-analysis", "content-analysis", "content-analysis-frozen", "endurance",
]

METRICS = [
    ("pilote >2P", lambda r: r["frames"]["over2P"], "{:.0f}"),
    ("pilote >32 ms", lambda r: r["frames"]["over32ms"], "{:.0f}"),
    ("pilote p95 ms", lambda r: r["frames"]["gapP95ms"], "{:.1f}"),
    ("pilote max ms", lambda r: r["frames"]["gapMaxms"], "{:.1f}"),
    ("reprise max ms", lambda r: r["main"]["longestStallMs"], "{:.0f}"),
    ("hôte ms", lambda r: r["hosting"]["totalMs"], "{:.0f}"),
    ("hôte n", lambda r: r["hosting"]["layouts"], "{:.0f}"),
    ("publications", lambda r: r["publishes"], "{:.0f}"),
    ("image à l'apparition %", lambda r: r["thumbs"]["imageAtAppearPct"], "{:.0f}"),
    ("délai p95 ms", lambda r: r["thumbs"]["latencyP95ms"], "{:.0f}"),
    ("sorties sans image", lambda r: r["thumbs"]["leftWithoutImage"], "{:.0f}"),
    ("mémoire après Mio", lambda r: r["memoryAfterMB"], "{:.0f}"),
]

TRACE_KEYS = [
    "grid.apply", "toolbar.relayMeasure", "model.recompute", "cell.configure",
    "thumb.originalDecode", "thumb.diskHit", "thumb.queueWait", "cache.persistIndex",
]


def load(paths):
    records = []
    for arg in paths:
        path = pathlib.Path(arg)
        files = sorted(path.glob("*.jsonl")) if path.is_dir() else [path]
        for file in files:
            for line in file.read_text().splitlines():
                if line.strip():
                    records.append(json.loads(line))
    return records


def summary(values, fmt):
    if not values:
        return "–"
    med = statistics.median(values)
    if len(values) == 1:
        return fmt.format(med)
    return f"{fmt.format(med)} [{fmt.format(min(values))}–{fmt.format(max(values))}]"


def main():
    records = load(sys.argv[1:] or ["."])
    passes = defaultdict(list)
    setups = defaultdict(list)
    for r in records:
        if r["kind"] == "pass":
            traced = bool(r.get("trace"))
            passes[(r["entries"], r["phase"], (traced, r.get("progressInterval")))].append(r)
        elif r["kind"] in ("setup", "end", "fs", "content", "idle"):
            setups[(r["entries"], r["kind"])].append(r)

    conditions = next((r.get("conditions") for r in records if r.get("conditions")), None)
    if conditions:
        print("## Conditions\n")
        print(", ".join(f"{k} = {v}" for k, v in sorted(conditions.items())))
        print()

    sizes = sorted({key[0] for key in passes})
    for size in sizes:
        print(f"## {size} entrées\n")
        for setup in setups.get((size, "setup"), []):
            print(f"- installation {setup['run']} : {setup['setupSeconds']:.0f} s, mémoire "
                  f"{setup['memoryAfterSetupMB']:.0f} Mio, cache système {setup.get('fsResidency')}")
        for fs in setups.get((size, "fs"), []):
            print(f"- {fs['run']} {fs['phase']} : originaux en cache système {fs['fsResident'] * 100:.0f} %")
        for idle in setups.get((size, "idle"), []):
            print(f"- {idle['run']} {idle['phase']} (sans défilement) : reprise max "
                  f"{idle['main']['longestStallMs']:.0f} ms, publications {idle['publishes']}")
        for end in setups.get((size, "end"), []):
            print(f"- fin {end['run']} : mémoire {end['memoryAtEndMB']:.0f} Mio, "
                  f"images décodées comptées {end['accountedDecodedMB']:.0f} Mio")
        print()
        variants = sorted({key[2] for key in passes if key[0] == size}, key=lambda v: (v[0], v[1] or -1))
        for variant in variants:
            traced, interval = variant
            phases = [p for p in PHASES if (size, p, variant) in passes]
            if not phases:
                continue
            title = f"Instrumentation {'active' if traced else 'inactive'}"
            if interval is not None:
                title += f", intervalle d'avancement {interval} s"
            print(f"### {title}\n")
            print("| indicateur | " + " | ".join(phases) + " |")
            print("|---|" + "---|" * len(phases))
            for name, getter, fmt in METRICS:
                cells = [summary([getter(r) for r in passes[(size, p, variant)]], fmt) for p in phases]
                print(f"| {name} | " + " | ".join(cells) + " |")
            print("| passages | " + " | ".join(str(len(passes[(size, p, variant)])) for p in phases) + " |")
            print()
            if traced:
                print("Compteurs (médiane du nombre / du total ms par passage) :\n")
                print("| compteur | " + " | ".join(phases) + " |")
                print("|---|" + "---|" * len(phases))
                for key in TRACE_KEYS:
                    cells = []
                    for p in phases:
                        stats = [r["trace"].get(key, {}) for r in passes[(size, p, variant)]]
                        counts = [s.get("n", 0) for s in stats]
                        totals = [s.get("totalMs", 0) for s in stats]
                        cells.append(f"{statistics.median(counts):.0f} / {statistics.median(totals):.0f}")
                    print(f"| {key} | " + " | ".join(cells) + " |")
                print()


if __name__ == "__main__":
    main()
