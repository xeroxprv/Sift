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
import hashlib
import json
import math
import os
import re
import sys
import urllib.parse
import urllib.request
from collections import Counter
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import feedparser
from bs4 import BeautifulSoup
from sklearn.cluster import AgglomerativeClustering
from sklearn.feature_extraction.text import TfidfVectorizer

USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
FEED_TIMEOUT_SECONDS = 8
MAX_ARTICLE_AGE_HOURS = 48
MAX_OUTPUT_STORIES = 130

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
)

PROMO_OUTLET_BLOCKLIST = {
    "lifehacker", "wirecutter", "vogue", "gq", "cosmopolitan",
    "rolling stone", "buzzfeed", "tom's guide", "tomsguide", "macrumors",
    "9to5mac", "9to5toys", "dealabs", "clubic", "journal du geek",
    "les numériques", "01net", "frandroid",
}

PROMO_URL_SUBSTRINGS = (
    "/deals/", "/shopping/", "/coupons/", "/bons-plans/", "/bon-plan/",
    "/guide-achat/", "/guides-d-achat/", "/comparatif/", "/sponsored/",
    "/partner/", "/affiliat", "/black-friday", "/cyber-monday",
    "/prime-day", "/horoscope", "/loterie", "/euromillions", "/quinte",
)

PROMO_TEXT_REGEX = re.compile(
    r"black friday|cyber monday|prime day|french days|\bbons?\s+plans?\b|"
    r"ventes?\s+flash|codes?\s+promo|gift guide|buying guide|"
    r"guide d['’]achat|sélection shopping|steeply discounted|\bon sale\b|"
    r"save \$\d|\d+%\s*off\b|lowest price|price drop|best .* deals|"
    r"apple deals|official .* offer|à saisir|prix cassé|à petit prix|"
    r"à moins de \d+\s*€|à \d+\s*€|en promotion|profite d['’]une remise|"
    r"\bsoldé|\bsponsored\b|sponsorisé|partenariat|contenu partenaire|"
    r"advertorial|\bhoroscope\b|euromillions|\bloto\b|\bquinté\b",
    re.IGNORECASE,
)


def is_promotional_or_junk(title: str, summary: str, url: str, outlet_name: str) -> bool:
    outlet_l = outlet_name.strip().lower()
    if any(b in outlet_l for b in PROMO_OUTLET_BLOCKLIST):
        return True
    url_l = url.lower()
    if any(sub in url_l for sub in PROMO_URL_SUBSTRINGS):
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


def clean_html(raw: str | None) -> str:
    if not raw:
        return ""
    soup1 = BeautifulSoup(raw, "html.parser")
    text = soup1.get_text(" ", strip=True)
    if "<" in text and ">" in text:
        soup2 = BeautifulSoup(text, "html.parser")
        text = soup2.get_text(" ", strip=True)
    text = re.sub(r"»\s*LIRE AUSSI\s*[-–—:]\s*[^.!?]+[.!?]?", " ", text, flags=re.IGNORECASE)
    text = re.sub(r"\bÀ lire aussi\s*[:–—-]\s*[^.!?]+[.!?]?", " ", text, flags=re.IGNORECASE)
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
    }

    for entry in parsed.entries[:30]:
        title = clean_html(entry.get("title"))
        link = (entry.get("link") or "").strip()
        if not title or not link.startswith("http"):
            continue

        published_dt = parse_entry_datetime(entry) or now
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
        full_rss_text = raw_full[:3000].strip()

        summary_text = clean_html(raw_summary)
        if not summary_text and content_blocks:
            summary_text = clean_html(content_blocks[0])
        if summary_text.lower() == title.lower():
            summary_text = ""
        summary_text = truncate_summary(summary_text)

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
            continue
        seen_urls.add(art.url)
        if norm_title:
            seen_titles[norm_title] = art
        unique.append(art)
    return unique


