#!/usr/bin/env python3
"""
Sift French Politics Pipeline
Scrapes the 12 major 2027 presidential candidates directly from votons-2027.fr,
gathers diversified empirical & academic studies via OpenAlex and Crossref,
synthesizes feasibility and 3-part evidence analysis via Gemini (with deterministic fallback),
and writes docs/politics_fr.json.
"""

from __future__ import annotations

import argparse
import html
import json
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from bs4 import BeautifulSoup


def _load_local_env() -> None:
    """Load key=value pairs from gitignored .env files if not already in os.environ."""
    repo_root = Path(__file__).resolve().parent.parent
    for env_path in (repo_root / ".env", Path(__file__).resolve().parent / ".env"):
        if not env_path.is_file():
            continue
        for raw_line in env_path.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, val = line.split("=", 1)
            key = key.strip()
            val = val.strip().strip('"').strip("'")
            if key and key not in os.environ:
                os.environ[key] = val


_load_local_env()

USER_AGENT = "SiftPoliticsPipeline/1.1 (https://xeroxprv.github.io/Sift/; mailto:contact@siftnews.app)"
MAILTO = "contact@siftnews.app"
HTTP_TIMEOUT_SECONDS = 15
DEFAULT_GEMINI_MODEL = (
    os.environ.get("SIFT_GEMINI_MODEL", "gemini-3.1-flash-lite").strip()
    or "gemini-3.1-flash-lite"
)
GEMINI_MODELS: tuple[str, ...] = tuple(
    dict.fromkeys([DEFAULT_GEMINI_MODEL, "gemini-3.5-flash-lite"])
)
_GEMINI_PRICING_PER_1M: dict[str, tuple[float, float]] = {
    "2.5": (0.10, 0.40),
    "3.1": (0.25, 1.50),
    "3.5": (0.30, 2.50),
}
_POLITICS_BATCH_SIZE = 5
_POLITICS_MAX_OUTPUT_TOKENS = 4096
_FALLBACK_TIMELINE = (
    "Déploiement progressif sur le quinquennat par voie législative ordinaire, "
    "décrets d'application ou négociation européenne."
)
VOTONS_ROOT_URL = "https://votons-2027.fr/"

CANDIDATE_SLUGS = [
    "melenchon",
    "roussel",
    "tondelier",
    "glucksmann",
    "arthaud",
    "cazeneuve",
    "attal",
    "philippe",
    "retailleau",
    "bertrand",
    "le-pen",
    "zemmour",
]

PARTY_SHORT_NAMES = {
    "La France Insoumise": "LFI",
    "Parti communiste français": "PCF",
    "Les Écologistes": "EELV",
    "Place publique": "Place publique",
    "Lutte Ouvrière": "LO",
    "La Convention": "La Convention",
    "Renaissance": "Renaissance",
    "Horizons": "Horizons",
    "Les Républicains": "LR",
    "Nous France (ex-LR)": "Nous France",
    "Rassemblement National": "RN",
    "Reconquête": "Reconquête",
}

_API_LOCK = threading.Lock()
_LAST_API_CALL = 0.0
_QUERY_CACHE: dict[str, list[dict[str, Any]]] = {}
_OPENALEX_RATE_LIMITED = False


def _clean_text(raw: str | None) -> str:
    if not raw:
        return ""
    text = html.unescape(raw)
    text = re.sub(r"<[^>]+>", " ", text)
    text = re.sub(r"\s+", " ", text).strip()
    return text


def _normalize_doi_url(doi: str | None) -> str | None:
    if not doi:
        return None
    doi = doi.strip()
    if doi.startswith("https://doi.org/") or doi.startswith("http://doi.org/"):
        return doi.replace("http://", "https://", 1)
    if doi.startswith("doi:"):
        doi = doi[4:].strip()
    if doi.startswith("10."):
        return f"https://doi.org/{doi}"
    return doi if doi.startswith("https://") or doi.startswith("http://") else None


def _rate_limited_get_json(url: str, min_interval: float = 0.3, retry_429: bool = True) -> dict[str, Any]:
    """Polite HTTP GET with rate limiting and optional 429 retry."""
    global _LAST_API_CALL
    attempts = 3 if retry_429 else 1
    for attempt in range(attempts):
        with _API_LOCK:
            now = time.monotonic()
            wait = min_interval - (now - _LAST_API_CALL)
            if wait > 0:
                time.sleep(wait)
            _LAST_API_CALL = time.monotonic()

        req = urllib.request.Request(
            url,
            headers={
                "User-Agent": USER_AGENT,
                "Accept": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=HTTP_TIMEOUT_SECONDS) as resp:
                return json.loads(resp.read().decode("utf-8", errors="replace"))
        except urllib.error.HTTPError as exc:
            if exc.code == 429 and retry_429 and attempt < attempts - 1:
                time.sleep(2.0 * (attempt + 1))
                continue
            raise
    return {}


def _fetch_html(url: str) -> str:
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36",
            "Accept": "text/html,application/xhtml+xml",
        },
    )
    with urllib.request.urlopen(req, timeout=HTTP_TIMEOUT_SECONDS) as resp:
        return resp.read().decode("utf-8", errors="replace")


def _map_votons_theme(raw_theme: str, measure_text: str) -> str:
    """Map votons-2027.fr themes to the 6 canonical Sift themes."""
    t = raw_theme.strip().lower()
    m = measure_text.lower()

    if "économie" in t or "economie" in t:
        return "Économie"
    if "écologie" in t or "ecologie" in t:
        return "Énergie & Climat"
    if "europe" in t:
        return "Europe & International"
    if "éducation" in t or "education" in t:
        return "Éducation & Santé"
    if "sécurité" in t or "securite" in t or "immigration" in t:
        return "Sécurité & Immigration"
    if "santé" in t or "sante" in t:
        health_kw = (
            "santé", "hôpital", "hôpitaux", "médecin", "soin", "médicament",
            "assurance maladie", "sécurité sociale", "ehpad", "handicap",
            "désert médical", "euthanasie", "fin de vie", "infirmier",
        )
        if any(kw in m for kw in health_kw):
            return "Éducation & Santé"
        return "Social & Retraites"
    if "institution" in t or "société" in t or "societe" in t:
        if any(kw in m for kw in ("europe", "ue ", "union européenne", "otan", "traité")):
            return "Europe & International"
        if any(kw in m for kw in ("police", "justice", "prison", "délinquance", "frontière", "immigration")):
            return "Sécurité & Immigration"
        return "Social & Retraites"
    return "Social & Retraites"


def _make_concise_title(verbatim_text: str) -> str:
    """Return the full cleaned Phare measure text without truncation."""
    return _clean_text(verbatim_text)


