#!/usr/bin/env python3
"""
Sift French Politics Pipeline
Reads curated French political forces & flagship proposals from backend/french_politics_sources.json,
queries OpenAlex and Crossref for real, verifiable academic studies, synthesizes neutral
feasibility & scientific evidence summaries via Gemini (with clean deterministic fallback),
and writes docs/politics_fr.json.
"""

from __future__ import annotations

import argparse
import html
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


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

USER_AGENT = "SiftPoliticsPipeline/1.0 (https://xeroxprv.github.io/Sift/; mailto:contact@siftnews.app)"
HTTP_TIMEOUT_SECONDS = 12
GEMINI_MODELS = ("gemini-3.5-flash", "gemini-3.5-flash-lite", "gemini-3.8-flash")
VOTONS_ROOT_URL = "https://votons-2027.fr/"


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


def _http_get_json(url: str) -> dict[str, Any]:
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=HTTP_TIMEOUT_SECONDS) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


def _check_votons_reachable() -> bool:
    """Verify votons-2027.fr is reachable as a primary civic reference."""
    try:
        req = urllib.request.Request(
            VOTONS_ROOT_URL,
            headers={"User-Agent": "Mozilla/5.0 (compatible; SiftPoliticsPipeline/1.0)"},
        )
        with urllib.request.urlopen(req, timeout=8) as resp:
            return resp.status == 200
    except Exception:
        return False


def fetch_openalex_studies(query: str, limit: int = 3) -> list[dict[str, Any]]:
    """Query OpenAlex works API for relevant peer-reviewed or institutional studies."""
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
            f"&filter=publication_year:>2009,has_doi:true&per-page={limit + 2}"
        )
        try:
            data = _http_get_json(url)
            if data.get("results"):
                break
        except Exception as exc:
            print(f"[warn] OpenAlex query failed for '{q}': {exc}", file=sys.stderr)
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

        results.append(
            {
                "title": title,
                "authors": authors,
                "year": int(year) if isinstance(year, int) else None,
                "journal": journal,
                "url": final_url,
                "provider": "OpenAlex",
            }
        )
        if len(results) >= limit:
            break
    return results


def fetch_crossref_studies(query: str, limit: int = 3) -> list[dict[str, Any]]:
    """Query Crossref works API for relevant academic articles."""
    encoded = urllib.parse.quote(query)
    url = f"https://api.crossref.org/works?query={encoded}&rows={limit + 2}&sort=relevance"
    results: list[dict[str, Any]] = []
    try:
        data = _http_get_json(url)
    except Exception as exc:
        print(f"[warn] Crossref query failed for '{query}': {exc}", file=sys.stderr)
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

        results.append(
            {
                "title": title,
                "authors": authors,
                "year": year,
                "journal": journal,
                "url": str(final_url),
                "provider": "Crossref",
            }
        )
        if len(results) >= limit:
            break
    return results


def gather_studies_for_proposal(proposal: dict[str, Any]) -> list[dict[str, Any]]:
    """Fetch and deduplicate studies from OpenAlex and Crossref for a single proposal."""
    query = proposal.get("searchQuery") or proposal.get("title", "")
    oa = fetch_openalex_studies(query, limit=3)
    cr = fetch_crossref_studies(query, limit=3)

    merged: list[dict[str, Any]] = []
    seen_urls: set[str] = set()
    seen_titles: set[str] = set()
    for study in oa + cr:
        url_key = study["url"].lower().rstrip("/")
        title_key = re.sub(r"[^a-z0-9]+", "", study["title"].lower())[:80]
        if url_key in seen_urls or title_key in seen_titles:
            continue
        seen_urls.add(url_key)
        seen_titles.add(title_key)
        merged.append(study)
        if len(merged) >= 4:
            break
    return merged


