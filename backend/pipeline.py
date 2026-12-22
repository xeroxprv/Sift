#!/usr/bin/env python3
"""
Sift News Pipeline
Fetches curated direct RSS feeds + Google News multi-outlet cluster feeds,
upgrades cover images to high resolution, deduplicates & clusters related articles,
computes media bias distributions, extracts in-app story briefs, and builds
article-grounded Left/Center/Right stand comparisons.
"""

from __future__ import annotations

import argparse
import calendar
import gzip
import hashlib
import html as html_lib
import json
import math
import os
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
import warnings
import zlib
from collections import Counter
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass, field
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import feedparser
import numpy as np
from bs4 import BeautifulSoup, MarkupResemblesLocatorWarning
from sklearn.cluster import AgglomerativeClustering
from sklearn.feature_extraction.text import TfidfVectorizer

warnings.filterwarnings("ignore", category=MarkupResemblesLocatorWarning)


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

USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
FEED_TIMEOUT_SECONDS = 8
MAX_ARTICLE_AGE_HOURS = 48
MAX_OUTPUT_STORIES = 80
FR_TARGET_SLOTS = 50
GLOBAL_TARGET_SLOTS = 30
FR_DOMESTIC_FLOOR = 36

DEFAULT_GEMINI_MODEL = (
    os.environ.get("SIFT_GEMINI_MODEL", "gemini-3.1-flash-lite").strip()
    or "gemini-3.1-flash-lite"
)
GEMINI_FALLBACK_MODELS: tuple[str, ...] = tuple(
    dict.fromkeys([DEFAULT_GEMINI_MODEL, "gemini-3.5-flash-lite"])
)
ENRICH_UTC_HOURS: set[int] = {5, 6, 11, 12, 17, 18, 21, 22}
_GEMINI_PRICING_PER_1M: dict[str, tuple[float, float]] = {
    "2.5": (0.10, 0.40),
    "3.1": (0.25, 1.50),
    "3.5": (0.30, 2.50),
}

GEMINI_USAGE: dict[str, Any] = {
    "calls": 0,
    "batch_calls": 0,
    "free_tier_calls": 0,
    "groq_calls": 0,
    "openrouter_calls": 0,
    "cache_hits": 0,
    "enriched_total": 0,
    "prompt_tokens": 0,
    "candidates_tokens": 0,
    "thoughts_tokens": 0,
    "models": [],
    "last_model": None,
}


def _reset_gemini_usage() -> None:
    GEMINI_USAGE["calls"] = 0
    GEMINI_USAGE["batch_calls"] = 0
    GEMINI_USAGE["free_tier_calls"] = 0
    GEMINI_USAGE["groq_calls"] = 0
    GEMINI_USAGE["openrouter_calls"] = 0
    GEMINI_USAGE["cache_hits"] = 0
    GEMINI_USAGE["enriched_total"] = 0
    GEMINI_USAGE["prompt_tokens"] = 0
    GEMINI_USAGE["candidates_tokens"] = 0
    GEMINI_USAGE["thoughts_tokens"] = 0
    GEMINI_USAGE["models"] = []
    GEMINI_USAGE["last_model"] = None

GOOGLE_NEWS_CLUSTER_FEEDS = [
    ("global", "world", "https://news.google.com/rss?hl=en-US&gl=US&ceid=US:en"),
    ("global", "world", "https://news.google.com/rss/headlines/section/topic/WORLD?hl=en-US&gl=US&ceid=US:en"),
    ("global", "business", "https://news.google.com/rss/headlines/section/topic/BUSINESS?hl=en-US&gl=US&ceid=US:en"),
    ("global", "tech", "https://news.google.com/rss/headlines/section/topic/TECHNOLOGY?hl=en-US&gl=US&ceid=US:en"),
    ("fr", "france", "https://news.google.com/rss?hl=fr&gl=FR&ceid=FR:fr"),
    ("fr", "france", "https://news.google.com/rss/headlines/section/topic/NATION?hl=fr&gl=FR&ceid=FR:fr"),
    ("fr", "world", "https://news.google.com/rss/headlines/section/topic/WORLD?hl=fr&gl=FR&ceid=FR:fr"),
    ("fr", "business", "https://news.google.com/rss/headlines/section/topic/BUSINESS?hl=fr&gl=FR&ceid=FR:fr"),
]

EN_STOP_WORDS = {
    "a", "an", "and", "are", "as", "at", "be", "but", "by", "for", "from",
    "has", "have", "he", "in", "is", "it", "its", "more", "new", "not", "of",
    "on", "or", "over", "says", "said", "she", "that", "the", "their", "they",
    "this", "to", "was", "were", "what", "when", "where", "which", "who",
    "will", "with", "after", "amid", "into", "about", "than", "how", "why",
    "us", "u.s", "uk", "year", "years", "day", "days", "live", "updates",
}

FR_STOP_WORDS = {
    "au", "aux", "avec", "ce", "ces", "cette", "dans", "de", "des", "du",
    "elle", "en", "est", "et", "etre", "être", "il", "ils", "je", "la", "le",
    "les", "leur", "leurs", "lui", "mais", "ne", "nous", "on", "ou", "où",
    "par", "pas", "plus", "pour", "qu", "que", "qui", "sa", "se", "ses",
    "son", "sont", "sur", "tout", "tous", "un", "une", "vos", "vous", "à",
    "a", "apres", "après", "avant", "contre", "direct", "fait", "face",
}

BOILERPLATE_TOKENS = (
    "cookie", "navigateur", "confidentialité", "abonnez-vous",
    "réservé à nos abonnés", "réservé aux abonnés", "newsletter",
    "subscribe", "sign up", "privacy policy", "terms of service",
    "terms of use", "all rights reserved", "advertisement", "publicité",
    "à lire aussi", "lire aussi", "read more", "en savoir plus", "suivez-nous",
    "crédit photo", "manage preferences", "consent", "black friday",
    "cyber monday", "on sale", "discount", "affiliate", "commission",
    "we may earn", "achetez", "code promo", "téléchargez",
    "download the app", "soutenez", "support our", "inscrivez-vous",
    "cet article est réservé", "offres d'abonnement", "<p>", "<a ", "href=",
    "republished from the conversation", "republié à partir de the conversation",
    "creative commons", "ne travaille pas, ne conseille pas",
    "does not work for, consult, own shares", "receive funding from",
    "reçoit des financements", "getty images", "shutterstock",
    "follow us on", "listen to the podcast", "watch live",
    "already a subscriber", "pour lire la suite", "enable cookies",
    "copyright ©", "javascript is required", "turn on javascript",
    "refresh the page", "refresh your browser", "automatically logged in",
    "to be logged in", "bookmark your favourite", "bookmark your favorite",
    "membership today", "become a member", "join our membership",
    "create a free account", "create an account", "already have an account",
    "sign in to", "log in to", "connectez-vous", "identifiez-vous",
    "créer un compte", "devenir membre", "accès illimité",
    "poursuivre votre lecture", "unlock this article", "unlock full access",
    "continue reading with", "register for free", "free registration",
    "enable javascript", "disable your ad blocker", "adblocker",
    "désactivez votre bloqueur", "share this article", "partager cet article",
    "comments are closed", "leave a comment", "recommended for you",
    "most popular", "you may also like", "sponsored content", "contenu sponsorisé",
    "inscrivez-vous à notre newsletter", "recevez notre newsletter",
    "suivez-nous sur", "téléchargez notre application", "tous droits réservés",
    "all rights reserved", "sign up for our newsletter", "subscribe to our newsletter",
)

_BOILERPLATE_RE = re.compile(
    r"(?:"
    r"^(?:please\s+refresh|want\s+to\s+bookmark|click\s+here|tap\s+here|subscribe\s+now|"
    r"sign\s+in|log\s+in|join\s+now|get\s+unlimited|veuillez\s+rafraîchir|vous\s+souhaitez|"
    r"à\s+lire\s+aussi|lire\s+aussi|sur\s+le\s+même\s+sujet|voir\s+aussi|read\s+more\s*:|"
    r"related\s*:|more\s+from\s+|crédits?\s+photo|par\s+la\s+rédaction|publié\s+le\s+\d|"
    r"mis\s+à\s+jour\s+le\s+\d|"
    r"(?:DIRECT|EN\s+DIRECT|VIDÉO|VIDEO|INFO\s+[A-ZÉÈÊÀ]+|EXCLUSIF|EXCLUSIVITÉ|PODCAST|LIVE)\s*[.:–—-])"
    r"|start\s+your\s+\w+\s+membership"
    r"|navigate\s+to\s+another\s+page\s+on\s+the\s+site"
    r"|to\s+read\s+or\s+reference\s+later"
    r"|aller\s+au\s+contenu\s+principal"
    r"|rechercher\s+du\s+contenu\s+sur\s+le\s+site"
    r"|découvrez\s+l['’]ensemble\s+de\s+nos\s+applications"
    r"|pour\s+sauvegarder\s+un\s+article"
    r"|profitez\s+des\s+avantages\s+de\s+l['’]offre"
    r"|tous\s+droits\s+réservés|site\s+édité\s+par"
    r")",
    re.IGNORECASE,
)

_PHOTO_CAPTION_RE = re.compile(
    r"(?:\s[-–—/]\s*(?:AFP|Reuters|AP|Getty(?:\s+Images)?|Hans\s+Lucas|Sipa|MaxPPP|Abaca|Bestimage|NurPhoto|LP/[A-Za-zÀ-ÿ\s.-]+)$"
    r"|©\s*[A-ZÀ-Ÿ])",
    re.IGNORECASE,
)

PAYWALL_CUES = (
    "réservé à nos abonnés",
    "réservé aux abonnés",
    "cet article est réservé",
    "article réservé aux abonnés",
    "subscribe to continue reading",
    "already a subscriber",
    "pour lire la suite",
    "connectez-vous pour lire la suite",
    "abonnez-vous pour lire la suite",
    "this article is for subscribers",
    "subscribers only",
    "for subscribers only",
    "you have reached your article limit",
    "subscribe to read the full",
)

PAYWALL_OUTLET_HINTS = (
    "wsj.com", "wall street journal", "ft.com", "financial times",
    "economist.com", "economist", "bloomberg.com", "bloomberg",
    "lesechos.fr", "les échos", "les echos", "mediapart.fr", "mediapart",
    "lepoint.fr", "le point", "lexpress.fr", "l'express",
    "thetimes.co.uk", "thetimes.com", "the times", "telegraph.co.uk",
    "telegraph", "barrons.com", "barron's", "challenges.fr", "challenges",
    "businessinsider.com", "business insider", "theatlantic.com",
    "the atlantic", "fortune.com", "bostonglobe.com", "chicagotribune.com",
    "courrierinternational.com", "telerama.fr", "valeursactuelles.com",
)

METERED_OUTLET_HINTS = (
    "nytimes.com", "new york times", "washingtonpost.com", "washington post",
    "lemonde.fr", "le monde", "lefigaro.fr", "le figaro",
    "la-croix.com", "la croix", "liberation.fr", "libération",
    "humanite.fr", "l'humanité", "humanité", "reuters.com",
    "ouest-france.fr", "leparisien.fr", "sudouest.fr", "marianne.net",
    "nouvelobs.com", "wired.com", "theverge.com", "marketwatch.com",
    "nationalreview.com", "forbes.com", "latimes.com", "newyorker.com",
)

ACCESS_RANK = {"free": 0, "metered": 1, "paywall": 2}
FACTUALITY_RANK = {"high": 0, "mostly_factual": 1, "mixed": 2}


def infer_access(domain: str, name: str = "") -> str:
    combined = f"{domain.lower().strip()} {name.lower().strip()}"
    if any(h in combined for h in PAYWALL_OUTLET_HINTS):
        return "paywall"
    if any(h in combined for h in METERED_OUTLET_HINTS):
        return "metered"
    return "free"


def has_paywall_cue(text: str | None) -> bool:
    if not text:
        return False
    lower = re.sub(r"\s+", " ", text).lower()
    return any(cue in lower for cue in PAYWALL_CUES)

PROMO_OUTLET_BLOCKLIST = {
    "lifehacker", "wirecutter", "vogue", "gq", "cosmopolitan",
    "rolling stone", "buzzfeed", "tom's guide", "tomsguide", "macrumors",
    "9to5mac", "9to5toys", "dealabs", "clubic", "journal du geek",
    "les numériques", "01net", "frandroid",
    # Commercial comparison / SEO / clickbait / gossip sites dragged in via Google News
    "selectra", "jechange", "kelwatt", "fournisseurs-electricite", "papernest",
    "planet.fr", "comment ça marche", "commentcamarche", "mce tv", "mcetv",
    "geeky gadgets", "techbarrista", "journalarta", "aufeminin", "doctissimo",
    "marmiton", "voici", "gala", "closer", "public.fr", "purepeople", "melty",
    "jeuxvideo.com",
    # Pure sports outlets (Sift focuses on news, economy, science, tech & policy)
    "espn", "cbs sports", "nbc sports", "fox sports", "sky sports", "nfl.com",
    "nba.com", "mlb.com", "nhl.com", "packers.com", "l'équipe", "lequipe",
    "rmc sport", "foot mercato", "so foot", "eurosport", "maxifoot",
    "facebook", "instagram", "tiktok", "youtube", "twitter", "x.com", "reddit", "linkedin",
    "la france insoumise", "rassemblement national", "les républicains", "parti socialiste",
    "renaissance", "reconquête", "wikipédia", "wikipedia", "bourse direct",
    "amazon", "fnac", "cdiscount",
}

PROMO_URL_SUBSTRINGS = (
    "/deals/", "/shopping/", "/coupons/", "/bons-plans/", "/bon-plan/",
    "/guide-achat/", "/guides-d-achat/", "/comparatif/", "/sponsored/",
    "/partner/", "/affiliat", "/black-friday", "/cyber-monday",
    "/prime-day", "/horoscope", "/loterie", "/euromillions", "/quinte",
    "/outkick-betting/", "/outkick-", "/betting/", "/odds/", "/sportsbook/",
    "/casino/", "/pari-sportif", "/paris-sportifs", "/pronostic",
    "/select/", "/underscored/", "/wirecutter/", "/strategist/",
    "/verge-deals/", "/commerce/", "/buy/", "/gift-guide",
    "/people/", "/gossip/", "/celebrity/", "/astro", "/quiz/",
    "/direct-", "/en-direct-", "/live-score", "/liveblog/",
    "/sport/", "/sports/", "/football/", "/soccer/", "/rugby/", "/tennis/",
    "/basketball/", "/nfl/", "/nba/", "/mlb/", "/nhl/", "/f1/", "/athletic/",
    "/mercato/", "/ligue-1/", "/champions-league/",
    "/lifestyle/", "/lifeandstyle/", "/wellness/", "/bien-etre/",
    "/insolite/", "/odd-news/", "/weird-news/", "/recipes/", "/recettes/",
    "facebook.com", "instagram.com", "tiktok.com", "twitter.com", "x.com/", "reddit.com",
    "lafranceinsoumise.fr", "rassemblementnational.fr", "parti-socialiste.fr",
    "wikipedia.org", "boursedirect.fr",
)

_AFFILIATE_QUERY_RE = re.compile(r"(?:^|[?&])(aff_id|awc|ranmid|tag)=", re.IGNORECASE)

PROMO_TEXT_REGEX = re.compile(
    r"black friday|cyber monday|prime day|french days|\bbons?\s+plans?\b|"
    r"ventes?\s+flash|codes?\s+promo|gift guide|buying guide|"
    r"guide d['’]achat|sélection shopping|notre sélection shopping|steeply discounted|\bon sale\b|"
    r"save \$\d|\d+%\s*off\b|lowest price|price drop|best .* deals|"
    r"apple deals|official .* offer|à saisir|prix cassé|à petit prix|"
    r"à moins de \d+\s*€|à \d+\s*€|en promotion|profite d['’]une remise|"
    r"\bsoldé|\bsponsored\b|sponsorisé|partenariat|contenu partenaire|"
    r"advertorial|\bhoroscope\b|euromillions|\bloto\b|\bquinté\b|"
    r"\b(?:betting odds|point spread|moneyline|parlay|prop bets?|best bets|sportsbook|paris sportifs|cote[s]? boostée[s]?|pronostic[s]? du jour)\b|"
    r"\b(?:best .{2,35} to buy|where to buy|meilleurs? .{2,30} comparatif)\b|"
    r"\b(?:ce qu['’]il faut retenir de l['’]actualité|récap['’]? de l['’]actu|morning mail|evening briefing|watch live:|suivez en direct)\b|"
    r"\b(?:touchdowns?|quarterback|playoffs?|super bowl|nfl draft|nba finals|premier league|champions league|ligue [12]|bundesliga|serie a|top 14|ballon d['’]or|mercato|ol\s*-\s*om|psg\s*-\s*om|comeback victory over|leads .{2,28} to victory over)\b|"
    r"^pourquoi est-il dangereux de\b|\brunaway kangaroo\b",
    re.IGNORECASE,
)


def is_promotional_or_junk(title: str, summary: str, url: str, outlet_name: str) -> bool:
    outlet_l = outlet_name.strip().lower()
    if any(b in outlet_l for b in PROMO_OUTLET_BLOCKLIST):
        return True
    url_l = url.lower()
    if any(sub in url_l for sub in PROMO_URL_SUBSTRINGS):
        return True
    if _AFFILIATE_QUERY_RE.search(url_l):
        return True
    if PROMO_TEXT_REGEX.search(f"{title} {summary}"):
        return True
    return False


@dataclass
class RawArticle:
    id: str
    title: str
    summary: str
    full_rss_text: str
    url: str
    published_at: datetime
    image_url: str | None
    source: dict[str, Any]
    category: str
    region: str
    gnews_cluster_id: str | None = None
    gnews_is_lead: bool = False
    is_une: bool = False
    une_rank: int | None = None
    rss_paragraphs: list[str] = field(default_factory=list)
    rss_paywall_cue: bool = False


def extract_html_paragraphs(raw_html: str | None) -> list[str]:
    if not raw_html:
        return []
    soup = BeautifulSoup(raw_html, "html.parser")
    for tag in soup(["script", "style", "nav", "footer", "header", "aside", "form", "figcaption", "figure", "button"]):
        tag.decompose()
    paras: list[str] = []
    for p in soup.find_all("p"):
        txt = clean_html(p.get_text(" ", strip=True))
        if _is_substantive_paragraph(txt):
            paras.append(txt)
        if len(paras) >= 16:
            break
    return paras


def _unescape_html_entities(text: str) -> str:
    if not text or "&" not in text:
        return text
    cur = text
    for _ in range(3):
        nxt = html_lib.unescape(cur)
        if nxt == cur:
            break
        cur = nxt
    return cur


def _normalize_sentence_spacing(text: str) -> str:
    if not text:
        return ""
    return re.sub(
        r'(?<=[a-zà-ÿ»"”\)])([.!?][»"”\)]?)(?=[A-ZÀ-Ÿ«"“])',
        r"\1 ",
        text,
    )


def clean_html(raw: str | None) -> str:
    if not raw:
        return ""
    pre = _unescape_html_entities(raw)
    soup1 = BeautifulSoup(pre, "html.parser")
    text = soup1.get_text(" ", strip=True)
    if "<" in text and ">" in text:
        soup2 = BeautifulSoup(text, "html.parser")
        text = soup2.get_text(" ", strip=True)
    text = _unescape_html_entities(text)
    text = re.sub(r"»\s*LIRE AUSSI\s*[-–—:]\s*[^.!?]+[.!?]?", " ", text, flags=re.IGNORECASE)
    text = re.sub(r"\bÀ lire aussi\s*[:–—-]\s*[^.!?]+[.!?]?", " ", text, flags=re.IGNORECASE)
    text = re.sub(r"(?:>>|»)\s*Plus d['’]informations à suivre.*$", " ", text, flags=re.IGNORECASE)
    return re.sub(r"\s+", " ", text).strip()


def truncate_summary(text: str, max_len: int = 260) -> str:
    if not text:
        return ""
    text = re.sub(r"\s+", " ", text).strip()
    if len(text) <= max_len:
        return text
    cut = text[: max_len - 1]
    last_period = cut.rfind(". ")
    if last_period > max_len * 0.55:
        return cut[: last_period + 1].strip()
    last_space = cut.rfind(" ")
    if last_space > 0:
        cut = cut[:last_space]
    return cut.rstrip(" ,;:-") + "…"


def normalize_url(url: str) -> str:
    try:
        parsed = urllib.parse.urlsplit(url.strip())
        query_pairs = [
            (k, v)
            for k, v in urllib.parse.parse_qsl(parsed.query)
            if not k.lower().startswith("utm_")
            and k.lower() not in {"fbclid", "gclid", "ocid", "ref", "src"}
        ]
        clean_query = urllib.parse.urlencode(query_pairs)
        clean_path = parsed.path.rstrip("/") or "/"
        return urllib.parse.urlunsplit(
            (parsed.scheme.lower(), parsed.netloc.lower(), clean_path, clean_query, "")
        )
    except Exception:
        return url.strip()


def upgrade_image_url(url: str | None) -> str | None:
    if not url:
        return None
    u = url.strip()
    if not u.startswith("https://"):
        return None

    lower = u.lower()
    bad_tokens = (
        "1x1", "pixel", "tracker", "avatar", "logo", "icon",
        "/150x", "/200x", "/240x", "thumbsmall", "moth",
    )
    if any(tok in lower for tok in bad_tokens) and "ichef.bbci.co.uk" not in lower:
        return None

    if "%3F" in u or "%3D" in u:
        decoded = urllib.parse.unquote(u)
        if decoded.startswith("https://"):
            u = decoded

    if "ichef.bbci.co.uk" in u:
        for size in ("/240/", "/320/", "/480/", "/640/", "/800/"):
            u = u.replace(size, "/1024/")

    if "img.lemde.fr" in u:
        u = re.sub(r"/\d+/\d+/60/0/", "/1408/704/75/0/", u)
        u = u.replace("/644/322/", "/1408/704/")

    u = re.sub(r"-\d{2,3}x\d{2,3}(?=\.(?:jpg|jpeg|png|webp)$)", "", u, flags=re.IGNORECASE)
    u = re.sub(r"([?&])w=\d{2,3}\b", r"\1w=1200", u)
    u = re.sub(r"([?&])width=\d{2,3}\b", r"\1width=1200", u)
    return u


def _looks_low_res_url(url: str | None) -> bool:
    if not url:
        return True
    lower = url.lower()
    return any(tok in lower for tok in ("432x243", "/240/", "/320/", "/300x", "w=300", "w=400"))


def extract_image_url(entry: Any, raw_html_blocks: list[str]) -> str | None:
    candidates: list[tuple[int, str]] = []

    for bucket_name in ("media_content", "media_thumbnail"):
        for item in entry.get(bucket_name) or []:
            if not isinstance(item, dict):
                continue
            url = upgrade_image_url(item.get("url"))
            if not url:
                continue
            try:
                width = int(item.get("width") or 600)
            except Exception:
                width = 600
            if 0 < width < 360:
                continue
            candidates.append((width, url))

    if candidates:
        candidates.sort(key=lambda pair: pair[0], reverse=True)
        return candidates[0][1]

    for link in entry.get("links") or []:
        if isinstance(link, dict) and str(link.get("type", "")).startswith("image/"):
            url = upgrade_image_url(link.get("href"))
            if url:
                return url

    for block in raw_html_blocks:
        if not block:
            continue
        soup = BeautifulSoup(block, "html.parser")
        img = soup.find("img")
        if img and img.get("src"):
            url = upgrade_image_url(str(img.get("src")))
            if url:
                return url
    return None


def parse_entry_datetime(entry: Any) -> datetime | None:
    for key in ("published_parsed", "updated_parsed", "created_parsed"):
        parsed_struct = entry.get(key)
        if parsed_struct:
            try:
                ts = calendar.timegm(parsed_struct)
                return datetime.fromtimestamp(ts, tz=timezone.utc)
            except Exception:
                continue
    return None


def stable_hash(value: str, length: int = 16) -> str:
    return hashlib.sha256(value.encode("utf-8")).hexdigest()[:length]


def fetch_single_feed(source: dict[str, Any], now: datetime) -> tuple[str, list[RawArticle], str | None]:
    rss_url = source["rssUrl"]
    req = urllib.request.Request(
        rss_url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "application/rss+xml, application/atom+xml, application/xml, text/xml, */*",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=FEED_TIMEOUT_SECONDS) as resp:
            raw_bytes = resp.read()
    except Exception as exc:
        return source["id"], [], f"{type(exc).__name__}: {exc}"

    parsed = feedparser.parse(raw_bytes)
    articles: list[RawArticle] = []
    cutoff = now - timedelta(hours=MAX_ARTICLE_AGE_HOURS)

    source_summary = {
        "id": source["id"],
        "name": source["name"],
        "domain": source["domain"],
        "bias": source["bias"],
        "factuality": source["factuality"],
        "ownership": source.get("ownership") or "Independent media",
        "country": source.get("country") or infer_country(source.get("domain", ""), source.get("name", "")),
        "access": source.get("access") or infer_access(source.get("domain", ""), source.get("name", "")),
    }

    is_une_source = bool(source.get("isUne"))
    for entry_idx, entry in enumerate(parsed.entries[:30]):
        title = clean_html(entry.get("title"))
        link = (entry.get("link") or "").strip()
        if not title or not link.startswith("http"):
            continue

        published_dt = parse_entry_datetime(entry) or now
        if published_dt > now + timedelta(minutes=30):
            published_dt = now
        if published_dt < cutoff:
            continue

        raw_summary = entry.get("summary") or entry.get("description") or ""
        content_blocks = [
            c.get("value", "") for c in (entry.get("content") or []) if isinstance(c, dict)
        ]
        raw_full = clean_html(content_blocks[0]) if content_blocks else clean_html(raw_summary)
        if not raw_full:
            raw_full = clean_html(raw_summary)
        if raw_full.lower() == title.lower():
            raw_full = ""
        full_rss_text = raw_full[:4500].strip()

        summary_text = clean_html(raw_summary)
        if not summary_text and content_blocks:
            summary_text = clean_html(content_blocks[0])
        if summary_text.lower() == title.lower():
            summary_text = ""
        summary_text = truncate_summary(summary_text)

        rss_paywall_cue = has_paywall_cue(f"{title} {clean_html(raw_summary)} {raw_full[:1500]}")
        rss_paragraphs: list[str] = []
        if not rss_paywall_cue and source_summary["access"] != "paywall":
            if content_blocks:
                rss_paragraphs = extract_html_paragraphs(content_blocks[0])
            if not rss_paragraphs and raw_summary:
                rss_paragraphs = extract_html_paragraphs(raw_summary)
            if not rss_paragraphs and len(full_rss_text) >= 180:
                rss_paragraphs = [
                    p for p in _split_into_paragraphs(full_rss_text)
                    if _is_substantive_paragraph(p)
                ]

        image_url = extract_image_url(entry, [raw_summary, *content_blocks])
        norm_link = normalize_url(link)
        if is_promotional_or_junk(title, summary_text, norm_link, source["name"]):
            continue
        article_id = stable_hash(f"{source['id']}|{norm_link}")

        articles.append(
            RawArticle(
                id=article_id,
                title=title,
                summary=summary_text,
                full_rss_text=full_rss_text,
                url=norm_link,
                published_at=published_dt,
                image_url=image_url,
                source=source_summary,
                category=source["category"],
                region=source["region"],
                is_une=is_une_source and entry_idx < 10,
                une_rank=(entry_idx + 1) if (is_une_source and entry_idx < 10) else None,
                rss_paragraphs=rss_paragraphs,
                rss_paywall_cue=rss_paywall_cue,
            )
        )

    return source["id"], articles, None