def _build_search_query(theme: str, verbatim_text: str) -> str:
    """Build a focused academic search query from theme and measure text."""
    m = verbatim_text.lower()
    if any(w in m for w in ("immigr", "asile", "oqtf", "fronti", "titre de séjour", "régularisation")):
        return "immigration fiscal impact crime CEPII France"
    if any(w in m for w in ("délinquance", "prison", "police", "peine", "récidive", "victime", "bracelet")):
        return "policing sentencing deterrence recidivism criminal justice"
    if any(w in m for w in ("logement", "loyer", "hlm", "hébergement")):
        return "social housing supply rent control France"
    if any(w in m for w in ("étudiant", "jeune", "bourse", "rsa", "revenu d'autonomie", "garantie d'autonomie")):
        return "youth basic income student grant higher education"
    if any(w in m for w in ("retraite", "pension", "annuité", "64 ans", "60 ans")):
        return "pension reform retirement age sustainability France"
    if any(w in m for w in ("smic", "salaire", "pouvoir d'achat", "35 heures", "32 heures", "temps de travail")):
        return "minimum wage working hours employment inflation France"
    if any(w in m for w in ("isf", "zucman", "patrimoine", "milliardaire", "exit tax", "impôt", "fiscal", "taxe", "dividende")):
        return "wealth tax capital taxation inequality Piketty Zucman"
    if any(w in m for w in ("pesticide", "glyphosate", "engrais", "agriculture", "agricole", "agroécolog")):
        return "pesticides agroecology sustainable agriculture food policy"
    if any(w in m for w in ("nucléaire", "epr", "renouvelable", "éolien", "solaire", "électricité", "énergie")):
        return "nuclear renewable energy decarbonization electricity France"
    if any(w in m for w in ("hôpital", "santé", "médecin", "désert médical", "soin", "sécurité sociale", "infirmier")):
        return "public hospital healthcare access medical deserts France"
    if any(w in m for w in ("école", "éducation", "université", "enseign", "professeur", "parcoursup", "mixité")):
        return "public education class size teacher pay inequality France"
    if any(w in m for w in ("référendum", "ric", "constituante", "proportionnelle", "49.3", "démocratie", "média")):
        return "direct democracy citizens assembly proportional representation"
    if any(w in m for w in ("otan", "défense", "armée", "militaire", "ukraine")):
        return "NATO European defense strategic autonomy security"
    if any(w in m for w in ("climat", "carbone", "ges", "décroissance", "sobriété", "ferroviaire", "train")):
        return "decarbonization climate policy rail transport ecological transition"
    if re.search(r"\b(?:europe|européen|européenne|ue|traité|euro|souveraineté|bruxelles|schengen)\b", m):
        return "European Union fiscal rules Stability Growth Pact"

    stopwords = {
        "les", "des", "une", "pour", "dans", "avec", "sans", "sur", "par", "plus",
        "tous", "toutes", "tout", "être", "faire", "mise", "place", "afin", "vers",
        "entre", "leurs", "leur", "notre", "cette", "ces", "aux", "qui", "que",
    }
    words = [
        w for w in re.findall(r"[a-zàâäéèêëïîôöùûüç]{4,}", m)
        if w not in stopwords
    ]
    if words:
        return " ".join(words[:5])
    return theme


def scrape_votons_candidate(slug: str) -> dict[str, Any]:
    """Scrape candidate metadata and 10-12 Phare measures across themes from votons-2027.fr."""
    programme_url = f"https://votons-2027.fr/candidats/{slug}/programme"
    raw_html = _fetch_html(programme_url)
    soup = BeautifulSoup(raw_html, "html.parser")

    # 1. Candidate full name from JSON-LD BreadcrumbList
    leader = ""
    for sc in soup.find_all("script", type="application/ld+json"):
        try:
            data = json.loads(sc.string or "{}")
            for node in data.get("@graph", []):
                if node.get("@type") == "BreadcrumbList":
                    for item in node.get("itemListElement", []):
                        if item.get("position") == 3:
                            leader = _clean_text(item.get("name"))
        except Exception:
            continue
    if not leader:
        h1 = soup.find("h1")
        h1_text = _clean_text(h1.get_text(" ", strip=True) if h1 else "")
        leader = re.sub(r"^Programme\s+(de|d’|d')\s*", "", h1_text)
        leader = re.sub(r"\s+pour\s+2027$", "", leader).strip() or slug.title()

    # 2. Party name & spectrum label
    party_el = soup.select_one("span.party-name")
    party_name = _clean_text(party_el.get_text(" ", strip=True) if party_el else "") or leader
    short_name = PARTY_SHORT_NAMES.get(party_name, party_name)

    hemi_el = soup.select_one("span.hemi-lg") or soup.select_one("span.hemi-sm")
    spectrum_label = _clean_text(hemi_el.get_text(" ", strip=True) if hemi_el else "") or "Non classé"

    fsrc_el = soup.select_one("a.fsrc")
    official_program_url = (
        fsrc_el["href"].strip()
        if fsrc_el and fsrc_el.has_attr("href") and str(fsrc_el["href"]).startswith("http")
        else programme_url
    )

    # 3. Collect Phare measures per theme
    by_theme: list[tuple[str, list[dict[str, str]]]] = []
    for body in soup.select("div.all-sec-body"):
        sec = body.parent
        h3 = sec.find("h3") if sec else None
        raw_theme = _clean_text(h3.get_text(" ", strip=True) if h3 else "") or "Société"
        theme_measures: list[dict[str, str]] = []
        for li in body.select("li.measure"):
            phare_badge = li.select_one("span.m-phare")
            if not phare_badge:
                continue
            p_text = li.select_one("p.m-text")
            if not p_text:
                continue
            p_clone = BeautifulSoup(str(p_text), "html.parser")
            for badge in p_clone.select("span.m-phare"):
                badge.decompose()
            verbatim = _clean_text(p_clone.get_text(" ", strip=True))
            if not verbatim:
                continue
            a_src = li.select_one("a.m-src")
            src_url = (
                a_src["href"].strip()
                if a_src and a_src.has_attr("href") and str(a_src["href"]).startswith("http")
                else programme_url
            )
            theme_measures.append(
                {
                    "rawTheme": raw_theme,
                    "verbatim": verbatim,
                    "sourceUrl": src_url,
                }
            )
        if theme_measures:
            by_theme.append((raw_theme, theme_measures))

    # 4. Round-robin selection across all available themes to pick 12 Phare measures
    selected: list[dict[str, str]] = []
    seen_texts: set[str] = set()
    max_depth = max((len(items) for _, items in by_theme), default=0)
    for depth in range(max_depth):
        for _, items in by_theme:
            if depth >= len(items):
                continue
            item = items[depth]
            key = item["verbatim"][:120].lower()
            if key in seen_texts:
                continue
            seen_texts.add(key)
            selected.append(item)
            if len(selected) >= 12:
                break
        if len(selected) >= 12:
            break

    proposals: list[dict[str, Any]] = []
    for idx, item in enumerate(selected, start=1):
        sift_theme = _map_votons_theme(item["rawTheme"], item["verbatim"])
        proposals.append(
            {
                "id": f"{slug}-{idx:02d}",
                "theme": sift_theme,
                "rawTheme": item["rawTheme"],
                "title": _make_concise_title(item["verbatim"]),
                "officialSummary": item["verbatim"],
                "officialSourceUrl": item["sourceUrl"],
                "votonsUrl": programme_url,
                "searchQuery": _build_search_query(sift_theme, item["verbatim"]),
            }
        )

    return {
        "id": slug,
        "name": party_name,
        "shortName": short_name,
        "leader": leader,
        "spectrumLabel": spectrum_label,
        "officialProgramUrl": official_program_url,
        "votonsUrl": programme_url,
        "proposals": proposals,
    }


def _infer_study_methodology(text: str) -> str | None:
    low = (text or "").lower()
    if any(k in low for k in ("meta-analysis", "méta-analyse", "systematic review", "revue systématique")):
        return "Meta-analysis"
    if any(k in low for k in ("randomized", "randomised", "rct", "controlled trial", "essai contrôlé", "essai randomisé")):
        return "RCT"
    if any(k in low for k in ("difference-in-differences", "diff-in-diff", "quasi-experimental", "quasi-expérimental", "natural experiment", "regression discontinuity", "instrumental variable")):
        return "Quasi-exp / DiD"
    if any(k in low for k in ("panel data", "longitudinal", "cohort", "survey", "enquête", "donnees de panel", "données de panel")):
        return "Panel / Survey"
    if any(k in low for k in ("simulation", "microsimulation", "computable general equilibrium", "modèle", "policy brief", "rapport", "working paper")):
        return "Policy / Model"
    return None