def _build_fallback_analysis(
    party: dict[str, Any],
    proposal: dict[str, Any],
    studies: list[dict[str, Any]],
) -> dict[str, Any]:
    """Deterministic neutral fallback when Gemini API is unavailable or rate-limited."""
    party_name = party["name"]
    official_summary = proposal.get("officialSummary") or proposal["title"]

    if studies:
        study_refs = "; ".join(
            f"« {s['title']} » ({s['journal']}, {s['year']})" if s.get("year") else f"« {s['title']} » ({s['journal']})"
            for s in studies[:3]
        )
        evidence_summary = (
            f"Les travaux académiques recensés via OpenAlex et Crossref ({study_refs}) "
            f"analysent les effets économiques, sociaux et institutionnels de mesures comparables. "
            f"Les résultats empiriques soulignent généralement des effets contrastés selon le calibrage budgétaire, "
            f"le contexte macroéconomique et les modalités d'application nationales ou européennes."
        )
    else:
        evidence_summary = (
            "Aucune étude académique directe n'a pu être récupérée automatiquement pour cette requête ; "
            "utilisez la recherche en direct OpenAlex / Crossref pour consulter les publications récentes."
        )

    return {
        "id": proposal["id"],
        "summary": f"Selon le programme de {party_name}, cette proposition vise à : {official_summary}",
        "feasibility": {
            "budget": (
                f"Coût budgétaire et mode de financement avancés par {party_name} : "
                f"dépendent du chiffrage en loi de finances (PLF/PLFSS) et de l'arbitrage entre fiscalité, économies et déficit."
            ),
            "legalAndEU": (
                "Compatibilité à apprécier au regard de la Constitution française (Conseil constitutionnel), "
                "des traités européens (TFUE, Pacte de stabilité) et des directives sectorielles."
            ),
            "timeline": (
                "Mise en œuvre échelonnée sur le quinquennat (vecteur législatif ordinaire, loi organique ou révision constitutionnelle selon le champ)."
            ),
            "concreteReality": (
                "L'impact concret dépend des décrets d'application, de la capacité administrative de déploiement et des réactions des acteurs économiques."
            ),
        },
        "evidenceSummary": evidence_summary,
    }


