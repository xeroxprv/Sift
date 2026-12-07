#!/usr/bin/env python3
"""Merge the 15 party shards into ios/Sift/Resources/politics_fr.json and docs/politics_fr.json, then validate."""

from datetime import datetime, timezone
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent
SHARDS_DIR = ROOT / "backend" / "politics_shards"
IOS_OUT = ROOT / "ios" / "Sift" / "Resources" / "politics_fr.json"
DOCS_OUT = ROOT / "docs" / "politics_fr.json"

PARTY_ORDER = [
    "arthaud",
    "melenchon",
    "roussel",
    "tondelier",
    "glucksmann",
    "cazeneuve",
    "villepin",
    "attal",
    "philippe",
    "bertrand",
    "retailleau",
    "lisnard",
    "dupont-aignan",
    "le-pen",
    "zemmour",
]

EXPECTED_SPECTRUM_LABELS = {
    "arthaud": "Extrême gauche",
    "melenchon": "Gauche radicale",
    "roussel": "Gauche radicale",
    "tondelier": "Écologiste",
    "glucksmann": "Centre gauche",
    "cazeneuve": "Centre gauche",
    "villepin": "Centre",
    "attal": "Centre",
    "philippe": "Centre droit",
    "bertrand": "Droite",
    "retailleau": "Droite",
    "lisnard": "Droite",
    "dupont-aignan": "Droite souverainiste",
    "le-pen": "Extrême droite",
    "zemmour": "Extrême droite",
}

VOTONS_2027_LEANING = {
    "arthaud": -95,
    "melenchon": -85,
    "roussel": -70,
    "tondelier": -55,
    "glucksmann": -35,
    "cazeneuve": -30,
    "villepin": 10,
    "attal": 15,
    "philippe": 25,
    "bertrand": 45,
    "retailleau": 55,
    "lisnard": 64,
    "dupont-aignan": 72,
    "le-pen": 85,
    "zemmour": 90,
}

ALLOWED_THEMES = {
    "Économie",
    "Institutions & société",
    "Écologie",
    "Europe",
    "Santé & social",
    "Éducation",
    "Sécurité",
    "Immigration",
}

ALLOWED_VERDICTS = {"Favorable", "Nuancé", "Critique"}
REQUIRED_ANALYSIS_FIELDS = (
    "authorsAndThinkers",
    "empiricalStudies",
    "normativeAssessment",
    "normativeVerdict",
)


def merge() -> dict:
    with IOS_OUT.open("r", encoding="utf-8") as f:
        existing = json.load(f)

    country = existing["country"]
    thinkers = existing["thinkers"]

    parties = []
    for slug in PARTY_ORDER:
        shard_path = SHARDS_DIR / f"{slug}.json"
        with shard_path.open("r", encoding="utf-8") as f:
            party = json.load(f)
            party["leaning"] = VOTONS_2027_LEANING[slug]
            parties.append(party)

    parties.sort(key=lambda p: p["leaning"])

    merged = {
        "generatedAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "country": country,
        "parties": parties,
        "thinkers": thinkers,
    }

    formatted = json.dumps(merged, indent=2, ensure_ascii=False) + "\n"
    IOS_OUT.write_text(formatted, encoding="utf-8")
    DOCS_OUT.write_text(formatted, encoding="utf-8")
    return merged


def validate(data: dict) -> list[str]:
    errors: list[str] = []

    if data.get("country") != "FR":
        errors.append(f"Expected country 'FR', got {data.get('country')!r}")

    parties = data.get("parties", [])
    if len(parties) != 15:
        errors.append(f"Expected 15 parties, got {len(parties)}")

    actual_order = [p.get("id") for p in parties]
    if actual_order != PARTY_ORDER:
        errors.append(f"Expected party order {PARTY_ORDER}, got {actual_order}")

    for party in parties:
        pid = party.get("id", "<unknown>")
        expected_label = EXPECTED_SPECTRUM_LABELS.get(pid)
        actual_label = party.get("spectrumLabel")
        if expected_label is not None and actual_label != expected_label:
            errors.append(f"Party {pid!r}: expected spectrumLabel {expected_label!r}, got {actual_label!r}")

    thinkers = data.get("thinkers", [])
    if len(thinkers) != 6:
        errors.append(f"Expected 6 thinkers, got {len(thinkers)}")

    total_proposals = 0
    bad_themes = []
    missing_analysis = []
    bad_verdicts = []
    forbidden_terms = []

    for party in parties:
        pid = party.get("id", "<unknown>")
        for idx, prop in enumerate(party.get("proposals", [])):
            total_proposals += 1
            prop_id = prop.get("id", f"{pid}[{idx}]")

            theme = prop.get("theme")
            if theme not in ALLOWED_THEMES:
                bad_themes.append((prop_id, theme))

            aa = prop.get("academicAnalysis")
            if not isinstance(aa, dict) or not aa:
                missing_analysis.append((prop_id, "academicAnalysis missing or not dict"))
                continue

            for field in REQUIRED_ANALYSIS_FIELDS:
                val = aa.get(field)
                if not isinstance(val, str) or not val.strip():
                    missing_analysis.append((prop_id, f"empty/missing {field}"))

            verdict = aa.get("normativeVerdict")
            if verdict not in ALLOWED_VERDICTS:
                bad_verdicts.append((prop_id, verdict))

            aa_text = json.dumps(aa, ensure_ascii=False).lower()
            for term in ("gauche", "left-wing"):
                if term in aa_text:
                    forbidden_terms.append((prop_id, term))

    if total_proposals != 509:
        errors.append(f"Expected 509 proposals, got {total_proposals}")
    if bad_themes:
        errors.append(f"Invalid themes ({len(bad_themes)}): {bad_themes[:10]}")
    if missing_analysis:
        errors.append(f"Missing/empty academicAnalysis fields ({len(missing_analysis)}): {missing_analysis[:10]}")
    if bad_verdicts:
        errors.append(f"Invalid normativeVerdict ({len(bad_verdicts)}): {bad_verdicts[:10]}")
    if forbidden_terms:
        errors.append(f"Forbidden terms in academicAnalysis ({len(forbidden_terms)}): {forbidden_terms[:10]}")

    if IOS_OUT.read_bytes() != DOCS_OUT.read_bytes():
        errors.append("ios/Sift/Resources/politics_fr.json and docs/politics_fr.json are not byte-identical")

    return errors


def main() -> int:
    data = merge()
    errors = validate(data)
    if errors:
        for err in errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1

    total_proposals = sum(len(p.get("proposals", [])) for p in data["parties"])
    print(
        f"OK: {len(data['parties'])} parties, {total_proposals} proposals, "
        f"{len(data['thinkers'])} thinkers, generatedAt={data['generatedAt']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