def fetch_openalex_studies(query: str, limit: int = 3) -> list[dict[str, Any]]:
    """Query OpenAlex works API for relevant peer-reviewed or institutional studies."""
    global _OPENALEX_RATE_LIMITED
    if _OPENALEX_RATE_LIMITED:
        return []
    cache_key = f"oa:{query}:{limit}"
    if cache_key in _QUERY_CACHE:
        return _QUERY_CACHE[cache_key]

    results: list[dict[str, Any]] = []
    queries_to_try = [query]
    words = query.split()
    if len(words) > 4:
        queries_to_try.append(" ".join(words[:4]))

    data: dict[str, Any] = {}
    for q in queries_to_try:
        encoded = urllib.parse.quote(q)
        url = (
            f"https://api.openalex.org/works?search={encoded}"
            f"&filter=publication_year:>2009,has_doi:true&per-page={limit + 2}&mailto={MAILTO}"
        )
        try:
            data = _rate_limited_get_json(url, min_interval=0.3, retry_429=False)
            if data.get("results"):
                break
        except urllib.error.HTTPError as exc:
            if exc.code == 429:
                _OPENALEX_RATE_LIMITED = True
                print("[warn] OpenAlex returned 429; relying on Crossref + domain anchors for remaining queries.", file=sys.stderr)
            else:
                print(f"[warn] OpenAlex query failed for '{q}': {exc}", file=sys.stderr)
            _QUERY_CACHE[cache_key] = results
            return results
        except Exception as exc:
            print(f"[warn] OpenAlex query failed for '{q}': {exc}", file=sys.stderr)
            _QUERY_CACHE[cache_key] = results
            return results

    for work in data.get("results", []):
        title = _clean_text(work.get("title"))
        if not title or len(title) < 8:
            continue
        doi_url = _normalize_doi_url(work.get("doi"))
        primary_loc = work.get("primary_location") or {}
        landing_url = primary_loc.get("landing_page_url")
        final_url = doi_url or (landing_url if isinstance(landing_url, str) and landing_url.startswith("http") else None)
        if not final_url:
            continue

        source_obj = primary_loc.get("source") or {}
        journal = _clean_text(source_obj.get("display_name")) or "OpenAlex"
        year = work.get("publication_year")
        authorships = work.get("authorships") or []
        authors = [
            _clean_text((a.get("author") or {}).get("display_name"))
            for a in authorships[:3]
            if (a.get("author") or {}).get("display_name")
        ]

        raw_doi = work.get("doi")
        doi_str = None
        if isinstance(raw_doi, str) and raw_doi.strip():
            doi_str = raw_doi.strip().replace("https://doi.org/", "").replace("http://doi.org/", "")
        abstract_terms = " ".join((work.get("abstract_inverted_index") or {}).keys())
        methodology = _infer_study_methodology(f"{title} {abstract_terms}")
        cited_by = work.get("cited_by_count")
        is_oa = (work.get("open_access") or {}).get("is_oa")

        results.append(
            {
                "title": title,
                "authors": authors,
                "year": int(year) if isinstance(year, int) else None,
                "journal": journal,
                "url": final_url,
                "doi": doi_str,
                "citedByCount": int(cited_by) if isinstance(cited_by, int) else None,
                "isOpenAccess": bool(is_oa) if isinstance(is_oa, bool) else None,
                "methodology": methodology,
                "provider": "OpenAlex",
            }
        )
        if len(results) >= limit:
            break

    _QUERY_CACHE[cache_key] = results
    return results


def fetch_crossref_studies(query: str, limit: int = 3) -> list[dict[str, Any]]:
    """Query Crossref works API for relevant academic articles."""
    cache_key = f"cr:{query}:{limit}"
    if cache_key in _QUERY_CACHE:
        return _QUERY_CACHE[cache_key]

    encoded = urllib.parse.quote(query)
    url = f"https://api.crossref.org/works?query={encoded}&rows={limit + 2}&sort=relevance&mailto={MAILTO}"
    results: list[dict[str, Any]] = []
    try:
        data = _rate_limited_get_json(url, min_interval=0.25)
    except Exception as exc:
        print(f"[warn] Crossref query failed for '{query}': {exc}", file=sys.stderr)
        _QUERY_CACHE[cache_key] = results
        return results

    items = (data.get("message") or {}).get("items") or []
    for item in items:
        titles = item.get("title") or []
        title = _clean_text(titles[0] if titles else "")
        if not title or len(title) < 8:
            continue
        final_url = _normalize_doi_url(item.get("DOI")) or item.get("URL")
        if not final_url or not str(final_url).startswith("http"):
            continue

        container = item.get("container-title") or []
        journal = _clean_text(container[0] if container else "") or _clean_text(item.get("publisher")) or "Crossref"

        year: int | None = None
        for date_key in ("published-print", "published-online", "created"):
            parts = ((item.get(date_key) or {}).get("date-parts") or [[]])[0]
            if parts and isinstance(parts[0], int):
                year = parts[0]
                break

        raw_authors = item.get("author") or []
        authors = []
        for a in raw_authors[:3]:
            given = _clean_text(a.get("given"))
            family = _clean_text(a.get("family"))
            full = f"{given} {family}".strip()
            if full:
                authors.append(full)

        raw_doi = item.get("DOI")
        doi_str = str(raw_doi).strip() if isinstance(raw_doi, str) and raw_doi.strip() else None
        cited_by = item.get("is-referenced-by-count")
        methodology = _infer_study_methodology(title)

        results.append(
            {
                "title": title,
                "authors": authors,
                "year": year,
                "journal": journal,
                "url": str(final_url),
                "doi": doi_str,
                "citedByCount": int(cited_by) if isinstance(cited_by, int) else None,
                "methodology": methodology,
                "provider": "Crossref",
            }
        )
        if len(results) >= limit:
            break

    _QUERY_CACHE[cache_key] = results
    return results