def cluster_region_articles(articles: list[RawArticle], region: str) -> list[list[RawArticle]]:
    if not articles:
        return []

    # Cluster direct RSS + Google News lead articles via TF-IDF cosine similarity,
    # then attach Google News sibling articles sharing gnews_cluster_id.
    clusterables = [a for a in articles if a.gnews_cluster_id is None or a.gnews_is_lead]
    siblings_by_gid: dict[str, list[RawArticle]] = {}
    for art in articles:
        if art.gnews_cluster_id and not art.gnews_is_lead:
            siblings_by_gid.setdefault(art.gnews_cluster_id, []).append(art)

    if len(clusterables) <= 1:
        base_groups = [clusterables] if clusterables else []
    else:
        stop_words = list(FR_STOP_WORDS | EN_STOP_WORDS) if region == "fr" else list(EN_STOP_WORDS)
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
        clustering = AgglomerativeClustering(
            n_clusters=None,
            distance_threshold=0.68,
            metric="cosine",
            linkage="average",
        )
        labels = clustering.fit_predict(matrix.toarray())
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
    factuality_rank = {"high": 0, "mostly_factual": 1, "mixed": 2}
    bias_rank = {"center": 0, "lean_left": 1, "lean_right": 1, "left": 2, "right": 2}

    def score(art: RawArticle) -> tuple[int, int, int, int, float]:
        is_direct = 0 if "news.google.com" not in art.url else 1
        return (
            is_direct,
            bias_rank.get(art.source["bias"], 2),
            factuality_rank.get(art.source["factuality"], 2),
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


def assess_article_stand(
    title: str,
    summary: str,
    resume_paras: list[str],
    baseline_bias: str,
) -> str:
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

    left_hits = sum(1 for c in left_cues if c in text)
    right_hits = sum(1 for c in right_cues if c in text)

    order = ["left", "lean_left", "center", "lean_right", "right"]
    idx = order.index(baseline_bias) if baseline_bias in order else 2

    if left_hits >= right_hits + 2 and idx > 0:
        idx -= 1
    elif right_hits >= left_hits + 2 and idx < 4:
        idx += 1
    return order[idx]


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

    # Ensure the bucket where the lead article is placed always reflects what this article actually says
    placed_bucket = bias_bucket(placed_bias)
    if placed_bucket == "left" and not left_vision:
        left_vision = f"{lead_source['name']} (« {title} ») : {lead_claim}" if region == "fr" else f"{lead_source['name']} (“{title}”) — {lead_claim}"
    elif placed_bucket == "center" and not center_vision:
        center_vision = f"{lead_source['name']} (« {title} ») : {lead_claim}" if region == "fr" else f"{lead_source['name']} (“{title}”) — {lead_claim}"
    elif placed_bucket == "right" and not right_vision:
        right_vision = f"{lead_source['name']} (« {title} ») : {lead_claim}" if region == "fr" else f"{lead_source['name']} (“{title}”) — {lead_claim}"

    bias_labels_fr = {
        "left": "Gauche", "lean_left": "Centre gauche", "center": "Centre",
        "lean_right": "Centre droit", "right": "Droite",
    }
    bias_labels_en = {
        "left": "Left", "lean_left": "Lean Left", "center": "Center",
        "lean_right": "Lean Right", "right": "Right",
    }

    if region == "fr":
        placed_str = bias_labels_fr.get(placed_bias, "Centre")
        if lead_claim:
            key_diff = f"Positionné à {placed_str} d’après son propos : {lead_claim}"
        else:
            key_diff = f"Cet article de {lead_source['name']} adopte un angle {placed_str} centré sur « {title} »."
    else:
        placed_str = bias_labels_en.get(placed_bias, "Center")
        if lead_claim:
            key_diff = f"Placed in {placed_str} based on what it states: {lead_claim}"
        else:
            key_diff = f"This {lead_source['name']} piece takes a {placed_str} framing centered on “{title}”."

    return {
        "placedBias": placed_bias,
        "keyDifference": key_diff,
        "leftVision": left_vision,
        "centerVision": center_vision,
        "rightVision": right_vision,
        "isAIGenerated": False,
    }


def enrich_top_stories_with_gemini(stories: list[dict[str, Any]]) -> None:
    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not api_key:
        return

    multi_source = [s for s in stories if s["biasBreakdown"]["totalSources"] >= 3][:20]
    if not multi_source:
        return

    try:
        from google import genai
        from google.genai import types
    except Exception as exc:
        print(f"[warn] google-genai unavailable, skipping LLM synthesis: {exc}", file=sys.stderr)
        return

    client = genai.Client(api_key=api_key)
    payload = [
        {
            "id": s["id"],
            "leadOutlet": s["leadSource"]["name"],
            "leadBrief": " ".join((s.get("resume") or [s["summary"]])[:2]),
            "articles": [
                {
                    "outlet": a["source"]["name"],
                    "bias": a["source"]["bias"],
                    "title": a["title"],
                    "summary": a["summary"],
                }
                for a in s["articles"][:10]
            ],
        }
        for s in multi_source
    ]

    prompt = (
        "You are a neutral news editor. Base your analysis STRICTLY on what the articles actually say—never invent generic textbook ideology.\n"
        "For each story cluster below, return a JSON array where each element has:\n"
        "- id: exact cluster id\n"
        "- neutralTitle: concise, factual headline\n"
        "- neutralOverview: 2 crisp neutral sentences summarizing consensus facts\n"
        "- resume: array of 3 concise paragraphs summarizing all key facts from the articles\n"
        "- visionComparison: object with:\n"
        "  - placedBias: one of left, lean_left, center, lean_right, right based on the stand and framing of the lead article\n"
        "  - keyDifference: 1-2 sentences explaining the lead article's concrete stand and how outlets in the cluster differ in what they emphasize\n"
        "  - leftVision: 1-2 sentences summarizing what the Left/Lean-Left articles actually reported or argued (or null if none covered it)\n"
        "  - centerVision: 1-2 sentences summarizing what the Center articles actually reported (or null if none covered it)\n"
        "  - rightVision: 1-2 sentences summarizing what the Right/Lean-Right articles actually reported or argued (or null if none covered it)\n"
        "Preserve the language of the story (French for French stories, English for English stories).\n\n"
        f"Clusters:\n{json.dumps(payload, ensure_ascii=False)}"
    )

    try:
        response = client.models.generate_content(
            model="gemini-2.5-flash",
            contents=prompt,
            config=types.GenerateContentConfig(
                response_mime_type="application/json",
                temperature=0.2,
            ),
        )
        items = json.loads(response.text or "[]")
        by_id = {item["id"]: item for item in items if isinstance(item, dict) and "id" in item}
        valid_biases = {"left", "lean_left", "center", "lean_right", "right"}
        for story in multi_source:
            enriched = by_id.get(story["id"])
            if not enriched:
                continue
            if enriched.get("neutralTitle"):
                story["title"] = str(enriched["neutralTitle"]).strip()
            if enriched.get("neutralOverview"):
                story["summary"] = str(enriched["neutralOverview"]).strip()
            if isinstance(enriched.get("resume"), list) and enriched["resume"]:
                clean_resume = [str(p).strip() for p in enriched["resume"] if str(p).strip()]
                if clean_resume:
                    story["resume"] = clean_resume
            vc = enriched.get("visionComparison")
            if isinstance(vc, dict) and vc.get("keyDifference"):
                placed = str(vc.get("placedBias") or story["leadSource"]["bias"]).strip()
                if placed not in valid_biases:
                    placed = story["leadSource"]["bias"]
                story["visionComparison"] = {
                    "placedBias": placed,
                    "keyDifference": str(vc["keyDifference"]).strip(),
                    "leftVision": str(vc["leftVision"]).strip() if vc.get("leftVision") else None,
                    "centerVision": str(vc["centerVision"]).strip() if vc.get("centerVision") else None,
                    "rightVision": str(vc["rightVision"]).strip() if vc.get("rightVision") else None,
                    "isAIGenerated": True,
                }
        print(f"[info] Enriched {len(by_id)} multi-source stories with Gemini 2.5 Flash.")
    except Exception as exc:
        print(f"[warn] Gemini synthesis failed, using article-grounded fallback: {exc}", file=sys.stderr)


def _is_substantive_paragraph(text: str) -> bool:
    if len(text) < 65 or len(text) > 950:
        return False
    lower = text.lower()
    return not any(tok in lower for tok in BOILERPLATE_TOKENS)


def _split_into_paragraphs(text: str) -> list[str]:
    text = re.sub(r"\s+", " ", text).strip()
    if len(text) <= 280:
        return [text] if text else []
    sentences = re.split(r"(?<=[.!?])\s+", text)
    chunks: list[str] = []
    buf = ""
    for sent in sentences:
        sent = sent.strip()
        if not sent:
            continue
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


def _extract_article_data(url: str) -> tuple[list[str], str | None, list[dict[str, Any]]]:
    if "news.google.com" in url:
        return [], None, []

    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
            "Accept-Language": "fr-FR,fr;q=0.9,en-US;q=0.8,en;q=0.7",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=4.5) as resp:
            raw = resp.read()
    except Exception:
        return [], None, []

    html = raw.decode("utf-8", errors="ignore")
    soup = BeautifulSoup(html, "html.parser")

    og_meta = soup.find("meta", attrs={"property": "og:image"}) or soup.find("meta", attrs={"name": "twitter:image"})
    hd_image = upgrade_image_url(og_meta.get("content") if og_meta else None)

    primary_links: list[dict[str, Any]] = []
    seen_primary_urls: set[str] = set()
    link_root = soup.find("article") or soup.find("main") or soup
    for a_tag in link_root.find_all("a", href=True):
        href = urllib.parse.urljoin(url, str(a_tag.get("href") or "").strip())
        if href in seen_primary_urls:
            continue
        item = _classify_primary_link(href, a_tag.get_text(" ", strip=True))
        if item:
            seen_primary_urls.add(href)
            primary_links.append(item)
            if len(primary_links) >= 4:
                break

    paragraphs: list[str] = []
    for script in soup.find_all("script", type="application/ld+json"):
        raw_json = script.string or ""
        if "articleBody" not in raw_json:
            continue
        try:
            data = json.loads(raw_json)
            nodes = data if isinstance(data, list) else [data]
            for node in nodes:
                if isinstance(node, dict) and isinstance(node.get("articleBody"), str):
                    body = re.sub(r"\s+", " ", node["articleBody"]).strip()
                    paragraphs.extend(p for p in _split_into_paragraphs(body) if _is_substantive_paragraph(p))
        except Exception:
            continue

    if len(paragraphs) < 3:
        for tag in soup(["script", "style", "nav", "footer", "header", "aside", "form", "figcaption", "button"]):
            tag.decompose()
        container = soup.find("article") or soup
        for p in container.find_all("p"):
            txt = clean_html(p.get_text(" ", strip=True))
            if _is_substantive_paragraph(txt):
                paragraphs.append(txt)
            if len(paragraphs) >= 18:
                break
        if len(paragraphs) < 3 and container is not soup:
            for p in soup.find_all("p"):
                txt = clean_html(p.get_text(" ", strip=True))
                if _is_substantive_paragraph(txt):
                    paragraphs.append(txt)
                if len(paragraphs) >= 18:
                    break

    return paragraphs, hd_image, primary_links