COUNTRY_FLAGS: dict[str, str] = {
    "US": "🇺🇸",
    "UK": "🇬🇧",
    "France": "🇫🇷",
    "Germany": "🇩🇪",
    "Qatar": "🇶🇦",
    "EU": "🇪🇺",
    "Canada": "🇨🇦",
    "Japan": "🇯🇵",
    "Israel": "🇮🇱",
    "Australia": "🇦🇺",
    "India": "🇮🇳",
    "Hong Kong": "🇭🇰",
    "Ireland": "🇮🇪",
    "Spain": "🇪🇸",
    "Italy": "🇮🇹",
    "Switzerland": "🇨🇭",
    "Belgium": "🇧🇪",
    "Brazil": "🇧🇷",
    "Argentina": "🇦🇷",
    "Portugal": "🇵🇹",
    "International": "🌐",
}


def infer_country(domain: str, name: str = "", region: str = "") -> str:
    d = domain.lower().strip()
    n = name.lower().strip()
    if region == "fr" or d.endswith(".fr") or d.endswith(".gouv.fr") or "france" in n or "afp" == n or "bfm" in n:
        return "France"
    if d.endswith(".co.uk") or d.endswith(".gov.uk") or d.endswith(".uk") or any(k in d for k in ("bbc.", "theguardian.", "ft.com", "economist.", "telegraph.", "independent.", "sky.com")):
        return "UK"
    if d.endswith(".de") or "dw.com" in d or "spiegel" in d:
        return "Germany"
    if "aljazeera" in d:
        return "Qatar"
    if d.endswith(".europa.eu") or d.endswith(".eu") or "euronews" in d or "politico.eu" in d:
        return "EU"
    if d.endswith(".ca") or any(k in d for k in ("cbc.ca", "theglobeandmail", "nationalpost")):
        return "Canada"
    if d.endswith(".au") or "abc.net.au" in d:
        return "Australia"
    if d.endswith(".jp") or "nhk.or.jp" in d or "japantimes" in d or "nikkei" in d:
        return "Japan"
    if d.endswith(".il") or "haaretz" in d or "timesofisrael" in d or "jpost" in d:
        return "Israel"
    if d.endswith(".in") or "thehindu" in d or "ndtv" in d or "indiatimes" in d:
        return "India"
    if "scmp.com" in d:
        return "Hong Kong"
    if d.endswith(".ie") or "irishtimes" in d or "rte.ie" in d:
        return "Ireland"
    if d.endswith(".es"):
        return "Spain"
    if d.endswith(".it"):
        return "Italy"
    if d.endswith(".ch"):
        return "Switzerland"
    if d.endswith(".be"):
        return "Belgium"
    if d.endswith(".br"):
        return "Brazil"
    if d.endswith(".ar"):
        return "Argentina"
    if d.endswith(".pt"):
        return "Portugal"
    if d.endswith(".int") or "reuters.com" in d:
        return "International"
    return "US"


def _extract_host(url: str) -> str:
    try:
        host = urllib.parse.urlsplit(url.strip()).netloc.lower()
        return host[4:] if host.startswith("www.") else host
    except Exception:
        return ""


def lookup_outlet_metadata(
    outlet_name: str,
    directory: dict[str, dict[str, str]],
    source_url: str = "",
) -> dict[str, str]:
    clean = re.sub(r"\s+", " ", outlet_name).strip()
    key = clean.lower()
    url_host = _extract_host(source_url)
    if key in directory:
        entry = directory[key]
        dom = entry["domain"]
        return {
            "id": stable_hash(dom, 10),
            "name": entry["name"],
            "domain": dom,
            "bias": entry["bias"],
            "factuality": entry["factuality"],
            "ownership": entry.get("ownership") or "Independent media",
            "country": entry.get("country") or infer_country(dom, entry["name"]),
            "access": entry.get("access") or infer_access(dom, entry["name"]),
        }

    stripped = re.sub(r"\.(com|fr|co\.uk|org|net)$", "", key).strip()
    if stripped in directory:
        entry = directory[stripped]
        dom = entry["domain"]
        return {
            "id": stable_hash(dom, 10),
            "name": entry["name"],
            "domain": dom,
            "bias": entry["bias"],
            "factuality": entry["factuality"],
            "ownership": entry.get("ownership") or "Independent media",
            "country": entry.get("country") or infer_country(dom, entry["name"]),
            "access": entry.get("access") or infer_access(dom, entry["name"]),
        }

    for dir_key, entry in directory.items():
        if len(dir_key) >= 5 and (dir_key in key or key in dir_key):
            dom = entry["domain"]
            return {
                "id": stable_hash(dom, 10),
                "name": entry["name"],
                "domain": dom,
                "bias": entry["bias"],
                "factuality": entry["factuality"],
                "ownership": entry.get("ownership") or "Independent media",
                "country": entry.get("country") or infer_country(dom, entry["name"]),
                "access": entry.get("access") or infer_access(dom, entry["name"]),
            }

    inferred_bias = "center"
    if any(tok in key for tok in ("fox", "breitbart", "newsmax", "daily wire", "daily mail", "valeurs", "cnews", "jdd")):
        inferred_bias = "right"
    elif any(tok in key for tok in ("msnbc", "huffpost", "vox", "jacobin", "libération", "humanité", "mediapart")):
        inferred_bias = "left"
    elif any(tok in key for tok in ("figaro", "echos", "échos", "telegraph", "wsj", "wall street")):
        inferred_bias = "lean_right"
    elif any(tok in key for tok in ("guardian", "nytimes", "new york times", "lemonde", "le monde", "cnn", "npr")):
        inferred_bias = "lean_left"

    slug = re.sub(r"[^a-z0-9]+", "", key) or "outlet"
    dom = url_host or f"{slug}.news"
    return {
        "id": stable_hash(key, 10),
        "name": clean,
        "domain": dom,
        "bias": inferred_bias,
        "factuality": "mostly_factual",
        "ownership": "Independent media",
        "country": infer_country(dom, clean),
        "access": infer_access(dom, clean),
    }