def _anchor_studies_for_proposal(proposal: dict[str, Any]) -> list[dict[str, Any]]:
    """Return diversified, domain-matched empirical anchor studies by theme & topic."""
    theme = (proposal.get("theme") or "").lower()
    hay = f"{proposal.get('title', '')} {proposal.get('officialSummary', '')} {proposal.get('searchQuery', '')}".lower()
    anchors: list[dict[str, Any]] = []

    # 1. Immigration & Security: CEPII Philippe & Valette + INSEE / François Héran
    if any(k in hay for k in ("immigr", "étrang", "fronti", "asile", "oqtf", "délinquance", "sécurité", "prison", "police", "nationalité")) or "sécurité" in theme:
        anchors.append({
            "title": "Pourquoi le lien entre immigration et délinquance est une illusion",
            "authors": ["Arnaud Philippe", "Jérôme Valette"],
            "year": 2023,
            "journal": "CEPII / La Lettre du CEPII n° 436",
            "url": "https://doi.org/10.64628/aak.uda4nu5ax",
        })
        anchors.append({
            "title": "Immigrés et descendants d'immigrés en France",
            "authors": ["INSEE", "François Héran"],
            "year": 2023,
            "journal": "INSEE Références",
            "url": "https://www.insee.fr/fr/statistiques/6793391",
        })

    # 2. Wealth & Taxation: Piketty / Saez / Zucman / WID
    if any(k in hay for k in ("impôt", "isf", "fortune", "patrimoine", "milliardaire", "dividende", "capital", "fiscal", "héritage", "taxe", "tva", "csg", "dette")):
        anchors.append({
            "title": "Wealth Inequality in the United States since 1913: Evidence from Capitalized Income Tax Data",
            "authors": ["Emmanuel Saez", "Gabriel Zucman"],
            "year": 2016,
            "journal": "Quarterly Journal of Economics (NBER w20625)",
            "url": "https://doi.org/10.3386/w20625",
        })
        anchors.append({
            "title": "World Inequality Database (WID.world) — France",
            "authors": ["Thomas Piketty", "Lucas Chancel", "Gabriel Zucman"],
            "year": 2024,
            "journal": "World Inequality Lab",
            "url": "https://wid.world/fr/accueil/",
        })

    # 3. Labor, Wages & Pensions: OFCE / David Card / Michaël Zemmour
    if any(k in hay for k in ("salaire", "smic", "travail", "35 heures", "retraite", "pension", "chômage", "emploi", "cotisation", "pouvoir d'achat", "social")) or "social" in theme:
        anchors.append({
            "title": "Myth and Measurement: The New Economics of the Minimum Wage",
            "authors": ["David Card", "Alan B. Krueger"],
            "year": 2015,
            "journal": "Princeton University Press",
            "url": "https://doi.org/10.1515/9781400880874",
        })
        anchors.append({
            "title": "Protection sociale : cotiser plus pour socialiser plus",
            "authors": ["Michaël Zemmour"],
            "year": 2025,
            "journal": "Alternatives Économiques / OFCE",
            "url": "https://doi.org/10.3917/ae.462.0038",
        })

    # 4. Energy & Climate: ADEME / RTE / IPCC (and Hickel STRICTLY for degrowth/post-growth/ecological limits)
    if "énergie" in theme or "climat" in theme or any(k in hay for k in ("énergie", "nucléaire", "renouvelable", "climat", "carbone", "écolog", "rénovation", "ferroviaire", "train")):
        anchors.append({
            "title": "Transitions 2050 : choisir maintenant pour le climat",
            "authors": ["ADEME"],
            "year": 2022,
            "journal": "ADEME",
            "url": "https://transitions2050.ademe.fr/",
        })
        anchors.append({
            "title": "Futurs énergétiques 2050",
            "authors": ["RTE France"],
            "year": 2022,
            "journal": "RTE",
            "url": "https://www.rte-france.com/analyses-tendances-et-prospectives/bilan-previsionnel-2050-futurs-energetiques",
        })
        anchors.append({
            "title": "Climate Change 2022: Mitigation of Climate Change (AR6 WGIII)",
            "authors": ["IPCC / GIEC"],
            "year": 2022,
            "journal": "IPCC",
            "url": "https://www.ipcc.ch/report/ar6/wg3/",
        })

    # Jason Hickel strictly reserved for degrowth / post-growth / ecological limits
    if any(k in hay for k in ("décroissance", "post-croissance", "degrowth", "sobriété", "limites planétaires", "croissance verte", "planification écologique")):
        anchors.append({
            "title": "Degrowth scenarios for emissions neutrality",
            "authors": ["Jason Hickel"],
            "year": 2022,
            "journal": "Nature Food",
            "url": "https://doi.org/10.1038/s43016-022-00516-9",
        })

    # 5. Health & Education: DREES / Julien Grenet
    if "éducation" in theme or "santé" in theme or any(k in hay for k in ("santé", "hôpital", "médecin", "école", "éducation", "université", "professeur", "parcoursup", "enseign", "soin")):
        anchors.append({
            "title": "Les dépenses de santé et l'offre de soins en France",
            "authors": ["DREES"],
            "year": 2024,
            "journal": "DREES — Ministère de la Santé",
            "url": "https://drees.solidarites-sante.gouv.fr/",
        })
        anchors.append({
            "title": "Économie des politiques publiques",
            "authors": ["Antoine Bozio", "Julien Grenet"],
            "year": 2010,
            "journal": "La Découverte / IPP",
            "url": "https://doi.org/10.3917/dec.bozio.2010.01",
        })

    # 6. Europe & International fallback anchor
    if "europe" in theme and not anchors:
        anchors.append({
            "title": "Études et analyses sur la gouvernance économique et politique de l'UE",
            "authors": ["Institut Jacques Delors"],
            "year": 2024,
            "journal": "Institut Jacques Delors",
            "url": "https://www.institutdelors.eu/",
        })

    return anchors


def gather_studies_for_proposal(proposal: dict[str, Any]) -> list[dict[str, Any]]:
    """Fetch and deduplicate studies from OpenAlex, Crossref, and domain anchors."""
    query = proposal.get("searchQuery") or proposal.get("title", "")
    oa = fetch_openalex_studies(query, limit=2)
    cr = fetch_crossref_studies(query, limit=2)
    anchors = _anchor_studies_for_proposal(proposal)

    merged: list[dict[str, Any]] = []
    seen_urls: set[str] = set()
    seen_titles: set[str] = set()
    for study in anchors + oa + cr:
        url_key = study["url"].lower().rstrip("/")
        title_key = re.sub(r"[^a-z0-9]+", "", study["title"].lower())[:80]
        if url_key in seen_urls or title_key in seen_titles:
            continue
        seen_urls.add(url_key)
        seen_titles.add(title_key)
        merged.append(study)
        if len(merged) >= 5:
            break
    return merged


def _format_study_refs(studies: list[dict[str, Any]], max_items: int = 3) -> str:
    refs = []
    for s in studies[:max_items]:
        authors = ", ".join(s.get("authors") or [])
        prefix = f"{authors}, " if authors else ""
        yr = f", {s['year']}" if s.get("year") else ""
        refs.append(f"{prefix}« {s['title']} » ({s['journal']}{yr})")
    return "; ".join(refs)


def _build_fallback_analysis(
    party: dict[str, Any],
    proposal: dict[str, Any],
    studies: list[dict[str, Any]],
) -> dict[str, Any]:
    """Deterministic source-cited fallback when Gemini API is unavailable or rate-limited."""
    leader = party["leader"]
    party_name = party["name"]
    official_summary = proposal.get("officialSummary") or proposal["title"]
    refs = _format_study_refs(studies, max_items=3)

    if studies:
        evidence_summary = (
            f"Les données empiriques et travaux recensés ({refs}) examinent les effets distributifs, "
            f"budgétaires et institutionnels de mesures comparables en France et dans l'OCDE."
        )
        supporting_evidence = (
            f"Les analyses empiriques citées ({refs}) documentent les conditions dans lesquelles "
            f"l'intervention publique ciblée peut améliorer la protection sociale, l'investissement ou l'efficacité du dispositif."
        )
        contradicting_evidence = (
            f"Plusieurs travaux et évaluations ({refs}) soulignent toutefois des risques de coûts budgétaires "
            f"élevés, d'effets d'éviction, de rigidités juridiques européennes ou d'impact variable selon le calibrage."
        )
    else:
        evidence_summary = (
            "Les données institutionnelles françaises (INSEE, OFCE, DREES) permettent d'évaluer l'ordre de grandeur budgétaire et social de cette mesure."
        )
        supporting_evidence = (
            "Les partisans de la mesure s'appuient sur la nécessité de corriger des déséquilibres structurels identifiés dans le débat public."
        )
        contradicting_evidence = (
            "Les critiques mettent en avant les contraintes de financement public, les délais de mise en œuvre et les risques d'effets indirects."
        )

    return {
        "id": proposal["id"],
        "summary": f"Dans le programme de {leader} ({party_name}), cette mesure phare prévoit : {official_summary}",
        "feasibility": {
            "budget": (
                f"Impact financier à chiffrer en loi de finances (PLF/PLFSS) selon l'arbitrage entre fiscalité, "
                f"redéploiement de crédits et évolution de la dette publique."
            ),
            "legalAndEU": (
                "Soumise au contrôle du Conseil constitutionnel et à la compatibilité avec le droit de l'Union européenne "
                "(traités TFUE, règles budgétaires et directives sectorielles)."
            ),
            "timeline": (
                "Déploiement progressif sur le quinquennat par voie législative ordinaire, décrets d'application ou négociation européenne."
            ),
            "concreteReality": (
                "L'efficacité réelle dépend des moyens administratifs mobilisés, du comportement des acteurs économiques et du suivi d'évaluation."
            ),
        },
        "evidenceSummary": evidence_summary,
        "supportingEvidence": supporting_evidence,
        "contradictingEvidence": contradicting_evidence,
    }


