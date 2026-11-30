#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

export PATH="/Users/orlanloison/.local/bin:/opt/homebrew/bin:$PATH"

if git diff --quiet && git diff --cached --quiet && [ -z "$(git ls-files --others --exclude-standard)" ]; then
  echo "→ Pulling latest changes from GitHub..."
  git pull --rebase -X ours origin main || true
fi

echo "→ Fetching & clustering latest stories across 66 sources + Google News..."
uv run --project backend python backend/pipeline.py --output docs/feed.json

cp docs/feed.json ios/Sift/Resources/seed_feed.json
cp backend/outlet_directory.json docs/outlet_directory.json
cp backend/outlet_directory.json ios/Sift/Resources/outlet_directory.json
cp backend/sources.json ios/Sift/Resources/sources.json

echo "→ Publishing latest stories to GitHub..."
git add -A
if ! git diff --cached --quiet; then
  git commit -m "Publish latest Sift stories ($(date -u +'%Y-%m-%d %H:%M UTC'))"
  git pull --rebase -X ours origin main || true
  git push origin main
  echo "✓ Latest stories pushed live to https://xeroxprv.github.io/Sift/"
else
  echo "✓ Feed is already up to date."
fi