def analyze_party_with_gemini(
    party: dict[str, Any],
    studies_by_proposal: dict[str, list[dict[str, Any]]],
    client: Any | None,
    types_mod: Any | None,
) -> dict[str, dict[str, Any]]:
    """Synthesize neutral feasibility & evidence analysis for all 6 proposals of a party in one Gemini call."""
    fallback_map = {
        p["id"]: _build_fallback_analysis(party, p, studies_by_proposal.get(p["id"], []))
        for p in party["proposals"]
    }
    if client is None or types_mod is None:
        return fallback_map

    payload = []
    for p in party["proposals"]:
        studies = studies_by_proposal.get(p["id"], [])
        payload.append(
            {
                "id": p["id"],
                "theme": p["theme"],
                "title": p["title"],
                "officialProgramSummary": p.get("officialSummary", ""),
                "retrievedStudies": [
                    {
                        "title": s["title"],
                        "authors": s.get("authors", []),
                        "year": s.get("year"),
                        "journal": s["journal"],
                    }
                    for s in studies
                ],
            }
        )

    prompt = (
        "Tu es un analyste de politiques publiques strictement neutre et non partisan pour l'application Sift.\n"
        f"Force politique : {party['name']} ({party['shortName']}) — étiquette descriptive : {party['spectrumLabel']}.\n\n"
        "RÈGLES STRICTES DE NEUTRALITÉ :\n"
        "1. Ne classe JAMAIS les partis, n'attribue aucune note, aucun score, et n'emploie aucun jugement de valeur (pas de « meilleur », « pire », « irréaliste », « idéal »).\n"
        "2. Attribue explicitement chaque proposition au programme du parti (« Selon le programme de... », « Le parti propose de... »).\n"
        "3. Rédige en français clair, factuel et encyclopédique.\n"
        "4. Pour `evidenceSummary`, appuie-toi uniquement sur les études listées dans `retrievedStudies` et les mécanismes économiques/juridiques établis : présente à la fois les arguments/effets attendus soutenus par la littérature ET les limites, risques ou conditions d'efficacité.\n\n"
        "Retourne UNIQUEMENT un tableau JSON valide d'objets (un par proposition), avec exactement ces clés :\n"
        '- "id": identifiant exact de la proposition\n'
        '- "summary": résumé factuel neutre en 2 à 3 phrases\n'
        '- "feasibility": objet avec 4 chaînes concises (1-2 phrases chacune) :\n'
        '    - "budget": ordre de grandeur financier, recettes/dépenses ou point de vigilance budgétaire\n'
        '    - "legalAndEU": cadre constitutionnel, législatif et compatibilité avec le droit de l\'UE\n'
        '    - "timeline": horizon de mise en œuvre (décret, loi, révision constitutionnelle, négociation européenne)\n'
        '    - "concreteReality": effets pratiques attendus, contraintes opérationnelles et points de friction\n'
        '- "evidenceSummary": synthèse neutre de ce que montrent les études scientifiques récupérées (effets observés + limites/risques)\n\n'
        f"Propositions à analyser :\n{json.dumps(payload, ensure_ascii=False)}"
    )

    response_text: str | None = None
    for attempt, model_name in enumerate(GEMINI_MODELS):
        try:
            response = client.models.generate_content(
                model=model_name,
                contents=prompt,
                config=types_mod.GenerateContentConfig(
                    response_mime_type="application/json",
                    temperature=0.1,
                ),
            )
            response_text = response.text or "[]"
            break
        except Exception as exc:
            err_str = str(exc).lower()
            if attempt < len(GEMINI_MODELS) - 1 and (
                "429" in err_str or "quota" in err_str or "rate" in err_str or "503" in err_str or "404" in err_str
            ):
                time.sleep(1.5 * (attempt + 1))
                continue
            print(f"[warn] Gemini call failed for {party['shortName']} ({model_name}): {exc}", file=sys.stderr)
            break

    if not response_text:
        return fallback_map

    try:
        parsed = json.loads(response_text)
        if not isinstance(parsed, list):
            return fallback_map
        by_id = {item["id"]: item for item in parsed if isinstance(item, dict) and "id" in item}
        merged: dict[str, dict[str, Any]] = {}
        for pid, fb in fallback_map.items():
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
            }
        return merged
    except Exception as exc:
        print(f"[warn] Gemini JSON parse failed for {party['shortName']}: {exc}", file=sys.stderr)
        return fallback_map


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
                    "channel": "Better Future (avec Michael Mezzatesta)",
                    "url": "https://www.youtube.com/watch?v=MU1QdQsjGpM&t=3039s",
                    "timestampLabel": "Passage clé à 50:39 (t=3039s)",
                    "summary": (
                        "Dans cet entretien, Jason Hickel soutient qu'une économie centrée sur l'accumulation du profit échoue à financer "
                        "les biens publics essentiels (santé, logement, transition écologique) tout en accélérant le dépassement des limites planétaires. "
                        "Autour de 50:39, il détaille le rôle de la souveraineté monétaire de l'État (inspirée de la MMT), d'une garantie publique d'emploi "
                        "et d'une démocratisation de la production et de l'IA pour orienter les ressources vers le climat et les services universels."
                    ),
                    "keyTakeaways": [
                        "Découplage PIB / limites planétaires : selon Hickel, la poursuite infinie du PIB rend difficile le respect des objectifs climatiques.",
                        "Financement public (50:39) : mobiliser la capacité monétaire de l'État (MMT) pour financer la transition écologique, encadrée par la capacité productive réelle et la fiscalité sur les hauts patrimoines.",
                        "Garantie publique d'emploi & services universels : réallouer la main-d'œuvre des secteurs carbonés ou superflus vers le soin, le rail, la rénovation thermique et l'éducation.",
                        "Technologie & IA : sans contrôle démocratique, l'IA tend à concentrer les rentes ; sous gouvernance publique/coopérative, elle peut réduire le temps de travail.",
                        "Géopolitique & échange inégal : l'extraction de ressources et de travail du Sud global vers le Nord soutient le modèle actuel de croissance."
                    ],
                }
            ],
            "academicDebates": (
                "Les économistes néoclassiques et certains keynésiens soulignent trois limites débattues : "
                "(1) le risque d'inflation si la dépense publique financée par création monétaire (MMT) dépasse les capacités productives ou se heurte aux règles de la zone euro ; "
                "(2) la faisabilité politique et fiscale de réduire certains secteurs sans hausse du chômage ou perte de compétitivité ; "
                "(3) l'argument de la « croissance verte » selon lequel l'innovation technologique et la tarification du carbone permettraient de découpler PIB et émissions sans décroissance."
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
                    "theme": "energie",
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
                        "Les études de modélisation (Nature Food 2022 ; Globalizations 2021) indiquent que les scénarios combinant sobriété et énergies renouvelables réduisent le recours spéculatif aux technologies à émissions négatives. "
                        "Les critiques soulignent toutefois la difficulté de maintenir le consensus social sans croissance du revenu matériel."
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
                    "theme": "social",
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
                        "Les travaux sur la garantie d'emploi et les services universels (SSRN 2022 ; BMJ 2024) montrent une réduction de la précarité et des inégalités de santé. "
                        "Les économistes orthodoxes pointent cependant des risques d'inflation salariale et de moindre productivité si les emplois créés sont mal calibrés."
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
                    "theme": "economie",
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
                        "Dans Monthly Review (2023) et l'entretien Better Future (50:39), Hickel distingue l'innovation utile (sobriété, santé, rail) "
                        "de l'automatisation orientée vers la seule baisse du coût du travail. La littérature sur les 4 jours montre des gains de bien-être, avec des effets variables selon les secteurs."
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
                            "publisherOrJournal": "Better Future (YouTube · 50:39)",
                            "year": 2025,
                            "url": "https://www.youtube.com/watch?v=MU1QdQsjGpM&t=3039s",
                            "kind": "official",
                        },
                    ],
                },
            ],
        }
    ]