def fetch_google_news_cluster_feed(
    region: str,
    category: str,
    rss_url: str,
    directory: dict[str, dict[str, str]],
    now: datetime,
) -> list[RawArticle]:
    req = urllib.request.Request(rss_url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(req, timeout=FEED_TIMEOUT_SECONDS) as resp:
            raw_bytes = resp.read()
    except Exception as exc:
        print(f"[warn] Google News cluster feed failed ({region}/{category}): {exc}", file=sys.stderr)
        return []

    parsed = feedparser.parse(raw_bytes)
    cutoff = now - timedelta(hours=MAX_ARTICLE_AGE_HOURS)
    results: list[RawArticle] = []

    for entry in parsed.entries[:40]:
        published_dt = parse_entry_datetime(entry) or now
        if published_dt > now + timedelta(minutes=30):
            published_dt = now
        if published_dt < cutoff:
            continue

        desc_html = entry.get("description") or entry.get("summary") or ""
        soup = BeautifulSoup(desc_html, "html.parser")
        lis = soup.find_all("li")
        cluster_id = stable_hash(f"gnews|{region}|{entry.get('id') or entry.get('link') or entry.get('title')}")

        parsed_items: list[tuple[str, str, str, str]] = []
        for li in lis:
            a_tag = li.find("a")
            font_tag = li.find("font")
            if not a_tag or not font_tag:
                continue
            item_title = clean_html(a_tag.get_text(" ", strip=True))
            item_link = (a_tag.get("href") or "").strip()
            outlet_name = clean_html(font_tag.get_text(" ", strip=True))
            if item_title and item_link.startswith("http") and outlet_name:
                parsed_items.append((item_title, item_link, outlet_name, ""))

        if not parsed_items:
            raw_title = clean_html(entry.get("title"))
            link = (entry.get("link") or "").strip()
            src_href = ""
            if isinstance(entry.get("source"), dict):
                src_href = str(entry["source"].get("href") or "")
            if " - " in raw_title and link.startswith("http"):
                t_part, o_part = raw_title.rsplit(" - ", 1)
                parsed_items.append((t_part.strip(), link, o_part.strip(), src_href))

        for idx, (item_title, item_link, outlet_name, src_href) in enumerate(parsed_items[:10]):
            norm_link = normalize_url(item_link)
            if is_promotional_or_junk(item_title, "", norm_link, outlet_name):
                continue
            src_summary = lookup_outlet_metadata(outlet_name, directory, source_url=src_href or norm_link)
            results.append(
                RawArticle(
                    id=stable_hash(f"gnews|{src_summary['id']}|{norm_link}"),
                    title=item_title,
                    summary="",
                    full_rss_text="",
                    url=norm_link,
                    published_at=published_dt,
                    image_url=None,
                    source=src_summary,
                    category=category,
                    region=region,
                    gnews_cluster_id=cluster_id,
                    gnews_is_lead=(idx == 0),
                )
            )

    return results


def deduplicate_articles(articles: list[RawArticle]) -> list[RawArticle]:
    seen_urls: set[str] = set()
    seen_titles: dict[str, RawArticle] = {}
    unique: list[RawArticle] = []

    # Direct publisher URLs always sort ahead of news.google.com links for the same title
    ordered = sorted(
        articles,
        key=lambda a: (0 if "news.google.com" not in a.url else 1, -a.published_at.timestamp()),
    )
    for art in ordered:
        norm_title = re.sub(r"[^a-z0-9à-ÿ]+", " ", art.title.lower()).strip()
        if art.url in seen_urls:
            continue
        if norm_title in seen_titles:
            existing = seen_titles[norm_title]
            if existing.gnews_cluster_id is None and art.gnews_cluster_id is not None:
                existing.gnews_cluster_id = art.gnews_cluster_id
                existing.gnews_is_lead = existing.gnews_is_lead or art.gnews_is_lead
            if art.is_une:
                existing.is_une = True
                if art.une_rank is not None:
                    existing.une_rank = (
                        art.une_rank
                        if existing.une_rank is None
                        else min(existing.une_rank, art.une_rank)
                    )
            continue
        seen_urls.add(art.url)
        if norm_title:
            seen_titles[norm_title] = art
        unique.append(art)
    return unique


GENERIC_HEADLINE_WORDS = {
    "news", "report", "reports", "reported", "reporting", "latest", "update",
    "today", "week", "month", "year", "time", "world", "people", "public",
    "state", "states", "government", "official", "officials", "minister",
    "president", "leader", "leaders", "chief", "police", "court", "judge",
    "case", "deal", "plan", "plans", "talk", "talks", "meeting", "summit",
    "market", "markets", "company", "companies", "business", "price", "prices",
    "calls", "warns", "urges", "seeks", "faces", "back", "first", "second",
    "third", "major", "could", "would", "should", "might", "still",
    "monde", "france", "paris", "etat", "état", "gouvernement", "ministre",
    "président", "chef", "justice", "procès", "affaire", "accord", "réunion",
    "sommet", "marché", "marchés", "entreprise", "entreprises", "prix", "appel",
    "appelle", "selon", "ans", "mois", "jour", "jours", "semaine", "nouveau",
    "nouvelle", "nouveaux", "nouvelles", "premier", "première", "grande",
    "grand", "grands", "grandes", "peut", "veut", "fait",
}


def _extract_headline_signals(title: str, stop_words: set[str]) -> tuple[set[str], set[str]]:
    """Extract non-generic headline content tokens and entity/numeric anchors."""
    excluded = stop_words | GENERIC_HEADLINE_WORDS
    raw_words = re.findall(r"[a-z0-9à-ÿ]+", title.lower())
    content_tokens = {w for w in raw_words if len(w) >= 3 and w not in excluded}

    cap_words = re.findall(r"\b[A-ZÀ-Ÿ][a-zA-ZÀ-ÿ0-9'-]{1,}\b", title)
    entity_tokens: set[str] = set()
    for w in cap_words:
        wl = w.lower()
        if wl not in excluded:
            entity_tokens.add(wl)
            folded = unicodedata.normalize("NFKD", wl).encode("ascii", "ignore").decode("ascii")
            if folded:
                entity_tokens.add(folded)
    entity_tokens.update(re.findall(r"\b\d+(?:[.,]\d+)?\b", title))
    return content_tokens, entity_tokens


def _has_strong_headline_overlap(
    tokens_a: set[str],
    entities_a: set[str],
    tokens_b: set[str],
    entities_b: set[str],
) -> bool:
    """Require meaningful shared headline terms or entity anchors before merging."""
    shared_tokens = tokens_a & tokens_b
    shared_entities = entities_a & entities_b
    if len(shared_tokens) >= 2 and (len(shared_entities) >= 1 or len(shared_tokens) >= 3):
        return True
    if len(shared_entities) >= 2:
        return True
    return False


_EMBEDDING_MODEL: Any | None = None
_EMBEDDING_INIT_FAILED = False


def _get_embedding_model() -> Any | None:
    global _EMBEDDING_MODEL, _EMBEDDING_INIT_FAILED
    if _EMBEDDING_MODEL is not None:
        return _EMBEDDING_MODEL
    if _EMBEDDING_INIT_FAILED:
        return None
    try:
        os.environ.setdefault("HF_HUB_DISABLE_XET", "1")
        from fastembed import TextEmbedding
        cache_dir = os.environ.get("FASTEMBED_CACHE_PATH")
        kwargs = {"cache_dir": os.path.expanduser(cache_dir)} if cache_dir else {}
        _EMBEDDING_MODEL = TextEmbedding(
            model_name="sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2",
            **kwargs,
        )
        return _EMBEDDING_MODEL
    except Exception as exc:
        _EMBEDDING_INIT_FAILED = True
        print(f"[warn] fastembed unavailable, using TF-IDF fallback: {exc}", file=sys.stderr)
        return None


def _embed_texts(texts: list[str]) -> np.ndarray | None:
    if not texts:
        return None
    model = _get_embedding_model()
    if model is None:
        return None
    try:
        vecs = np.asarray(list(model.embed(texts)), dtype=np.float32)
        if vecs.ndim != 2 or vecs.shape[0] != len(texts):
            return None
        norms = np.linalg.norm(vecs, axis=1, keepdims=True)
        norms = np.where(norms == 0, 1.0, norms)
        return vecs / norms
    except Exception as exc:
        print(f"[warn] Embedding computation failed, using TF-IDF fallback: {exc}", file=sys.stderr)
        return None


def cluster_region_articles(articles: list[RawArticle], region: str) -> list[list[RawArticle]]:
    if not articles:
        return []

    # Cluster direct RSS + Google News lead articles via multilingual semantic embeddings
    # (fastembed MiniLM-L12-v2) + TF-IDF/entity overlap gating, then attach Google News siblings.
    clusterables = [a for a in articles if a.gnews_cluster_id is None or a.gnews_is_lead]
    siblings_by_gid: dict[str, list[RawArticle]] = {}
    for art in articles:
        if art.gnews_cluster_id and not art.gnews_is_lead:
            siblings_by_gid.setdefault(art.gnews_cluster_id, []).append(art)

    if len(clusterables) <= 1:
        base_groups = [clusterables] if clusterables else []
    else:
        stop_words_set = (FR_STOP_WORDS | EN_STOP_WORDS) if region == "fr" else EN_STOP_WORDS
        stop_words = list(stop_words_set)
        corpus = [
            f"{art.title} {art.title} {art.summary[:160]}"
            for art in clusterables
        ]
        vectorizer = TfidfVectorizer(
            ngram_range=(1, 2),
            min_df=1,
            sublinear_tf=True,
            stop_words=stop_words,
        )
        matrix = vectorizer.fit_transform(corpus)
        sim_matrix = (matrix @ matrix.T).toarray()
        signals = [_extract_headline_signals(art.title, stop_words_set) for art in clusterables]
        n = len(clusterables)

        emb_inputs = [
            f"{art.title}. {art.summary[:200]}".strip() if art.summary else art.title
            for art in clusterables
        ]
        emb_matrix = _embed_texts(emb_inputs)
        if emb_matrix is not None:
            emb_sim = np.clip(emb_matrix @ emb_matrix.T, 0.0, 1.0)
            dist_matrix = np.ones((n, n), dtype=np.float64)
            np.fill_diagonal(dist_matrix, 0.0)
            stems_list = [{t[:5] for t in tok if len(t) >= 5} for tok, _ in signals]
            for i in range(n):
                tok_i, ent_i = signals[i]
                stems_i = stems_list[i]
                for j in range(i + 1, n):
                    tok_j, ent_j = signals[j]
                    es = float(emb_sim[i, j])
                    ts = float(sim_matrix[i, j])
                    has_anchor = bool(ent_i & ent_j) or bool(stems_i & stems_list[j])
                    allow_semantic = es >= 0.78 or (es >= 0.62 and has_anchor)
                    allow_lexical = ts >= 0.36 and _has_strong_headline_overlap(tok_i, ent_i, tok_j, ent_j)
                    if allow_semantic or allow_lexical:
                        eff_sim = max(es, ts if allow_lexical else 0.0)
                        d = max(0.0, min(1.0, 1.0 - eff_sim))
                        dist_matrix[i, j] = d
                        dist_matrix[j, i] = d
            threshold = 0.36
        else:
            dist_matrix = 1.0 - sim_matrix
            np.fill_diagonal(dist_matrix, 0.0)
            for i in range(n):
                tok_i, ent_i = signals[i]
                for j in range(i + 1, n):
                    tok_j, ent_j = signals[j]
                    if sim_matrix[i, j] < 0.36 or not _has_strong_headline_overlap(tok_i, ent_i, tok_j, ent_j):
                        dist_matrix[i, j] = 1.0
                        dist_matrix[j, i] = 1.0
            threshold = 0.64

        dist_matrix = np.clip(dist_matrix, 0.0, 1.0)
        clustering = AgglomerativeClustering(
            n_clusters=None,
            distance_threshold=threshold,
            metric="precomputed",
            linkage="average",
        )
        labels = clustering.fit_predict(dist_matrix)
        groups_map: dict[int, list[RawArticle]] = {}
        for art, label in zip(clusterables, labels):
            groups_map.setdefault(int(label), []).append(art)
        base_groups = list(groups_map.values())

    cleaned_clusters: list[list[RawArticle]] = []
    for group in base_groups:
        expanded = list(group)
        seen_gids = {a.gnews_cluster_id for a in group if a.gnews_cluster_id}
        for gid in seen_gids:
            expanded.extend(siblings_by_gid.pop(gid, []))

        # Deduplicate per outlet, strictly preferring direct publisher articles over Google News links
        by_outlet: dict[str, RawArticle] = {}
        ordered = sorted(
            expanded,
            key=lambda a: (0 if "news.google.com" not in a.url else 1, -a.published_at.timestamp()),
        )
        for art in ordered:
            outlet_key = art.source["name"].lower()
            if outlet_key not in by_outlet:
                by_outlet[outlet_key] = art
        cleaned_clusters.append(list(by_outlet.values()))

    for leftover_siblings in siblings_by_gid.values():
        if leftover_siblings:
            cleaned_clusters.append(leftover_siblings)

    return cleaned_clusters


def bias_bucket(bias: str) -> str:
    if bias in ("left", "lean_left"):
        return "left"
    if bias in ("right", "lean_right"):
        return "right"
    return "center"


def pick_lead_article(cluster: list[RawArticle]) -> RawArticle:
    bias_rank = {"center": 0, "lean_left": 1, "lean_right": 1, "left": 2, "right": 2}

    def score(art: RawArticle) -> tuple[int, int, int, int, int, float]:
        is_direct = 0 if "news.google.com" not in art.url else 1
        return (
            is_direct,
            bias_rank.get(art.source["bias"], 2),
            FACTUALITY_RANK.get(art.source["factuality"], 2),
            ACCESS_RANK.get(art.source.get("access", "free"), 1),
            0 if art.summary else 1,
            -art.published_at.timestamp(),
        )

    return min(cluster, key=score)


def build_bias_breakdown(cluster: list[RawArticle]) -> dict[str, Any]:
    left_count = 0
    center_count = 0
    right_count = 0

    for art in cluster:
        bucket = bias_bucket(art.source["bias"])
        if bucket == "left":
            left_count += 1
        elif bucket == "right":
            right_count += 1
        else:
            center_count += 1

    total = len(cluster)
    left_share = round(left_count / total, 4) if total else 0.0
    center_share = round(center_count / total, 4) if total else 0.0
    right_share = round(right_count / total, 4) if total else 0.0

    is_blindspot = False
    blindspot_label: str | None = None
    if total >= 4:
        if left_share == 0.0 and right_share >= 0.5:
            is_blindspot = True
            blindspot_label = "Low Left Coverage"
        elif right_share == 0.0 and left_share >= 0.5:
            is_blindspot = True
            blindspot_label = "Low Right Coverage"

    return {
        "leftCount": left_count,
        "centerCount": center_count,
        "rightCount": right_count,
        "leftShare": left_share,
        "centerShare": center_share,
        "rightShare": right_share,
        "totalSources": total,
        "isBlindspot": is_blindspot,
        "blindspotLabel": blindspot_label,
    }


def deterministic_perspective(cluster: list[RawArticle], lead: RawArticle) -> dict[str, Any] | None:
    if len(cluster) < 2:
        return None

    left_art = next((a for a in cluster if bias_bucket(a.source["bias"]) == "left"), None)
    center_art = next((a for a in cluster if bias_bucket(a.source["bias"]) == "center"), None)
    right_art = next((a for a in cluster if bias_bucket(a.source["bias"]) == "right"), None)

    buckets_present = sum(1 for x in (left_art, center_art, right_art) if x is not None)
    if buckets_present < 2 and len(cluster) < 3:
        return None

    return {
        "neutralOverview": lead.summary or f"Reported across {len(cluster)} outlets.",
        "leftAngle": f"{left_art.source['name']}: “{left_art.title}”" if left_art else None,
        "centerAngle": f"{center_art.source['name']}: “{center_art.title}”" if center_art else None,
        "rightAngle": f"{right_art.source['name']}: “{right_art.title}”" if right_art else None,
    }


def _detect_article_cues(
    title: str,
    summary: str,
    resume_paras: list[str],
) -> tuple[list[str], list[str]]:
    text = f"{title} {summary} {' '.join(resume_paras[:2])}".lower()
    left_cues = (
        "inequality", "inégalités", "workers", "travailleurs", "union", "syndicat",
        "climate crisis", "marginalized", "civil rights", "droits fondamentaux",
        "corporate greed", "social justice", "justice sociale", "ultra-riches",
        "public services", "services publics", "austerity", "austérité",
    )
    right_cues = (
        "taxpayer", "contribuable", "deregulation", "déficit", "border security",
        "illegal immigrant", "law and order", "ordre public", "fermeté",
        "free market", "dépense publique", "fiscal restraint", "woke", "sovereignty",
        "souveraineté", "soft on crime", "government overreach",
    )
    return [c for c in left_cues if c in text], [c for c in right_cues if c in text]


def assess_article_stand(
    title: str,
    summary: str,
    resume_paras: list[str],
    baseline_bias: str,
) -> str:
    left_hits_list, right_hits_list = _detect_article_cues(title, summary, resume_paras)
    left_hits = len(left_hits_list)
    right_hits = len(right_hits_list)

    order = ["left", "lean_left", "center", "lean_right", "right"]
    idx = order.index(baseline_bias) if baseline_bias in order else 2

    if left_hits >= right_hits + 2 and idx > 0:
        idx -= 1
    elif right_hits >= left_hits + 2 and idx < 4:
        idx += 1
    return order[idx]


def explain_article_placement(
    title: str,
    summary: str,
    resume_paras: list[str],
    lead_source_name: str,
    baseline_bias: str,
    placed_bias: str,
    region: str,
) -> str:
    left_cues, right_cues = _detect_article_cues(title, summary, resume_paras)
    cues = left_cues[:2] if len(left_cues) > len(right_cues) else right_cues[:2]
    if cues:
        cue_str = ", ".join(f"« {c} »" if region == "fr" else f"“{c}”" for c in cues)
        if region == "fr":
            return f"Le cadrage de {lead_source_name} s’appuie notamment sur les termes {cue_str}."
        return f"{lead_source_name} frames the story around terms such as {cue_str}."
    if region == "fr":
        return f"Dépêche factuelle publiée par {lead_source_name}, centrée sur les éléments rapportés."
    return f"Factual report by {lead_source_name} focused on the reported events."


def build_deterministic_tldr(summary: str, resume_paras: list[str], title: str) -> list[str]:
    candidates: list[str] = []
    for block in ([summary] if summary else []) + (resume_paras or []):
        for sent in re.split(r"(?<=[.!?])\s+", (block or "").strip()):
            s = re.sub(r"\s+", " ", sent).strip()
            if len(s) < 35 or s.lower() == title.strip().lower():
                continue
            if len(s) > 145:
                s = s[:142].rsplit(" ", 1)[0] + "…"
            if not any(s[:40].lower() == ex[:40].lower() for ex in candidates):
                candidates.append(s)
            if len(candidates) >= 2:
                return candidates
    return candidates


def _summarize_bucket_articles(
    bucket_articles: list[dict[str, Any]],
    region: str,
) -> str | None:
    if not bucket_articles:
        return None

    snippets: list[str] = []
    for art in bucket_articles[:2]:
        outlet = art["source"]["name"]
        headline = art["title"]
        summary = (art.get("summary") or "").strip()
        if summary and summary.lower() not in headline.lower():
            first_sent = re.split(r"(?<=[.!?])\s+", summary)[0].strip()
            if len(first_sent) > 155:
                first_sent = first_sent[:152].rsplit(" ", 1)[0] + "…"
            snippets.append(f"{outlet} (« {headline} ») : {first_sent}" if region == "fr" else f"{outlet} (“{headline}”) — {first_sent}")
        else:
            snippets.append(f"{outlet} : « {headline} »" if region == "fr" else f"{outlet}: “{headline}”")

    if len(bucket_articles) > 2:
        extra = len(bucket_articles) - 2
        tail = f" (+{extra} autre{'s' if extra > 1 else ''})" if region == "fr" else f" (+{extra} more)"
        return " | ".join(snippets) + tail
    return " | ".join(snippets)


def build_article_vision_comparison(
    title: str,
    summary: str,
    resume_paras: list[str],
    region: str,
    lead_source: dict[str, Any],
    articles: list[dict[str, Any]],
) -> dict[str, Any]:
    placed_bias = assess_article_stand(title, summary, resume_paras, lead_source["bias"])

    left_arts = [a for a in articles if bias_bucket(a["source"]["bias"]) == "left"]
    center_arts = [a for a in articles if bias_bucket(a["source"]["bias"]) == "center"]
    right_arts = [a for a in articles if bias_bucket(a["source"]["bias"]) == "right"]

    lead_claim = resume_paras[0] if resume_paras else summary
    if len(lead_claim) > 210:
        lead_claim = lead_claim[:207].rsplit(" ", 1)[0] + "…"

    left_vision = _summarize_bucket_articles(left_arts, region)
    center_vision = _summarize_bucket_articles(center_arts, region)
    right_vision = _summarize_bucket_articles(right_arts, region)

    # Strict bucket lock: never invent a vision for a political bucket with 0 articles in this cluster.
    placed_bucket = bias_bucket(placed_bias)
    if not left_arts:
        left_vision = None
    if not center_arts:
        center_vision = None
    if not right_arts:
        right_vision = None

    distinct_arts: list[dict[str, Any]] = []
    seen_outlets: set[str] = set()
    for a in articles:
        oname = a["source"]["name"]
        if oname not in seen_outlets:
            seen_outlets.add(oname)
            distinct_arts.append(a)

    if len(distinct_arts) >= 2:
        a1, a2 = distinct_arts[0], distinct_arts[1]
        if region == "fr":
            key_diff = (
                f"{a1['source']['name']} met l’accent sur « {a1['title']} », "
                f"tandis que {a2['source']['name']} aborde le sujet sous l’angle « {a2['title']} »."
            )
        else:
            key_diff = (
                f"{a1['source']['name']} leads with “{a1['title']}”, "
                f"whereas {a2['source']['name']} frames the story around “{a2['title']}”."
            )
    else:
        key_diff = lead_claim or title

    placement_reason = explain_article_placement(
        title, summary, resume_paras, lead_source["name"], lead_source["bias"], placed_bias, region
    )

    return {
        "placedBias": placed_bias,
        "placementReason": placement_reason,
        "keyDifference": key_diff,
        "leftVision": left_vision,
        "centerVision": center_vision,
        "rightVision": right_vision,
        "isAIGenerated": False,
    }


ENRICH_RESPONSE_SCHEMA: dict[str, Any] = {
    "type": "ARRAY",
    "items": {
        "type": "OBJECT",
        "properties": {
            "id": {"type": "STRING"},
            "neutralTitle": {"type": "STRING"},
            "neutralOverview": {"type": "STRING"},
            "category": {
                "type": "STRING",
                "enum": ["france", "world", "business", "tech"],
            },
            "tldr": {"type": "ARRAY", "items": {"type": "STRING"}},
            "visionComparison": {
                "type": "OBJECT",
                "properties": {
                    "placedBias": {
                        "type": "STRING",
                        "enum": ["left", "lean_left", "center", "lean_right", "right"],
                    },
                    "placementReason": {"type": "STRING"},
                    "keyDifference": {"type": "STRING"},
                    "leftVision": {"type": "STRING", "nullable": True},
                    "centerVision": {"type": "STRING", "nullable": True},
                    "rightVision": {"type": "STRING", "nullable": True},
                },
                "required": ["placedBias", "placementReason", "keyDifference"],
            },
        },
        "required": ["id", "neutralTitle", "neutralOverview", "tldr", "visionComparison"],
    },
}


def _build_gemini_config(
    types_mod: Any,
    model_name: str,
    *,
    temperature: float,
    max_output_tokens: int,
    response_schema: dict[str, Any] | None = None,
) -> Any:
    config_kwargs: dict[str, Any] = {
        "response_mime_type": "application/json",
        "temperature": temperature,
        "max_output_tokens": max_output_tokens,
    }
    if response_schema is not None:
        config_kwargs["response_schema"] = response_schema
    thinking_cls = getattr(types_mod, "ThinkingConfig", None)
    if thinking_cls is not None:
        if "2.5" in model_name:
            config_kwargs["thinking_config"] = thinking_cls(thinking_budget=0)
        elif "3." in model_name:
            config_kwargs["thinking_config"] = thinking_cls(thinking_level="minimal")
    return types_mod.GenerateContentConfig(**config_kwargs)


def _call_gemini_json(
    client: Any,
    types_mod: Any,
    prompt: str,
    *,
    temperature: float,
    max_output_tokens: int,
    label: str,
    response_schema: dict[str, Any] | None = None,
    is_free_tier: bool = False,
) -> str | None:
    """Call Gemini with pinned model, strict output cap, schema, model-aware ThinkingConfig, and usage telemetry."""
    for attempt, model_name in enumerate(GEMINI_FALLBACK_MODELS):
        config = _build_gemini_config(
            types_mod,
            model_name,
            temperature=temperature,
            max_output_tokens=max_output_tokens,
            response_schema=response_schema,
        )
        try:
            response = client.models.generate_content(
                model=model_name,
                contents=prompt,
                config=config,
            )
            if is_free_tier:
                GEMINI_USAGE["free_tier_calls"] += 1
            else:
                GEMINI_USAGE["calls"] += 1
                GEMINI_USAGE["last_model"] = model_name
                if model_name not in GEMINI_USAGE["models"]:
                    GEMINI_USAGE["models"].append(model_name)
                usage = getattr(response, "usage_metadata", None)
                if usage is not None:
                    GEMINI_USAGE["prompt_tokens"] += int(getattr(usage, "prompt_token_count", 0) or 0)
                    GEMINI_USAGE["candidates_tokens"] += int(getattr(usage, "candidates_token_count", 0) or 0)
                    GEMINI_USAGE["thoughts_tokens"] += int(getattr(usage, "thoughts_token_count", 0) or 0)
            return response.text or "[]"
        except Exception as exc:
            err_str = str(exc).lower()
            is_transient = any(
                k in err_str
                for k in ("429", "quota", "rate", "503", "504", "deadline", "timed out", "timeout", "404", "not found")
            )
            if attempt < len(GEMINI_FALLBACK_MODELS) - 1 and is_transient:
                time.sleep(2.0 * (attempt + 1))
                continue
            # One extra retry on the last fallback model if it's a transient 504/timeout/503
            if is_transient and any(k in err_str for k in ("504", "deadline", "timed out", "timeout", "503")):
                time.sleep(2.5)
                try:
                    response = client.models.generate_content(
                        model=model_name,
                        contents=prompt,
                        config=config,
                    )
                    if is_free_tier:
                        GEMINI_USAGE["free_tier_calls"] += 1
                    else:
                        GEMINI_USAGE["calls"] += 1
                        GEMINI_USAGE["last_model"] = model_name
                        if model_name not in GEMINI_USAGE["models"]:
                            GEMINI_USAGE["models"].append(model_name)
                    return response.text or "[]"
                except Exception:
                    pass
            print(f"[warn] {label} failed ({model_name}): {exc}", file=sys.stderr)
            return None
    return None


def verify_story_resumes_with_gemini(
    stories: list[dict[str, Any]],
    all_paragraphs_by_story: dict[str, list[str]] | None = None,
    prev_stories_by_id: dict[str, dict[str, Any]] | None = None,
) -> None:
    """Inspect story brief paragraphs with Gemini Flash-Lite and drop any non-article junk.

    Never rewrites or invents news text: only returns paragraph indices to drop.
    Opt-in only via SIFT_ENABLE_LLM_QC=1.
    """
    if os.environ.get("SIFT_ENABLE_LLM_QC") != "1":
        print("[info] LLM resume QC disabled (using deterministic boilerplate/paywall cleaner; saves ~85% input tokens)")
        return

    import hashlib
    import time

    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not api_key:
        print("[info] GEMINI_API_KEY not set — skipping Gemini brief verification (deterministic guard active)")
        return

    now_ts = int(time.time())
    qc_cache = _load_qc_cache(now_ts)
    prev_map = prev_stories_by_id or {}
    pending_items: list[tuple[dict[str, Any], list[dict[str, Any]], str]] = []
    skipped_cached = 0
    dropped_paras = 0
    affected_stories = 0

    for s in stories:
        paras = s.get("resume") or []
        if not paras:
            continue
        qc_key = hashlib.sha256("\n".join(paras).encode("utf-8")).hexdigest()[:20]
        cached_entry = qc_cache.get(qc_key)
        if cached_entry is not None:
            bad_indices = {int(i) for i in (cached_entry.get("dropIndices") or []) if isinstance(i, int)}
            removed = _apply_qc_drops(s, bad_indices, all_paragraphs_by_story)
            if removed > 0:
                dropped_paras += removed
                affected_stories += 1
            skipped_cached += 1
            continue

        prev_paras = set((prev_map.get(s["id"]) or {}).get("resume") or [])
        unverified = [
            {"i": idx, "text": para[:220]}
            for idx, para in enumerate(paras)
            if para not in prev_paras
        ]
        if not unverified:
            qc_cache[qc_key] = {"ts": now_ts, "dropIndices": []}
            skipped_cached += 1
            continue
        pending_items.append((s, unverified, qc_key))

    if not pending_items:
        _save_qc_cache(qc_cache)
        if skipped_cached:
            print(f"[info] Gemini resume verification skipped {skipped_cached} cached stories (dropped {dropped_paras} cached junk paragraphs)")
        return

    try:
        from google import genai
        from google.genai import types
    except Exception as exc:
        print(f"[warn] google-genai unavailable, skipping brief verification: {exc}", file=sys.stderr)
        return

    client = genai.Client(api_key=api_key, http_options=types.HttpOptions(timeout=25_000))
    batch_size = 15
    checked = 0

    for start in range(0, len(pending_items), batch_size):
        batch = pending_items[start:start + batch_size]
        payload = [
            {
                "id": s["id"],
                "title": (s["title"] or "")[:120],
                "paragraphs": unverified,
            }
            for s, unverified, _ in batch
        ]
        prompt = (
            "Strict journalism QC gate. Return ONLY a JSON array of {\"id\": str, \"dropIndices\": int[]}.\n"
            "In each story, list indices `i` that are NOT genuine article prose "
            "(login/refresh prompts, paywall/subscription/bookmark pitches, cookie notices, "
            "newsletters, ads/promos, related links, author bio/copyright footers, HTML/nav junk, "
            "or text unrelated to `title`). Return `[]` if all are genuine. Never rewrite text.\n\n"
            f"Stories:\n{json.dumps(payload, ensure_ascii=False)}"
        )

        response_text = _call_gemini_json(
            client,
            types,
            prompt,
            temperature=0.0,
            max_output_tokens=1024,
            label=f"Gemini brief verification batch {start // batch_size + 1}",
        )
        if not response_text:
            continue

        try:
            results = json.loads(response_text)
        except Exception as exc:
            print(f"[warn] Gemini brief verification JSON parse failed: {exc}", file=sys.stderr)
            continue

        if not isinstance(results, list):
            continue

        drops_by_id: dict[str, set[int]] = {}
        for item in results:
            if not isinstance(item, dict):
                continue
            sid = item.get("id")
            raw_indices = item.get("dropIndices") or []
            if isinstance(sid, str) and isinstance(raw_indices, list):
                drops_by_id[sid] = {int(i) for i in raw_indices if isinstance(i, int)}

        for s, _, qc_key in batch:
            checked += 1
            bad_indices = drops_by_id.get(s["id"], set())
            qc_cache[qc_key] = {"ts": now_ts, "dropIndices": sorted(bad_indices)}
            removed_count = _apply_qc_drops(s, bad_indices, all_paragraphs_by_story)
            if removed_count > 0:
                dropped_paras += removed_count
                affected_stories += 1

    _save_qc_cache(qc_cache)
    print(
        f"[info] Gemini resume verification checked {checked} stories (skipped {skipped_cached} cached), "
        f"dropped {dropped_paras} junk paragraphs across {affected_stories} stories"
    )


def _qc_cache_path() -> Path:
    return Path(__file__).resolve().parent / "gemini_qc_cache.json"


def _load_qc_cache(now_ts: int) -> dict[str, dict[str, Any]]:
    path = _qc_cache_path()
    if not path.exists():
        return {}
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(raw, dict):
            return {}
        cutoff = now_ts - 72 * 3600
        return {
            k: v for k, v in raw.items()
            if isinstance(v, dict) and isinstance(v.get("ts"), (int, float)) and v["ts"] >= cutoff
        }
    except Exception:
        return {}


def _save_qc_cache(cache: dict[str, dict[str, Any]]) -> None:
    try:
        _qc_cache_path().write_text(json.dumps(cache, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    except Exception as exc:
        print(f"[warn] Could not save gemini_qc_cache.json: {exc}", file=sys.stderr)


def _apply_qc_drops(
    s: dict[str, Any],
    bad_indices: set[int],
    all_paragraphs_by_story: dict[str, list[str]] | None,
) -> int:
    orig = s.get("resume") or []
    if not bad_indices:
        return 0
    dropped_texts = {orig[i] for i in bad_indices if 0 <= i < len(orig)}
    cleaned = [p for idx, p in enumerate(orig) if idx not in bad_indices]
    removed_count = len(orig) - len(cleaned)
    if removed_count <= 0:
        return 0
    if all_paragraphs_by_story is not None and s["id"] in all_paragraphs_by_story:
        all_paragraphs_by_story[s["id"]] = [
            p for p in all_paragraphs_by_story[s["id"]] if p not in dropped_texts
        ]
    if cleaned:
        s["resume"] = cleaned
        if len(cleaned) < 2 or sum(len(p) for p in cleaned) < 220:
            s["briefIsFullText"] = False
    else:
        fallback = (s.get("summary") or "").strip()
        if fallback and not has_paywall_cue(fallback) and not _BOILERPLATE_RE.search(fallback):
            s["resume"] = [fallback]
        else:
            s["resume"] = []
        s["briefIsFullText"] = False
    s["estimatedReadMinutes"] = _compute_estimated_read_minutes(s)
    return removed_count


def _enrich_cache_path() -> Path:
    return Path(__file__).resolve().parent / "gemini_enrich_cache.json"


def _load_enrich_cache(now_ts: int) -> dict[str, dict[str, Any]]:
    path = _enrich_cache_path()
    if not path.exists():
        return {}
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(raw, dict):
            return {}
        cutoff = now_ts - 72 * 3600
        return {
            k: v for k, v in raw.items()
            if isinstance(v, dict) and isinstance(v.get("ts"), (int, float)) and v["ts"] >= cutoff
        }
    except Exception:
        return {}


def _save_enrich_cache(cache: dict[str, dict[str, Any]]) -> None:
    try:
        _enrich_cache_path().write_text(
            json.dumps(cache, ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8",
        )
    except Exception as exc:
        print(f"[warn] Could not save gemini_enrich_cache.json: {exc}", file=sys.stderr)


def _story_lead_url(story: dict[str, Any]) -> str:
    direct_lead = str(story.get("leadUrl") or "").strip()
    if direct_lead:
        return normalize_url(direct_lead)
    articles = story.get("articles") or []
    lead_name = (story.get("leadSource") or {}).get("name")
    lead_art = next((a for a in articles if (a.get("source") or {}).get("name") == lead_name), None)
    if lead_art is None and articles:
        lead_art = articles[0]
    raw = str((lead_art or {}).get("url") or "").strip()
    return normalize_url(raw) if raw else ""


def _story_non_gnews_urls(story: dict[str, Any]) -> list[str]:
    urls: list[str] = []
    seen: set[str] = set()
    for a in story.get("articles") or []:
        u = str(a.get("url") or "").strip()
        if not u or "news.google.com" in u.lower():
            continue
        nu = normalize_url(u)
        if nu and nu not in seen:
            seen.add(nu)
            urls.append(nu)
    return urls


def _populated_bias_buckets(story: dict[str, Any]) -> tuple[bool, bool, bool]:
    bd = story.get("biasBreakdown") or {}
    return (
        bool((bd.get("leftShare", 0) or 0) > 0),
        bool((bd.get("centerShare", 0) or 0) > 0),
        bool((bd.get("rightShare", 0) or 0) > 0),
    )


def _enrich_cache_key(story: dict[str, Any]) -> str:
    non_gnews = sorted(_story_non_gnews_urls(story))
    lead_url = _story_lead_url(story)
    if lead_url and "news.google.com" not in lead_url.lower():
        return lead_url
    if non_gnews:
        return non_gnews[0]
    return lead_url or str(story["id"])


_EN_CHECK_RE = re.compile(
    r"\b(?:the|announces|announced|government|says|said|after|with|from|over|amid|new|their|this|are|is|for|to|of|in|on)\b",
    re.IGNORECASE,
)
_FR_CHECK_RE = re.compile(
    r"\b(?:le|la|les|des|un|une|dans|pour|sur|avec|est|sont|par|au|aux|qui|que|contre|selon)\b|[ldqu]['’]",
    re.IGNORECASE,
)


def _looks_english_for_fr_story(text: str) -> bool:
    if not text or len(text.strip()) < 12:
        return False
    en_hits = len(_EN_CHECK_RE.findall(text))
    fr_hits = len(_FR_CHECK_RE.findall(text))
    return (en_hits >= 2 and fr_hits == 0) or (en_hits >= 3 and en_hits > fr_hits)


_KNOWN_OUTLETS_CACHE: set[str] | None = None


def _collect_known_outlet_names(stories: list[dict[str, Any]] | None = None) -> set[str]:
    global _KNOWN_OUTLETS_CACHE
    names: set[str] = set(_KNOWN_OUTLETS_CACHE or ())
    if _KNOWN_OUTLETS_CACHE is None:
        src_path = Path(__file__).resolve().parent / "sources.json"
        if src_path.exists():
            try:
                for src in json.loads(src_path.read_text(encoding="utf-8")):
                    n = str((src or {}).get("name") or "").strip()
                    if len(n) >= 6:
                        names.add(n)
            except Exception:
                pass
        _KNOWN_OUTLETS_CACHE = set(names)
    for s in stories or []:
        for a in s.get("articles") or []:
            n = str((a.get("source") or {}).get("name") or "").strip()
            if len(n) >= 6:
                names.add(n)
    return names


def _vc_cites_absent_outlet(
    story: dict[str, Any],
    vc: dict[str, Any] | None,
    known_outlets: set[str],
) -> list[str]:
    if not isinstance(vc, dict) or not known_outlets:
        return []
    present = {
        str((a.get("source") or {}).get("name") or "").strip()
        for a in (story.get("articles") or [])
    }
    vc_text = " ".join(
        str(vc.get(k) or "")
        for k in ("keyDifference", "leftVision", "centerVision", "rightVision")
    )
    if not vc_text.strip():
        return []
    absent: list[str] = []
    for o in known_outlets:
        if len(o) >= 6 and o not in present and re.search(r"\b" + re.escape(o) + r"\b", vc_text):
            absent.append(o)
    return absent


def _sanitize_phantom_outlet_mentions(story: dict[str, Any], known_outlets: set[str]) -> None:
    vc = story.get("visionComparison")
    if not isinstance(vc, dict) or not known_outlets:
        return
    present = {
        str((a.get("source") or {}).get("name") or "").strip()
        for a in (story.get("articles") or [])
    }
    articles = story.get("articles") or []
    region = story.get("region", "global")

    def _has_phantom(txt: str | None) -> bool:
        if not txt:
            return False
        return any(
            len(o) >= 6 and o not in present and re.search(r"\b" + re.escape(o) + r"\b", txt)
            for o in known_outlets
        )

    for b_key, b_name in (("leftVision", "left"), ("centerVision", "center"), ("rightVision", "right")):
        if _has_phantom(vc.get(b_key)):
            b_arts = [a for a in articles if bias_bucket(((a.get("source") or {}).get("bias") or "center")) == b_name]
            vc[b_key] = _summarize_bucket_articles(b_arts, region)

    if _has_phantom(vc.get("keyDifference")):
        distinct_arts: list[dict[str, Any]] = []
        seen_o: set[str] = set()
        for a in articles:
            oname = str((a.get("source") or {}).get("name") or "").strip()
            if oname and oname not in seen_o:
                seen_o.add(oname)
                distinct_arts.append(a)
        if len(distinct_arts) >= 2:
            a1, a2 = distinct_arts[0], distinct_arts[1]
            if region == "fr":
                vc["keyDifference"] = (
                    f"{a1['source']['name']} met l’accent sur « {a1['title']} », "
                    f"tandis que {a2['source']['name']} aborde le sujet sous l’angle « {a2['title']} »."
                )
            else:
                vc["keyDifference"] = (
                    f"{a1['source']['name']} leads with “{a1['title']}”, "
                    f"whereas {a2['source']['name']} frames the story around “{a2['title']}”."
                )
        else:
            vc["keyDifference"] = str(story.get("summary") or story.get("title") or "").strip()


def _reconcile_story_bias_and_vision(story: dict[str, Any], known_outlets: set[str] | None = None) -> None:
    """Single source of truth: recompute biasBreakdown from story['articles'] and null out empty vision buckets."""
    articles = story.get("articles") or []
    if articles:
        left_count = 0
        center_count = 0
        right_count = 0
        for art in articles:
            b = bias_bucket(((art.get("source") or {}).get("bias") or "center"))
            if b == "left":
                left_count += 1
            elif b == "right":
                right_count += 1
            else:
                center_count += 1
        total = len(articles)
        left_share = round(left_count / total, 4) if total else 0.0
        center_share = round(center_count / total, 4) if total else 0.0
        right_share = round(right_count / total, 4) if total else 0.0
        is_blindspot = False
        blindspot_label: str | None = None
        if total >= 4:
            if left_share == 0.0 and right_share >= 0.5:
                is_blindspot = True
                blindspot_label = "Low Left Coverage"
            elif right_share == 0.0 and left_share >= 0.5:
                is_blindspot = True
                blindspot_label = "Low Right Coverage"
        story["biasBreakdown"] = {
            "leftCount": left_count,
            "centerCount": center_count,
            "rightCount": right_count,
            "leftShare": left_share,
            "centerShare": center_share,
            "rightShare": right_share,
            "totalSources": total,
            "isBlindspot": is_blindspot,
            "blindspotLabel": blindspot_label,
        }
    else:
        bd = story.get("biasBreakdown") or {}
        left_count = int(bd.get("leftCount", 0) or 0)
        center_count = int(bd.get("centerCount", 0) or 0)
        right_count = int(bd.get("rightCount", 0) or 0)

    vc = story.get("visionComparison")
    if isinstance(vc, dict):
        valid_biases = {"left", "lean_left", "center", "lean_right", "right"}
        lead_bias = ((story.get("leadSource") or {}).get("bias") or "center")
        if vc.get("placedBias") not in valid_biases:
            vc["placedBias"] = lead_bias if lead_bias in valid_biases else "center"
        if left_count == 0:
            vc["leftVision"] = None
        if center_count == 0:
            vc["centerVision"] = None
        if right_count == 0:
            vc["rightVision"] = None
        if known_outlets:
            _sanitize_phantom_outlet_mentions(story, known_outlets)


def _story_outlet_names(story: dict[str, Any]) -> list[str]:
    return sorted({
        str((a.get("source") or {}).get("name") or "").strip()
        for a in (story.get("articles") or [])
        if str((a.get("source") or {}).get("name") or "").strip()
    })


def _meaningful_title_tokens(text: str) -> set[str]:
    tokens = re.findall(r"[a-zA-ZÀ-ÿ0-9]{4,}", (text or "").lower())
    stop = FR_STOP_WORDS | EN_STOP_WORDS
    return {t for t in tokens if t not in stop}


def _can_reuse_enrichment(
    story: dict[str, Any],
    cand_id: str,
    cand_lead_url: str,
    cand_urls: set[str],
    cand_buckets: tuple[bool, bool, bool],
    cand_vc: dict[str, Any] | None,
    cand_title: str = "",
    cand_outlets: list[str] | None = None,
    known_outlets: set[str] | None = None,
) -> bool:
    if not isinstance(cand_vc, dict) or cand_vc.get("isAIGenerated") is not True:
        return False
    if story.get("region") == "fr" and _looks_english_for_fr_story(cand_title):
        return False
    curr_urls = set(_story_non_gnews_urls(story))
    if story["id"] != cand_id and not (curr_urls & cand_urls):
        return False
    # Strict bucket parity: never reuse a cached visionComparison when populated Left/Center/Right buckets differ
    if _populated_bias_buckets(story) != cand_buckets:
        return False
    # Outlet compatibility check when cached entry records outlets
    if cand_outlets:
        curr_outlets = set(_story_outlet_names(story))
        prev_outlets = {str(o).strip() for o in cand_outlets if str(o).strip()}
        if curr_outlets and prev_outlets:
            overlap_outlets = curr_outlets & prev_outlets
            if not overlap_outlets:
                return False
            min_len = min(len(curr_outlets), len(prev_outlets))
            if min_len >= 2 and len(overlap_outlets) * 2 < min_len:
                return False
    # Topic sanity check to prevent cross-topic cache collisions (e.g. URL/ID collision)
    if cand_title:
        cand_tokens = _meaningful_title_tokens(cand_title)
        raw_titles = " ".join(
            [str(story.get("title") or "")]
            + [str(a.get("title") or "") for a in (story.get("articles") or [])]
        )
        curr_tokens = _meaningful_title_tokens(raw_titles)
        if len(cand_tokens) >= 2 and len(curr_tokens) >= 2 and not (cand_tokens & curr_tokens):
            return False
    # Never reuse cached visionComparison if it cites outlets that are no longer in this cluster
    if known_outlets and _vc_cites_absent_outlet(story, cand_vc, known_outlets):
        return False
    return True


def _apply_cached_enrichment(
    story: dict[str, Any],
    cached: dict[str, Any],
    known_outlets: set[str] | None = None,
) -> None:
    if cached.get("title"):
        story["title"] = cached["title"]
    if cached.get("summary"):
        story["summary"] = cached["summary"]
    cached_cat = str(cached.get("category") or "").strip().lower()
    if cached_cat in ("france", "world", "business", "tech"):
        story["category"] = cached_cat
    story["category"] = refine_story_category(story)
    raw_tldr = cached.get("tldr")
    if isinstance(raw_tldr, list):
        cleaned_tldr = [str(x).strip() for x in raw_tldr if str(x).strip()]
        if cleaned_tldr:
            story["tldr"] = cleaned_tldr
    if not story.get("tldr"):
        fallback_tldr = [
            truncate_summary(p, 140)
            for p in (story.get("resume") or [])[:2]
            if isinstance(p, str) and p.strip()
        ]
        if fallback_tldr:
            story["tldr"] = fallback_tldr
    story["visionComparison"] = dict(cached["visionComparison"]) if isinstance(cached.get("visionComparison"), dict) else cached.get("visionComparison")
    _reconcile_story_bias_and_vision(story, known_outlets=known_outlets)


def _select_representative_articles(articles: list[dict[str, Any]], max_articles: int = 5) -> list[dict[str, Any]]:
    if len(articles) <= max_articles:
        return articles
    by_bucket: dict[str, list[dict[str, Any]]] = {"left": [], "center": [], "right": []}
    for art in articles:
        bucket = bias_bucket((art.get("source") or {}).get("bias", "center"))
        by_bucket[bucket].append(art)
    for bucket in by_bucket:
        by_bucket[bucket].sort(
            key=lambda a: (
                0 if "news.google.com" not in str(a.get("url") or "") else 1,
                0 if (a.get("summary") or "").strip() else 1,
            )
        )
    selected: list[dict[str, Any]] = []
    seen_ids: set[int] = set()
    while len(selected) < max_articles:
        added_in_round = False
        for bucket in ("left", "center", "right"):
            while by_bucket[bucket]:
                cand = by_bucket[bucket].pop(0)
                if id(cand) not in seen_ids:
                    selected.append(cand)
                    seen_ids.add(id(cand))
                    added_in_round = True
                    break
            if len(selected) >= max_articles:
                break
        if not added_in_round:
            break
    return selected


def _batch_state_path() -> Path:
    return Path(__file__).resolve().parent / "gemini_batch_state.json"


def _load_batch_state() -> dict[str, Any]:
    path = _batch_state_path()
    if not path.exists():
        return {}
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
        return raw if isinstance(raw, dict) else {}
    except Exception:
        return {}


def _save_batch_state(state: dict[str, Any]) -> None:
    try:
        _batch_state_path().write_text(json.dumps(state, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    except Exception as exc:
        print(f"[warn] Could not save gemini_batch_state.json: {exc}", file=sys.stderr)


def _build_enrichment_prompt(batch: list[dict[str, Any]], lang: str = "en", wrap_object: bool = False) -> str:
    payload = []
    for s in batch:
        rep_articles = _select_representative_articles(s.get("articles") or [], max_articles=6)
        excerpts = s.get("_articleExcerpts") or {}
        compact_articles = []
        for a in rep_articles:
            art_obj: dict[str, Any] = {
                "outlet": a["source"]["name"],
                "bias": a["source"]["bias"],
                "title": (a.get("title") or "")[:140],
            }
            art_excerpt = (excerpts.get(a.get("id")) or a.get("summary") or "").strip()[:240]
            if art_excerpt:
                art_obj["excerpt"] = art_excerpt
            compact_articles.append(art_obj)
        payload.append(
            {
                "id": s["id"],
                "leadOutlet": s["leadSource"]["name"],
                "leadBrief": (" ".join((s.get("resume") or [s["summary"]])[:2]))[:220],
                "articles": compact_articles,
            }
        )

    lang_rule = (
        "LANGUE OBLIGATOIRE : Écris TOUS les champs (neutralTitle, neutralOverview, tldr, "
        "placementReason, keyDifference, leftVision, centerVision, rightVision) EXCLUSIVEMENT en FRANÇAIS "
        "naturel, journalistique et précis (style Le Monde / Courrier international). Ne traduis JAMAIS en anglais."
        if lang == "fr"
        else "MANDATORY LANGUAGE: Write ALL fields strictly in crisp, natural journalistic ENGLISH (FT / Economist register)."
    )
    format_rule = (
        'Return ONLY a JSON object {"items": [...]} matching the schema below for each cluster.'
        if wrap_object
        else "Return ONLY a JSON array matching the schema below for each cluster."
    )
    return (
        f"{lang_rule}\n"
        "Senior human news editor. Base analysis STRICTLY on provided articles and excerpts—never invent generic ideology "
        "and never use AI clichés ('delves into', 'underscores', 'amidst', 'highlights', 'Dans un contexte de', 'met en lumière', 'souligne l’importance'). "
        "Name concrete outlets, numbers, angles, or omissions.\n"
        f"{format_rule}\n"
        "- id: exact cluster id\n"
        "- neutralTitle: factual newspaper headline (max 14 words, no clickbait)\n"
        "- neutralOverview: 2 crisp sentences stating the shared factual core confirmed across outlets\n"
        "- category: one of france|world|business|tech ('france' ONLY for French domestic politics/society/justice/public policy; NEVER use 'france' for US/UK/foreign domestic politics or international events — use 'world'; 'business' for economy/markets/central banks, 'tech' for AI/space/software)\n"
        "- tldr: array of max 2 short chapô sentences (<=18 words each, no bullet prefixes)\n"
        "- visionComparison: {placedBias: left|lean_left|center|lean_right|right for lead article, "
        "placementReason: 1 crisp sentence citing specific tone/framing/vocab from lead article, "
        "keyDifference: 2 concrete sentences naming specific outlets in this cluster and contrasting what each emphasizes or omits, "
        "leftVision: 1-2 grounded sentences citing ONLY Left/Lean-Left outlets present in `articles` (MUST be null if no Left/Lean-Left article is in `articles`), "
        "centerVision: 1-2 grounded sentences citing ONLY Center outlets present in `articles` (MUST be null if no Center article is in `articles`), "
        "rightVision: 1-2 grounded sentences citing ONLY Right/Lean-Right outlets present in `articles` (MUST be null if no Right/Lean-Right article is in `articles`). NEVER cite an outlet absent from `articles`.}\n\n"
        f"Clusters:\n{json.dumps(payload, ensure_ascii=False, separators=(',', ':'))}\n\n{lang_rule}"
    )


def _extract_json_items(raw_text: str) -> list[dict[str, Any]] | None:
    if not raw_text:
        return None
    txt = raw_text.strip()
    if txt.startswith("```"):
        txt = re.sub(r"^```(?:json)?\s*|\s*```$", "", txt, flags=re.I | re.S).strip()
    try:
        parsed = json.loads(txt)
    except Exception:
        return None
    if isinstance(parsed, list):
        return [x for x in parsed if isinstance(x, dict)]
    if isinstance(parsed, dict):
        for key in ("items", "stories", "clusters", "results", "data"):
            val = parsed.get(key)
            if isinstance(val, list):
                return [x for x in val if isinstance(x, dict)]
    return None


_DISCOVERED_GROQ_MODELS: list[str] | None = None


def _discover_groq_models(groq_key: str) -> list[str]:
    """Query Groq /v1/models once per run so deprecated model IDs never 404."""
    global _DISCOVERED_GROQ_MODELS
    if _DISCOVERED_GROQ_MODELS is not None:
        return list(_DISCOVERED_GROQ_MODELS)
    if not groq_key:
        _DISCOVERED_GROQ_MODELS = list(GROQ_FREE_MODELS)
        return list(_DISCOVERED_GROQ_MODELS)
    try:
        import httpx
        with httpx.Client(timeout=10.0) as hclient:
            resp = hclient.get(
                "https://api.groq.com/openai/v1/models",
                headers={"Authorization": f"Bearer {groq_key}", "Accept": "application/json"},
            )
        if resp.status_code == 200:
            raw_ids = [
                str(m.get("id") or "").strip()
                for m in (resp.json().get("data") or [])
                if isinstance(m, dict) and m.get("id")
            ]
            skip_tokens = ("whisper", "tts", "guard", "orpheus", "allam", "playai", "compound", "safeguard")
            chat_ids = [mid for mid in raw_ids if not any(tok in mid.lower() for tok in skip_tokens)]
            pref_order = ("llama-3.3", "llama-4", "qwen", "gpt-oss", "llama-3.1", "gemma", "mixtral")

            def _rank(mid: str) -> tuple[int, str]:
                low = mid.lower()
                for idx, pref in enumerate(pref_order):
                    if pref in low:
                        return (idx, low)
                return (len(pref_order), low)

            chat_ids.sort(key=_rank)
            if chat_ids:
                _DISCOVERED_GROQ_MODELS = chat_ids[:6]
                return list(_DISCOVERED_GROQ_MODELS)
    except Exception:
        pass
    _DISCOVERED_GROQ_MODELS = list(GROQ_FREE_MODELS)
    return list(_DISCOVERED_GROQ_MODELS)


GROQ_FREE_MODELS: tuple[str, ...] = (
    "llama-3.3-70b-versatile",
    "qwen/qwen3-32b",
    "llama-3.1-8b-instant",
)


def _call_openai_compat_json(
    endpoint: str,
    api_key: str,
    model_name: str,
    prompt: str,
    *,
    extra_headers: dict[str, str] | None = None,
    timeout: int = 40,
    max_tokens: int = 3000,
) -> tuple[list[dict[str, Any]] | dict[str, Any] | None, bool, str]:
    """Call an OpenAI-compatible JSON endpoint via httpx. Returns (parsed_json, should_disable_model, err_msg)."""
    import httpx

    headers = {
        "User-Agent": "openai-python/1.60.0",
        "Authorization": f"Bearer {api_key}",
        "Content-Type": "application/json",
        "Accept": "application/json",
    }
    if extra_headers:
        headers.update(extra_headers)

    last_err = ""
    for use_json_mode in (True, False):
        payload_dict: dict[str, Any] = {
            "model": model_name,
            "temperature": 0.2,
            "max_tokens": max_tokens,
            "messages": [
                {
                    "role": "system",
                    "content": "You are a senior newspaper editor. Respond strictly with valid JSON only (no prose).",
                },
                {"role": "user", "content": prompt},
            ],
        }
        if use_json_mode:
            payload_dict["response_format"] = {"type": "json_object"}
        try:
            with httpx.Client(timeout=float(timeout), follow_redirects=True) as hclient:
                resp = hclient.post(endpoint, headers=headers, json=payload_dict)
            ctype = str(resp.headers.get("content-type") or "").lower()
            raw = resp.text or ""
            if resp.status_code == 400 and use_json_mode:
                continue
            if resp.status_code != 200:
                snippet = raw.strip()[:120].replace("\n", " ")
                last_err = f"HTTP {resp.status_code}: {snippet}"
                break
            if not raw.lstrip().startswith(("{", "[")):
                snippet = raw.strip()[:80].replace("\n", " ")
                last_err = f"non-JSON ({resp.status_code}, {ctype}, {snippet!r})"
                break
            data = json.loads(raw)
            content = (((data.get("choices") or [{}])[0]).get("message") or {}).get("content") or ""
            txt = content.strip()
            if txt.startswith("```"):
                txt = re.sub(r"^```(?:json)?\s*|\s*```$", "", txt, flags=re.I | re.S).strip()
            parsed = json.loads(txt)
            return parsed, False, ""
        except Exception as exc:
            last_err = f"{type(exc).__name__}: {exc}"
            break

    trip = any(code in last_err for code in ("HTTP 401", "HTTP 402", "HTTP 403", "HTTP 404", "HTTP 429", "non-JSON"))
    return None, trip, last_err


def declutter_stories_with_free_ai(
    stories: list[dict[str, Any]],
    approved_urls: set[str] | None = None,
) -> None:
    """Use zero-cost free models to drop remaining clutter on newly seen candidates before trimming to 80."""
    if len(stories) <= 20:
        return
    free_gem_key = os.environ.get("GEMINI_FREE_API_KEY", "").strip()
    groq_key = os.environ.get("GROQ_API_KEY", "").strip()
    or_key = os.environ.get("OPENROUTER_API_KEY", "").strip()
    paid_gem_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not any((free_gem_key, groq_key, or_key, paid_gem_key)):
        return

    known = approved_urls or set()
    unseen_stories = [
        s for s in stories
        if not (set(_story_non_gnews_urls(s)) & known)
    ]
    if not unseen_stories:
        print("[info] Free AI declutter: all candidates already verified in cache (0 API calls).")
        return

    unseen_ids = {s["id"] for s in unseen_stories}
    already_kept = [
        {
            "r": s["region"],
            "s": s["biasBreakdown"]["totalSources"],
            "t": (s["title"] or "")[:100],
        }
        for s in stories
        if s["id"] not in unseen_ids
    ][:45]
    compact = [
        {
            "id": s["id"],
            "r": s["region"],
            "s": s["biasBreakdown"]["totalSources"],
            "fp": bool(s.get("isFrontPage")),
            "t": (s["title"] or "")[:115],
        }
        for s in unseen_stories
    ]
    prompt = (
        'Declutter a serious international & French newspaper feed (like Le Monde / FT / Economist).\n'
        'Return ONLY a JSON object {"dropIds": ["..."]} listing IDs from Candidates (NEVER from AlreadyKept) that are:\n'
        '1) Sports match scores/recaps/transfers (NFL, NBA, football, Ligue 1, tennis, F1, etc.)\n'
        '2) Celebrity/influencer gossip, TV/movie/album promos, horoscopes, quizzes, lotteries\n'
        '3) Trivial clickbait, lifestyle tips ("why rubbing eyes is bad"), animal oddities, or disguised shopping/price-comparison promos\n'
        '4) Redundant duplicate or secondary angle of ANY higher-source story in Candidates OR AlreadyKept in the SAME region (`r`) covering the same event, summit, or ceremony.\n'
        'Do NOT drop serious national/international front-page stories (fp=true) covering politics, justice, diplomacy, economy, or public controversy unless they are duplicates of a higher-source story on the exact same event, pure sports scores, or celebrity gossip.\n'
        'Keep all substantive politics, geopolitics, economy, business, tech, science, society, and major world events.\n\n'
        f'AlreadyKept (reference only, do not list):\n{json.dumps(already_kept, ensure_ascii=False, separators=(",", ":"))}\n\n'
        f'Candidates:\n{json.dumps(compact, ensure_ascii=False, separators=(",", ":"))}'
    )

    parsed: Any = None
    used_provider = ""

    # Tier 0: Unbilled Google AI Studio Free-Tier Key ($0.00)
    if free_gem_key:
        try:
            from google import genai
            from google.genai import types as g_types
            g_client = genai.Client(api_key=free_gem_key, http_options=g_types.HttpOptions(timeout=20_000))
            raw_txt = _call_gemini_json(
                g_client,
                g_types,
                prompt,
                temperature=0.0,
                max_output_tokens=600,
                label="AI feed declutter (gemini-free-tier)",
                is_free_tier=True,
            )
            if raw_txt:
                cand_obj = json.loads(raw_txt.strip())
                if isinstance(cand_obj, dict) and isinstance(cand_obj.get("dropIds"), list):
                    parsed = cand_obj
                    used_provider = "gemini-free-tier"
        except Exception as exc:
            print(f"[info] Free Gemini declutter skipped: {exc}")

    # Tier 1: Groq Free Tier ($0.00)
    if parsed is None and groq_key:
        custom_groq = os.environ.get("SIFT_GROQ_MODEL", "").strip()
        groq_models = list(dict.fromkeys(([custom_groq] if custom_groq else []) + list(GROQ_FREE_MODELS)))
        for g_mod in groq_models:
            res, trip, err = _call_openai_compat_json(
                "https://api.groq.com/openai/v1/chat/completions",
                groq_key,
                g_mod,
                prompt,
                timeout=30,
                max_tokens=700,
            )
            if isinstance(res, dict) and isinstance(res.get("dropIds"), list):
                parsed = res
                used_provider = g_mod
                GEMINI_USAGE["groq_calls"] += 1
                break
            if err:
                print(f"[info] Groq declutter ({g_mod}) skipped: {err}")
            if trip and ("HTTP 401" in err or "HTTP 403" in err):
                break

    # Tier 2: OpenRouter Free ($0.00)
    if parsed is None and or_key:
        or_model = os.environ.get("SIFT_OPENROUTER_MODEL", "openrouter/free").strip() or "openrouter/free"
        res, _, err = _call_openai_compat_json(
            "https://openrouter.ai/api/v1/chat/completions",
            or_key,
            or_model,
            prompt,
            extra_headers={"HTTP-Referer": "https://xeroxprv.github.io/Sift/", "X-Title": "Sift News"},
            timeout=30,
            max_tokens=700,
        )
        if isinstance(res, dict) and isinstance(res.get("dropIds"), list):
            parsed = res
            used_provider = or_model
            GEMINI_USAGE["openrouter_calls"] += 1
        elif err:
            print(f"[info] OpenRouter declutter skipped: {err}")

    # Tier 3: Paid Gemini Fallback (only when no free provider succeeded)
    if parsed is None and paid_gem_key:
        try:
            from google import genai
            from google.genai import types as g_types
            g_client = genai.Client(api_key=paid_gem_key, http_options=g_types.HttpOptions(timeout=20_000))
            raw_txt = _call_gemini_json(
                g_client,
                g_types,
                prompt,
                temperature=0.0,
                max_output_tokens=600,
                label="AI feed declutter (gemini-flash-lite)",
                is_free_tier=False,
            )
            if raw_txt:
                cand_obj = json.loads(raw_txt.strip())
                if isinstance(cand_obj, dict) and isinstance(cand_obj.get("dropIds"), list):
                    parsed = cand_obj
                    used_provider = "gemini-flash-lite"
        except Exception as exc:
            print(f"[warn] Gemini declutter skipped: {exc}", file=sys.stderr)

    if not isinstance(parsed, dict):
        return

    raw_drops = {str(x) for x in (parsed.get("dropIds") or []) if x}
    if not raw_drops:
        print(f"[info] Free AI declutter ({used_provider}): 0 stories flagged.")
        return

    # Safety floor: never drop below 64 total stories
    kept: list[dict[str, Any]] = []
    dropped = 0
    remaining_total = len(stories)
    for s in stories:
        if s["id"] in raw_drops and (len(kept) + (remaining_total - 1)) >= 64:
            dropped += 1
        else:
            kept.append(s)
        remaining_total -= 1

    stories[:] = kept
    print(f"[info] Free AI declutter ({used_provider}, $0): removed {dropped} low-value/duplicate clusters ({len(stories)} kept).")


def _collect_pending_batch_into_cache(
    client: Any,
    enrich_cache: dict[str, dict[str, Any]],
    now_ts: int,
) -> bool:
    """Poll any pending Gemini Batch API job; ingest completed items into enrich_cache.
    Returns True if a batch job is still actively running/pending.
    """
    bstate = _load_batch_state()
    job_name = bstate.get("jobName")
    if not isinstance(job_name, str) or not job_name:
        return False

    try:
        job = client.batches.get(name=job_name)
    except Exception as exc:
        print(f"[warn] Could not poll Gemini batch job {job_name}: {exc}", file=sys.stderr)
        # Clear stale jobs older than 24h so we don't stay stuck
        if now_ts - int(bstate.get("submittedAt") or 0) > 24 * 3600:
            _save_batch_state({})
            return False
        return True

    state_str = str(getattr(job, "state", "") or "").upper()
    if "PENDING" in state_str or "RUNNING" in state_str or "QUEUED" in state_str:
        print(f"[info] Gemini batch job {job_name} still in progress ({state_str}); will collect next run.")
        return True

    if "SUCCEEDED" not in state_str:
        print(f"[warn] Gemini batch job {job_name} ended with state {state_str}; clearing batch state.", file=sys.stderr)
        _save_batch_state({})
        return False

    story_meta: dict[str, dict[str, Any]] = bstate.get("storyMeta") or {}
    dest = getattr(job, "dest", None)
    responses = getattr(dest, "inlined_responses", None) or []
    valid_biases = {"left", "lean_left", "center", "lean_right", "right"}
    collected = 0
    for resp_wrap in responses:
        resp = getattr(resp_wrap, "response", None)
        if resp is None:
            continue
        usage = getattr(resp, "usage_metadata", None)
        if usage is not None:
            GEMINI_USAGE["calls"] += 1
            GEMINI_USAGE["batch_calls"] = GEMINI_USAGE.get("batch_calls", 0) + 1
            GEMINI_USAGE["prompt_tokens"] += int(getattr(usage, "prompt_token_count", 0) or 0)
            GEMINI_USAGE["candidates_tokens"] += int(getattr(usage, "candidates_token_count", 0) or 0)
            GEMINI_USAGE["thoughts_tokens"] += int(getattr(usage, "thoughts_token_count", 0) or 0)
            bmodel = str(bstate.get("model") or DEFAULT_GEMINI_MODEL)
            GEMINI_USAGE["last_model"] = bmodel
            if bmodel not in GEMINI_USAGE["models"]:
                GEMINI_USAGE["models"].append(bmodel)
        raw_text = getattr(resp, "text", None)
        if not raw_text:
            continue
        try:
            items = json.loads(raw_text)
        except Exception:
            continue
        if not isinstance(items, list):
            continue
        for item in items:
            if not isinstance(item, dict) or not item.get("id"):
                continue
            sid = str(item["id"])
            meta = story_meta.get(sid)
            vc = item.get("visionComparison")
            if not meta or not isinstance(vc, dict) or not vc.get("keyDifference"):
                continue
            placed = str(vc.get("placedBias") or meta.get("leadBias") or "center").strip()
            if placed not in valid_biases:
                placed = str(meta.get("leadBias") or "center")
            cleaned_tldr = [str(x).strip() for x in (item.get("tldr") or []) if str(x).strip()][:2]
            enrich_cache[meta["cacheKey"]] = {
                "ts": now_ts,
                "id": sid,
                "leadUrl": meta.get("leadUrl") or "",
                "urls": meta.get("urls") or [],
                "buckets": meta.get("buckets") or [False, True, False],
                "title": str(item.get("neutralTitle") or "").strip(),
                "summary": str(item.get("neutralOverview") or "").strip(),
                "tldr": cleaned_tldr,
                "visionComparison": {
                    "placedBias": placed,
                    "placementReason": str(vc.get("placementReason") or "").strip(),
                    "keyDifference": str(vc["keyDifference"]).strip(),
                    "leftVision": str(vc["leftVision"]).strip() if vc.get("leftVision") else None,
                    "centerVision": str(vc["centerVision"]).strip() if vc.get("centerVision") else None,
                    "rightVision": str(vc["rightVision"]).strip() if vc.get("rightVision") else None,
                    "isAIGenerated": True,
                },
            }
            collected += 1

    _save_enrich_cache(enrich_cache)
    _save_batch_state({})
    print(f"[info] Collected {collected} enriched stories from Gemini Batch API job {job_name} (50% batch pricing).")
    return False


def enrich_top_stories_with_gemini(
    stories: list[dict[str, Any]],
    prev_stories_by_id: dict[str, dict[str, Any]] | None = None,
) -> None:
    # Enrich 100% of stories in the feed so every story has a top chapô recap & real newsroom comparison.
    multi_source = list(stories[:MAX_OUTPUT_STORIES])
    if not multi_source:
        return

    now_ts = int(time.time())
    enrich_cache = _load_enrich_cache(now_ts)

    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    batch_still_running = False
    if api_key and _load_batch_state().get("jobName"):
        try:
            from google import genai
            from google.genai import types
            poll_client = genai.Client(api_key=api_key, http_options=types.HttpOptions(timeout=20_000))
            batch_still_running = _collect_pending_batch_into_cache(poll_client, enrich_cache, now_ts)
        except Exception as exc:
            print(f"[warn] Batch collection skipped: {exc}", file=sys.stderr)

    prev_map = prev_stories_by_id or {}
    prev_by_url: dict[str, list[dict[str, Any]]] = {}
    for ps in prev_map.values():
        if ((ps.get("visionComparison") or {}).get("isAIGenerated")) is True:
            for u in _story_non_gnews_urls(ps):
                prev_by_url.setdefault(u, []).append(ps)

    cache_by_id: dict[str, dict[str, Any]] = {}
    cache_by_url: dict[str, list[dict[str, Any]]] = {}
    for entry in sorted(enrich_cache.values(), key=lambda e: float(e.get("ts") or 0), reverse=True):
        eid = entry.get("id")
        if isinstance(eid, str) and eid and eid not in cache_by_id:
            cache_by_id[eid] = entry
        for u in entry.get("urls") or []:
            if isinstance(u, str) and u:
                cache_by_url.setdefault(u, []).append(entry)

    to_enrich: list[dict[str, Any]] = []
    known_outlets = _collect_known_outlet_names(multi_source)
    reused_prev = 0
    reused_cache = 0
    for story in multi_source:
        curr_urls = _story_non_gnews_urls(story)

        prev_candidates: list[dict[str, Any]] = []
        seen_prev_objs: set[int] = set()
        if story["id"] in prev_map:
            ps = prev_map[story["id"]]
            prev_candidates.append(ps)
            seen_prev_objs.add(id(ps))
        for u in curr_urls:
            for ps in prev_by_url.get(u, []):
                if id(ps) not in seen_prev_objs:
                    prev_candidates.append(ps)
                    seen_prev_objs.add(id(ps))

        reused = False
        for ps in prev_candidates:
            if _can_reuse_enrichment(
                story,
                str(ps.get("id") or ""),
                _story_lead_url(ps),
                set(_story_non_gnews_urls(ps)),
                _populated_bias_buckets(ps),
                ps.get("visionComparison"),
                str(ps.get("title") or ""),
                _story_outlet_names(ps),
                known_outlets=known_outlets,
            ):
                _apply_cached_enrichment(story, ps, known_outlets=known_outlets)
                enrich_cache[_enrich_cache_key(story)] = {
                    "ts": now_ts,
                    "id": story["id"],
                    "leadUrl": _story_lead_url(story),
                    "urls": curr_urls,
                    "buckets": list(_populated_bias_buckets(story)),
                    "outlets": _story_outlet_names(story),
                    "title": story["title"],
                    "summary": story["summary"],
                    "category": story.get("category", "world"),
                    "tldr": story.get("tldr") or [],
                    "visionComparison": story["visionComparison"],
                }
                reused_prev += 1
                reused = True
                break
        if reused:
            continue

        cache_candidates: list[dict[str, Any]] = []
        seen_cache_objs: set[int] = set()
        if story["id"] in cache_by_id:
            ce = cache_by_id[story["id"]]
            cache_candidates.append(ce)
            seen_cache_objs.add(id(ce))
        for u in curr_urls:
            for ce in cache_by_url.get(u, []):
                if id(ce) not in seen_cache_objs:
                    cache_candidates.append(ce)
                    seen_cache_objs.add(id(ce))

        for ce in cache_candidates:
            raw_buckets = ce.get("buckets") or [False, False, False]
            cand_buckets = (
                (bool(raw_buckets[0]), bool(raw_buckets[1]), bool(raw_buckets[2]))
                if isinstance(raw_buckets, list) and len(raw_buckets) == 3
                else (False, False, False)
            )
            if _can_reuse_enrichment(
                story,
                str(ce.get("id") or ""),
                str(ce.get("leadUrl") or ""),
                {str(u) for u in (ce.get("urls") or []) if u},
                cand_buckets,
                ce.get("visionComparison"),
                str(ce.get("title") or ""),
                ce.get("outlets") if isinstance(ce.get("outlets"), list) else None,
                known_outlets=known_outlets,
            ):
                _apply_cached_enrichment(story, ce, known_outlets=known_outlets)
                reused_cache += 1
                reused = True
                break
        if not reused:
            to_enrich.append(story)

    GEMINI_USAGE["cache_hits"] = reused_prev + reused_cache
    if not to_enrich:
        _save_enrich_cache(enrich_cache)
        print(
            f"[info] Story enrichment ({DEFAULT_GEMINI_MODEL}): enriched=0, "
            f"reused_prev={reused_prev}, reused_cache={reused_cache}, failed=0."
        )
        return

    utc_hour = datetime.now(timezone.utc).hour
    if os.environ.get("SIFT_FORCE_ENRICH") != "1" and utc_hour not in ENRICH_UTC_HOURS:
        if reused_prev or reused_cache:
            _save_enrich_cache(enrich_cache)
        print(
            f"[info] Story enrichment deferred outside UTC windows (now {utc_hour:02d}h): "
            f"reused_prev={reused_prev}, reused_cache={reused_cache}, deferred={len(to_enrich)}."
        )
        return

    groq_key = os.environ.get("GROQ_API_KEY", "").strip()
    groq_disabled = not groq_key
    custom_groq = os.environ.get("SIFT_GROQ_MODEL", "").strip()
    groq_pool: list[str] = list(dict.fromkeys(([custom_groq] if custom_groq else []) + _discover_groq_models(groq_key))) if groq_key else []
    groq_dead: set[str] = set()

    or_key = os.environ.get("OPENROUTER_API_KEY", "").strip()
    or_disabled = not or_key
    or_model = os.environ.get("SIFT_OPENROUTER_MODEL", "openrouter/free").strip() or "openrouter/free"

    free_gem_key = os.environ.get("GEMINI_FREE_API_KEY", "").strip()
    free_gemini_client = None
    gemini_client = None
    gemini_types = None
    if free_gem_key or api_key:
        try:
            from google import genai
            from google.genai import types as g_types
            gemini_types = g_types
            if free_gem_key:
                free_gemini_client = genai.Client(api_key=free_gem_key, http_options=g_types.HttpOptions(timeout=45_000))
            if api_key:
                gemini_client = genai.Client(api_key=api_key, http_options=g_types.HttpOptions(timeout=35_000))
        except Exception as exc:
            print(f"[warn] google-genai unavailable: {exc}", file=sys.stderr)

    if free_gemini_client is None and groq_disabled and or_disabled and gemini_client is None:
        if reused_prev or reused_cache:
            _save_enrich_cache(enrich_cache)
        print(
            f"[info] No AI provider credentials available — skipping enrichment "
            f"(enriched=0, reused_prev={reused_prev}, reused_cache={reused_cache})."
        )
        return

    # Strict FR / EN batch separation in 6-story chunks to minimize repeated system-prompt tokens
    batch_sz = 6
    fr_targets = [s for s in to_enrich if s.get("region") == "fr"]
    en_targets = [s for s in to_enrich if s.get("region") != "fr"]
    lang_batches: list[tuple[str, list[dict[str, Any]]]] = []
    for start in range(0, len(fr_targets), batch_sz):
        lang_batches.append(("fr", fr_targets[start:start + batch_sz]))
    for start in range(0, len(en_targets), batch_sz):
        lang_batches.append(("en", en_targets[start:start + batch_sz]))

    enriched = 0
    failed = 0
    batch_models: list[str] = []
    valid_biases = {"left", "lean_left", "center", "lean_right", "right"}
    free_gem_consec_fails = 0

    for batch_idx, (lang, batch) in enumerate(lang_batches, start=1):
        items: list[dict[str, Any]] | None = None

        # Tier 0: Unbilled Google AI Studio Free-Tier Key ($0.00/mo, paced at 15 RPM)
        if items is None and free_gemini_client is not None and gemini_types is not None:
            if batch_idx > 1:
                time.sleep(4.2)
            prompt_arr = _build_enrichment_prompt(batch, lang=lang, wrap_object=False)
            response_text = _call_gemini_json(
                free_gemini_client,
                gemini_types,
                prompt_arr,
                temperature=0.2,
                max_output_tokens=4096,
                label=f"Gemini Free-Tier {lang.upper()} batch {batch_idx}",
                response_schema=ENRICH_RESPONSE_SCHEMA,
                is_free_tier=True,
            )
            if response_text:
                items = _extract_json_items(response_text)
                free_gem_consec_fails = 0
                if "gemini-free-tier" not in batch_models:
                    batch_models.append("gemini-free-tier")
            else:
                free_gem_consec_fails += 1
                if free_gem_consec_fails >= 2:
                    free_gemini_client = None

        # Tier 1: Groq Free Tier ($0.00, fast open-weight models)
        if items is None and not groq_disabled:
            avail_groq = [m for m in groq_pool if m not in groq_dead]
            if not avail_groq:
                groq_disabled = True
            else:
                if batch_idx > 1:
                    time.sleep(2.5)
                prompt_obj = _build_enrichment_prompt(batch, lang=lang, wrap_object=True)
                for cand_groq in avail_groq:
                    raw_res, trip_model, err_msg = _call_openai_compat_json(
                        "https://api.groq.com/openai/v1/chat/completions",
                        groq_key,
                        cand_groq,
                        prompt_obj,
                        timeout=35,
                        max_tokens=3000,
                    )
                    parsed_items = (
                        [x for x in raw_res if isinstance(x, dict)]
                        if isinstance(raw_res, list)
                        else _extract_json_items(json.dumps(raw_res, ensure_ascii=False)) if isinstance(raw_res, dict) else None
                    )
                    if parsed_items:
                        items = parsed_items
                        GEMINI_USAGE["groq_calls"] += 1
                        if cand_groq not in batch_models:
                            batch_models.append(cand_groq)
                        break
                    if trip_model:
                        groq_dead.add(cand_groq)
                        print(f"[info] Groq {cand_groq} skipped ({err_msg}).")
                        if "HTTP 401" in err_msg or "HTTP 403" in err_msg:
                            groq_disabled = True
                            break

        # Tier 2: OpenRouter Free ($0.00)
        if items is None and not or_disabled:
            prompt_obj = _build_enrichment_prompt(batch, lang=lang, wrap_object=True)
            raw_res, trip, err_msg = _call_openai_compat_json(
                "https://openrouter.ai/api/v1/chat/completions",
                or_key,
                or_model,
                prompt_obj,
                extra_headers={"HTTP-Referer": "https://xeroxprv.github.io/Sift/", "X-Title": "Sift News"},
                timeout=35,
                max_tokens=3000,
            )
            parsed_items = (
                [x for x in raw_res if isinstance(x, dict)]
                if isinstance(raw_res, list)
                else _extract_json_items(json.dumps(raw_res, ensure_ascii=False)) if isinstance(raw_res, dict) else None
            )
            if parsed_items:
                items = parsed_items
                GEMINI_USAGE["openrouter_calls"] += 1
                if or_model not in batch_models:
                    batch_models.append(or_model)
            elif trip:
                or_disabled = True
                print(f"[info] OpenRouter unavailable ({err_msg}); falling back to Gemini.")

        # Tier 3: Paid Gemini Fallback (only when no free provider succeeded)
        if items is None and gemini_client is not None and gemini_types is not None:
            prompt_arr = _build_enrichment_prompt(batch, lang=lang, wrap_object=False)
            response_text = _call_gemini_json(
                gemini_client,
                gemini_types,
                prompt_arr,
                temperature=0.2,
                max_output_tokens=4096,
                label=f"Gemini {lang.upper()} enrichment batch {batch_idx}",
                response_schema=ENRICH_RESPONSE_SCHEMA,
                is_free_tier=False,
            )
            used_model = GEMINI_USAGE.get("last_model")
            if response_text is not None and isinstance(used_model, str) and used_model and used_model not in batch_models:
                batch_models.append(used_model)
            if response_text:
                items = _extract_json_items(response_text)

        if not items:
            failed += len(batch)
            continue

        by_id = {str(item["id"]): item for item in items if isinstance(item, dict) and item.get("id")}
        for story in batch:
            item = by_id.get(story["id"])
            if not item:
                failed += 1
                continue
            cand_title = str(item.get("neutralTitle") or "").strip()
            cand_overview = str(item.get("neutralOverview") or "").strip()
            if story.get("region") == "fr" and (
                _looks_english_for_fr_story(cand_title) or _looks_english_for_fr_story(cand_overview)
            ):
                failed += 1
                continue
            if cand_title:
                story["title"] = cand_title
            if cand_overview:
                story["summary"] = cand_overview
            cand_cat = str(item.get("category") or "").strip().lower()
            if cand_cat in ("france", "world", "business", "tech"):
                story["category"] = cand_cat
            story["category"] = refine_story_category(story)
            raw_tldr = item.get("tldr")
            if isinstance(raw_tldr, list):
                cleaned_tldr = [str(x).strip() for x in raw_tldr if str(x).strip()][:2]
                if cleaned_tldr:
                    story["tldr"] = cleaned_tldr
            # Keep story["resume"] 100% real verbatim journalist sentences (never overwrite with AI text).
            vc = item.get("visionComparison")
            if isinstance(vc, dict) and vc.get("keyDifference"):
                placed = str(vc.get("placedBias") or story["leadSource"]["bias"]).strip()
                if placed not in valid_biases:
                    placed = story["leadSource"]["bias"]
                story["visionComparison"] = {
                    "placedBias": placed,
                    "placementReason": str(vc.get("placementReason") or "").strip() or explain_article_placement(
                        story["title"], story["summary"], story.get("resume") or [],
                        story["leadSource"]["name"], story["leadSource"]["bias"], placed, story.get("region", "en")
                    ),
                    "keyDifference": str(vc["keyDifference"]).strip(),
                    "leftVision": str(vc["leftVision"]).strip() if vc.get("leftVision") else None,
                    "centerVision": str(vc["centerVision"]).strip() if vc.get("centerVision") else None,
                    "rightVision": str(vc["rightVision"]).strip() if vc.get("rightVision") else None,
                    "isAIGenerated": True,
                }
                _reconcile_story_bias_and_vision(story, known_outlets=known_outlets)
                enrich_cache[_enrich_cache_key(story)] = {
                    "ts": now_ts,
                    "id": story["id"],
                    "leadUrl": _story_lead_url(story),
                    "urls": _story_non_gnews_urls(story),
                    "buckets": list(_populated_bias_buckets(story)),
                    "outlets": _story_outlet_names(story),
                    "title": story["title"],
                    "summary": story["summary"],
                    "category": story.get("category", "world"),
                    "tldr": story.get("tldr") or [],
                    "visionComparison": story["visionComparison"],
                }
                enriched += 1
            else:
                failed += 1

    GEMINI_USAGE["enriched_total"] = enriched
    _save_enrich_cache(enrich_cache)
    models_label = ", ".join(batch_models) if batch_models else DEFAULT_GEMINI_MODEL
    print(
        f"[info] Story enrichment ({models_label}): enriched={enriched}, "
        f"reused_prev={reused_prev}, reused_cache={reused_cache}, failed={failed}."
    )


_INLINE_PROMO_CTA_RE = re.compile(
    r"\b(?:download .{0,30} podcast|listen to .{0,30} podcast|écoutez notre podcast|"
    r"retrouvez notre (?:podcast|émission)|suivez notre direct|téléchargez l['’]application|"
    r"inscrivez-vous à la newsletter|sign up for .{0,25} newsletter|click here to|cliquez ici pour|"
    r"affiliate commission|earn a commission|independently selected by our editors|"
    r"liens affiliés|percevoir une commission|partenariat rémunéré)\b|"
    r"^(?:lire aussi|à lire aussi|sur le même sujet|en savoir plus|read more|related:|also read|voir aussi)\b",
    re.IGNORECASE,
)


def _is_substantive_paragraph(text: str) -> bool:
    if len(text) < 60 or len(text) > 950:
        return False
    lower = text.lower().strip()
    if lower.startswith(("photo:", "photo :", "image:", "image :", "credit:", "crédit:", "caption:", "illustration:")):
        return False
    alpha_chars = [c for c in text if c.isalpha()]
    if len(alpha_chars) >= 35 and (sum(1 for c in alpha_chars if c.isupper()) / len(alpha_chars)) > 0.52:
        return False
    if _INLINE_PROMO_CTA_RE.search(text):
        return False
    if any(tok in lower for tok in BOILERPLATE_TOKENS):
        return False
    if _BOILERPLATE_RE.search(text):
        return False
    if has_paywall_cue(lower):
        return False
    # Reject photo captions with agency credits or copyright when lacking normal sentence ending
    stripped = text.strip()
    ends_sentence = stripped.endswith((".", "!", "?", "»", '"', "”", "…"))
    if len(stripped) < 220 and not ends_sentence and _PHOTO_CAPTION_RE.search(stripped):
        return False
    # Reject bare cross-article headline lines lacking terminal punctuation
    if len(stripped) < 180 and not ends_sentence and (":" in stripped or "|" in stripped):
        return False
    return True


def _dedupe_sentences(sentences: list[str]) -> list[str]:
    kept: list[str] = []
    kept_norms: list[str] = []
    kept_toks: list[set[str]] = []
    for raw_s in sentences:
        s = raw_s.strip()
        if not s or not re.search(r"[a-zA-ZÀ-ÿ0-9]", s):
            continue
        norm = re.sub(r"[^\w\s]", " ", s.lower())
        norm = re.sub(r"\s+", " ", norm).strip()
        toks = _tokens_for_resume(s)
        is_dup = False
        if len(norm) >= 28:
            for kn, kt in zip(kept_norms, kept_toks):
                if norm in kn:
                    is_dup = True
                    break
                union = len(toks | kt)
                if union > 0 and (len(toks & kt) / union) >= 0.72:
                    is_dup = True
                    break
        if not is_dup:
            kept.append(s)
            kept_norms.append(norm)
            kept_toks.append(toks)
    return kept


def _split_into_paragraphs(text: str) -> list[str]:
    text = _normalize_sentence_spacing(clean_html(text))
    if not text:
        return []
    raw_sentences = re.split(r'(?<=[.!?][»"”\)])\s+|(?<=[.!?])(?![»"”\)])\s+', text)
    sentences = _dedupe_sentences(raw_sentences)
    joined = " ".join(sentences)
    if len(joined) <= 280:
        return [joined] if joined else []
    chunks: list[str] = []
    buf = ""
    for sent in sentences:
        if not buf:
            buf = sent
        elif len(buf) + len(sent) < 280:
            buf = f"{buf} {sent}"
        else:
            chunks.append(buf)
            buf = sent
    if buf:
        chunks.append(buf)
    return chunks


PRIMARY_GOV_DOMAINS = (
    ".gov", ".gouv.fr", ".gov.uk", "whitehouse.gov", "elysee.fr", "state.gov",
    "diplomatie.gouv.fr", "defense.gov", "treasury.gov", "economie.gouv.fr", "bundesregierung.de",
)
PRIMARY_COURT_DOMAINS = (
    "supremecourt.gov", "uscourts.gov", "congress.gov", "parliament.uk", "legislation.gov.uk",
    "assemblee-nationale.fr", "senat.fr", "legifrance.gouv.fr", "conseil-constitutionnel.fr",
    "conseil-etat.fr", "curia.europa.eu", "eur-lex.europa.eu", "icj-cij.org", "icc-cpi.int",
)
PRIMARY_INTL_DOMAINS = (
    ".europa.eu", ".int", "un.org", "who.int", "wto.org", "imf.org",
    "worldbank.org", "oecd.org", "nato.int", "iaea.org", "mercosur.int",
)
PRIMARY_REG_DOMAINS = (
    "sec.gov", "federalreserve.gov", "ecb.europa.eu", "banque-france.fr",
    "bankofengland.co.uk", "fda.gov", "ftc.gov", "fcc.gov", "cnil.fr",
)
PRIMARY_RESEARCH_DOMAINS = (
    "arxiv.org", "biorxiv.org", "medrxiv.org", "doi.org", "nature.com/articles",
    "science.org/doi", "thelancet.com", "nejm.org", "jamanetwork.com",
    "bmj.com", "pnas.org", "cell.com", "pubmed.ncbi.nlm.nih.gov", "hal.science",
)
PRIMARY_BAD_WORDS = ("privacy", "cookie", "terms", "mediakit", "rate-card", "abonnement", "cgv", "cgu", "login", "subscribe")


def _classify_primary_link(href: str, anchor_text: str) -> dict[str, Any] | None:
    if not href.startswith("https://"):
        return None
    lower_url = href.lower()
    lower_text = anchor_text.lower()
    if any(b in lower_url or b in lower_text for b in PRIMARY_BAD_WORDS):
        return None

    parsed = urllib.parse.urlsplit(href)
    host = parsed.netloc.lower()
    if host.startswith("www."):
        host = host[4:]
    if not host:
        return None

    path_lower = parsed.path.lower()
    kind: str | None = None
    if any(d in lower_url for d in PRIMARY_RESEARCH_DOMAINS):
        kind = "Research / Study"
    elif any(host == d or host.endswith(d) for d in PRIMARY_COURT_DOMAINS):
        kind = "Court / Legislation"
    elif any(host == d or host.endswith(d) for d in PRIMARY_REG_DOMAINS):
        kind = "Central Bank / Regulator"
    elif any(host == d or host.endswith(d) for d in PRIMARY_INTL_DOMAINS):
        kind = "International Body"
    elif any(host == d or host.endswith(d) for d in PRIMARY_GOV_DOMAINS):
        kind = "Official Government"
    elif path_lower.endswith(".pdf"):
        kind = "PDF Document"

    if not kind:
        return None

    clean_label = re.sub(r"\s+", " ", anchor_text).strip(" .,:;-—")
    if len(clean_label) < 4 or clean_label.lower() in {"here", "link", "source", "pdf", "click here", "read more", "ici", "voir"}:
        clean_label = f"{kind} ({host})"
    elif len(clean_label) > 78:
        clean_label = clean_label[:75].rsplit(" ", 1)[0] + "…"

    return {
        "title": clean_label,
        "kind": kind,
        "domain": host,
        "url": href,
        "isDirectLink": True,
    }


@dataclass
class ExtractedArticle:
    paragraphs: list[str]
    hd_image: str | None
    primary_links: list[dict[str, Any]]
    is_paywalled: bool
    meta_description: str
    is_promo: bool = False
    verified_free: bool = False
    fetch_error: str | None = None


def _iter_jsonld_nodes(obj: Any) -> list[dict[str, Any]]:
    nodes: list[dict[str, Any]] = []
    if isinstance(obj, dict):
        nodes.append(obj)
        graph = obj.get("@graph")
        if isinstance(graph, list):
            for item in graph:
                nodes.extend(_iter_jsonld_nodes(item))
    elif isinstance(obj, list):
        for item in obj:
            nodes.extend(_iter_jsonld_nodes(item))
    return nodes


def _jsonld_marks_paywalled(node: dict[str, Any]) -> bool:
    val = node.get("isAccessibleForFree")
    if val is False or (isinstance(val, str) and val.strip().lower() == "false"):
        return True
    has_part = node.get("hasPart")
    parts = has_part if isinstance(has_part, list) else ([has_part] if isinstance(has_part, dict) else [])
    for part in parts:
        if isinstance(part, dict):
            pval = part.get("isAccessibleForFree")
            if pval is False or (isinstance(pval, str) and pval.strip().lower() == "false"):
                return True
    return False


def _jsonld_marks_free(node: dict[str, Any]) -> bool:
    if _jsonld_marks_paywalled(node):
        return False
    val = node.get("isAccessibleForFree")
    return val is True or (isinstance(val, str) and val.strip().lower() == "true")


_BFMTV_DOSSIER_RE = re.compile(r"bfmtv\.com/.*_DN-\d+\.html", re.IGNORECASE)


def _is_non_article_url(url: str) -> bool:
    return bool(_BFMTV_DOSSIER_RE.search(url or ""))


SITE_BODY_SELECTORS: list[tuple[str, tuple[str, ...]]] = [
    ("leparisien.fr", (".article-section", "section.content")),
    ("bfmtv.com", (".content_body",)),
    ("20minutes.fr", ("article.o-paper__content", ".o-paper__content")),
    ("lefigaro.fr", (".fig-content-body", ".fig-body")),
    ("ouest-france.fr", (".su-content", "[itemprop='articleBody']")),
    ("francetvinfo.fr", (".c-body", ".article__body")),
    ("franceinfo.fr", (".c-body", ".article__body")),
    ("lemonde.fr", (".article__content",)),
    ("liberation.fr", (".article-body", "[class*='article-body']")),
    ("huffingtonpost.fr", (".entry__content", ".article-body")),
    ("europe1.fr", (".article-content", ".content")),
    ("theguardian.com", (".article-body-commercial-selector", "#maincontent")),
    ("bbc.com", ("[data-component='text-block']",)),
    ("bbc.co.uk", ("[data-component='text-block']",)),
    ("apnews.com", (".RichTextStoryBody",)),
    ("npr.org", ("#storytext", ".storytext")),
    ("france24.com", (".t-content__body", ".m-em-article-body")),
    ("rfi.fr", (".t-content__body", ".m-em-article-body")),
    ("radio-canada.ca", (".document-main-content", "[class*='DocumentContent']")),
    ("rtbf.be", (".article-body", ".wysiwyg")),
    ("cnbc.com", (".ArticleBody-articleBody", ".group")),
    ("axios.com", ("[data-cy='story-body']", ".StoryBody")),
    ("foxnews.com", (".article-body",)),
    ("nypost.com", (".single__content", ".entry-content")),
    ("washingtontimes.com", (".article-text", ".story-body")),
]


def _is_standalone_link_paragraph(p_tag: Any) -> bool:
    """Return True when a <p> is essentially a standalone cross-link card to another article."""
    full_txt = re.sub(r"\s+", "", p_tag.get_text(" ", strip=True))
    if not full_txt:
        return True
    anchors = p_tag.find_all("a")
    if not anchors:
        return False
    link_txt = re.sub(r"\s+", "", "".join(a.get_text(" ", strip=True) for a in anchors))
    return len(link_txt) / len(full_txt) >= 0.80


_AFFILIATE_LINK_RE = re.compile(
    r"(amazon\.|amzn\.to|fnac\.com|cdiscount\.|darty\.com|boulanger\.com|"
    r"awin1\.com|rakuten\.|skimresources\.|[?&](?:tag|aff_id|ranmid|awc)=)",
    re.IGNORECASE,
)
_NOISY_NODE_RE = re.compile(
    r"(?:^|[-_\s])(promo|sponsor|advert|ad|ads|adslot|newsletter|subscribe|"
    r"related|read-more|read-also|article-read-also|c-read-also|lire-aussi|a-lire-aussi|"
    r"recirculation|most-read|plus-lus|card-most|carousel|three-columns-articles|"
    r"fleuve|bandeau|breaking|encart|teaser|tooltip|app-banner|ad-content|inread|"
    r"outstream|pub|banniere|breadcrumb|menu|sticky|sur-le-meme-sujet|voir-aussi|"
    r"footer-links|offer-article|premium-mark|share-tool|"
    r"outbrain|taboola|podcast|callout|sidebar|widget|social|share|cookie|paywall|"
    r"author-bio|disclaimer|affiliate|shopping|betting)(?:$|[-_\s])",
    re.IGNORECASE,
)
_PROTECTED_BODY_RE = re.compile(
    r"(?:article-section|content_body|o-paper__content|fig-content-body|c-body|article__body|article__content|article-body)",
    re.IGNORECASE,
)


def _extract_article_data(url: str, source_access: str = "free") -> ExtractedArticle:
    if "news.google.com" in url or _is_non_article_url(url):
        return ExtractedArticle([], None, [], is_paywalled=(source_access == "paywall"), meta_description="")
    if source_access == "paywall":
        # Never fetch or scrape body text from hard-paywall outlets.
        return ExtractedArticle([], None, [], is_paywalled=True, meta_description="")

    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
            "Accept-Language": "fr-FR,fr;q=0.9,en-US;q=0.8,en;q=0.7",
            "Accept-Encoding": "gzip, deflate",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=7.0) as resp:
            raw = resp.read()
            enc = (resp.headers.get("Content-Encoding") or "").lower()
            if "gzip" in enc:
                try:
                    raw = gzip.decompress(raw)
                except Exception:
                    pass
            elif "deflate" in enc:
                try:
                    raw = zlib.decompress(raw)
                except Exception:
                    pass
    except urllib.error.HTTPError as exc:
        return ExtractedArticle([], None, [], is_paywalled=False, meta_description="", fetch_error=f"HTTP {exc.code}")
    except Exception as exc:
        return ExtractedArticle([], None, [], is_paywalled=False, meta_description="", fetch_error=type(exc).__name__)

    html = raw.decode("utf-8", errors="ignore")
    html_lower = html[:8000].lower()
    if (
        "using a security service to protect itself" in html_lower
        or "attention required! | cloudflare" in html_lower
        or "cf-error-details" in html_lower
    ):
        return ExtractedArticle([], None, [], is_paywalled=False, meta_description="", fetch_error="Cloudflare")
    soup = BeautifulSoup(html, "html.parser")

    og_meta = soup.find("meta", attrs={"property": "og:image"}) or soup.find("meta", attrs={"name": "twitter:image"})
    hd_image = upgrade_image_url(og_meta.get("content") if og_meta else None)

    desc_meta = (
        soup.find("meta", attrs={"property": "og:description"})
        or soup.find("meta", attrs={"name": "description"})
    )
    meta_description = clean_html(str(desc_meta.get("content") or "")) if desc_meta else ""
    if has_paywall_cue(meta_description):
        meta_description = ""

    is_paywalled = False
    jsonld_explicitly_free = False
    jsonld_bodies: list[str] = []
    for script in soup.find_all("script", type="application/ld+json"):
        raw_json = script.string or ""
        if not raw_json.strip():
            continue
        try:
            data = json.loads(raw_json)
        except Exception:
            if re.search(r'"isAccessibleForFree"\s*:\s*(?:false|"false"|"False")', raw_json, re.I):
                is_paywalled = True
            continue
        for node in _iter_jsonld_nodes(data):
            if _jsonld_marks_paywalled(node):
                is_paywalled = True
            elif _jsonld_marks_free(node):
                jsonld_explicitly_free = True
            if isinstance(node.get("articleBody"), str):
                body = clean_html(node["articleBody"])
                if body:
                    jsonld_bodies.append(body)

    if is_paywalled:
        jsonld_explicitly_free = False

    if "bfmtv.com" in url.lower() and not soup.select_one(".content_body"):
        if soup.select_one(".content_dossier, .fleuve_card"):
            return ExtractedArticle([], hd_image, [], is_paywalled=False, meta_description=meta_description)

    lp_chapo = ""
    if "leparisien.fr" in url.lower():
        chapo_tag = soup.select_one("p.lp-f-subtitle-01")
        if chapo_tag:
            cand_chapo = clean_html(chapo_tag.get_text(" ", strip=True))
            if _is_substantive_paragraph(cand_chapo):
                lp_chapo = cand_chapo

    # Strip chrome before checking in-article paywall teaser cues to avoid site-header false positives.
    primary_links: list[dict[str, Any]] = []
    seen_primary_urls: set[str] = set()
    link_root = soup.find("article") or soup.find("main") or soup
    affiliate_links = 0
    for a_tag in link_root.find_all("a", href=True):
        href = urllib.parse.urljoin(url, str(a_tag.get("href") or "").strip())
        if _AFFILIATE_LINK_RE.search(href):
            affiliate_links += 1
        if not is_paywalled and href not in seen_primary_urls and len(primary_links) < 4:
            item = _classify_primary_link(href, a_tag.get_text(" ", strip=True))
            if item:
                seen_primary_urls.add(href)
                primary_links.append(item)

    if affiliate_links >= 3:
        return ExtractedArticle(
            paragraphs=[],
            hd_image=hd_image,
            primary_links=[],
            is_paywalled=False,
            meta_description="",
            is_promo=True,
        )

    for tag in soup(["script", "style", "nav", "footer", "header", "aside", "form", "figure", "figcaption", "button", "noscript", "iframe", "svg"]):
        tag.decompose()

    for tag in list(soup.find_all(True)):
        if getattr(tag, "decomposed", False) or getattr(tag, "attrs", None) is None:
            continue
        if tag.name in ("html", "body", "main", "article"):
            continue
        cls_val = tag.attrs.get("class")
        cls = " ".join(cls_val) if isinstance(cls_val, list) else str(cls_val or "")
        tid = str(tag.attrs.get("id") or "")
        if cls and _PROTECTED_BODY_RE.search(cls):
            continue
        if (cls and _NOISY_NODE_RE.search(cls)) or (tid and _NOISY_NODE_RE.search(tid)):
            tag.decompose()

    parsed_host = urllib.parse.urlparse(url).netloc.lower()
    matched_blocks: list[Any] = []
    for dom_hint, selectors in SITE_BODY_SELECTORS:
        if dom_hint in parsed_host:
            for sel in selectors:
                found = soup.select(sel)
                if found:
                    matched_blocks = found
                    break
            if matched_blocks:
                break

    if matched_blocks:
        body_visible_text = " ".join(b.get_text(" ", strip=True) for b in matched_blocks)
        container = matched_blocks[0]
    else:
        container = (
            soup.select_one("[itemprop='articleBody']")
            or soup.find("article")
            or soup.find("main")
            or soup
        )
        body_visible_text = container.get_text(" ", strip=True)

    if not jsonld_explicitly_free and has_paywall_cue(body_visible_text):
        is_paywalled = True

    if is_paywalled:
        # Respect paywalls strictly: return no body paragraphs, only public metadata.
        return ExtractedArticle(
            paragraphs=[],
            hd_image=hd_image,
            primary_links=[],
            is_paywalled=True,
            meta_description=meta_description,
            verified_free=False,
        )

    paragraphs: list[str] = []
    if lp_chapo:
        paragraphs.append(lp_chapo)

    if matched_blocks:
        for block in matched_blocks:
            for p in block.find_all("p"):
                if _is_standalone_link_paragraph(p):
                    continue
                txt = clean_html(p.get_text(" ", strip=True))
                if _is_substantive_paragraph(txt) and txt not in paragraphs:
                    paragraphs.append(txt)
                if len(paragraphs) >= 18:
                    break
            if len(paragraphs) >= 18:
                break
        if len(paragraphs) < 2:
            try:
                import trafilatura
                joined_html = "<div>" + "".join(str(b) for b in matched_blocks) + "</div>"
                trafi_text = trafilatura.extract(
                    joined_html,
                    include_comments=False,
                    include_tables=False,
                    include_links=False,
                    favor_precision=True,
                    no_fallback=False,
                )
                if trafi_text:
                    for block_txt in re.split(r"\n+", trafi_text):
                        txt = clean_html(block_txt.strip())
                        if _is_substantive_paragraph(txt) and txt not in paragraphs:
                            paragraphs.append(txt)
                        if len(paragraphs) >= 18:
                            break
            except Exception:
                pass
    else:
        try:
            import trafilatura
            trafi_text = trafilatura.extract(
                str(container),
                include_comments=False,
                include_tables=False,
                include_links=False,
                favor_precision=True,
                no_fallback=False,
            )
            if trafi_text:
                for block_txt in re.split(r"\n+", trafi_text):
                    txt = clean_html(block_txt.strip())
                    if _is_substantive_paragraph(txt) and txt not in paragraphs:
                        paragraphs.append(txt)
                    if len(paragraphs) >= 18:
                        break
        except Exception:
            pass

        if len(paragraphs) < 2:
            paragraphs = [lp_chapo] if lp_chapo else []
            for p in container.find_all("p"):
                if _is_standalone_link_paragraph(p):
                    continue
                txt = clean_html(p.get_text(" ", strip=True))
                if _is_substantive_paragraph(txt) and txt not in paragraphs:
                    paragraphs.append(txt)
                if len(paragraphs) >= 18:
                    break

    if jsonld_explicitly_free and len(paragraphs) < 2 and has_paywall_cue(body_visible_text):
        return ExtractedArticle(
            paragraphs=[],
            hd_image=hd_image,
            primary_links=[],
            is_paywalled=True,
            meta_description=meta_description,
            verified_free=False,
        )

    if len(paragraphs) < 3 and jsonld_bodies:
        for body in jsonld_bodies:
            if has_paywall_cue(body):
                continue
            for p in _split_into_paragraphs(body):
                if _is_substantive_paragraph(p) and p not in paragraphs:
                    paragraphs.append(p)
            if len(paragraphs) >= 18:
                break

    verified_free = (
        source_access == "free"
        or jsonld_explicitly_free
        or (source_access == "metered" and len(paragraphs) >= 3 and sum(len(p) for p in paragraphs) >= 450)
    )

    return ExtractedArticle(
        paragraphs=paragraphs,
        hd_image=hd_image,
        primary_links=primary_links,
        is_paywalled=False,
        meta_description=meta_description,
        verified_free=verified_free,
    )


def _tokens_for_resume(text: str) -> set[str]:
    all_stop = EN_STOP_WORDS | FR_STOP_WORDS
    words = re.findall(r"[a-zà-ÿ0-9]{4,}", text.lower())
    return {w for w in words if w not in all_stop}


def _select_resume_paragraphs(
    candidates: list[str],
    title: str,
    lead_summary: str,
    max_paragraphs: int = 28,
    max_chars: int = 10000,
) -> list[str]:
    unique: list[str] = []
    seen_sigs: set[str] = set()
    norm_title = re.sub(r"\s+", " ", title).strip().lower()
    for para in candidates:
        clean = _normalize_sentence_spacing(clean_html(para))
        if len(clean) >= 240:
            deduped = _dedupe_sentences(re.split(r'(?<=[.!?][»"”\)])\s+|(?<=[.!?])(?![»"”\)])\s+', clean))
            clean = " ".join(deduped)
        if not _is_substantive_paragraph(clean):
            continue
        if clean.lower() == norm_title:
            continue
        sig = clean[:64].lower()
        if sig in seen_sigs:
            continue
        c_toks = _tokens_for_resume(clean)
        is_dup = False
        for existing in unique:
            e_toks = _tokens_for_resume(existing)
            union = len(c_toks | e_toks)
            if union > 0 and (len(c_toks & e_toks) / union) > 0.65:
                is_dup = True
                break
        if not is_dup:
            seen_sigs.add(sig)
            unique.append(clean)

    # Boundary coherence filter: drop off-topic injected cards/headlines at start or end (up to 2 passes each).
    if len(unique) >= 3:
        base_anchor = _tokens_for_resume(title) | _tokens_for_resume(lead_summary)
        for _ in range(2):
            if len(unique) <= 2:
                break
            p0 = unique[0]
            p0_toks = _tokens_for_resume(p0)
            core_toks = set().union(*(_tokens_for_resume(x) for x in unique[1:]))
            anchor = base_anchor | core_toks
            p0_headline_stub = len(p0) < 200 and not p0.rstrip().endswith((".", "!", "?", "»", '"', "”", "…"))
            if (len(p0_toks) >= 4 and len(p0_toks & anchor) == 0) or p0_headline_stub:
                unique.pop(0)
            else:
                break
        for _ in range(2):
            if len(unique) <= 2:
                break
            plast = unique[-1]
            plast_toks = _tokens_for_resume(plast)
            core_toks = set().union(*(_tokens_for_resume(x) for x in unique[:-1]))
            anchor = base_anchor | core_toks
            plast_headline_stub = len(plast) < 200 and not plast.rstrip().endswith((".", "!", "?", "»", '"', "”", "…"))
            if (len(plast_toks) >= 4 and len(plast_toks & anchor) == 0) or plast_headline_stub:
                unique.pop()
            else:
                break

    # Preserve the journalist's natural inverted-pyramid paragraph order (4-6 paragraphs, up to ~1,800 chars).
    chosen: list[str] = []
    total_chars = 0
    for para in unique:
        if len(chosen) >= max_paragraphs:
            break
        if chosen and (total_chars + len(para) > max_chars):
            if len(chosen) >= 4 or total_chars >= 1200:
                break
        chosen.append(para)
        total_chars += len(para)
    return chosen


def _compute_estimated_read_minutes(story: dict[str, Any]) -> int:
    """Estimate reading time in minutes (~200 wpm, minimum 1) from story resume or summary."""
    resume = story.get("resume") or []
    text = " ".join(p for p in resume if isinstance(p, str)).strip()
    if not text:
        text = (story.get("summary") or "").strip()
    word_count = len(text.split())
    return max(1, round(word_count / 200))


def populate_story_resumes(
    stories: list[dict[str, Any]],
    rss_data_by_article_id: dict[str, tuple[list[str], str]],
) -> tuple[dict[str, list[str]], dict[str, list[dict[str, Any]]]]:
    # Decide which direct, non-paywall URLs to fetch (prioritizing FREE outlets first).
    fetch_plan: dict[str, list[tuple[str, str]]] = {}
    for story in stories:
        articles = story["articles"]
        lead_art = next(
            (a for a in articles if a["source"]["name"] == story["leadSource"]["name"]),
            articles[0] if articles else None,
        )
        lead_url = lead_art["url"] if lead_art else ""
        # Check if any FREE non-paywalled article already supplies rich verbatim RSS paragraphs
        has_rich_free_rss = False
        for art in articles:
            if art.get("isPaywalled") or art["source"].get("access") != "free":
                continue
            rss_paras, _ = rss_data_by_article_id.get(art["id"], ([], ""))
            selected = _select_resume_paragraphs(rss_paras, story["title"], story["summary"])
            if len(selected) >= 4 and sum(len(p) for p in selected) >= 850:
                has_rich_free_rss = True
                break

        # Sort direct, non-hard-paywall articles: non-403 free -> metered -> known-403, then high factuality first.
        known_403_domains = {
            "leparisien.fr", "france24.com", "rfi.fr", "liberation.fr",
            "nytimes.com", "thehill.com",
        }
        direct_candidates = [
            a for a in articles
            if "news.google.com" not in a["url"]
            and not _is_non_article_url(a["url"])
            and a["source"].get("access", "free") != "paywall"
            and not a.get("isPaywalled")
        ]

        def _cand_host(art_obj: dict[str, Any]) -> str:
            return urllib.parse.urlparse(art_obj["url"]).netloc.lower().removeprefix("www.")

        direct_candidates.sort(
            key=lambda a: (
                1 if _cand_host(a) in known_403_domains else 0,
                ACCESS_RANK.get(a["source"].get("access", "free"), 1),
                FACTUALITY_RANK.get(a["source"].get("factuality", "mostly_factual"), 1),
                0 if a["url"] == lead_url else 1,
            )
        )

        planned: list[tuple[str, str]] = []
        seen_urls: set[str] = set()
        needs_hd_image = (not story.get("imageUrl")) or _looks_low_res_url(story.get("imageUrl"))

        if not has_rich_free_rss:
            for art in direct_candidates[:7]:
                planned.append((art["url"], art["source"].get("access", "free")))
                seen_urls.add(art["url"])
        elif needs_hd_image and direct_candidates:
            art = direct_candidates[0]
            planned.append((art["url"], art["source"].get("access", "free")))
            seen_urls.add(art["url"])

        # Also inspect the lead article if it is direct & metered so isPaywalled is accurately tagged.
        if (
            lead_art
            and "news.google.com" not in lead_art["url"]
            and lead_art["source"].get("access") == "metered"
            and lead_art["url"] not in seen_urls
        ):
            planned.append((lead_art["url"], "metered"))
            seen_urls.add(lead_art["url"])

        if planned:
            fetch_plan[story["id"]] = planned

    url_access_map: dict[str, str] = {}
    for items in fetch_plan.values():
        for url, acc in items:
            if url not in url_access_map:
                url_access_map[url] = acc

    fetched_by_url: dict[str, ExtractedArticle] = {}
    if url_access_map:
        with ThreadPoolExecutor(max_workers=24) as pool:
            future_map = {
                pool.submit(_extract_article_data, url, acc): url
                for url, acc in url_access_map.items()
            }
            for fut in as_completed(future_map):
                url = future_map[fut]
                fetched_by_url[url] = fut.result()

        err_counts: Counter[tuple[str, str]] = Counter()
        for url, ext in fetched_by_url.items():
            if ext.fetch_error:
                host = urllib.parse.urlparse(url).netloc.lower().removeprefix("www.")
                err_counts[(host, ext.fetch_error)] += 1
        if err_counts:
            summary_str = ", ".join(f"{h}({err})={c}" for (h, err), c in err_counts.most_common(12))
            print(f"[info] Article fetch errors by domain: {summary_str}")

    all_paragraphs_by_story: dict[str, list[str]] = {}
    primary_links_by_story: dict[str, list[dict[str, Any]]] = {}

    for story in stories:
        articles = story["articles"]
        hd_images: list[str] = []
        collected_primary: list[dict[str, Any]] = []
        seen_primary: set[str] = set()
        all_story_paras: list[str] = []
        paras_by_article_id: dict[str, list[str]] = {}
        meta_desc_by_article_id: dict[str, str] = {}

        # 1. Propagate HTML paywall detections, HD images, primary links, and verbatim paragraphs per article
        for art in articles:
            fetched = fetched_by_url.get(art["url"])
            if fetched:
                if fetched.is_promo:
                    art["_isPromo"] = True
                    paras_by_article_id[art["id"]] = []
                    continue
                if fetched.is_paywalled:
                    art["isPaywalled"] = True
                elif fetched.verified_free:
                    art["_verifiedFree"] = True
                if fetched.hd_image:
                    hd_images.append(fetched.hd_image)
                if fetched.meta_description:
                    meta_desc_by_article_id[art["id"]] = fetched.meta_description
                if not fetched.is_paywalled:
                    for pl in fetched.primary_links:
                        if pl["url"] not in seen_primary and len(collected_primary) < 4:
                            seen_primary.add(pl["url"])
                            collected_primary.append(pl)

            if art.get("isPaywalled") or art["source"].get("access") == "paywall":
                art["isPaywalled"] = True
                paras_by_article_id[art["id"]] = []
                continue

            rss_paras, _ = rss_data_by_article_id.get(art["id"], ([], ""))
            rss_selected = _select_resume_paragraphs(rss_paras, story["title"], story["summary"])
            html_paras = fetched.paragraphs if (fetched and not fetched.is_paywalled) else []
            html_selected = _select_resume_paragraphs(html_paras, story["title"], story["summary"])

            # Prefer rich RSS full-text from free feeds (e.g. The Conversation, Public Sénat, Carbon Brief);
            # otherwise prefer direct open-access HTML paragraphs.
            if (
                art["source"].get("access") == "free"
                and len(rss_selected) >= 4
                and sum(len(p) for p in rss_selected) >= 850
            ):
                chosen_paras = rss_selected
            elif len(html_selected) >= len(rss_selected) and html_selected:
                chosen_paras = html_selected
            else:
                chosen_paras = rss_selected or html_selected

            paras_by_article_id[art["id"]] = chosen_paras
            if chosen_paras:
                story.setdefault("_articleExcerpts", {})[art["id"]] = " ".join(chosen_paras[:2])[:260]
            all_story_paras.extend(chosen_paras)

        if hd_images and ((not story.get("imageUrl")) or _looks_low_res_url(story.get("imageUrl"))):
            story["imageUrl"] = hd_images[0]

        all_paragraphs_by_story[story["id"]] = all_story_paras
        primary_links_by_story[story["id"]] = collected_primary

        # 2. Pick the highest-quality verbatim brief source: FREE (or verified-free) full-text first, then open metered, else public excerpt
        def brief_candidate_rank(art: dict[str, Any]) -> tuple[int, int, int, int, int]:
            paras = paras_by_article_id.get(art["id"], [])
            char_count = sum(len(p) for p in paras)
            access_tier = (
                0
                if (art["source"].get("access", "free") == "free" or art.get("_verifiedFree"))
                else ACCESS_RANK.get(art["source"].get("access", "free"), 1)
            )
            return (
                access_tier,
                0 if (len(paras) >= 4 and char_count >= 750) else 1,
                FACTUALITY_RANK.get(art["source"].get("factuality", "mostly_factual"), 1),
                0 if art["source"]["name"] == story["leadSource"]["name"] else 1,
                -min(char_count, 1800),
            )

        open_full_candidates = [
            a for a in articles
            if not a.get("isPaywalled")
            and not a.get("_isPromo")
            and len(paras_by_article_id.get(a["id"], [])) >= 2
            and sum(len(p) for p in paras_by_article_id.get(a["id"], [])) >= 220
        ]

        if open_full_candidates:
            best_art = min(open_full_candidates, key=brief_candidate_rank)
            chosen_resume = paras_by_article_id[best_art["id"]]
            story["resume"] = chosen_resume
            story["briefSourceName"] = best_art["source"]["name"]
            story["briefIsFullText"] = (
                len(chosen_resume) >= 3 and sum(len(p) for p in chosen_resume) >= 600
            )
        else:
            # Paywalled preview or short public excerpt only (never bypass paywalls)
            excerpt_candidates = sorted(
                articles,
                key=lambda a: (
                    0 if not a.get("isPaywalled") else 1,
                    ACCESS_RANK.get(a["source"].get("access", "free"), 1),
                    0 if (a.get("summary") or meta_desc_by_article_id.get(a["id"])) else 1,
                    0 if a["source"]["name"] == story["leadSource"]["name"] else 1,
                ),
            )
            chosen_excerpt = ""
            chosen_outlet = story["leadSource"]["name"]
            best_len = 0
            for art in excerpt_candidates:
                pub_text = (art.get("summary") or meta_desc_by_article_id.get(art["id"]) or "").strip()
                if pub_text and not has_paywall_cue(pub_text) and len(pub_text) > best_len:
                    chosen_excerpt = pub_text
                    chosen_outlet = art["source"]["name"]
                    best_len = len(pub_text)
                    if best_len >= 180:
                        break
            if (not chosen_excerpt or len(chosen_excerpt) < 120) and story.get("summary") and not has_paywall_cue(story["summary"]):
                if len(story["summary"].strip()) > len(chosen_excerpt):
                    chosen_excerpt = story["summary"].strip()
            story["resume"] = [chosen_excerpt] if chosen_excerpt else []
            story["briefSourceName"] = chosen_outlet
            story["briefIsFullText"] = False

        story["estimatedReadMinutes"] = _compute_estimated_read_minutes(story)

        # 3. Populate freeArticleUrl & freeArticleSourceName (highest-factuality free article in cluster)
        free_candidates = [
            a for a in articles
            if not a.get("isPaywalled") and a["source"].get("access") == "free"
        ]
        if free_candidates:
            free_candidates.sort(
                key=lambda a: (
                    0 if "news.google.com" not in a["url"] else 1,
                    0 if len(paras_by_article_id.get(a["id"], [])) >= 2 else 1,
                    FACTUALITY_RANK.get(a["source"].get("factuality", "mostly_factual"), 1),
                    0 if a["source"].get("bias") == "center" else 1,
                    -len(paras_by_article_id.get(a["id"], [])),
                )
            )
            best_free = free_candidates[0]
            story["freeArticleUrl"] = best_free["url"]
            story["freeArticleSourceName"] = best_free["source"]["name"]
        else:
            story["freeArticleUrl"] = None
            story["freeArticleSourceName"] = None

    # Drop single-source stories that turned out to be affiliate/promo pages, and clean internal flag
    stories[:] = [
        s for s in stories
        if not (
            len(s.get("articles") or []) == 1
            and bool((s.get("articles") or [{}])[0].get("_isPromo"))
        )
    ]
    for s in stories:
        for a in s.get("articles") or []:
            a.pop("_isPromo", None)
            a.pop("_verifiedFree", None)

    return all_paragraphs_by_story, primary_links_by_story


REFERENCED_SOURCE_PATTERNS: list[tuple[re.Pattern[str], str, str, str, str]] = [
    (re.compile(r"\bsupreme court\b|\bscotus\b", re.I), "US Supreme Court Opinions", "Court / Legislation", "supremecourt.gov", "https://www.supremecourt.gov/opinions/opinions.aspx"),
    (re.compile(r"\b(?:sec filing|10-k|8-k|securities and exchange commission)\b", re.I), "SEC EDGAR Filings", "Central Bank / Regulator", "sec.gov", "https://www.sec.gov/edgar/searchedgar/companysearch"),
    (re.compile(r"\bcongress(?:ional)?\b|\bsenate bill\b|\bhouse bill\b", re.I), "US Congress Legislation", "Court / Legislation", "congress.gov", "https://www.congress.gov/search"),
    (re.compile(r"\bfederal reserve\b|\bfomc\b", re.I), "Federal Reserve Releases", "Central Bank / Regulator", "federalreserve.gov", "https://www.federalreserve.gov/newsevents/pressreleases.htm"),
    (re.compile(r"\b(?:conseil constitutionnel)\b", re.I), "Décisions du Conseil constitutionnel", "Court / Legislation", "conseil-constitutionnel.fr", "https://www.conseil-constitutionnel.fr/les-decisions"),
    (re.compile(r"\b(?:assemblée nationale|projet de loi|proposition de loi)\b", re.I), "Dossiers de l’Assemblée nationale", "Court / Legislation", "assemblee-nationale.fr", "https://www.assemblee-nationale.fr/dyn/17/dossiers"),
    (re.compile(r"\bsénat\b", re.I), "Travaux du Sénat", "Court / Legislation", "senat.fr", "https://www.senat.fr/dossiers-legislatifs/"),
    (re.compile(r"\blégifrance\b|\bjournal officiel\b|\bdécret\b", re.I), "Textes sur Légifrance", "Court / Legislation", "legifrance.gouv.fr", "https://www.legifrance.gouv.fr/"),
    (re.compile(r"\b(?:european commission|commission européenne|eu parliament|parlement européen)\b", re.I), "European Union Law & Press", "International Body", "eur-lex.europa.eu", "https://eur-lex.europa.eu/homepage.html"),
    (re.compile(r"\b(?:european central bank|banque centrale européenne|\becb\b|\bbce\b)\b", re.I), "European Central Bank Releases", "Central Bank / Regulator", "ecb.europa.eu", "https://www.ecb.europa.eu/press/html/index.en.html"),
    (re.compile(r"\b(?:imf|fmi|international monetary fund|fonds monétaire international)\b", re.I), "IMF Research & Reports", "International Body", "imf.org", "https://www.imf.org/en/Publications"),
    (re.compile(r"\b(?:un security council|united nations|conseil de sécurité|onu)\b", re.I), "United Nations Official Documents", "International Body", "un.org", "https://www.un.org/en/our-work/documents"),
    (re.compile(r"\b(?:world health organization|\bwho\b|\boms\b)\b", re.I), "WHO Official Briefings", "International Body", "who.int", "https://www.who.int/news"),
    (re.compile(r"\b(?:arxiv|peer-reviewed study|published in nature|the lancet|new england journal)\b", re.I), "Peer-Reviewed Research Index", "Research / Study", "doi.org", "https://scholar.google.com/"),
]


def detect_referenced_primary_sources(
    story: dict[str, Any],
    paragraphs: list[str],
    existing: list[dict[str, Any]],
) -> list[dict[str, Any]] | None:
    combined = list(existing)
    seen_domains = {item["domain"] for item in combined}
    seen_urls = {item["url"] for item in combined}

    if len(combined) < 2:
        text = " ".join([story["title"], story["summary"], *paragraphs[:3]])
        for pat, label, kind, domain, url in REFERENCED_SOURCE_PATTERNS:
            if domain in seen_domains or url in seen_urls:
                continue
            if pat.search(text):
                seen_domains.add(domain)
                seen_urls.add(url)
                combined.append({
                    "title": label,
                    "kind": kind,
                    "domain": domain,
                    "url": url,
                    "isDirectLink": False,
                })
            if len(combined) >= 3:
                break

    return combined or None


LOADED_WORDS_EN = (
    "crisis", "crackdown", "slams", "slam", "historic", "landmark", "backlash",
    "surge", "soar", "plunge", "warns", "warn", "threat", "chaos", "clash",
    "collapse", "victory", "blow", "urgent", "controversial", "turmoil", "sweeping",
)
LOADED_WORDS_FR = (
    "crise", "menace", "historique", "colère", "revers", "choc", "alerte",
    "polémique", "offensive", "flambée", "chute", "urgence", "camouflet", "bras de fer",
)

FRAMING_RULES = [
    (
        ("market", "stocks", "inflation", "tariff", "tariffs", "growth", "taxpayer", "gdp", "deficit", "wall street", "marchés", "bourse", "croissance", "contribuable", "déficit", "impôt", "pouvoir d'achat"),
        "Economic & Market Lens",
        "Angle économique & budgétaire",
    ),
    (
        ("workers", "union", "protest", "strike", "families", "refugees", "civilians", "health", "hospital", "rights", "manifestation", "grève", "salariés", "familles", "droits", "santé", "social", "victimes"),
        "Social & Human Impact",
        "Impact social & humain",
    ),
    (
        ("police", "military", "border", "arrest", "court", "law", "ruling", "defense", "security", "sanctions", "arme", "sécurité", "frontière", "justice", "tribunal", "défense", "souveraineté", "fermeté"),
        "Security, Law & Sovereignty",
        "Sécurité, droit & souveraineté",
    ),
    (
        ("summit", "treaty", "talks", "parliament", "vote", "minister", "senate", "election", "coalition", "agreement", "sommet", "traité", "négociation", "parlement", "vote", "accord", "diplomatie", "gouvernement"),
        "Diplomatic & Institutional",
        "Jeu diplomatique & institutionnel",
    ),
]


def _classify_framing(text: str, region: str) -> tuple[str, list[str]]:
    lower = text.lower()
    cue = "Direct News Dispatch" if region != "fr" else "Fait d’actualité direct"
    for keywords, label_en, label_fr in FRAMING_RULES:
        if any(k in lower for k in keywords):
            cue = label_fr if region == "fr" else label_en
            break

    vocab = LOADED_WORDS_FR + LOADED_WORDS_EN if region == "fr" else LOADED_WORDS_EN
    hits: list[str] = []
    for word in vocab:
        if re.search(rf"\b{re.escape(word)}\b", lower):
            hits.append(word)
        if len(hits) >= 3:
            break
    return cue, hits


def build_framing_comparison(story: dict[str, Any]) -> dict[str, Any] | None:
    arts = story.get("articles") or []
    if len(arts) < 2:
        return None

    region = story.get("region", "global")
    candidates: list[tuple[dict[str, Any], str, list[str]]] = []
    for art in arts:
        cue, terms = _classify_framing(f"{art['title']} {art.get('summary', '')}", region)
        candidates.append((art, cue, terms))

    chosen: list[tuple[dict[str, Any], str, list[str]]] = []
    seen_buckets: set[str] = set()
    seen_outlets: set[str] = set()

    # Pass 1: pick highest-contrast representatives across distinct bias buckets
    for art, cue, terms in sorted(candidates, key=lambda item: (0 if item[2] else 1)):
        b = bias_bucket(art["source"]["bias"])
        name = art["source"]["name"]
        if b not in seen_buckets and name not in seen_outlets:
            seen_buckets.add(b)
            seen_outlets.add(name)
            chosen.append((art, cue, terms))
        if len(chosen) >= 4:
            break

    # Pass 2: fill up to 3–4 items with distinct framing cues if available
    for art, cue, terms in candidates:
        if len(chosen) >= 4:
            break
        name = art["source"]["name"]
        if name in seen_outlets:
            continue
        if len(chosen) < 2 or cue not in {c[1] for c in chosen} or terms:
            seen_outlets.add(name)
            chosen.append((art, cue, terms))

    if len(chosen) < 2:
        return None

    items = [
        {
            "sourceName": art["source"]["name"],
            "bias": art["source"]["bias"],
            "country": art["source"].get("country") or "US",
            "framingCue": cue,
            "quote": art["title"],
            "highlightedTerms": terms,
        }
        for art, cue, terms in chosen
    ]

    distinct_cues = list(dict.fromkeys(it["framingCue"] for it in items))
    total_terms = sum(len(it["highlightedTerms"]) for it in items)
    if region == "fr":
        if len(distinct_cues) >= 2:
            overview = f"Angles comparés entre {items[0]['sourceName']} ({distinct_cues[0].lower()}) et {items[1]['sourceName']} ({distinct_cues[1].lower()})."
        elif total_terms > 0:
            overview = f"Comparaison du vocabulaire retenu dans {len(items)} rédactions sur le même fait."
        else:
            overview = f"Les {len(items)} rédactions utilisent des formulations proches centrées sur les faits."
    else:
        if len(distinct_cues) >= 2:
            overview = f"Coverage shifts between {distinct_cues[0].lower()} ({items[0]['sourceName']}) and {distinct_cues[1].lower()} ({items[1]['sourceName']})."
        elif total_terms > 0:
            overview = f"Word-choice intensity compared across {len(items)} outlets covering the same event."
        else:
            overview = f"All {len(items)} compared outlets frame this development in relatively restrained language."

    return {
        "overview": overview,
        "items": items,
    }


def build_country_perspectives(story: dict[str, Any]) -> list[dict[str, Any]] | None:
    arts = story.get("articles") or []
    grouped: dict[str, list[dict[str, Any]]] = {}
    for art in arts:
        country = (art["source"].get("country") or "").strip()
        if not country:
            continue
        grouped.setdefault(country, []).append(art)

    if len(grouped) < 2:
        return None

    region = story.get("region", "global")
    sorted_groups = sorted(grouped.items(), key=lambda kv: len(kv[1]), reverse=True)[:5]
    results: list[dict[str, Any]] = []
    for country, group_arts in sorted_groups:
        outlets = list(dict.fromkeys(a["source"]["name"] for a in group_arts))
        lead_art = group_arts[0]
        if len(group_arts) >= 2 and group_arts[1]["title"] != lead_art["title"]:
            angle_summary = (
                f"{lead_art['source']['name']} (« {lead_art['title']} ») · {group_arts[1]['source']['name']} (« {group_arts[1]['title']} »)"
                if region == "fr"
                else f"{lead_art['source']['name']} (“{lead_art['title']}”) · {group_arts[1]['source']['name']} (“{group_arts[1]['title']}”)"
            )
        else:
            angle_summary = (
                f"{lead_art['source']['name']} : « {lead_art['title']} »"
                if region == "fr"
                else f"{lead_art['source']['name']}: “{lead_art['title']}”"
            )

        results.append({
            "country": country,
            "flag": COUNTRY_FLAGS.get(country, "🌐"),
            "outlets": outlets,
            "articleCount": len(group_arts),
            "angleSummary": angle_summary,
        })

    return results if len(results) >= 2 else None


DATE_CUE_PATTERNS = [
    re.compile(r"\b(Le \d{1,2} (?:janvier|février|mars|avril|mai|juin|juillet|août|septembre|octobre|novembre|décembre)(?: \d{4})?)\b", re.I),
    re.compile(r"\b((?:En|Depuis) (?:19|20)\d{2})\b", re.I),
    re.compile(r"\b(La semaine dernière|Le mois dernier|L’an dernier)\b", re.I),
    re.compile(r"\b(On (?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday|(?:January|February|March|April|May|June|July|August|September|October|November|December) \d{1,2}(?:, \d{4})?))\b", re.I),
    re.compile(r"\b((?:In|Since) (?:19|20)\d{2})\b", re.I),
    re.compile(r"\b(Last (?:week|month|year)|Earlier this (?:week|month))\b", re.I),
]


def _format_short_iso(iso_str: str, include_time: bool = False) -> str:
    try:
        dt = datetime.strptime(iso_str, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
        return dt.strftime("%d %b %Y · %H:%M" if include_time else "%d %b %Y").lstrip("0")
    except Exception:
        return iso_str[:10]


def _extract_dated_background_milestones(
    paragraphs: list[str],
    lead_outlet: str,
    title: str,
) -> list[dict[str, Any]]:
    milestones: list[dict[str, Any]] = []
    seen_labels: set[str] = set()
    norm_title = title.lower()[:50]

    for para in paragraphs[:12]:
        for sent in re.split(r"(?<=[.!?])\s+", para):
            s = sent.strip()
            if len(s) < 45 or len(s) > 190 or s.lower()[:50] == norm_title:
                continue
            for pat in DATE_CUE_PATTERNS:
                m = pat.search(s)
                if m:
                    label = m.group(1).strip()
                    key = label.lower()
                    if key in seen_labels:
                        break
                    seen_labels.add(key)
                    text = s if len(s) <= 145 else s[:142].rsplit(" ", 1)[0] + "…"
                    milestones.append({
                        "dateLabel": label,
                        "text": text,
                        "outlet": lead_outlet,
                    })
                    break
            if len(milestones) >= 2:
                return milestones
    return milestones


def build_story_timelines(
    stories: list[dict[str, Any]],
    all_paragraphs_by_story: dict[str, list[str]],
    archive_path: Path,
    now: datetime,
) -> None:
    archive_entries: list[dict[str, Any]] = []
    if archive_path.exists():
        try:
            archive_entries = json.loads(archive_path.read_text(encoding="utf-8"))
        except Exception:
            archive_entries = []

    cutoff_14d = now - timedelta(days=14)
    max_future = now + timedelta(hours=2)
    fresh_archive: list[dict[str, Any]] = []
    for entry in archive_entries:
        try:
            dt = datetime.strptime(entry["publishedAt"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
            if cutoff_14d <= dt <= max_future:
                entry["_dt"] = dt
                entry["_toks"] = _tokens_for_resume(entry.get("title", ""))
                fresh_archive.append(entry)
        except Exception:
            continue

    for story in stories:
        story_dt = datetime.strptime(story["publishedAt"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
        story_toks = _tokens_for_resume(story["title"])
        milestones: list[dict[str, Any]] = []

        # 1. Past runs from rolling 14-day archive (>= 4h earlier)
        matched_archive: list[tuple[datetime, dict[str, Any]]] = []
        for arch in fresh_archive:
            if arch.get("region") != story["region"]:
                continue
            if (story_dt - arch["_dt"]).total_seconds() < 4 * 3600:
                continue
            inter = len(story_toks & arch["_toks"])
            union = len(story_toks | arch["_toks"])
            if inter >= 2 and union > 0 and (inter / union) >= 0.34:
                matched_archive.append((arch["_dt"], arch))

        matched_archive.sort(key=lambda pair: pair[0])
        for dt, arch in matched_archive[:2]:
            milestones.append({
                "dateLabel": _format_short_iso(arch["publishedAt"]),
                "text": arch["title"],
                "outlet": arch.get("outlet"),
            })

        # 2. Dated background context inside article paragraphs
        if len(milestones) < 2:
            paras = all_paragraphs_by_story.get(story["id"], []) + (story.get("resume") or [])
            bg = _extract_dated_background_milestones(paras, story["leadSource"]["name"], story["title"])
            milestones.extend(bg[: max(0, 2 - len(milestones))])

        # 3. Multi-outlet timing span within today's cluster (>= 60 min apart)
        arts = story.get("articles") or []
        if len(arts) >= 2:
            dated_arts: list[tuple[datetime, dict[str, Any]]] = []
            for a in arts:
                try:
                    adt = datetime.strptime(a["publishedAt"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
                    dated_arts.append((adt, a))
                except Exception:
                    continue
            if len(dated_arts) >= 2:
                dated_arts.sort(key=lambda pair: pair[0])
                earliest_dt, earliest_art = dated_arts[0]
                latest_dt, _ = dated_arts[-1]
                if (latest_dt - earliest_dt).total_seconds() >= 3600 and len(milestones) < 3:
                    milestones.append({
                        "dateLabel": _format_short_iso(earliest_art["publishedAt"], include_time=True),
                        "text": earliest_art["title"],
                        "outlet": earliest_art["source"]["name"],
                    })

        # 4. Current milestone at the end if we have at least 1 prior milestone
        if milestones:
            milestones.append({
                "dateLabel": _format_short_iso(story["publishedAt"], include_time=True),
                "text": story["title"],
                "outlet": story["leadSource"]["name"],
            })
            story["timeline"] = milestones[:4]
        else:
            story["timeline"] = None


def update_rolling_archive(
    stories: list[dict[str, Any]],
    archive_path: Path,
    now: datetime,
) -> None:
    archive_entries: list[dict[str, Any]] = []
    if archive_path.exists():
        try:
            loaded = json.loads(archive_path.read_text(encoding="utf-8"))
            if isinstance(loaded, list):
                archive_entries = loaded
        except Exception:
            archive_entries = []

    cutoff_14d = now - timedelta(days=14)
    max_future = now + timedelta(hours=2)
    fresh_archive: list[dict[str, Any]] = []
    for entry in archive_entries:
        if not isinstance(entry, dict) or not entry.get("title") or not entry.get("publishedAt"):
            continue
        try:
            dt = datetime.strptime(entry["publishedAt"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
            if cutoff_14d <= dt <= max_future:
                entry["_dt"] = dt
                fresh_archive.append(entry)
        except Exception:
            continue

    candidates: list[tuple[datetime, dict[str, Any]]] = []
    for story in stories:
        try:
            sdt = datetime.strptime(story["publishedAt"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
        except Exception:
            sdt = now
        if sdt > max_future:
            sdt = now
        if sdt < cutoff_14d:
            continue
        bb = story.get("biasBreakdown") or {}
        lead = story.get("leadSource") or {}
        arts = story.get("articles") or []
        compact_sources = [
            {
                "t": (a.get("title") or "")[:110],
                "o": (a.get("source") or {}).get("name", ""),
                "b": (a.get("source") or {}).get("bias", "center"),
                "u": a.get("url", ""),
            }
            for a in arts[:3]
            if isinstance(a, dict) and a.get("url")
        ]
        lead_url = arts[0]["url"] if arts and isinstance(arts[0], dict) and arts[0].get("url") else ""
        raw_tldr_val = story.get("tldr")
        tldr_str = " ".join(str(x).strip() for x in raw_tldr_val if str(x).strip()) if isinstance(raw_tldr_val, list) else str(raw_tldr_val or "").strip()
        candidates.append((
            sdt,
            {
                "id": story["id"],
                "title": story["title"],
                "summary": (story.get("summary") or "")[:180],
                "tldr": tldr_str[:240],
                "publishedAt": sdt.strftime("%Y-%m-%dT%H:%M:%SZ"),
                "category": story.get("category", "world"),
                "region": story.get("region", "global"),
                "outlet": lead.get("name", ""),
                "bias": lead.get("bias", "center"),
                "totalSources": int(bb.get("totalSources") or len(arts) or 1),
                "leftShare": int(bb.get("leftShare") or 0),
                "centerShare": int(bb.get("centerShare") or 0),
                "rightShare": int(bb.get("rightShare") or 0),
                "uneCount": int(story.get("uneCount") or 0),
                "url": lead_url,
                "sources": compact_sources,
            },
        ))

    for arch in sorted(fresh_archive, key=lambda e: e["_dt"], reverse=True):
        dt = arch.pop("_dt")
        cleaned = {
            "id": arch.get("id", ""),
            "title": arch["title"],
            "publishedAt": arch["publishedAt"],
            "outlet": arch.get("outlet") or "",
            "region": arch.get("region", "global"),
            "url": arch.get("url", ""),
        }
        for opt_key in (
            "summary", "tldr", "category", "bias",
            "totalSources", "leftShare", "centerShare", "rightShare",
            "uneCount", "sources",
        ):
            if opt_key in arch and arch[opt_key] not in (None, "", []):
                cleaned[opt_key] = arch[opt_key]
        candidates.append((dt, cleaned))

    updated_archive: list[dict[str, Any]] = []
    seen_ids: set[str] = set()
    seen_urls: set[str] = set()
    seen_titles: set[str] = set()
    kept_sigs: list[tuple[datetime, str, set[str]]] = []

    for dt, entry in candidates:
        eid = str(entry.get("id") or "").strip()
        entry_urls = {
            str(u).strip()
            for u in ([entry.get("url")] + [s.get("u") for s in (entry.get("sources") or []) if isinstance(s, dict)])
            if isinstance(u, str) and str(u).strip() and "news.google.com" not in str(u)
        }
        norm_t = re.sub(r"[^a-z0-9à-ÿ]+", " ", entry["title"].lower()).strip()
        if not norm_t:
            continue
        if eid and eid in seen_ids:
            continue
        if entry_urls and (entry_urls & seen_urls):
            continue
        if norm_t in seen_titles:
            continue

        toks = _tokens_for_resume(entry["title"])
        reg = entry.get("region", "global")
        is_near_dup = False
        if len(toks) >= 2:
            for kdt, kreg, ktoks in kept_sigs:
                if kreg != reg:
                    continue
                if abs((kdt - dt).total_seconds()) > 48 * 3600:
                    continue
                inter = len(toks & ktoks)
                union = len(toks | ktoks)
                if inter >= 2 and union > 0 and (inter / union) >= 0.45:
                    is_near_dup = True
                    break
        if is_near_dup:
            continue

        if eid:
            seen_ids.add(eid)
        seen_urls.update(entry_urls)
        seen_titles.add(norm_t)
        kept_sigs.append((dt, reg, toks))
        updated_archive.append(entry)
        if len(updated_archive) >= 1200:
            break

    archive_path.parent.mkdir(parents=True, exist_ok=True)
    archive_path.write_text(json.dumps(updated_archive, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")
    print(f"[info] Updated rolling 14d archive: {len(updated_archive)} unique stories ({archive_path.stat().st_size // 1024} KB)")


_FR_DOMESTIC_RE = re.compile(
    r"\b(france|fran[çc]ais(?:e|es)?|paris|macron|s[ée]nat|assembl[ée]e|matignon|[ée]lys[ée]e|"
    r"le pen|m[ée]lenchon|lisnard|attal|philippe|retailleau|darmanin|barnier|bayrou|lecornu|"
    r"lfi|rn|ps|lr|nu[ñn]ez|kolinka|grenoble|lyon|marseille|clichy|nanterre|lyc[ée]e|"
    r"outre-mer|s[ée]curit[ée] sociale|bercy|pr[ée]sidentielle|municipales|d[ée]partement|"
    r"pr[ée]fecture|gendarmerie|patrimoine|retraites|smic|ch[ôo]mage|imp[ôo]t|budget de l['’][ée]tat)\b",
    re.IGNORECASE,
)
_INTL_NON_FR_RE = re.compile(
    r"\b(trump|poutine|zelensky|ukraine|russie|russe|g20|mar-a-lago|gaza|isra[ëe]l|netanyahou|"
    r"venezuela|raoni|br[ée]sil|lula|cor[ée]e du nord|londres|royaume-uni|britannique|chine|chinois|"
    r"iran|irak|ha[ïi]ti|serbie|saxe-anhalt|allemagne|allemand|inde|nvidia|jensen huang|wall street|"
    r"fbi|pentagone|maison-blanche|maison blanche|états-unis|am[ée]ricain(?:e|s)?|mexique|canada|"
    r"soudan|syrie|liban|libanais(?:e|es)?|beyrouth|y[ée]men|houthi|arabie saoudite|onu)\b",
    re.IGNORECASE,
)
_US_POLITICS_RE = re.compile(
    r"\b(congress|senate|house of representatives|white house|jd vance|vance|boebert|turning point|"
    r"pacific northwest|seattle|washington,?\s*d\.?c\.?|trump|biden|gop|republicans|democrats|pentagon)\b",
    re.IGNORECASE,
)
_FR_TECH_RE = re.compile(r"\b(nvidia|intelligence artificielle|vols habit[ée]s|spatial|openai|google|apple|tesla|semiconductor|starship|spacex|anthropic)\b", re.IGNORECASE)
_FR_BIZ_RE = re.compile(r"\b(bce|billets en euros|inflation|taux directeurs|bourse|stocks?|wall street|markets?|tariff)\b", re.IGNORECASE)


def refine_story_category(story: dict[str, Any]) -> str:
    cat = str(story.get("category") or "world").lower()
    if cat != "france":
        return cat
    text = f"{story.get('title') or ''} {story.get('summary') or ''}"
    has_fr = bool(_FR_DOMESTIC_RE.search(text))
    if story.get("region") != "fr":
        if has_fr and not _US_POLITICS_RE.search(text):
            return "france"
        if _FR_TECH_RE.search(text):
            return "tech"
        if _FR_BIZ_RE.search(text):
            return "business"
        return "world"
    if has_fr:
        return "france"
    if _FR_TECH_RE.search(text):
        return "tech"
    if _FR_BIZ_RE.search(text):
        return "business"
    if _INTL_NON_FR_RE.search(text):
        return "world"
    return cat


def build_stories(
    clusters: list[list[RawArticle]],
    now: datetime,
) -> tuple[list[dict[str, Any]], dict[str, tuple[list[str], str]]]:
    stories: list[dict[str, Any]] = []
    rss_data_by_article_id: dict[str, tuple[list[str], str]] = {}

    for cluster in clusters:
        # Skip hollow Google-News-only clusters that have zero direct RSS publisher URLs
        # (they have no extractable text or summary and frequently pull in SEO comparison sites).
        if all("news.google.com" in a.url for a in cluster):
            continue

        sorted_cluster = sorted(
            cluster,
            key=lambda a: (0 if "news.google.com" not in a.url else 1, -a.published_at.timestamp()),
        )
        lead = pick_lead_article(sorted_cluster)
        lead_dt = lead.published_at

        category_counts = Counter(a.category for a in sorted_cluster)
        primary_category = category_counts.most_common(1)[0][0]

        best_summary = lead.summary
        if not best_summary:
            best_summary = next((a.summary for a in sorted_cluster if a.summary), "")

        all_images = [a.image_url for a in sorted_cluster if a.image_url]
        hd_candidate = next((u for u in all_images if not _looks_low_res_url(u)), None)
        image_url = hd_candidate or (lead.image_url or (all_images[0] if all_images else None))

        breakdown = build_bias_breakdown(sorted_cluster)
        perspective = deterministic_perspective(sorted_cluster, lead)

        cluster_key = "|".join(sorted(a.url for a in sorted_cluster))
        story_id = stable_hash(cluster_key)

        articles_json: list[dict[str, Any]] = []
        for a in sorted_cluster:
            rss_data_by_article_id[a.id] = (a.rss_paragraphs, a.full_rss_text or a.summary)
            is_paywalled = (a.source.get("access") == "paywall") or a.rss_paywall_cue
            articles_json.append(
                {
                    "id": a.id,
                    "title": a.title,
                    "summary": a.summary,
                    "url": a.url,
                    "publishedAt": a.published_at.strftime("%Y-%m-%dT%H:%M:%SZ"),
                    "imageUrl": a.image_url,
                    "source": a.source,
                    "isPaywalled": is_paywalled,
                }
            )

        age_hours = max(0.0, (now - lead_dt).total_seconds() / 3600.0)
        has_rich_open_text = any(
            a.source.get("access") == "free"
            and not a.rss_paywall_cue
            and len(a.rss_paragraphs) >= 3
            for a in sorted_cluster
        )
        has_high_fact_free = any(
            a.source.get("access") == "free"
            and a.source.get("factuality") == "high"
            and "news.google.com" not in a.url
            for a in sorted_cluster
        )
        open_boost = 1.35 if has_rich_open_text else (1.12 if has_high_fact_free else 1.0)
        pop_buckets = sum(
            1 for k in ("leftShare", "centerShare", "rightShare")
            if (breakdown.get(k, 0) or 0) > 0
        )
        total_src = breakdown["totalSources"]
        if total_src >= 3 and pop_buckets >= 2:
            multi_boost = 4.2
        elif total_src >= 2:
            multi_boost = 3.2
        else:
            multi_boost = 0.25

        une_outlets = {
            a.source["name"]
            for a in sorted_cluster
            if a.is_une and (a.une_rank is not None and a.une_rank <= 10)
        }
        une_count = len(une_outlets)
        has_top5_une = any(a.is_une and a.une_rank is not None and a.une_rank <= 5 for a in sorted_cluster)
        is_front_page = une_count >= 2
        if une_count >= 4:
            une_boost = 2.15
        elif une_count == 3:
            une_boost = 1.85
        elif une_count == 2:
            une_boost = 1.50
        elif has_top5_une:
            une_boost = 1.22
        else:
            une_boost = 1.0

        decay_hours = 24.0 if is_front_page else 14.0
        rank_score = (
            math.exp(-age_hours / decay_hours)
            * (1.0 + 0.35 * math.log2(max(1, total_src)))
            * open_boost
            * multi_boost
            * une_boost
        )

        stories.append(
            {
                "_score": rank_score,
                "id": story_id,
                "title": lead.title,
                "summary": best_summary,
                "resume": None,
                "estimatedReadMinutes": _compute_estimated_read_minutes({"summary": best_summary}),
                "briefSourceName": lead.source["name"],
                "briefIsFullText": False,
                "freeArticleUrl": None,
                "freeArticleSourceName": None,
                "category": refine_story_category({"category": primary_category, "region": lead.region, "title": lead.title, "summary": best_summary}),
                "region": lead.region,
                "publishedAt": lead_dt.strftime("%Y-%m-%dT%H:%M:%SZ"),
                "imageUrl": image_url,
                "leadSource": lead.source,
                "articles": articles_json,
                "biasBreakdown": breakdown,
                "perspective": perspective,
                "uneCount": une_count,
                "isFrontPage": is_front_page,
                "visionComparison": None,
                "timeline": None,
                "framingComparison": None,
                "countryPerspectives": None,
                "primarySources": None,
            }
        )

    stories.sort(key=lambda s: s["_score"], reverse=True)

    # Suppress intra-region semantic duplicates before trimming so both FR & Global get full unique slots
    if len(stories) > 1:
        emb_matrix = _embed_texts([f"{s['title']}. {(s.get('summary') or '')[:180]}".strip() for s in stories])
        if emb_matrix is not None:
            emb_sim = emb_matrix @ emb_matrix.T
            stop_all = FR_STOP_WORDS | EN_STOP_WORDS
            ent_list = [_extract_headline_signals(s["title"], stop_all)[1] for s in stories]
            suppressed: set[int] = set()
            for i in range(len(stories)):
                if i in suppressed:
                    continue
                for j in range(i + 1, len(stories)):
                    if j in suppressed:
                        continue
                    if stories[i]["region"] != stories[j]["region"]:
                        continue
                    sim = float(emb_sim[i, j])
                    shared_ents = ent_list[i] & ent_list[j]
                    if sim >= 0.74 or (sim >= 0.63 and len(shared_ents) >= 2):
                        suppressed.add(j)
            if suppressed:
                stories = [s for idx, s in enumerate(stories) if idx not in suppressed]

    # Prioritize multi-source (>=2 sources) clusters; reserve 66 FR (incl. >=44 domestic France) + 42 Global candidates
    # so free AI declutter can prune noise before trimming to 50 FR / 30 Global = 80.
    candidate_cap = MAX_OUTPUT_STORIES + 28
    fr_cand_cap = FR_TARGET_SLOTS + 16
    global_cand_cap = GLOBAL_TARGET_SLOTS + 12
    fr_domestic_cand_floor = FR_DOMESTIC_FLOOR + 8

    trimmed: list[dict[str, Any]] = []
    used_ids: set[str] = set()
    multi_pool = [s for s in stories if s["biasBreakdown"]["totalSources"] >= 2]
    single_fallbacks = [s for s in stories if s["biasBreakdown"]["totalSources"] < 2]

    # 1. Guarantee French domestic/national front-page & political candidates first
    fr_count = 0
    for s in multi_pool:
        if fr_count >= fr_domestic_cand_floor or len(trimmed) >= candidate_cap:
            break
        if s["region"] == "fr" and s.get("category") == "france":
            trimmed.append(s)
            used_ids.add(s["id"])
            fr_count += 1

    # 2. Fill remaining FR & Global candidate quotas in score order
    region_counts: Counter[str] = Counter({"fr": fr_count, "global": 0})
    deferred: list[dict[str, Any]] = []
    for s in multi_pool:
        if s["id"] in used_ids:
            continue
        if len(trimmed) >= candidate_cap:
            break
        reg = s["region"]
        cap = fr_cand_cap if reg == "fr" else global_cand_cap
        if region_counts[reg] >= cap:
            deferred.append(s)
            continue
        region_counts[reg] += 1
        trimmed.append(s)
        used_ids.add(s["id"])

    if len(trimmed) < candidate_cap:
        for s in deferred + single_fallbacks:
            if s["id"] in used_ids:
                continue
            if len(trimmed) >= candidate_cap:
                break
            trimmed.append(s)
            used_ids.add(s["id"])

    trimmed.sort(key=lambda s: s["_score"], reverse=True)
    return trimmed, rss_data_by_article_id


def finalize_story_resumes_and_twins(stories: list[dict[str, Any]]) -> None:
    """Guarantee non-empty resumes, suppress post-enrichment same-region twins, and pair cross-region FR/EN twins."""
    kept: list[dict[str, Any]] = []
    for s in stories:
        resume = [p for p in (s.get("resume") or []) if isinstance(p, str) and p.strip()]
        summary = (s.get("summary") or "").strip()
        if not resume and summary and not has_paywall_cue(summary):
            resume = [summary]
            s["resume"] = resume
            s["briefIsFullText"] = False
            s["estimatedReadMinutes"] = _compute_estimated_read_minutes(s)
        elif not resume and not summary:
            # Drop completely empty headline-only stubs
            continue
        kept.append(s)
    stories[:] = kept

    if len(stories) <= 1:
        return

    emb_matrix = _embed_texts([f"{s['title']}. {(s.get('summary') or '')[:180]}".strip() for s in stories])
    if emb_matrix is None:
        return

    emb_sim = emb_matrix @ emb_matrix.T
    stop_all = FR_STOP_WORDS | EN_STOP_WORDS

    def _ent_prefixes(title: str) -> set[str]:
        _, ents = _extract_headline_signals(title, stop_all)
        return {(e[:4] if len(e) >= 4 else e) for e in ents if e}

    ep_list = [_ent_prefixes(s["title"]) for s in stories]

    # 1. Remove any post-enrichment same-region duplicates (e.g. two FR G20 Miami/Florida clusters)
    # plus cap multi-card event splintering (max 2 cards per region sharing the same event entity anchor).
    generic_ent_prefixes = {"fran", "euro", "etat", "état", "pres", "prés", "gouv", "mini", "mili", "pari", "mond"}
    event_anchor_counts: Counter[tuple[str, str]] = Counter()
    suppressed: set[int] = set()
    for i in range(len(stories)):
        if i in suppressed:
            continue
        reg = stories[i]["region"]
        anchors_i = sorted(e for e in ep_list[i] if len(e) >= 3 and e not in generic_ent_prefixes)
        pair_keys = [f"{a}|{b}" for idx_a, a in enumerate(anchors_i) for b in anchors_i[idx_a + 1:]]
        if "g20" in anchors_i:
            pair_keys.append("g20")
        if any(event_anchor_counts[(reg, k)] >= 2 for k in pair_keys):
            suppressed.add(i)
            continue
        for k in pair_keys:
            event_anchor_counts[(reg, k)] += 1

        for j in range(i + 1, len(stories)):
            if j in suppressed or stories[i]["region"] != stories[j]["region"]:
                continue
            sim = float(emb_sim[i, j])
            if sim >= 0.74 or (sim >= 0.63 and len(ep_list[i] & ep_list[j]) >= 2):
                suppressed.add(j)

    if suppressed:
        keep_indices = [idx for idx in range(len(stories)) if idx not in suppressed]
        stories[:] = [stories[idx] for idx in keep_indices]
        emb_sim = emb_sim[np.ix_(keep_indices, keep_indices)]
        ep_list = [ep_list[idx] for idx in keep_indices]

    # 2. Tag 1-to-1 cross-region FR/EN semantic twins with shared crossRegionPairId
    for s in stories:
        s.pop("crossRegionPairId", None)

    cand_pairs: list[tuple[float, int, int]] = []
    for i in range(len(stories)):
        for j in range(i + 1, len(stories)):
            if stories[i]["region"] == stories[j]["region"]:
                continue
            sim = float(emb_sim[i, j])
            shared = ep_list[i] & ep_list[j]
            if sim >= 0.73 or (sim >= 0.65 and len(shared) >= 2) or (sim >= 0.69 and len(shared) >= 1):
                cand_pairs.append((sim, i, j))

    cand_pairs.sort(reverse=True)
    paired: set[int] = set()
    for _, i, j in cand_pairs:
        if i in paired or j in paired:
            continue
        pair_id = f"pair-{stories[i]['id'][:10]}"
        stories[i]["crossRegionPairId"] = pair_id
        stories[j]["crossRegionPairId"] = pair_id
        paired.add(i)
        paired.add(j)

    known_outlets = _collect_known_outlet_names(stories)
    for s in stories:
        s["category"] = refine_story_category(s)
        _reconcile_story_bias_and_vision(s, known_outlets=known_outlets)


def _fr_translation_cache_path() -> Path:
    return Path(__file__).resolve().parent / "fr_translation_cache.json"


def _load_fr_translation_cache(now_ts: int) -> dict[str, dict[str, Any]]:
    path = _fr_translation_cache_path()
    if not path.exists():
        return {}
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(raw, dict):
            return {}
        cutoff = now_ts - 72 * 3600
        return {
            k: v for k, v in raw.items()
            if isinstance(v, dict) and isinstance(v.get("ts"), (int, float)) and v["ts"] >= cutoff
        }
    except Exception:
        return {}


def _save_fr_translation_cache(cache: dict[str, dict[str, Any]]) -> None:
    try:
        _fr_translation_cache_path().write_text(
            json.dumps(cache, ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8",
        )
    except Exception as exc:
        print(f"[warn] Could not save fr_translation_cache.json: {exc}", file=sys.stderr)


def _story_translation_hash(story: dict[str, Any]) -> str:
    import hashlib
    vc = story.get("visionComparison") or {}
    payload = {
        "title": story.get("title") or "",
        "summary": story.get("summary") or "",
        "tldr": story.get("tldr") or [],
        "resume": story.get("resume") or [],
        "vc": {
            "placementReason": vc.get("placementReason") or "",
            "keyDifference": vc.get("keyDifference") or "",
            "leftVision": vc.get("leftVision") or "",
            "centerVision": vc.get("centerVision") or "",
            "rightVision": vc.get("rightVision") or "",
        },
    }
    return hashlib.sha256(json.dumps(payload, ensure_ascii=False, sort_keys=True).encode("utf-8")).hexdigest()[:24]


def _translate_story_via_deepl(story: dict[str, Any], deepl_key: str) -> tuple[dict[str, Any] | None, bool, str]:
    import httpx
    texts: list[str] = []
    slots: list[tuple[str, int]] = []

    def _add(field: str, val: str, idx: int = 0) -> None:
        clean = str(val or "").strip()
        if clean:
            texts.append(clean)
            slots.append((field, idx))

    _add("title", story.get("title") or "")
    _add("summary", story.get("summary") or "")
    for i, item in enumerate(story.get("tldr") or []):
        _add("tldr", item, i)
    for i, p in enumerate(story.get("resume") or []):
        _add("resume", p, i)
    vc = story.get("visionComparison") or {}
    _add("vc_placementReason", vc.get("placementReason") or "")
    _add("vc_keyDifference", vc.get("keyDifference") or "")
    _add("vc_leftVision", vc.get("leftVision") or "")
    _add("vc_centerVision", vc.get("centerVision") or "")
    _add("vc_rightVision", vc.get("rightVision") or "")

    if not texts:
        return None, False, "empty"

    endpoint = (
        "https://api-free.deepl.com/v2/translate"
        if deepl_key.endswith(":fx")
        else "https://api.deepl.com/v2/translate"
    )
    try:
        with httpx.Client(timeout=25.0) as hclient:
            resp = hclient.post(
                endpoint,
                headers={
                    "Authorization": f"DeepL-Auth-Key {deepl_key}",
                    "Content-Type": "application/json",
                },
                json={
                    "text": texts,
                    "source_lang": "EN",
                    "target_lang": "FR",
                },
            )
        if resp.status_code != 200:
            trip = resp.status_code in (401, 403, 456, 429)
            return None, trip, f"HTTP {resp.status_code}"
        data = resp.json()
        translations = data.get("translations") or []
        if len(translations) != len(texts):
            return None, False, "count_mismatch"
    except Exception as exc:
        return None, False, f"{type(exc).__name__}: {exc}"

    out: dict[str, Any] = {
        "title": "",
        "summary": "",
        "tldr": [],
        "resume": [],
        "visionComparison": {
            "placementReason": None,
            "keyDifference": None,
            "leftVision": None,
            "centerVision": None,
            "rightVision": None,
        },
        "engine": "deepl",
    }
    for (field, _idx), tr_obj in zip(slots, translations):
        txt = str((tr_obj or {}).get("text") or "").strip()
        if field == "title":
            out["title"] = txt
        elif field == "summary":
            out["summary"] = txt
        elif field == "tldr":
            out["tldr"].append(txt)
        elif field == "resume":
            out["resume"].append(txt)
        elif field.startswith("vc_"):
            out["visionComparison"][field[3:]] = txt or None

    if not out["title"] or (len(out["title"]) > 15 and _looks_english_for_fr_story(out["title"])):
        return None, False, "invalid_fr_title"
    return out, False, ""


def _build_fr_translation_prompt(batch: list[dict[str, Any]], wrap_object: bool = False) -> str:
    payload = []
    for s in batch:
        vc = s.get("visionComparison") or {}
        payload.append({
            "id": s["id"],
            "title": s.get("title") or "",
            "summary": s.get("summary") or "",
            "tldr": s.get("tldr") or [],
            "resume": s.get("resume") or [],
            "visionComparison": {
                "placementReason": vc.get("placementReason"),
                "keyDifference": vc.get("keyDifference"),
                "leftVision": vc.get("leftVision"),
                "centerVision": vc.get("centerVision"),
                "rightVision": vc.get("rightVision"),
            },
        })
    format_rule = (
        'Retourne UNIQUEMENT un objet JSON {"items": [...]}'
        if wrap_object
        else "Retourne UNIQUEMENT un tableau JSON [...]"
    )
    return (
        "Traducteur éditorial senior (Courrier international / Le Monde).\n"
        "Traduis fidèlement chaque article de presse de l’anglais vers un français journalistique naturel, fluide et précis.\n"
        "RÈGLES STRICTES :\n"
        "- Ne résume pas et n’omets aucun paragraphe : conserve exactement le même nombre d’éléments dans `tldr` et `resume`.\n"
        "- Conserve les noms propres, sigles, montants et citations.\n"
        "- Garde à `null` tout champ de `visionComparison` qui est `null` en entrée.\n"
        f"{format_rule} avec pour chaque item : "
        "{id, title, summary, tldr, resume, visionComparison: {placementReason, keyDifference, leftVision, centerVision, rightVision}}.\n\n"
        f"Articles:\n{json.dumps(payload, ensure_ascii=False, separators=(',', ':'))}"
    )


def _validate_fr_translation_item(story: dict[str, Any], item: dict[str, Any], engine: str) -> dict[str, Any] | None:
    title = str(item.get("title") or "").strip()
    if not title or (len(title) > 15 and _looks_english_for_fr_story(title)):
        return None
    summary = str(item.get("summary") or "").strip() or title
    raw_tldr = item.get("tldr")
    tldr = [str(x).strip() for x in raw_tldr if str(x).strip()] if isinstance(raw_tldr, list) else []
    raw_resume = item.get("resume")
    resume = [str(x).strip() for x in raw_resume if str(x).strip()] if isinstance(raw_resume, list) else []
    orig_resume = story.get("resume") or []
    if orig_resume and not resume:
        return None

    orig_vc = story.get("visionComparison") or {}
    in_vc = item.get("visionComparison") if isinstance(item.get("visionComparison"), dict) else {}
    vc_out = {
        "placementReason": (str(in_vc.get("placementReason") or "").strip() or None) if orig_vc.get("placementReason") else None,
        "keyDifference": (str(in_vc.get("keyDifference") or "").strip() or None) if orig_vc.get("keyDifference") else None,
        "leftVision": (str(in_vc.get("leftVision") or "").strip() or None) if orig_vc.get("leftVision") else None,
        "centerVision": (str(in_vc.get("centerVision") or "").strip() or None) if orig_vc.get("centerVision") else None,
        "rightVision": (str(in_vc.get("rightVision") or "").strip() or None) if orig_vc.get("rightVision") else None,
    }
    return {
        "title": title,
        "summary": summary,
        "tldr": tldr,
        "resume": resume,
        "visionComparison": vc_out,
        "engine": engine,
    }


def translate_en_stories_to_fr(stories: list[dict[str, Any]]) -> dict[str, Any]:
    """Pre-compute high-quality FR translations for EN stories at $0.00 (DeepL Free -> Free AI waterfall)."""
    en_stories = [s for s in stories if s.get("region") != "fr"]
    if not en_stories:
        return {"translated": 0, "engine": "none"}

    now_ts = int(time.time())
    cache = _load_fr_translation_cache(now_ts)
    to_translate: list[dict[str, Any]] = []
    cache_hits = 0
    engines_used: list[str] = []

    for story in en_stories:
        h = _story_translation_hash(story)
        cached = cache.get(h)
        if cached and isinstance(cached.get("fr"), dict) and cached["fr"].get("title"):
            story["fr"] = cached["fr"]
            cache_hits += 1
            eng = str(cached["fr"].get("engine") or "cache")
            if eng not in engines_used:
                engines_used.append(eng)
        else:
            story["_tr_hash"] = h
            to_translate.append(story)

    translated_new = 0

    # Priority 1: DeepL Free API (if DEEPL_API_KEY secret is configured)
    deepl_key = os.environ.get("DEEPL_API_KEY", "").strip()
    if deepl_key and to_translate:
        remaining: list[dict[str, Any]] = []
        deepl_dead = False
        for story in to_translate:
            if deepl_dead:
                remaining.append(story)
                continue
            fr_obj, trip, err = _translate_story_via_deepl(story, deepl_key)
            if fr_obj:
                story["fr"] = fr_obj
                h = story.pop("_tr_hash", _story_translation_hash(story))
                cache[h] = {"ts": now_ts, "fr": fr_obj}
                translated_new += 1
                if "deepl" not in engines_used:
                    engines_used.append("deepl")
            else:
                remaining.append(story)
                if trip:
                    deepl_dead = True
                    print(f"[info] DeepL translation paused ({err}); falling back to free AI waterfall.")
        to_translate = remaining

    # Priority 2: Free-Tier AI Waterfall ONLY (NEVER paid Gemini calls!)
    if to_translate:
        free_gem_key = os.environ.get("GEMINI_FREE_API_KEY", "").strip()
        groq_key = os.environ.get("GROQ_API_KEY", "").strip()
        or_key = os.environ.get("OPENROUTER_API_KEY", "").strip()

        free_gemini_client = None
        gemini_types = None
        if free_gem_key:
            try:
                from google import genai
                from google.genai import types as g_types
                gemini_types = g_types
                free_gemini_client = genai.Client(api_key=free_gem_key, http_options=g_types.HttpOptions(timeout=45_000))
            except Exception:
                free_gemini_client = None

        groq_disabled = not groq_key
        custom_groq = os.environ.get("SIFT_GROQ_MODEL", "").strip()
        groq_pool = list(dict.fromkeys(([custom_groq] if custom_groq else []) + _discover_groq_models(groq_key))) if groq_key else []
        groq_dead: set[str] = set()
        or_disabled = not or_key
        or_model = os.environ.get("SIFT_OPENROUTER_MODEL", "openrouter/free").strip() or "openrouter/free"

        # Small batches (2 stories) so full article bodies never truncate
        batch_sz = 2
        free_gem_consec_fails = 0
        for b_idx, start in enumerate(range(0, len(to_translate), batch_sz), start=1):
            batch = to_translate[start:start + batch_sz]
            items: list[dict[str, Any]] | None = None
            used_engine = "free-ai"

            if items is None and free_gemini_client is not None and gemini_types is not None:
                if b_idx > 1:
                    time.sleep(4.2)
                prompt_arr = _build_fr_translation_prompt(batch, wrap_object=False)
                resp_txt = _call_gemini_json(
                    free_gemini_client,
                    gemini_types,
                    prompt_arr,
                    temperature=0.15,
                    max_output_tokens=6000,
                    label=f"Gemini Free-Tier FR translation batch {b_idx}",
                    response_schema=None,
                    is_free_tier=True,
                )
                if resp_txt:
                    items = _extract_json_items(resp_txt)
                    free_gem_consec_fails = 0
                    used_engine = "gemini-free"
                else:
                    free_gem_consec_fails += 1
                    if free_gem_consec_fails >= 2:
                        free_gemini_client = None

            if items is None and not groq_disabled:
                avail_groq = [m for m in groq_pool if m not in groq_dead]
                if not avail_groq:
                    groq_disabled = True
                else:
                    if b_idx > 1:
                        time.sleep(2.5)
                    prompt_obj = _build_fr_translation_prompt(batch, wrap_object=True)
                    for cand_groq in avail_groq:
                        raw_res, trip_model, err_msg = _call_openai_compat_json(
                            "https://api.groq.com/openai/v1/chat/completions",
                            groq_key,
                            cand_groq,
                            prompt_obj,
                            timeout=45,
                            max_tokens=4096,
                        )
                        parsed_items = (
                            [x for x in raw_res if isinstance(x, dict)]
                            if isinstance(raw_res, list)
                            else _extract_json_items(json.dumps(raw_res, ensure_ascii=False)) if isinstance(raw_res, dict) else None
                        )
                        if parsed_items:
                            items = parsed_items
                            GEMINI_USAGE["groq_calls"] += 1
                            used_engine = f"groq:{cand_groq}"
                            break
                        if trip_model:
                            groq_dead.add(cand_groq)
                            if "HTTP 401" in err_msg or "HTTP 403" in err_msg:
                                groq_disabled = True
                                break

            if items is None and not or_disabled:
                prompt_obj = _build_fr_translation_prompt(batch, wrap_object=True)
                raw_res, trip, _ = _call_openai_compat_json(
                    "https://openrouter.ai/api/v1/chat/completions",
                    or_key,
                    or_model,
                    prompt_obj,
                    extra_headers={"HTTP-Referer": "https://xeroxprv.github.io/Sift/", "X-Title": "Sift News"},
                    timeout=45,
                    max_tokens=4096,
                )
                parsed_items = (
                    [x for x in raw_res if isinstance(x, dict)]
                    if isinstance(raw_res, list)
                    else _extract_json_items(json.dumps(raw_res, ensure_ascii=False)) if isinstance(raw_res, dict) else None
                )
                if parsed_items:
                    items = parsed_items
                    GEMINI_USAGE["openrouter_calls"] += 1
                    used_engine = "openrouter-free"
                elif trip:
                    or_disabled = True

            if items:
                by_id = {str(it.get("id")): it for it in items if isinstance(it, dict) and it.get("id")}
                for story in batch:
                    it = by_id.get(story["id"])
                    if not it:
                        continue
                    fr_obj = _validate_fr_translation_item(story, it, used_engine)
                    if fr_obj:
                        story["fr"] = fr_obj
                        h = story.pop("_tr_hash", _story_translation_hash(story))
                        cache[h] = {"ts": now_ts, "fr": fr_obj}
                        translated_new += 1
                        if used_engine not in engines_used:
                            engines_used.append(used_engine)

    for story in stories:
        story.pop("_tr_hash", None)

    if translated_new or cache_hits:
        _save_fr_translation_cache(cache)

    total_translated = sum(1 for s in en_stories if isinstance(s.get("fr"), dict))
    eng_label = ", ".join(engines_used) if engines_used else "none"
    print(
        f"[info] EN->FR translation: {total_translated}/{len(en_stories)} EN stories ready "
        f"(new={translated_new}, cache_hits={cache_hits}, engines={eng_label})."
    )
    return {"translated": total_translated, "new": translated_new, "cacheHits": cache_hits, "engine": eng_label}


def main() -> int:
    _reset_gemini_usage()
    parser = argparse.ArgumentParser(description="Build Sift news feed.json from RSS sources.")
    parser.add_argument(
        "--sources",
        type=Path,
        default=Path(__file__).with_name("sources.json"),
        help="Path to sources.json",
    )
    parser.add_argument(
        "--directory",
        type=Path,
        default=Path(__file__).with_name("outlet_directory.json"),
        help="Path to outlet_directory.json",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=Path(__file__).resolve().parent.parent / "docs" / "feed.json",
        help="Output path for feed.json",
    )
    args = parser.parse_args()

    sources = json.loads(args.sources.read_text(encoding="utf-8"))
    directory = json.loads(args.directory.read_text(encoding="utf-8")) if args.directory.exists() else {}
    now = datetime.now(timezone.utc)

    raw_articles: list[RawArticle] = []
    ok_feeds = 0
    failed_feeds: list[tuple[str, str]] = []

    with ThreadPoolExecutor(max_workers=16) as pool:
        direct_futures = [pool.submit(fetch_single_feed, src, now) for src in sources]
        gnews_futures = [
            pool.submit(fetch_google_news_cluster_feed, reg, cat, url, directory, now)
            for reg, cat, url in GOOGLE_NEWS_CLUSTER_FEEDS
        ]

        for fut in as_completed(direct_futures):
            src_id, items, err = fut.result()
            if err:
                failed_feeds.append((src_id, err))
            else:
                ok_feeds += 1
                raw_articles.extend(items)

        for fut in as_completed(gnews_futures):
            raw_articles.extend(fut.result())

    for src_id, err in sorted(failed_feeds):
        print(f"[warn] Feed '{src_id}' failed: {err}", file=sys.stderr)

    deduped = deduplicate_articles(raw_articles)
    print(f"[info] Direct feeds OK: {ok_feeds}/{len(sources)} | Raw articles: {len(raw_articles)} | Deduped: {len(deduped)}")

    clusters: list[list[RawArticle]] = []
    for region in ("global", "fr"):
        region_articles = [a for a in deduped if a.region == region]
        clusters.extend(cluster_region_articles(region_articles, region))

    prev_stories_by_id: dict[str, dict[str, Any]] = {}
    if args.output.exists():
        try:
            prev_payload = json.loads(args.output.read_text(encoding="utf-8"))
            for prev_story in prev_payload.get("stories") or []:
                if isinstance(prev_story, dict) and isinstance(prev_story.get("id"), str):
                    prev_stories_by_id[prev_story["id"]] = prev_story
        except Exception:
            prev_stories_by_id = {}

    approved_urls: set[str] = set()
    for ps in prev_stories_by_id.values():
        approved_urls.update(_story_non_gnews_urls(ps))
    for ce in _load_enrich_cache(int(now.timestamp())).values():
        for u in ce.get("urls") or []:
            if isinstance(u, str) and u:
                approved_urls.add(u)

    stories, rss_data_by_article_id = build_stories(clusters, now)
    declutter_stories_with_free_ai(stories, approved_urls)
    # Trim cleanly to 50 FR (with >=36 strict France domestic floor) + 30 Global = 80 before scraping HTML
    if len(stories) > MAX_OUTPUT_STORIES:
        selected: list[dict[str, Any]] = []
        selected_ids: set[str] = set()
        fr_dom_count = 0
        for s in stories:
            if fr_dom_count >= FR_DOMESTIC_FLOOR or len(selected) >= MAX_OUTPUT_STORIES:
                break
            if s["region"] == "fr" and s.get("category") == "france":
                selected.append(s)
                selected_ids.add(s["id"])
                fr_dom_count += 1

        reg_c: Counter[str] = Counter({"fr": fr_dom_count, "global": 0})
        overflow: list[dict[str, Any]] = []
        for s in stories:
            if s["id"] in selected_ids:
                continue
            if len(selected) >= MAX_OUTPUT_STORIES:
                break
            reg = s["region"]
            cap = FR_TARGET_SLOTS if reg == "fr" else GLOBAL_TARGET_SLOTS
            if reg_c[reg] >= cap:
                overflow.append(s)
                continue
            reg_c[reg] += 1
            selected.append(s)
            selected_ids.add(s["id"])

        for s in overflow:
            if len(selected) >= MAX_OUTPUT_STORIES:
                break
            if s["id"] not in selected_ids:
                selected.append(s)
                selected_ids.add(s["id"])

        selected.sort(key=lambda s: s.get("_score", 0.0), reverse=True)
        stories = selected

    for s in stories:
        s.pop("_score", None)

    all_paragraphs_by_story, primary_links_by_story = populate_story_resumes(stories, rss_data_by_article_id)
    verify_story_resumes_with_gemini(stories, all_paragraphs_by_story, prev_stories_by_id)
    archive_path = args.output.parent / "archive.json"
    build_story_timelines(stories, all_paragraphs_by_story, archive_path, now)

    for story in stories:
        story["tldr"] = build_deterministic_tldr(
            story["summary"],
            story.get("resume") or [],
            story["title"],
        )
        story["visionComparison"] = build_article_vision_comparison(
            story["title"],
            story["summary"],
            story.get("resume") or [],
            story["region"],
            story["leadSource"],
            story["articles"],
        )
        story["framingComparison"] = build_framing_comparison(story)
        story["countryPerspectives"] = build_country_perspectives(story)
        story["primarySources"] = detect_referenced_primary_sources(
            story,
            all_paragraphs_by_story.get(story["id"], []) + (story.get("resume") or []),
            primary_links_by_story.get(story["id"], []),
        )

    enrich_top_stories_with_gemini(stories, prev_stories_by_id)
    for story in stories:
        story.pop("_articleExcerpts", None)
    finalize_story_resumes_and_twins(stories)
    tr_telemetry = translate_en_stories_to_fr(stories)
    update_rolling_archive(stories, archive_path, now)

    models_used = ", ".join(GEMINI_USAGE["models"]) or DEFAULT_GEMINI_MODEL
    rate_in, rate_out = 0.25, 1.50
    for key, rates in _GEMINI_PRICING_PER_1M.items():
        if key in (GEMINI_USAGE["last_model"] or DEFAULT_GEMINI_MODEL):
            rate_in, rate_out = rates
            break
    discount = 0.5 if GEMINI_USAGE.get("batch_calls", 0) == GEMINI_USAGE["calls"] and GEMINI_USAGE["calls"] > 0 else 1.0
    est_usd = (
        GEMINI_USAGE["prompt_tokens"] * rate_in * discount
        + (GEMINI_USAGE["candidates_tokens"] + GEMINI_USAGE["thoughts_tokens"]) * rate_out * discount
    ) / 1_000_000.0
    pricing_note = " (50% Batch API)" if discount < 1.0 else ""
    print(
        f"[info] Gemini usage: {GEMINI_USAGE['prompt_tokens']} in / "
        f"{GEMINI_USAGE['candidates_tokens']} out / {GEMINI_USAGE['thoughts_tokens']} thinking "
        f"tokens across {GEMINI_USAGE['calls']} calls "
        f"(~${est_usd:.4f} USD at ${rate_in * discount:.3f}/${rate_out * discount:.2f} per 1M{pricing_note}; model={models_used})"
    )

    multi_count = sum(1 for s in stories if s["biasBreakdown"]["totalSources"] >= 2)
    max_sources = max((s["biasBreakdown"]["totalSources"] for s in stories), default=0)
    print(f"[info] Output stories: {len(stories)} (multi-source clusters: {multi_count}, max outlets in a story: {max_sources})")

    payload = {
        "generatedAt": now.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "storyCount": len(stories),
        "meta": {
            "aiTelemetry": {
                "freeGeminiCalls": GEMINI_USAGE["free_tier_calls"],
                "groqCalls": GEMINI_USAGE["groq_calls"],
                "openrouterCalls": GEMINI_USAGE["openrouter_calls"],
                "paidGeminiCalls": GEMINI_USAGE["calls"],
                "cacheHits": GEMINI_USAGE["cache_hits"],
                "enrichedStories": GEMINI_USAGE["enriched_total"],
                "translatedEnStories": tr_telemetry.get("translated", 0),
                "translationEngine": tr_telemetry.get("engine", "none"),
                "estimatedPaidGeminiCostUsd": round(est_usd, 5),
            }
        },
        "stories": stories,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"[info] Wrote {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
