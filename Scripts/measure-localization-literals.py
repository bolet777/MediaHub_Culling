#!/usr/bin/env python3
"""Mesure les littéraux français (heuristique alignée sur LocalizationLiteralScanner) et écrit le JSON cliquet."""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

FRENCH_HINT = re.compile(r"[àâäéèêëïîôùûüçœæÀÂÄÉÈÊËÏÎÔÙÛÜÇŒÆ]")
FRENCH_WORD = re.compile(
    r"\b(le|la|les|des|une|un|pour|dans|avec|sans|photo|photos|étoile|étoiles|note|notes|"
    r"décision|conserver|rejet|rejetée|fichier|bibliothèque|mot-clé|collection|erreur|aucune|aucun|"
    r"vous|votre|afficher|retirer|enregistrer|supprimer|annuler|créer|modifier|ouvrir|fermer|"
    r"chargement|recherche|personnes|période|relocalisation|comparaison|format|structure|"
    r"vérification|accès|lecture|écrit|écrite|sidecar|hiérarchie)\b",
    re.I,
)
STRING_LITERAL = re.compile(r'"((?:[^"\\]|\\.)*)"')
L10N_CALL = re.compile(r"L10n\.(text|plural|photoCount)\s*\(")

LOT_A = {
    "Sources/MediaHubCulling/DecisionCommandBar.swift",
    "Sources/MediaHubCulling/RatingText.swift",
    "Sources/MediaHubCulling/GroupActionText.swift",
    "Sources/MediaHubCulling/DecisionMarkStyle.swift",
    "Sources/MediaHubCulling/DecisionPanel.swift",
}

EXEMPTIONS = [
    {
        "id": "heic_internal_diagnostics",
        "justification": (
            "Détails HEICNoteRefusal.detail et diagnostics d'écriture HEIC : jamais affichés bruts "
            "(research.md §3 ; l'app passe par HEICNoteL10n.localizedDiagnostic sur les clés catalogue)."
        ),
        "files": [
            "Sources/CullingMedia/HEICNoteWriter.swift",
            "Sources/CullingMedia/HEICNoteXMP.swift",
            "Sources/CullingMedia/HEICNoteContainer.swift",
        ],
    },
    {
        "id": "metadata_reader_internal",
        "justification": (
            "Messages MetadataReader.unreadable internes au parseur sidecar/XMP ; non exposés tels quels à l'écran."
        ),
        "files": ["Sources/CullingMedia/MetadataReader.swift"],
    },
    {
        "id": "technical_forbidden_word_list",
        "justification": "Liste de contrôle linguistique (TechnicalForbiddenWords), pas du texte utilisateur.",
        "files": ["Sources/CullingMedia/TechnicalJob.swift"],
    },
    {
        "id": "keyword_failure_legacy_db_values",
        "justification": (
            "Table de correspondance failure_reason FR historiques → codes (slice 050) ; jamais affichée, "
            "requis pour lecture tolérante sans migration SQL."
        ),
        "files": ["Sources/CullingMedia/KeywordWriteFailureKind.swift"],
    },
    {
        "id": "catalog_invalid_read_developer",
        "justification": "Messages KeywordCatalogError.invalidRead pour données incohérentes ; erreurs développeur, non exposées à l'écran.",
        "files": [
            "Sources/CullingCore/CatalogKeywords.swift",
            "Sources/CullingCore/CatalogPeople.swift",
            "Sources/CullingCore/CatalogFileWrite.swift",
            "Sources/CullingCore/CatalogRatings.swift",
            "Sources/CullingCore/Keyword.swift",
        ],
    },
    {
        "id": "rating_write_internal_diagnostics",
        "justification": (
            "RatingFileWrite : libellés parse XMP/Exif techniques et diagnostic NSError ; "
            "l'app traduit les EcritureFailure via L10n ; detail = cause système si exposé."
        ),
        "files": ["Sources/CullingMedia/RatingFileWrite.swift"],
    },
    {
        "id": "technical_specimen_token",
        "justification": "Jeton interne de specimen d'analyse (TechnicalAnalysisConversion), non UI.",
        "files": ["Sources/CullingMedia/TechnicalAnalysisConversion.swift"],
    },
]