def _estimate_gemini_cost_usd(
    model_name: str,
    prompt_tokens: int,
    output_tokens: int,
    thoughts_tokens: int = 0,
) -> float:
    """Estimate USD cost for a Gemini call from Paid Tier per-1M token rates."""
    in_rate, out_rate = 0.10, 0.40
    for prefix, rates in _GEMINI_PRICING_PER_1M.items():
        if prefix in model_name:
            in_rate, out_rate = rates
            break
    billable_out = output_tokens + thoughts_tokens
    return (prompt_tokens * in_rate + billable_out * out_rate) / 1_000_000.0


def _build_gemini_config(
    types_mod: Any,
    model_name: str,
    *,
    temperature: float = 0.1,
    max_output_tokens: int = _POLITICS_MAX_OUTPUT_TOKENS,
) -> Any:
    """Build GenerateContentConfig with model-appropriate ThinkingConfig guard."""
    config_kwargs: dict[str, Any] = {
        "response_mime_type": "application/json",
        "temperature": temperature,
        "max_output_tokens": max_output_tokens,
    }
    thinking_cls = getattr(types_mod, "ThinkingConfig", None)
    if thinking_cls is not None:
        if "2.5" in model_name:
            config_kwargs["thinking_config"] = thinking_cls(thinking_budget=0)
        elif "3." in model_name:
            config_kwargs["thinking_config"] = thinking_cls(thinking_level="minimal")
    return types_mod.GenerateContentConfig(**config_kwargs)


