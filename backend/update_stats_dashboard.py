#!/usr/bin/env python3
"""
Fetches Sift active-user telemetry & GitHub feedback issue counts,
writes docs/stats.json + docs/assets/stats-timeline.svg, and updates
the live Stats Dashboard section in README.md.
"""

from __future__ import annotations

import datetime as dt
import json
import os
import re
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
README_PATH = ROOT / "README.md"
STATS_JSON_PATH = ROOT / "docs" / "stats.json"
CHART_SVG_PATH = ROOT / "docs" / "assets" / "stats-timeline.svg"

OWNER = os.environ.get("GITHUB_REPOSITORY_OWNER", "xeroxprv")
REPO = os.environ.get("GITHUB_REPOSITORY", "xeroxprv/Sift").split("/")[-1]
TELEMETRY_URL = os.environ.get("SIFT_TELEMETRY_URL", "").strip().rstrip("/")
GITHUB_TOKEN = os.environ.get("GITHUB_TOKEN", "").strip()


def fetch_json(url: str, headers: dict[str, str] | None = None) -> dict | list | None:
    req = urllib.request.Request(url, headers=headers or {})
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as exc:
        print(f"Warning: failed to fetch {url}: {exc}")
        return None


def default_stats() -> dict:
    today = dt.datetime.now(dt.timezone.utc).date()
    series = [
        {"date": (today - dt.timedelta(days=i)).isoformat(), "total": 0, "ios": 0, "pwa": 0}
        for i in range(29, -1, -1)
    ]
    return {
        "generatedAt": dt.datetime.now(dt.timezone.utc).isoformat(),
        "source": "baseline",
        "timelines": {
            "last24h": {"total": 0, "ios": 0, "pwa": 0},
            "last7d": {"total": 0, "ios": 0, "pwa": 0},
            "last30d": {"total": 0, "ios": 0, "pwa": 0},
            "last90d": {"total": 0, "ios": 0, "pwa": 0},
            "allTime": {"total": 0, "ios": 0, "pwa": 0},
        },
        "ticketsTotal": 0,
        "dailySeries": series,
    }


def fetch_feedback_issue_counts() -> tuple[int, int]:
    headers = {"Accept": "application/vnd.github+json", "User-Agent": "sift-stats-bot"}
    if GITHUB_TOKEN:
        headers["Authorization"] = f"Bearer {GITHUB_TOKEN}"
    open_issues = fetch_json(
        f"https://api.github.com/repos/{OWNER}/{REPO}/issues?labels=feedback&state=open&per_page=100",
        headers=headers,
    )
    closed_issues = fetch_json(
        f"https://api.github.com/repos/{OWNER}/{REPO}/issues?labels=feedback&state=closed&per_page=100",
        headers=headers,
    )
    open_count = len(open_issues) if isinstance(open_issues, list) else 0
    closed_count = len(closed_issues) if isinstance(closed_issues, list) else 0
    return open_count, closed_count


def render_svg_chart(daily_series: list[dict]) -> str:
    width, height = 760, 220
    pad_l, pad_r, pad_t, pad_b = 44, 18, 26, 36
    plot_w = width - pad_l - pad_r
    plot_h = height - pad_t - pad_b

    series = daily_series[-30:] if daily_series else []
    max_val = max([max(d.get("total", 0), d.get("ios", 0), d.get("pwa", 0)) for d in series] + [5])
    n = max(len(series), 2)

    def pt_x(idx: int) -> float:
        return pad_l + (idx / max(n - 1, 1)) * plot_w

    def pt_y(val: float) -> float:
        return pad_t + plot_h - (val / max_val) * plot_h

    def polyline(key: str) -> str:
        return " ".join(f"{pt_x(i):.1f},{pt_y(d.get(key, 0)):.1f}" for i, d in enumerate(series))

    grid_lines = []
    for step in range(4):
        frac = step / 3
        y = pad_t + plot_h * (1 - frac)
        val = int(round(max_val * frac))
        grid_lines.append(
            f'<line x1="{pad_l}" y1="{y:.1f}" x2="{width - pad_r}" y2="{y:.1f}" '
            f'stroke="#E4E1DA" stroke-dasharray="3 3" stroke-width="1"/>'
            f'<text x="{pad_l - 8}" y="{y + 4:.1f}" text-anchor="end" '
            f'font-family="ui-monospace,SFMono-Regular,Menlo,monospace" font-size="10" fill="#686763">{val}</text>'
        )

    x_labels = []
    if series:
        for idx in [0, len(series) // 2, len(series) - 1]:
            if 0 <= idx < len(series):
                label = series[idx]["date"][5:]
                x_labels.append(
                    f'<text x="{pt_x(idx):.1f}" y="{height - 12}" text-anchor="middle" '
                    f'font-family="ui-monospace,SFMono-Regular,Menlo,monospace" font-size="10" fill="#686763">{label}</text>'
                )

    total_pts = polyline("total")
    ios_pts = polyline("ios")
    pwa_pts = polyline("pwa")

    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}" width="{width}" height="{height}" role="img" aria-label="Sift 30-day Active Users">
  <rect width="{width}" height="{height}" rx="12" fill="#FAF9F6" stroke="#E4E1DA"/>
  <text x="{pad_l}" y="18" font-family="-apple-system,BlinkMacSystemFont,Segoe UI,sans-serif" font-size="11" font-weight="700" fill="#121214" letter-spacing="0.8">ACTIVE USERS · LAST 30 DAYS</text>
  <g transform="translate({width - 210}, 10)" font-family="-apple-system,BlinkMacSystemFont,Segoe UI,sans-serif" font-size="10" fill="#5C5B57">
    <circle cx="0" cy="4" r="3.5" fill="#121214"/><text x="8" y="8">Total</text>
    <circle cx="52" cy="4" r="3.5" fill="#56739C"/><text x="60" y="8">iOS</text>
    <circle cx="96" cy="4" r="3.5" fill="#B5695B"/><text x="104" y="8">PWA</text>
  </g>
  {''.join(grid_lines)}
  {''.join(x_labels)}
  {f'<polyline fill="none" stroke="#56739C" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" points="{ios_pts}"/>' if series else ''}
  {f'<polyline fill="none" stroke="#B5695B" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" points="{pwa_pts}"/>' if series else ''}
  {f'<polyline fill="none" stroke="#121214" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" points="{total_pts}"/>' if series else ''}