def strip_comments(source: str) -> str:
    out = []
    i = 0
    chars = list(source)
    while i < len(chars):
        if i + 1 < len(chars) and chars[i] == "/" and chars[i + 1] == "/":
            i += 2
            while i < len(chars) and chars[i] != "\n":
                i += 1
            continue
        if i + 1 < len(chars) and chars[i] == "/" and chars[i + 1] == "*":
            i += 2
            while i + 1 < len(chars):
                if chars[i] == "*" and chars[i + 1] == "/":
                    i += 2
                    break
                i += 1
            continue
        out.append(chars[i])
        i += 1
    return "".join(out)


def looks_french(literal: str) -> bool:
    if len(literal) < 2:
        return False
    unescaped = literal.replace('\\"', '"').replace("\\n", "\n")
    if FRENCH_HINT.search(unescaped):
        return True
    return FRENCH_WORD.search(unescaped) is not None


def is_technical_id(literal: str) -> bool:
    if literal.startswith("DecisionCommandID") or literal.startswith("decision-"):
        return True
    if "\\(" in literal and not FRENCH_HINT.search(literal.replace('\\"', '"')):
        return True
    if " " in literal or "«" in literal:
        return False
    allowed = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-:")
    return all(c in allowed for c in literal)


def is_l10n_arg(source: str, start: int) -> bool:
    window = source[max(0, start - 120) : start]
    if L10N_CALL.search(window):
        return True
    if "localizationKey" in window or window.endswith("catalogKey)"):
        return True
    return False


def is_technical_ctx(source: str, start: int) -> bool:
    window = source[max(0, start - 80) : start + min(80, len(source) - start)]
    if ".accessibilityIdentifier(" in window:
        return True
    if 'LayoutMarker(' in window and 'name: "' in window:
        return True
    if "NSLocalizedString(" in window:
        return True
    if re.search(r'#"[A-Za-z0-9._-]+"#', window):
        return True
    if "String(format:" in window or "String(format :" in window:
        return True
    if "localizedDescription" in window:
        return True
    return False


def count_file(path: Path, exempt: bool) -> int:
    if exempt:
        return 0
    text = strip_comments(path.read_text(encoding="utf-8"))
    count = 0
    for match in STRING_LITERAL.finditer(text):
        literal = match.group(1)
        if not looks_french(literal) or is_technical_id(literal):
            continue
        if is_l10n_arg(text, match.start(1)):
            continue
        if is_technical_ctx(text, match.start(1)):
            continue
        count += 1
    return count


def main() -> int:
    exempt_files = {f for ex in EXEMPTIONS for f in ex["files"]}
    roots = [
        ROOT / "Sources/MediaHubCulling",
        ROOT / "Sources/CullingMedia",
        ROOT / "Sources/CullingCore",
    ]
    ceilings: dict[str, int] = {}
    for root in roots:
        if not root.is_dir():
            continue
        for path in root.rglob("*.swift"):
            rel = path.relative_to(ROOT).as_posix()
            exempt = rel in exempt_files
            ceilings[rel] = count_file(path, exempt)

    for rel in LOT_A:
        ceilings[rel] = 0

    for rel in exempt_files:
        ceilings[rel] = 0

    for root in (ROOT / "Sources/CullingCore", ROOT / "Sources/CullingMedia"):
        if root.is_dir():
            for path in root.rglob("*.swift"):
                rel = path.relative_to(ROOT).as_posix()
                if rel not in exempt_files:
                    ceilings[rel] = ceilings.get(rel, count_file(path, False))

    payload = {"ceilings": dict(sorted(ceilings.items())), "exemptions": EXEMPTIONS}
    out = ROOT / "Tests/Support/localization-literal-ceiling.json"
    out.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    total = sum(ceilings.values())
    nonzero = sum(1 for v in ceilings.values() if v > 0)
    print(f"Wrote {out}")
    print(f"files={len(ceilings)} nonzero={nonzero} total_literals={total}")
    return 0


if __name__ == "__main__":
    sys.exit(main())