# Sift Telemetry & Feedback Worker

Lightweight Cloudflare Worker (free tier) powering:
1. **In-app Feedback Tickets** (`POST /ticket`) -> creates labeled GitHub Issues on `xeroxprv/Sift` without requiring users to log in to GitHub (rate-limited to 5 tickets/hour/IP).
2. **Privacy-friendly Active User Stats** (`POST /ping` & `GET /stats`) -> stores only hashed anonymous install IDs (`SHA-256` prefix) per UTC day for `24h`, `7d`, `30d`, `90d`, and `All-time` timelines across iOS & PWA.

## 5-Minute Setup

```bash
cd worker
npm install -g wrangler
wrangler login
wrangler kv namespace create SIFT_STATS
# Copy the returned namespace id into worker/wrangler.toml
wrangler secret put GITHUB_TOKEN
# Paste a fine-grained GitHub PAT with Issues: Read & Write on xeroxprv/Sift
wrangler deploy
```

After `wrangler deploy`, copy the Worker URL (e.g. `https://sift-telemetry.<subdomain>.workers.dev`) into:
- `ios/Sift/Services/FeedbackService.swift` (`telemetryBaseURL`)
- `docs/app.js` (`SIFT_TELEMETRY_URL`)
- GitHub Actions repository variable `SIFT_TELEMETRY_URL` (for the live README dashboard).