</svg>
"""


def update_readme(stats: dict, open_tickets: int, closed_tickets: int) -> None:
    tl = stats["timelines"]
    updated_at = stats.get("generatedAt", "")[:19].replace("T", " ") + " UTC"

    block = f"""<!-- SIFT_STATS_START -->
## Sift Live Telemetry & Feedback Dashboard

> Updated: **{updated_at}** · [Interactive Stats Page](https://xeroxprv.github.io/Sift/stats.html) · [Feedback Tickets](https://github.com/{OWNER}/{REPO}/issues?q=label%3Afeedback)

| Timeline | Total Active Users | iOS | PWA |
| :--- | :---: | :---: | :---: |
| **Last 24h** | {tl['last24h']['total']} | {tl['last24h']['ios']} | {tl['last24h']['pwa']} |
| **Last 7 days** | {tl['last7d']['total']} | {tl['last7d']['ios']} | {tl['last7d']['pwa']} |
| **Last 30 days** | {tl['last30d']['total']} | {tl['last30d']['ios']} | {tl['last30d']['pwa']} |
| **Last 90 days** | {tl['last90d']['total']} | {tl['last90d']['ios']} | {tl['last90d']['pwa']} |
| **All-time** | {tl['allTime']['total']} | {tl['allTime']['ios']} | {tl['allTime']['pwa']} |

- **Feedback Tickets:** {open_tickets} open · {closed_tickets} closed

![Sift 30-day Active Users](docs/assets/stats-timeline.svg)
<!-- SIFT_STATS_END -->"""

    existing = README_PATH.read_text(encoding="utf-8") if README_PATH.exists() else ""
    pattern = re.compile(r"<!-- SIFT_STATS_START -->.*?<!-- SIFT_STATS_END -->", re.DOTALL)
    if pattern.search(existing):
        new_text = pattern.sub(block, existing)
    else:
        header = "# Sift News & Politics\n\n" if not existing.strip() else existing.rstrip() + "\n\n"
        new_text = header + block + "\n"
    README_PATH.write_text(new_text, encoding="utf-8")


def main() -> None:
    stats = None
    if TELEMETRY_URL:
        stats_url = TELEMETRY_URL if "script.google.com" in TELEMETRY_URL else f"{TELEMETRY_URL}/stats"
        fetched = fetch_json(stats_url)
        if isinstance(fetched, dict) and "timelines" in fetched:
            stats = fetched
            stats["source"] = "worker"

    if stats is None:
        if STATS_JSON_PATH.exists():
            try:
                stats = json.loads(STATS_JSON_PATH.read_text(encoding="utf-8"))
            except json.JSONDecodeError:
                stats = default_stats()
        else:
            stats = default_stats()

    open_tickets, closed_tickets = fetch_feedback_issue_counts()
    stats["ticketsOpen"] = open_tickets
    stats["ticketsClosed"] = closed_tickets

    STATS_JSON_PATH.parent.mkdir(parents=True, exist_ok=True)
    STATS_JSON_PATH.write_text(json.dumps(stats, indent=2) + "\n", encoding="utf-8")

    CHART_SVG_PATH.parent.mkdir(parents=True, exist_ok=True)
    CHART_SVG_PATH.write_text(render_svg_chart(stats.get("dailySeries", [])), encoding="utf-8")

    update_readme(stats, open_tickets, closed_tickets)
    print(f"Updated stats dashboard (source={stats.get('source', 'baseline')}, open={open_tickets}, closed={closed_tickets})")


if __name__ == "__main__":
    main()
