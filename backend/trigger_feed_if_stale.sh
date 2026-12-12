#!/usr/bin/env bash
set -euo pipefail

GH_BIN="/opt/homebrew/bin/gh"
if [[ ! -x "$GH_BIN" ]]; then
  GH_BIN="$(command -v gh || true)"
fi
if [[ -z "$GH_BIN" ]]; then
  echo "[warn] gh CLI not found" >&2
  exit 0
fi

# Check live feed age first so we never double-trigger within 75 minutes
AGE_OK=$(/usr/bin/python3 - <<'PY'
import json, urllib.request
from datetime import datetime, timezone
try:
    url = "https://raw.githubusercontent.com/xeroxprv/Sift/main/docs/feed.json"
    req = urllib.request.Request(url, headers={"User-Agent": "SiftTrigger/1.0"})
    with urllib.request.urlopen(req, timeout=10) as r:
        gen = json.loads(r.read().decode("utf-8")).get("generatedAt", "")
    dt = datetime.strptime(gen, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
    age_min = (datetime.now(timezone.utc) - dt).total_seconds() / 60.0
    print("SKIP" if age_min < 75 else "RUN")
except Exception:
    print("RUN")
PY
)

if [[ "$AGE_OK" == "SKIP" ]]; then
  echo "[info] $(date -u +'%Y-%m-%dT%H:%M:%SZ') Feed is fresh (<75 min), skipping dispatch."
  exit 0
fi

echo "[info] $(date -u +'%Y-%m-%dT%H:%M:%SZ') Triggering update_feed.yml via workflow_dispatch..."
"$GH_BIN" workflow run update_feed.yml --repo xeroxprv/Sift