def analyze_party_with_gemini(
    party: dict[str, Any],
    studies_by_proposal: dict[str, list[dict[str, Any]]],
    client: Any | None,
    types_mod: Any | None,
    prev_proposals_by_id: dict[str, dict[str, Any]] | None = None,
    usage_totals: dict[str, Any] | None = None,
) -> dict[str, dict[str, Any]]:
    """Synthesize feasibility & 3-part cited evidence analysis for all proposals of a candidate."""
    fallback_map = {
        p["id"]: _build_fallback_analysis(party, p, studies_by_proposal.get(p["id"], []))
        for p in party["proposals"]
    }
    if client is None or types_mod is None:
        return fallback_map

    prev_map = prev_proposals_by_id or {}
    cached_results: dict[str, dict[str, Any]] = {}
    pending_proposals: list[dict[str, Any]] = []
    for p in party["proposals"]:
        prev = prev_map.get(p["id"])
        prev_feas = (prev or {}).get("feasibility") if isinstance((prev or {}).get("feasibility"), dict) else {}
        if (
            prev
            and prev.get("title") == p["title"]
            and prev_feas.get("timeline")
            and prev_feas.get("timeline") != _FALLBACK_TIMELINE
            and prev.get("evidenceSummary")
        ):
            cached_results[p["id"]] = {
                "id": p["id"],
                "summary": prev["summary"],
                "feasibility": prev_feas,
                "evidenceSummary": prev["evidenceSummary"],
                "supportingEvidence": prev.get("supportingEvidence") or fallback_map[p["id"]]["supportingEvidence"],
                "contradictingEvidence": prev.get("contradictingEvidence") or fallback_map[p["id"]]["contradictingEvidence"],
            }
        else:
            pending_proposals.append(p)

    if not pending_proposals:
        print(f"[info] Reused cached analyses for all {len(cached_results)} proposals of {party['shortName']}")
        return cached_results

    by_id: dict[str, dict[str, Any]] = {}
    party_calls = 0
    party_in_tokens = 0
    party_out_tokens = 0
    party_think_tokens = 0
    party_total_tokens = 0
    party_cost_usd = 0.0
    used_model = GEMINI_MODELS[0]

    for batch_start in range(0, len(pending_proposals), _POLITICS_BATCH_SIZE):
        batch = pending_proposals[batch_start : batch_start + _POLITICS_BATCH_SIZE]
        batch_num = (batch_start // _POLITICS_BATCH_SIZE) + 1
        payload = []
        for p in batch:
            studies = studies_by_proposal.get(p["id"], [])[:4]
            payload.append(
                {
                    "id": p["id"],
                    "theme": p["theme"],
                    "title": (p["title"] or "")[:120],
                    "verbatimMeasure": (p.get("officialSummary") or "")[:320],
                    "retrievedStudies": [
                        {
                            "title": (s["title"] or "")[:140],
                            "authors": (s.get("authors") or [])[:2],
                            "year": s.get("year"),
                            "journal": s["journal"],
                        }
                        for s in studies
                    ],
                }
            )

        prompt = (
            f"Analyste de politiques publiques rigoureux. Candidat : {party['leader']} — {party['name']} ({party['shortName']}, {party['spectrumLabel']}).\n"
            "RÈGLES : 1) Attribue toujours au candidat/parti sans classer les candidats. "
            "2) Cite des études/auteurs/institutions réels de `retrievedStudies` ou reconnus (Piketty/Saez/Zucman/WID fiscalité; "
            "OFCE/Card/Zemmour travail; CEPII/INSEE/Héran immigration/sécurité; ADEME/RTE/GIEC climat, Hickel uniquement décroissance; DREES/Grenet/IPP santé/éducation). "
            "3) Français clair et concis, aucun chiffre/lien inventé.\n"
            "Retourne UNIQUEMENT un tableau JSON valide (1 objet/proposition) avec :\n"
            'id, summary (1-2 phrases), feasibility:{budget, legalAndEU, timeline, concreteReality} (1-2 phrases chacun), '
            'evidenceSummary (1. Recherche & données empiriques), supportingEvidence (2. Études & arguments favorables sourcés), '
            'contradictingEvidence (3. Contre-études & limites sourcées).\n\n'
            f"Propositions :\n{json.dumps(payload, ensure_ascii=False)}"
        )

        response_text: str | None = None
        for attempt, model_name in enumerate(GEMINI_MODELS):
            gen_config = _build_gemini_config(
                types_mod,
                model_name,
                temperature=0.1,
                max_output_tokens=_POLITICS_MAX_OUTPUT_TOKENS,
            )
            try:
                response = client.models.generate_content(
                    model=model_name,
                    contents=prompt,
                    config=gen_config,
                )
                used_model = model_name
                response_text = response.text or "[]"
                usage = getattr(response, "usage_metadata", None)
                in_tok = int(getattr(usage, "prompt_token_count", 0) or 0)
                out_tok = int(getattr(usage, "candidates_token_count", 0) or 0)
                think_tok = int(getattr(usage, "thoughts_token_count", 0) or 0)
                total_tok = int(getattr(usage, "total_token_count", 0) or (in_tok + out_tok + think_tok))
                call_cost = _estimate_gemini_cost_usd(model_name, in_tok, out_tok, think_tok)
                party_calls += 1
                party_in_tokens += in_tok
                party_out_tokens += out_tok
                party_think_tokens += think_tok
                party_total_tokens += total_tok
                party_cost_usd += call_cost
                if usage_totals is not None:
                    usage_totals["calls"] = int(usage_totals.get("calls", 0)) + 1
                    usage_totals["prompt_tokens"] = int(usage_totals.get("prompt_tokens", 0)) + in_tok
                    usage_totals["output_tokens"] = int(usage_totals.get("output_tokens", 0)) + out_tok
                    usage_totals["thoughts_tokens"] = int(usage_totals.get("thoughts_tokens", 0)) + think_tok
                    usage_totals["total_tokens"] = int(usage_totals.get("total_tokens", 0)) + total_tok
                    usage_totals["cost_usd"] = float(usage_totals.get("cost_usd", 0.0)) + call_cost
                    usage_totals["model"] = model_name
                break
            except Exception as exc:
                err_str = str(exc).lower()
                if attempt < len(GEMINI_MODELS) - 1 and (
                    "429" in err_str
                    or "quota" in err_str
                    or "rate" in err_str
                    or "503" in err_str
                    or "404" in err_str
                    or "not found" in err_str
                ):
                    time.sleep(1.5 * (attempt + 1))
                    continue
                print(
                    f"[warn] Gemini call failed for {party['shortName']} batch {batch_num} ({model_name}): {exc}",
                    file=sys.stderr,
                )
                break

        if not response_text:
            continue

        try:
            parsed = json.loads(response_text)
            if not isinstance(parsed, list):
                print(
                    f"[warn] Gemini returned non-list JSON for {party['shortName']} batch {batch_num}",
                    file=sys.stderr,
                )
                continue
            for item in parsed:
                if isinstance(item, dict) and isinstance(item.get("id"), str):
                    by_id[item["id"]] = item
        except Exception as exc:
            print(
                f"[warn] Gemini JSON parse failed for {party['shortName']} batch {batch_num}: {exc}",
                file=sys.stderr,
            )

    if party_calls > 0:
        print(
            f"[info] Gemini usage ({party['shortName']}, {used_model}, {party_calls} calls): "
            f"in={party_in_tokens} out={party_out_tokens} think={party_think_tokens} "
            f"total={party_total_tokens} est=${party_cost_usd:.5f}"
        )

    if not by_id:
        return {**fallback_map, **cached_results}

    merged: dict[str, dict[str, Any]] = {}
    for pid, fb in fallback_map.items():
        if pid in cached_results:
            merged[pid] = cached_results[pid]
            continue
        item = by_id.get(pid)
        if not item:
            merged[pid] = fb
            continue
        feas = item.get("feasibility") if isinstance(item.get("feasibility"), dict) else {}
        merged[pid] = {
            "id": pid,
            "summary": _clean_text(item.get("summary")) or fb["summary"],
            "feasibility": {
                "budget": _clean_text(feas.get("budget")) or fb["feasibility"]["budget"],
                "legalAndEU": _clean_text(feas.get("legalAndEU")) or fb["feasibility"]["legalAndEU"],
                "timeline": _clean_text(feas.get("timeline")) or fb["feasibility"]["timeline"],
                "concreteReality": _clean_text(feas.get("concreteReality")) or fb["feasibility"]["concreteReality"],
            },
            "evidenceSummary": _clean_text(item.get("evidenceSummary")) or fb["evidenceSummary"],
            "supportingEvidence": _clean_text(item.get("supportingEvidence")) or fb["supportingEvidence"],
            "contradictingEvidence": _clean_text(item.get("contradictingEvidence")) or fb["contradictingEvidence"],
        }
    return merged


def build_curated_thinkers() -> list[dict[str, Any]]:
    """Curated, source-attributed economic thinkers & research dossiers."""
    return [
        {
            "id": "jason-hickel",
            "name": "Jason Hickel",
            "role": "Anthropologue économiste · Professeur (ICTA-UAB) & LSE",
            "focusLabel": "Post-croissance · Économie écologique · Services publics",
            "bio": (
                "Jason Hickel étudie l'économie écologique, les inégalités Nord-Sud et la transition post-croissance. "
                "Ses travaux proposent de réorienter la production vers les besoins humains et la décarbonation plutôt que la seule croissance du PIB."
            ),
            "videos": [
                {
                    "id": "hickel-better-future-2025",
                    "title": "Why Capitalism Can't Save Us | Jason Hickel on Climate, AI & Empire",
                    "channel": "Better Future (with Michael Mezzatesta)",
                    "url": "https://www.youtube.com/watch?v=MU1QdQsjGpM",
                    "timestampLabel": "Full Interview · Better Future (Michael Mezzatesta)",
                    "summary": (
                        "In this full-length interview, Jason Hickel argues that capitalism is structurally incapable of solving the ecological crisis "
                        "because it depends on perpetual, exponential GDP growth and private profit accumulation rather than human needs. "
                        "He lays out a coherent ecosocialist alternative: breaking with 'growthism', democratically planning the phase-down of destructive and superfluous production, "
                        "expanding Universal Basic Services and a public Job Guarantee funded through monetary sovereignty (MMT) and wealth taxation, "
                        "bringing AI and technology under democratic control to shorten the working week, and confronting ecological imperialism and unequal exchange between the Global North and South."
                    ),
                    "keyTakeaways": [
                        "1. The Growth Imperative ('Growthism'): GDP no longer improves wellbeing in high-income nations while accelerating ecological breakdown; rapid absolute decoupling remains empirically absent at global scale.",
                        "2. Artificial Scarcity & Production Priorities: Private capital flows into SUVs, luxury goods, advertising, and speculation because they maximize profit—creating organized scarcity in public housing, rail, healthcare, and home insulation.",
                        "3. Ecosocialism & Democratic Planning: Collectively deciding what to expand (care, clean energy, public transit, food) and what to scale down (fossil fuels, private aviation, planned obsolescence), paired with work-time reduction.",
                        "4. The State, MMT & Public Job Guarantee: A currency-issuing state is not a household—it can directly finance decarbonization and a Job Guarantee, while taxing extreme wealth to curb inflation and luxury carbon consumption.",
                        "5. AI & Technology Under Democratic Control: Under corporate monopoly, AI concentrates rents, displaces workers, and devours energy; under public and cooperative governance, it can liberate free time.",
                        "6. Empire, Militarism & Unequal Exchange: Northern accumulation relies historically and today on extracting cheap labor and raw materials from the Global South, creating an unpaid climate and ecological debt."
                    ],
                }
            ],
            "academicDebates": (
                "La littérature écosocialiste et de post-croissance (Hickel, Kallis, Parrique) met en évidence l'impasse empirique de la « croissance verte » face aux objectifs de l'Accord de Paris. "
                "Les principaux verrous identifiés sont avant tout politiques et institutionnels : les traités européens (règle de concurrence, interdiction du financement monétaire direct par l'article 123 du TFUE), "
                "la résistance des détenteurs de capitaux fossiles et financiers, et la nécessité d'une transition sociale massive (garantie d'emploi, services gratuits) pour protéger les classes populaires."
            ),
            "studies": [
                {
                    "title": "What does degrowth mean? A few points of clarification",
                    "publisherOrJournal": "Globalizations",
                    "year": 2021,
                    "url": "https://doi.org/10.1080/14747731.2020.1812222",
                    "kind": "study",
                },
                {
                    "title": "The anti-colonial politics of degrowth",
                    "publisherOrJournal": "Political Geography",
                    "year": 2021,
                    "url": "https://doi.org/10.1016/j.polgeo.2021.102404",
                    "kind": "study",
                },
                {
                    "title": "Degrowth scenarios for emissions neutrality",
                    "publisherOrJournal": "Nature Food",
                    "year": 2022,
                    "url": "https://doi.org/10.1038/s43016-022-00516-9",
                    "kind": "study",
                },
                {
                    "title": "On Technology and Degrowth",
                    "publisherOrJournal": "Monthly Review",
                    "year": 2023,
                    "url": "https://doi.org/10.14452/mr-075-03-2023-07_3",
                    "kind": "study",
                },
                {
                    "title": "How to Pay for Saving the World: Modern Monetary Theory for a Degrowth Transition",
                    "publisherOrJournal": "SSRN Working Paper",
                    "year": 2022,
                    "url": "https://doi.org/10.2139/ssrn.4172005",
                    "kind": "study",
                },
                {
                    "title": "Degrowth: a new logic for the global economy",
                    "publisherOrJournal": "BMJ",
                    "year": 2024,
                    "url": "https://doi.org/10.1136/bmj.q2781",
                    "kind": "study",
                },
            ],
            "coreIdeas": [
                {
                    "id": "hickel-post-growth",
                    "theme": "Énergie & Climat",
                    "title": "Planification post-croissance & réduction des productions superflues",
                    "summary": (
                        "Jason Hickel propose de réduire délibérément les secteurs à forte empreinte matière/carbone (aviation privée, SUV, publicité agressive, obsolescence) "
                        "tout en développant les secteurs essentiels pour respecter l'accord de Paris."
                    ),
                    "searchQuery": "Jason Hickel degrowth emissions neutrality ecological economics",
                    "officialSourceUrl": "https://doi.org/10.1080/14747731.2020.1812222",
                    "feasibility": {
                        "budget": "Réorientation des subventions publiques fossiles vers les infrastructures bas-carbone ; baisse des coûts de santé et de dommages climatiques à moyen terme.",
                        "legalAndEU": "Forte contrainte des traités européens (règles de concurrence, libre circulation) et des accords commerciaux si des secteurs sont plafonnés unilatéralement en France.",
                        "timeline": "Déploiement progressif sur 5 à 15 ans via normes d'écoconception, quotas et fiscalité écologique ciblée.",
                        "concreteReality": "Les modèles Nature Food (2022) et Globalizations (2021) montrent qu'une baisse de la demande énergétique facilite la neutralité carbone, mais exige un accompagnement social massif."
                    },
                    "evidenceSummary": (
                        "Les études de modélisation (Nature Food 2022 ; Globalizations 2021) indiquent que les scénarios combinant sobriété et énergies renouvelables réduisent le recours spéculatif aux technologies à émissions négatives."
                    ),
                    "supportingEvidence": (
                        "Hickel et al. (Nature Food, 2022) démontrent que la réduction de la demande énergétique et matérielle dans les pays riches permet d'atteindre la neutralité carbone plus sûrement."
                    ),
                    "contradictingEvidence": (
                        "Les économistes néoclassiques soulignent la difficulté politique de maintenir l'emploi, les recettes fiscales et le consensus social sans croissance du PIB."
                    ),
                    "sources": [
                        {
                            "title": "What does degrowth mean? A few points of clarification",
                            "publisherOrJournal": "Globalizations",
                            "year": 2021,
                            "url": "https://doi.org/10.1080/14747731.2020.1812222",
                            "kind": "study",
                        },
                        {
                            "title": "Degrowth scenarios for emissions neutrality",
                            "publisherOrJournal": "Nature Food",
                            "year": 2022,
                            "url": "https://doi.org/10.1038/s43016-022-00516-9",
                            "kind": "study",
                        },
                    ],
                },
                {
                    "id": "hickel-job-guarantee-ubs",
                    "theme": "Social & Retraites",
                    "title": "Garantie publique d'emploi & Services de base universels (UBS)",
                    "summary": (
                        "Garantir à toute personne un emploi utile dans la transition écologique ou le soin à salaire décent, "
                        "complété par l'accès universel gratuit ou abordable au logement, à la santé, aux transports et à l'énergie de base."
                    ),
                    "searchQuery": "public job guarantee universal basic services degrowth",
                    "officialSourceUrl": "https://doi.org/10.2139/ssrn.4172005",
                    "feasibility": {
                        "budget": "Coût brut élevé compensé partiellement par la baisse des allocations chômage, la hausse des cotisations et la fiscalité sur les hauts revenus/patrimoines.",
                        "legalAndEU": "En zone euro, la France ne contrôle pas seule la BCE : un financement monétaire direct de type MMT heurterait l'article 123 du TFUE.",
                        "timeline": "Expérimentation locale rapide (type Territoires Zéro Chômeur de Longue Durée déjà existant en France), généralisation sur 3 à 5 ans.",
                        "concreteReality": "La France dispose déjà d'un socle proche (TZCLD, sécurité sociale) ; l'enjeu majeur reste le financement dans le cadre de l'euro et la formation des agents."
                    },
                    "evidenceSummary": (
                        "Les travaux sur la garantie d'emploi et les services universels (SSRN 2022 ; BMJ 2024) analysent l'effet d'un accès garanti aux biens essentiels sur la pauvreté et la santé."
                    ),
                    "supportingEvidence": (
                        "Hickel (BMJ, 2024 ; SSRN, 2022) montre que les services de base universels réduisent la précarité et l'empreinte carbone par unité de bien-être."
                    ),
                    "contradictingEvidence": (
                        "Les économistes orthodoxes pointent des risques d'inflation salariale, de coût budgétaire rigide et de moindre productivité dans les emplois créés."
                    ),
                    "sources": [
                        {
                            "title": "How to Pay for Saving the World: Modern Monetary Theory for a Degrowth Transition",
                            "publisherOrJournal": "SSRN Working Paper",
                            "year": 2022,
                            "url": "https://doi.org/10.2139/ssrn.4172005",
                            "kind": "study",
                        },
                        {
                            "title": "Degrowth: a new logic for the global economy",
                            "publisherOrJournal": "BMJ",
                            "year": 2024,
                            "url": "https://doi.org/10.1136/bmj.q2781",
                            "kind": "study",
                        },
                    ],
                },
                {
                    "id": "hickel-tech-ai-democracy",
                    "theme": "Économie",
                    "title": "Démocratisation économique & gouvernance publique de l'IA",
                    "summary": (
                        "Soumettre les gains de productivité liés à l'automatisation et à l'IA à un contrôle démocratique (réduction du temps de travail, communs numériques) "
                        "plutôt qu'à l'accumulation privée."
                    ),
                    "searchQuery": "Jason Hickel technology degrowth automation working time",
                    "officialSourceUrl": "https://doi.org/10.14452/mr-075-03-2023-07_3",
                    "feasibility": {
                        "budget": "Investissements publics dans le calcul souverain et la R&D ouverte, financés par taxation des rentes numériques et des monopoles.",
                        "legalAndEU": "Compatible avec les régulations européennes (AI Act, DMA), mais complexe face à la concurrence des plateformes américaines et chinoises.",
                        "timeline": "Moyen terme (3 à 7 ans) via fiscalité des données/rentes, soutien aux coopératives et baisse négociée du temps de travail.",
                        "concreteReality": "La réduction du temps de travail sans perte de salaire fonctionne dans plusieurs essais européens, mais la gouvernance publique de l'IA de pointe reste coûteuse."
                    },
                    "evidenceSummary": (
                        "Dans Monthly Review (2023) et l'entretien Better Future (2025), Hickel distingue l'innovation utile (sobriété, santé, rail) de l'automatisation orientée vers la baisse du coût du travail."
                    ),
                    "supportingEvidence": (
                        "La littérature sur la semaine de 4 jours et les communs numériques documente des gains de bien-être, de santé et une meilleure répartition des gains de productivité."
                    ),
                    "contradictingEvidence": (
                        "Les analyses industrielles soulignent les coûts massifs d'infrastructure de calcul et le risque de décrochage technologique face aux acteurs privés américains et chinois."
                    ),
                    "sources": [
                        {
                            "title": "On Technology and Degrowth",
                            "publisherOrJournal": "Monthly Review",
                            "year": 2023,
                            "url": "https://doi.org/10.14452/mr-075-03-2023-07_3",
                            "kind": "study",
                        },
                        {
                            "title": "Why Capitalism Can't Save Us | Jason Hickel on Climate, AI & Empire",
                            "publisherOrJournal": "Better Future (YouTube · Entretien complet)",
                            "year": 2025,
                            "url": "https://www.youtube.com/watch?v=MU1QdQsjGpM",
                            "kind": "official",
                        },
                    ],
                },
            ],
        }
    ]


def build_politics_dataset(prev_dataset_path: Path | None = None) -> dict[str, Any]:
    print(f"[info] Scraping {len(CANDIDATE_SLUGS)} candidates directly from {VOTONS_ROOT_URL}...")
    parties: list[dict[str, Any]] = []
    for slug in CANDIDATE_SLUGS:
        time.sleep(0.15)
        cand = scrape_votons_candidate(slug)
        print(f"[info]   {cand['leader']} ({cand['shortName']}, {cand['spectrumLabel']}): {len(cand['proposals'])} Phare measures")
        parties.append(cand)

    all_proposals = [(party, prop) for party in parties for prop in party.get("proposals", [])]
    print(f"[info] Querying OpenAlex & Crossref for {len(all_proposals)} proposals across {len(parties)} candidates...")

    studies_by_proposal: dict[str, list[dict[str, Any]]] = {}
    with ThreadPoolExecutor(max_workers=2) as pool:
        future_map = {pool.submit(gather_studies_for_proposal, prop): prop["id"] for _, prop in all_proposals}
        for future in as_completed(future_map):
            pid = future_map[future]
            try:
                studies_by_proposal[pid] = future.result()
            except Exception as exc:
                print(f"[warn] Study gather failed for {pid}: {exc}", file=sys.stderr)
                studies_by_proposal[pid] = []

    total_studies = sum(len(v) for v in studies_by_proposal.values())
    print(f"[info] Retrieved {total_studies} academic & institutional studies across {len(all_proposals)} proposals")

    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    client = None
    types_mod = None
    if api_key:
        try:
            from google import genai
            from google.genai import types

            client = genai.Client(
                api_key=api_key,
                http_options=types.HttpOptions(timeout=30_000),
            )
            types_mod = types
        except Exception as exc:
            print(f"[warn] Failed to initialize google.genai client: {exc}", file=sys.stderr)
    else:
        print("[info] GEMINI_API_KEY not set — using deterministic study-backed fallback")

    prev_proposals_by_party: dict[str, dict[str, dict[str, Any]]] = {}
    if prev_dataset_path and prev_dataset_path.exists():
        try:
            prev_data = json.loads(prev_dataset_path.read_text(encoding="utf-8"))
            for prev_party in prev_data.get("parties") or []:
                pid = prev_party.get("id")
                if isinstance(pid, str):
                    prev_proposals_by_party[pid] = {
                        pr["id"]: pr
                        for pr in (prev_party.get("proposals") or [])
                        if isinstance(pr, dict) and isinstance(pr.get("id"), str)
                    }
        except Exception:
            prev_proposals_by_party = {}

    usage_totals: dict[str, Any] = {
        "calls": 0,
        "prompt_tokens": 0,
        "output_tokens": 0,
        "thoughts_tokens": 0,
        "total_tokens": 0,
        "cost_usd": 0.0,
        "model": GEMINI_MODELS[0],
    }
    output_parties: list[dict[str, Any]] = []
    for party in parties:
        print(f"[info] Synthesizing candidate: {party['leader']} ({party['shortName']})")
        analyses = analyze_party_with_gemini(
            party,
            studies_by_proposal,
            client,
            types_mod,
            prev_proposals_by_party.get(party["id"]),
            usage_totals=usage_totals,
        )

        out_proposals: list[dict[str, Any]] = []
        for prop in party.get("proposals", []):
            pid = prop["id"]
            analysis = analyses[pid]
            studies = studies_by_proposal.get(pid, [])

            sources_list: list[dict[str, Any]] = []
            if prop.get("officialSourceUrl") and prop["officialSourceUrl"] != prop["votonsUrl"]:
                sources_list.append(
                    {
                        "title": f"Source officielle — {party['leader']} ({party['shortName']})",
                        "publisherOrJournal": party["shortName"],
                        "year": None,
                        "url": prop["officialSourceUrl"],
                        "kind": "official",
                    }
                )
            sources_list.append(
                {
                    "title": f"Votons 2027 — Programme de {party['leader']} ({prop['rawTheme']})",
                    "publisherOrJournal": "Votons 2027",
                    "year": 2027,
                    "url": prop["votonsUrl"],
                    "kind": "institution",
                }
            )
            for s in studies:
                study_entry: dict[str, Any] = {
                    "title": s["title"],
                    "publisherOrJournal": s["journal"],
                    "year": s.get("year"),
                    "url": s["url"],
                    "kind": "study",
                }
                if s.get("authors"):
                    study_entry["authors"] = s["authors"]
                if s.get("doi"):
                    study_entry["doi"] = s["doi"]
                if s.get("citedByCount") is not None:
                    study_entry["citedByCount"] = s["citedByCount"]
                if s.get("isOpenAccess") is not None:
                    study_entry["isOpenAccess"] = s["isOpenAccess"]
                if s.get("methodology"):
                    study_entry["methodology"] = s["methodology"]
                sources_list.append(study_entry)

            out_proposals.append(
                {
                    "id": pid,
                    "theme": prop["theme"],
                    "title": prop["title"],
                    "summary": analysis["summary"],
                    "searchQuery": prop["searchQuery"],
                    "officialSourceUrl": prop.get("officialSourceUrl") or prop["votonsUrl"],
                    "feasibility": analysis["feasibility"],
                    "evidenceSummary": analysis["evidenceSummary"],
                    "supportingEvidence": analysis["supportingEvidence"],
                    "contradictingEvidence": analysis["contradictingEvidence"],
                    "sources": sources_list,
                }
            )

        output_parties.append(
            {
                "id": party["id"],
                "name": party["name"],
                "shortName": party["shortName"],
                "leader": party["leader"],
                "spectrumLabel": party["spectrumLabel"],
                "officialProgramUrl": party["officialProgramUrl"],
                "proposals": out_proposals,
            }
        )

    if client is not None:
        print(
            f"[info] Gemini total usage ({usage_totals['calls']} calls, model={usage_totals['model']}): "
            f"in={usage_totals['prompt_tokens']} out={usage_totals['output_tokens']} "
            f"think={usage_totals['thoughts_tokens']} total={usage_totals['total_tokens']} "
            f"est=${usage_totals['cost_usd']:.5f}"
        )

    return {
        "generatedAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "country": "FR",
        "parties": output_parties,
        "thinkers": build_curated_thinkers(),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate Sift French politics dataset from votons-2027.fr.")
    parser.add_argument(
        "--output",
        default=str(Path(__file__).resolve().parent.parent / "docs" / "politics_fr.json"),
        help="Path to output politics_fr.json",
    )
    args = parser.parse_args()

    output_path = Path(args.output).resolve()
    output_path.parent.mkdir(parents=True, exist_ok=True)

    dataset = build_politics_dataset(output_path)
    output_path.write_text(json.dumps(dataset, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[ok] Wrote {output_path} ({len(dataset['parties'])} candidates)")


if __name__ == "__main__":
    main()
