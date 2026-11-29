# Sift — Minimalist Editorial News & Perspective Reader

**Sift** is a \$0, ad-free news reader with both a **native SwiftUI iOS app** and a **GitHub Pages PWA** so friends can install it on any iPhone or Android phone from a single link.

---

## Share With Friends via GitHub Pages (Option 3 — \$0, No 7-Day Limit)

Everything needed for the live web/PWA app lives in `docs/` (`index.html`, `styles.css`, `app.js`, `sw.js`, `manifest.webmanifest`, icons, and `feed.json`).

1. Create a new repository on GitHub (e.g. `sift-news`) and push this folder:
   ```sh
   cd /Users/orlanloison/.gemini/antigravity/scratch/sift-news
   git add .
   git commit -m "Initial Sift app and PWA"
   git remote add origin https://github.com/<your-username>/sift-news.git
   git push -u origin main
   ```
2. On GitHub, go to **Settings → Pages**:
   - **Source:** `Deploy from a branch`
   - **Branch:** `main`, folder **`/docs`** → click **Save**.
3. *(Optional)* In **Settings → Secrets and variables → Actions**, add `GEMINI_API_KEY` from Google AI Studio (free tier) so GitHub Actions refreshes `docs/feed.json` every 3 hours with Gemini summaries.
4. Share `https://<your-username>.github.io/sift-news/` with your friends:
   - **iPhone (Safari):** Open the link → tap **Share** → **Add to Home Screen**.
   - **Android (Chrome):** Open the link → tap **⋮** → **Install app**.

---

## Native iOS App (`ios/Sift.xcodeproj`)

- Open `ios/Sift.xcodeproj` in Xcode, select your Team + connected iPhone, and press **`Cmd + R`**.
- Pull-to-refresh fetches and clusters live RSS directly on-device, or you can paste your GitHub Pages `feed.json` URL in **Settings** inside the app.