def _tokens_for_resume(text: str) -> set[str]:
    all_stop = EN_STOP_WORDS | FR_STOP_WORDS
    words = re.findall(r"[a-zà-ÿ0-9]{4,}", text.lower())
    return {w for w in words if w not in all_stop}


def _select_resume_paragraphs(candidates: list[str], title: str, lead_summary: str) -> list[str]:
    unique: list[str] = []
    seen_sigs: set[str] = set()
    for para in candidates:
        clean = re.sub(r"\s+", " ", para).strip()
        if len(clean) < 50:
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

    if len(unique) <= 4:
        return unique

    anchor = _tokens_for_resume(f"{title} {lead_summary}")
    scored: list[tuple[int, float]] = []
    for idx, para in enumerate(unique):
        p_toks = _tokens_for_resume(para)
        overlap = (len(p_toks & anchor) / max(1, len(anchor))) if anchor else 0.0
        pos_boost = max(0.0, 1.0 - idx * 0.14)
        scored.append((idx, overlap * 1.6 + pos_boost))

    top_idxs = {idx for idx, _ in sorted(scored, key=lambda x: x[1], reverse=True)[:4]}
    chosen: list[str] = []
    total_chars = 0
    for idx, para in enumerate(unique):
        if idx in top_idxs:
            if total_chars > 1100 and len(chosen) >= 2:
                break
            chosen.append(para)
            total_chars += len(para)
    return chosen