def build_politics_dataset(sources_path: Path) -> dict[str, Any]:
    raw_sources = json.loads(sources_path.read_text(encoding="utf-8"))
    parties = raw_sources.get("parties", [])

    votons_ok = _check_votons_reachable()
    print(f"[info] Primary civic reference {VOTONS_ROOT_URL} reachable={votons_ok}")

    all_proposals = [(party, prop) for party in parties for prop in party.get("proposals", [])]
    print(f"[info] Querying OpenAlex & Crossref for {len(all_proposals)} proposals across {len(parties)} parties...")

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
    print(f"[info] Retrieved {total_studies} academic studies across {len(all_proposals)} proposals")

    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    client = None
    types_mod = None
    if api_key:
        try:
            from google import genai
            from google.genai import types

            client = genai.Client(api_key=api_key)
            types_mod = types
        except Exception as exc:
            print(f"[warn] Failed to initialize google.genai client: {exc}", file=sys.stderr)
    else:
        print("[info] GEMINI_API_KEY not set — using deterministic study-backed fallback")

    output_parties: list[dict[str, Any]] = []
    for party in parties:
        print(f"[info] Synthesizing party: {party['name']} ({party['shortName']})")
        analyses = analyze_party_with_gemini(party, studies_by_proposal, client, types_mod)

        out_proposals: list[dict[str, Any]] = []
        for prop in party.get("proposals", []):
            pid = prop["id"]
            analysis = analyses[pid]
            studies = studies_by_proposal.get(pid, [])

            sources_list: list[dict[str, Any]] = [
                {
                    "title": f"Programme officiel — {party['name']}",
                    "publisherOrJournal": party["shortName"],
                    "year": None,
                    "url": prop.get("officialSourceUrl") or party["officialProgramUrl"],
                    "kind": "official",
                },
                {
                    "title": f"Votons 2027 — Repères & programme ({party['shortName']})",
                    "publisherOrJournal": "Votons 2027",
                    "year": 2027,
                    "url": party.get("votonsUrl") or VOTONS_ROOT_URL,
                    "kind": "institution",
                },
            ]
            for s in studies:
                sources_list.append(
                    {
                        "title": s["title"],
                        "publisherOrJournal": s["journal"],
                        "year": s.get("year"),
                        "url": s["url"],
                        "kind": "study",
                    }
                )

            out_proposals.append(
                {
                    "id": pid,
                    "theme": prop["theme"],
                    "title": prop["title"],
                    "summary": analysis["summary"],
                    "searchQuery": prop["searchQuery"],
                    "officialSourceUrl": prop.get("officialSourceUrl") or party["officialProgramUrl"],
                    "feasibility": analysis["feasibility"],
                    "evidenceSummary": analysis["evidenceSummary"],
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

    return {
        "generatedAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "country": raw_sources.get("country", "FR"),
        "parties": output_parties,
        "thinkers": build_curated_thinkers(),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate Sift French politics dataset.")
    parser.add_argument(
        "--sources",
        default=str(Path(__file__).resolve().parent / "french_politics_sources.json"),
        help="Path to french_politics_sources.json",
    )
    parser.add_argument(
        "--output",
        default=str(Path(__file__).resolve().parent.parent / "docs" / "politics_fr.json"),
        help="Path to output politics_fr.json",
    )
    args = parser.parse_args()

    sources_path = Path(args.sources).resolve()
    output_path = Path(args.output).resolve()
    output_path.parent.mkdir(parents=True, exist_ok=True)

    dataset = build_politics_dataset(sources_path)
    output_path.write_text(json.dumps(dataset, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[ok] Wrote {output_path} ({len(dataset['parties'])} parties)")


if __name__ == "__main__":
    main()