def populate_story_resumes(
    stories: list[dict[str, Any]],
    full_texts_by_story: dict[str, list[str]],
) -> tuple[dict[str, list[str]], dict[str, list[dict[str, Any]]]]:
    urls_to_fetch: dict[str, list[str]] = {}
    for story in stories:
        rss_paras: list[str] = []
        for txt in full_texts_by_story.get(story["id"], []):
            rss_paras.extend(_split_into_paragraphs(txt))
        rss_selected = _select_resume_paragraphs(rss_paras, story["title"], story["summary"])
        total_rss_chars = sum(len(p) for p in rss_selected)
        direct_urls = [a["url"] for a in story["articles"] if "news.google.com" not in a["url"]][:2]

        needs_resume = len(rss_selected) < 3 or total_rss_chars < 420
        needs_hd_image = _looks_low_res_url(story.get("imageUrl"))

        if not needs_resume:
            story["resume"] = rss_selected
        if (needs_resume or needs_hd_image) and direct_urls:
            urls_to_fetch[story["id"]] = direct_urls if needs_resume else direct_urls[:1]

    fetched_by_url: dict[str, tuple[list[str], str | None, list[dict[str, Any]]]] = {}
    unique_urls = sorted({u for urls in urls_to_fetch.values() for u in urls})
    if unique_urls:
        with ThreadPoolExecutor(max_workers=24) as pool:
            future_map = {pool.submit(_extract_article_data, url): url for url in unique_urls}
            for fut in as_completed(future_map):
                url = future_map[fut]
                fetched_by_url[url] = fut.result()

    all_paragraphs_by_story: dict[str, list[str]] = {}
    primary_links_by_story: dict[str, list[dict[str, Any]]] = {}
    for story in stories:
        candidates: list[str] = []
        hd_images: list[str] = []
        collected_primary: list[dict[str, Any]] = []
        seen_primary: set[str] = set()
        for url in urls_to_fetch.get(story["id"], []):
            paras, og_img, p_links = fetched_by_url.get(url, ([], None, []))
            candidates.extend(paras)
            if og_img:
                hd_images.append(og_img)
            for pl in p_links:
                if pl["url"] not in seen_primary and len(collected_primary) < 4:
                    seen_primary.add(pl["url"])
                    collected_primary.append(pl)

        if hd_images and _looks_low_res_url(story.get("imageUrl")):
            story["imageUrl"] = hd_images[0]

        for txt in full_texts_by_story.get(story["id"], []):
            candidates.extend(_split_into_paragraphs(txt))

        all_paragraphs_by_story[story["id"]] = candidates
        primary_links_by_story[story["id"]] = collected_primary

        if not story.get("resume"):
            if not candidates and story["summary"]:
                candidates.append(story["summary"])
            selected = _select_resume_paragraphs(candidates, story["title"], story["summary"])
            story["resume"] = selected or ([story["summary"]] if story["summary"] else [])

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
    fresh_archive: list[dict[str, Any]] = []
    for entry in archive_entries:
        try:
            dt = datetime.strptime(entry["publishedAt"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
            if dt >= cutoff_14d:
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

    # Update rolling archive
    seen_titles: set[str] = set()
    updated_archive: list[dict[str, Any]] = []
    for story in stories:
        norm_t = re.sub(r"[^a-z0-9à-ÿ]+", " ", story["title"].lower()).strip()
        if norm_t and norm_t not in seen_titles:
            seen_titles.add(norm_t)
            updated_archive.append({
                "id": story["id"],
                "title": story["title"],
                "publishedAt": story["publishedAt"],
                "outlet": story["leadSource"]["name"],
                "region": story["region"],
            })

    for arch in sorted(fresh_archive, key=lambda e: e["_dt"], reverse=True):
        norm_t = re.sub(r"[^a-z0-9à-ÿ]+", " ", arch.get("title", "").lower()).strip()
        if norm_t and norm_t not in seen_titles:
            seen_titles.add(norm_t)
            updated_archive.append({
                "id": arch.get("id", ""),
                "title": arch["title"],
                "publishedAt": arch["publishedAt"],
                "outlet": arch.get("outlet"),
                "region": arch.get("region", "global"),
            })
        if len(updated_archive) >= 500:
            break

    archive_path.parent.mkdir(parents=True, exist_ok=True)
    archive_path.write_text(json.dumps(updated_archive, indent=2, ensure_ascii=False), encoding="utf-8")


def build_stories(clusters: list[list[RawArticle]], now: datetime) -> tuple[list[dict[str, Any]], dict[str, list[str]]]:
    stories: list[dict[str, Any]] = []
    full_texts_by_story: dict[str, list[str]] = {}

    for cluster in clusters:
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
        full_texts_by_story[story_id] = [
            a.full_rss_text or a.summary for a in sorted_cluster if (a.full_rss_text or a.summary)
        ]

        articles_json = [
            {
                "id": a.id,
                "title": a.title,
                "summary": a.summary,
                "url": a.url,
                "publishedAt": a.published_at.strftime("%Y-%m-%dT%H:%M:%SZ"),
                "imageUrl": a.image_url,
                "source": a.source,
            }
            for a in sorted_cluster
        ]

        age_hours = max(0.0, (now - lead_dt).total_seconds() / 3600.0)
        rank_score = math.exp(-age_hours / 10.0) * (1.0 + 0.30 * math.log2(max(1, len(sorted_cluster))))

        stories.append(
            {
                "_score": rank_score,
                "id": story_id,
                "title": lead.title,
                "summary": best_summary,
                "resume": None,
                "category": primary_category,
                "region": lead.region,
                "publishedAt": lead_dt.strftime("%Y-%m-%dT%H:%M:%SZ"),
                "imageUrl": image_url,
                "leadSource": lead.source,
                "articles": articles_json,
                "biasBreakdown": breakdown,
                "perspective": perspective,
                "visionComparison": None,
                "timeline": None,
                "framingComparison": None,
                "countryPerspectives": None,
                "primarySources": None,
            }
        )

    stories.sort(key=lambda s: s["_score"], reverse=True)
    trimmed = stories[:MAX_OUTPUT_STORIES]
    for s in trimmed:
        s.pop("_score", None)
    return trimmed, full_texts_by_story


def main() -> int:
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

    stories, full_texts_by_story = build_stories(clusters, now)
    all_paragraphs_by_story, primary_links_by_story = populate_story_resumes(stories, full_texts_by_story)
    archive_path = args.output.parent / "archive.json"
    build_story_timelines(stories, all_paragraphs_by_story, archive_path, now)

    for story in stories:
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

    enrich_top_stories_with_gemini(stories)

    multi_count = sum(1 for s in stories if s["biasBreakdown"]["totalSources"] >= 2)
    max_sources = max((s["biasBreakdown"]["totalSources"] for s in stories), default=0)
    print(f"[info] Output stories: {len(stories)} (multi-source clusters: {multi_count}, max outlets in a story: {max_sources})")

    payload = {
        "generatedAt": now.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "storyCount": len(stories),
        "stories": stories,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"[info] Wrote {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
