(() => {
  "use strict";

  const STORAGE_KEYS = {
    feedCache: "sift.pwa.feedCache.v3",
    saved: "sift.pwa.savedStories.v1",
    liveStories: "sift.pwa.liveStories.v1",
    researchCache: "sift.pwa.researchCache.v1",
    balance: "sift.pwa.readingBalance.v1",
    settings: "sift.pwa.settings.v1",
    installDismissed: "sift.pwa.installDismissed.v1",
    briefDate: "sift.pwa.briefDate.v1",
    briefReadIds: "sift.pwa.briefReadIds.v1"
  };

  const COUNTRY_FLAGS = {
    US: "🇺🇸", UK: "🇬🇧", France: "🇫🇷", Germany: "🇩🇪", Qatar: "🇶🇦",
    EU: "🇪🇺", Canada: "🇨🇦", Japan: "🇯🇵", Israel: "🇮🇱", Australia: "🇦🇺",
    India: "🇮🇳", "Hong Kong": "🇭🇰", Ireland: "🇮🇪", Spain: "🇪🇸", Italy: "🇮🇹",
    Switzerland: "🇨🇭", Belgium: "🇧🇪", Brazil: "🇧🇷", Argentina: "🇦🇷",
    Portugal: "🇵🇹", International: "🌐"
  };

  const BIAS_ORDER = ["left", "lean_left", "center", "lean_right", "right"];
  const BIAS_LABELS = {
    left: "Left",
    lean_left: "Lean Left",
    center: "Center",
    lean_right: "Lean Right",
    right: "Right"
  };
  const FACTUALITY_LABELS = {
    high: "High Factuality",
    mostly_factual: "Mostly Factual",
    mixed: "Mixed Factuality"
  };

  const state = {
    stories: [],
    liveStories: loadJSON(STORAGE_KEYS.liveStories, []),
    researchCache: loadJSON(STORAGE_KEYS.researchCache, {}),
    outletDirectory: {},
    generatedAt: "",
    activeTab: "today",
    filter: "All",
    searchQuery: "",
    searchAngle: "All",
    isGeneratingLive: false,
    liveSearchError: "",
    researchLoadingId: null,
    researchError: "",
    researchFilter: "All",
    editingResearchQuery: false,
    customResearchQuery: "",
    activeStoryId: null,
    briefIndex: 0,
    briefOpen: false,
    briefReadIds: loadTodayBriefIds(),
    savedStories: loadJSON(STORAGE_KEYS.saved, []),
    readingBalance: loadJSON(STORAGE_KEYS.balance, { left: 0, center: 0, right: 0 }),
    settings: Object.assign(
      { showBiasInFeed: true, includeFrenchNews: true, theme: "auto" },
      loadJSON(STORAGE_KEYS.settings, {})
    )
  };

  function todayDateKey() {
    return new Date().toISOString().slice(0, 10);
  }

  function loadTodayBriefIds() {
    try {
      if (localStorage.getItem(STORAGE_KEYS.briefDate) === todayDateKey()) {
        return JSON.parse(localStorage.getItem(STORAGE_KEYS.briefReadIds) || "[]");
      }
      localStorage.setItem(STORAGE_KEYS.briefDate, todayDateKey());
      localStorage.setItem(STORAGE_KEYS.briefReadIds, "[]");
    } catch {}
    return [];
  }

  function markBriefRead(id) {
    if (!id) return;
    if (!state.briefReadIds.includes(id)) {
      state.briefReadIds.push(id);
      localStorage.setItem(STORAGE_KEYS.briefDate, todayDateKey());
      saveJSON(STORAGE_KEYS.briefReadIds, state.briefReadIds);
    }
  }

  function loadJSON(key, fallback) {
    try {
      const raw = localStorage.getItem(key);
      return raw ? JSON.parse(raw) : fallback;
    } catch {
      return fallback;
    }
  }

  function saveJSON(key, value) {
    try {
      localStorage.setItem(key, JSON.stringify(value));
    } catch {
      // ignore storage quota errors
    }
  }

  function escapeHTML(str) {
    return String(str || "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function biasBucket(bias) {
    if (bias === "left" || bias === "lean_left") return "left";
    if (bias === "right" || bias === "lean_right") return "right";
    return "center";
  }

  function biasColorVar(bias) {
    const b = biasBucket(bias);
    if (b === "left") return "var(--bias-left)";
    if (b === "right") return "var(--bias-right)";
    return "var(--bias-center)";
  }

  function inferCountry(domain = "", name = "", region = "") {
    const d = String(domain || "").toLowerCase().trim();
    const n = String(name || "").toLowerCase().trim();
    if (region === "fr" || d.endsWith(".fr") || d.endsWith(".gouv.fr") || n.includes("france") || n === "afp" || n.includes("bfm") || n.includes("le monde") || n.includes("le figaro")) return "France";
    if (d.endsWith(".co.uk") || d.endsWith(".gov.uk") || d.endsWith(".uk") || ["bbc.", "theguardian.", "ft.com", "economist.", "telegraph.", "independent.", "sky.com"].some((k) => d.includes(k))) return "UK";
    if (d.endsWith(".de") || d.includes("dw.com") || d.includes("spiegel")) return "Germany";
    if (d.includes("aljazeera")) return "Qatar";
    if (d.endsWith(".europa.eu") || d.endsWith(".eu") || d.includes("euronews") || d.includes("politico.eu")) return "EU";
    if (d.endsWith(".ca") || d.includes("cbc.ca") || d.includes("theglobeandmail") || d.includes("nationalpost")) return "Canada";
    if (d.endsWith(".au") || d.includes("abc.net.au")) return "Australia";
    if (d.endsWith(".jp") || d.includes("nhk.or.jp") || d.includes("japantimes") || d.includes("nikkei")) return "Japan";
    if (d.endsWith(".il") || d.includes("haaretz") || d.includes("timesofisrael") || d.includes("jpost")) return "Israel";
    if (d.endsWith(".in") || d.includes("thehindu") || d.includes("ndtv") || d.includes("indiatimes")) return "India";
    if (d.includes("scmp.com")) return "Hong Kong";
    if (d.endsWith(".ie") || d.includes("irishtimes") || d.includes("rte.ie")) return "Ireland";
    if (d.endsWith(".es")) return "Spain";
    if (d.endsWith(".it")) return "Italy";
    if (d.endsWith(".ch")) return "Switzerland";
    if (d.endsWith(".be")) return "Belgium";
    if (d.endsWith(".br")) return "Brazil";
    if (d.endsWith(".ar")) return "Argentina";
    if (d.endsWith(".pt")) return "Portugal";
    if (d.endsWith(".int") || d.includes("reuters.com")) return "International";
    return "US";
  }

  function countryFlag(country) {
    return COUNTRY_FLAGS[country] || "🌐";
  }

  function lookupOutletInDirectory(outletName, sourceUrl = "") {
    const clean = String(outletName || "").replace(/\s+/g, " ").trim();
    const key = clean.toLowerCase();
    let urlHost = "";
    try {
      if (sourceUrl) {
        urlHost = new URL(sourceUrl).hostname.toLowerCase().replace(/^www\./, "");
      }
    } catch {}

    const dir = state.outletDirectory || {};
    const makeFromEntry = (entry) => ({
      id: entry.domain,
      name: entry.name,
      domain: entry.domain,
      bias: entry.bias || "center",
      factuality: entry.factuality || "mostly_factual",
      ownership: entry.ownership || "Independent media",
      country: entry.country || inferCountry(entry.domain, entry.name)
    });

    if (dir[key]) return makeFromEntry(dir[key]);
    const stripped = key.replace(/\.(com|fr|co\.uk|org|net)$/, "").trim();
    if (dir[stripped]) return makeFromEntry(dir[stripped]);

    for (const [dirKey, entry] of Object.entries(dir)) {
      if (dirKey.length >= 5 && (dirKey.includes(key) || key.includes(dirKey))) {
        return makeFromEntry(entry);
      }
    }

    let inferredBias = "center";
    if (/fox|breitbart|newsmax|daily wire|daily mail|valeurs|cnews|jdd/.test(key)) inferredBias = "right";
    else if (/msnbc|huffpost|vox|jacobin|libération|humanité|mediapart/.test(key)) inferredBias = "left";
    else if (/figaro|echos|échos|telegraph|wsj|wall street/.test(key)) inferredBias = "lean_right";
    else if (/guardian|nytimes|new york times|lemonde|le monde|cnn|npr/.test(key)) inferredBias = "lean_left";

    const slug = key.replace(/[^a-z0-9]+/g, "") || "outlet";
    const domain = urlHost || `${slug}.news`;
    return {
      id: slug,
      name: clean,
      domain,
      bias: inferredBias,
      factuality: "mostly_factual",
      ownership: "Independent media",
      country: inferCountry(domain, clean)
    };
  }

  const LOADED_WORDS_EN = [
    "crisis", "crackdown", "slams", "slam", "historic", "landmark", "backlash",
    "surge", "soar", "plunge", "warns", "warn", "threat", "chaos", "clash",
    "collapse", "victory", "blow", "urgent", "controversial", "turmoil", "sweeping"
  ];
  const LOADED_WORDS_FR = [
    "crise", "menace", "historique", "colère", "revers", "choc", "alerte",
    "polémique", "offensive", "flambée", "chute", "urgence", "camouflet", "bras de fer"
  ];
  const FRAMING_RULES = [
    [["market", "stocks", "inflation", "tariff", "tariffs", "growth", "taxpayer", "gdp", "deficit", "wall street", "marchés", "bourse", "croissance", "contribuable", "déficit", "impôt", "pouvoir d'achat"], "Economic & Market Lens", "Angle économique & budgétaire"],
    [["workers", "union", "protest", "strike", "families", "refugees", "civilians", "health", "hospital", "rights", "manifestation", "grève", "salariés", "familles", "droits", "santé", "social", "victimes"], "Social & Human Impact", "Impact social & humain"],
    [["police", "military", "border", "arrest", "court", "law", "ruling", "defense", "security", "sanctions", "arme", "sécurité", "frontière", "justice", "tribunal", "défense", "souveraineté", "fermeté"], "Security, Law & Sovereignty", "Sécurité, droit & souveraineté"],
    [["summit", "treaty", "talks", "parliament", "vote", "minister", "senate", "election", "coalition", "agreement", "sommet", "traité", "négociation", "parlement", "vote", "accord", "diplomatie", "gouvernement"], "Diplomatic & Institutional", "Jeu diplomatique & institutionnel"]
  ];

  function classifyFraming(text, region) {
    const lower = String(text || "").toLowerCase();
    let cue = region === "fr" ? "Fait d’actualité direct" : "Direct News Dispatch";
    for (const [kws, enLabel, frLabel] of FRAMING_RULES) {
      if (kws.some((k) => lower.includes(k))) {
        cue = region === "fr" ? frLabel : enLabel;
        break;
      }
    }
    const vocab = region === "fr" ? [...LOADED_WORDS_FR, ...LOADED_WORDS_EN] : LOADED_WORDS_EN;
    const highlightedTerms = [];
    for (const w of vocab) {
      const esc = w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
      if (new RegExp(`\\b${esc}\\b`, "i").test(lower)) highlightedTerms.push(w);
      if (highlightedTerms.length >= 3) break;
    }
    return { cue, highlightedTerms };
  }

  function buildFramingComparison(story) {
    const arts = story.articles || [];
    if (arts.length < 2) return null;
    const region = story.region || "global";
    const candidates = arts.map((art) => {
      const { cue, highlightedTerms } = classifyFraming(`${art.title} ${art.summary || ""}`, region);
      return { art, cue, highlightedTerms };
    });

    const chosen = [];
    const seenBuckets = new Set();
    const seenOutlets = new Set();
    const prioritized = [...candidates].sort((a, b) => (b.highlightedTerms.length > 0 ? 1 : 0) - (a.highlightedTerms.length > 0 ? 1 : 0));

    for (const c of prioritized) {
      const b = biasBucket(c.art.source?.bias);
      const name = c.art.source?.name || "";
      if (!seenBuckets.has(b) && !seenOutlets.has(name)) {
        seenBuckets.add(b);
        seenOutlets.add(name);
        chosen.push(c);
      }
      if (chosen.length >= 4) break;
    }
    for (const c of candidates) {
      if (chosen.length >= 4) break;
      const name = c.art.source?.name || "";
      if (seenOutlets.has(name)) continue;
      if (chosen.length < 2 || !chosen.some((x) => x.cue === c.cue) || c.highlightedTerms.length > 0) {
        seenOutlets.add(name);
        chosen.push(c);
      }
    }
    if (chosen.length < 2) return null;

    const items = chosen.map((c) => ({
      sourceName: c.art.source?.name || "",
      bias: c.art.source?.bias || "center",
      country: c.art.source?.country || inferCountry(c.art.source?.domain, c.art.source?.name, region),
      framingCue: c.cue,
      quote: c.art.title,
      highlightedTerms: c.highlightedTerms
    }));
    const distinctCues = [...new Set(items.map((i) => i.framingCue))];
    const totalTerms = items.reduce((acc, i) => acc + i.highlightedTerms.length, 0);

    let overview;
    if (region === "fr") {
      overview = distinctCues.length >= 2
        ? `Angles comparés entre ${items[0].sourceName} (${distinctCues[0].toLowerCase()}) et ${items[1].sourceName} (${distinctCues[1].toLowerCase()}).`
        : totalTerms > 0
          ? `Comparaison du vocabulaire retenu dans ${items.length} rédactions sur le même fait.`
          : `Les ${items.length} rédactions utilisent des formulations proches centrées sur les faits.`;
    } else {
      overview = distinctCues.length >= 2
        ? `Coverage shifts between ${distinctCues[0].toLowerCase()} (${items[0].sourceName}) and ${distinctCues[1].toLowerCase()} (${items[1].sourceName}).`
        : totalTerms > 0
          ? `Word-choice intensity compared across ${items.length} outlets covering the same event.`
          : `All ${items.length} compared outlets frame this development in relatively restrained language.`;
    }
    return { overview, items };
  }

  function buildCountryPerspectives(story) {
    const arts = story.articles || [];
    const grouped = new Map();
    for (const art of arts) {
      const c = art.source?.country || inferCountry(art.source?.domain, art.source?.name, story.region);
      if (!grouped.has(c)) grouped.set(c, []);
      grouped.get(c).push(art);
    }
    if (grouped.size < 2) return null;

    const isFr = story.region === "fr";
    return [...grouped.entries()]
      .sort((a, b) => b[1].length - a[1].length)
      .slice(0, 5)
      .map(([country, list]) => {
        const outlets = [...new Set(list.map((a) => a.source?.name).filter(Boolean))];
        const first = list[0];
        let angleSummary;
        if (list.length >= 2 && list[1].title !== first.title) {
          angleSummary = isFr
            ? `${first.source.name} (« ${first.title} ») · ${list[1].source.name} (« ${list[1].title} »)`
            : `${first.source.name} (“${first.title}”) · ${list[1].source.name} (“${list[1].title}”)`;
        } else {
          angleSummary = isFr
            ? `${first.source.name} : « ${first.title} »`
            : `${first.source.name}: “${first.title}”`;
        }
        return {
          country,
          flag: countryFlag(country),
          outlets,
          articleCount: list.length,
          angleSummary
        };
      });
  }

  const REFERENCED_PRIMARY_PATTERNS = [
    [/\bsupreme court\b|\bscotus\b/i, "US Supreme Court Opinions", "Court / Legislation", "supremecourt.gov", "https://www.supremecourt.gov/opinions/opinions.aspx"],
    [/\b(?:sec filing|10-k|8-k|securities and exchange commission)\b/i, "SEC EDGAR Filings", "Central Bank / Regulator", "sec.gov", "https://www.sec.gov/edgar/searchedgar/companysearch"],
    [/\bcongress(?:ional)?\b|\bsenate bill\b|\bhouse bill\b/i, "US Congress Legislation", "Court / Legislation", "congress.gov", "https://www.congress.gov/search"],
    [/\bfederal reserve\b|\bfomc\b/i, "Federal Reserve Releases", "Central Bank / Regulator", "federalreserve.gov", "https://www.federalreserve.gov/newsevents/pressreleases.htm"],
    [/\bconseil constitutionnel\b/i, "Décisions du Conseil constitutionnel", "Court / Legislation", "conseil-constitutionnel.fr", "https://www.conseil-constitutionnel.fr/les-decisions"],
    [/\b(?:assemblée nationale|projet de loi|proposition de loi)\b/i, "Dossiers de l’Assemblée nationale", "Court / Legislation", "assemblee-nationale.fr", "https://www.assemblee-nationale.fr/dyn/17/dossiers"],
    [/\blégifrance\b|\bjournal officiel\b|\bdécret\b/i, "Textes sur Légifrance", "Court / Legislation", "legifrance.gouv.fr", "https://www.legifrance.gouv.fr/"],
    [/\b(?:european commission|commission européenne|eu parliament|parlement européen)\b/i, "European Union Law & Press", "International Body", "eur-lex.europa.eu", "https://eur-lex.europa.eu/homepage.html"],
    [/\b(?:european central bank|banque centrale européenne|\becb\b|\bbce\b)\b/i, "European Central Bank Releases", "Central Bank / Regulator", "ecb.europa.eu", "https://www.ecb.europa.eu/press/html/index.en.html"],
    [/\b(?:imf|fmi|international monetary fund|fonds monétaire international)\b/i, "IMF Research & Reports", "International Body", "imf.org", "https://www.imf.org/en/Publications"],
    [/\b(?:un security council|united nations|conseil de sécurité|onu)\b/i, "United Nations Official Documents", "International Body", "un.org", "https://www.un.org/en/our-work/documents"],
    [/\b(?:world health organization|\bwho\b|\boms\b)\b/i, "WHO Official Briefings", "International Body", "who.int", "https://www.who.int/news"],
    [/\b(?:arxiv|peer-reviewed study|published in nature|the lancet|new england journal)\b/i, "Peer-Reviewed Research Index", "Research / Study", "doi.org", "https://scholar.google.com/"]
  ];

  function detectReferencedPrimarySources(story) {
    const existing = Array.isArray(story.primarySources) ? [...story.primarySources] : [];
    if (existing.length >= 2) return existing;
    const seenDomains = new Set(existing.map((i) => i.domain));
    const text = [story.title, story.summary, ...(story.resume || []).slice(0, 3)].join(" ");
    for (const [pat, title, kind, domain, url] of REFERENCED_PRIMARY_PATTERNS) {
      if (seenDomains.has(domain)) continue;
      if (pat.test(text)) {
        seenDomains.add(domain);
        existing.push({ title, kind, domain, url, isDirectLink: false });
      }
      if (existing.length >= 3) break;
    }
    return existing;
  }

  async function fetchViaCorsProxy(targetUrl) {
    const enc = encodeURIComponent(targetUrl);
    const endpoints = [
      { url: `https://api.allorigins.win/raw?url=${enc}`, jsonWrap: false },
      { url: `https://api.allorigins.win/get?url=${enc}`, jsonWrap: true },
      { url: `https://api.codetabs.com/v1/proxy?quest=${enc}`, jsonWrap: false }
    ];
    for (const ep of endpoints) {
      try {
        const res = await fetch(ep.url, { cache: "no-store" });
        if (!res.ok) continue;
        if (ep.jsonWrap) {
          const data = await res.json();
          if (data && typeof data.contents === "string" && data.contents.includes("<item>")) {
            return data.contents;
          }
        } else {
          const text = await res.text();
          if (text && (text.includes("<item>") || text.includes("<rss"))) {
            return text;
          }
        }
      } catch {}
    }
    return "";
  }

  function stripSimpleHTML(raw) {
    const tmp = document.createElement("div");
    tmp.innerHTML = String(raw || "");
    return (tmp.textContent || tmp.innerText || "").replace(/\s+/g, " ").trim();
  }

  function isPromoText(title, summary, url, outletName) {
    const hay = `${title} ${summary}`.toLowerCase();
    const u = String(url || "").toLowerCase();
    const o = String(outletName || "").toLowerCase();
    if (["lifehacker", "wirecutter", "vogue", "gq", "9to5mac", "9to5toys", "dealabs"].some((b) => o.includes(b))) return true;
    if (["/deals/", "/shopping/", "/coupons/", "/black-friday", "/horoscope"].some((p) => u.includes(p))) return true;
    return /black friday|cyber monday|prime day|bons?\s+plans?|codes?\s+promo|gift guide|buying guide|\bon sale\b|lowest price|sponsored|sponsorisé|advertorial|horoscope/i.test(hay);
  }

  async function generateLiveTopicDossier(rawQuery) {
    const trimmed = String(rawQuery || "").trim();
    if (trimmed.length < 2 || state.isGeneratingLive) return;

    state.isGeneratingLive = true;
    state.liveSearchError = "";
    renderSearch();

    try {
      const isFrQuery = /[éèêëàâçùûôîï]/i.test(trimmed) || /\b(france|macron|paris|assemblée|sénat|loi|budget|gouvernement)\b/i.test(trimmed);
      const fetchFr = state.settings.includeFrenchNews || isFrQuery;
      const encQ = encodeURIComponent(trimmed);

      const rssTargets = [
        { url: `https://www.bing.com/news/search?q=${encQ}&format=rss&mkt=en-US`, isBing: true, region: "global" },
        { url: `https://news.google.com/rss/search?q=${encQ}&hl=en-US&gl=US&ceid=US:en`, isBing: false, region: "global" }
      ];
      if (fetchFr) {
        rssTargets.push(
          { url: `https://www.bing.com/news/search?q=${encQ}&format=rss&mkt=fr-FR`, isBing: true, region: "fr" },
          { url: `https://news.google.com/rss/search?q=${encQ}&hl=fr&gl=FR&ceid=FR:fr`, isBing: false, region: "fr" }
        );
      }

      const wikiPromise = (async () => {
        try {
          const lang = isFrQuery ? "fr" : "en";
          const sRes = await fetch(`https://${lang}.wikipedia.org/w/api.php?action=query&list=search&srsearch=${encQ}&format=json&srlimit=1&origin=*`);
          if (!sRes.ok) return { extract: "", imageUrl: null };
          const sData = await sRes.json();
          const firstTitle = sData?.query?.search?.[0]?.title;
          if (!firstTitle) return { extract: "", imageUrl: null };
          const slug = encodeURIComponent(firstTitle.replace(/ /g, "_"));
          const sumRes = await fetch(`https://${lang}.wikipedia.org/api/rest_v1/page/summary/${slug}`);
          if (!sumRes.ok) return { extract: "", imageUrl: null };
          const sumData = await sumRes.json();
          return {
            extract: sumData.extract || "",
            imageUrl: sumData.originalimage?.source || sumData.thumbnail?.source || null
          };
        } catch {
          return { extract: "", imageUrl: null };
        }
      })();

      const xmlResults = await Promise.all(
        rssTargets.map(async (t) => ({ ...t, xml: await fetchViaCorsProxy(t.url) }))
      );
      const wiki = await wikiPromise;

      const parser = new DOMParser();
      const rawCandidates = [];

      for (const feed of xmlResults) {
        if (!feed.xml) continue;
        const doc = parser.parseFromString(feed.xml, "text/xml");
        const items = doc.querySelectorAll("item");
        for (const item of items) {
          let title = stripSimpleHTML(item.querySelector("title")?.textContent || "");
          let link = (item.querySelector("link")?.textContent || "").trim();
          const pubRaw = (item.querySelector("pubDate")?.textContent || "").trim();
          const descRaw = item.querySelector("description")?.textContent || "";
          const summary = feed.isBing ? stripSimpleHTML(descRaw) : "";

          let outlet = "";
          let sourceUrl = "";
          const sourceEl = item.getElementsByTagName("source")[0] || item.getElementsByTagName("News:Source")[0];
          if (sourceEl) {
            outlet = stripSimpleHTML(sourceEl.textContent || "");
            sourceUrl = sourceEl.getAttribute("url") || "";
          }

          if (feed.isBing && link.includes("apiclick.aspx")) {
            try {
              const targetParam = new URL(link).searchParams.get("url");
              if (targetParam && targetParam.startsWith("http")) link = targetParam;
            } catch {}
          }

          if (!outlet && title.includes(" - ")) {
            const idx = title.lastIndexOf(" - ");
            outlet = title.slice(idx + 3).trim();
            title = title.slice(0, idx).trim();
          }
          if (!outlet && link.startsWith("http")) {
            try { outlet = new URL(link).hostname.replace(/^www\./, ""); } catch {}
          }

          if (!title || !link.startsWith("http") || !outlet) continue;
          const ts = Date.parse(pubRaw);
          rawCandidates.push({
            title,
            summary,
            url: link,
            outlet,
            sourceUrl,
            publishedAt: Number.isNaN(ts) ? new Date().toISOString() : new Date(ts).toISOString(),
            ts: Number.isNaN(ts) ? Date.now() : ts,
            region: feed.region
          });
        }
      }

      rawCandidates.sort((a, b) => {
        const aDirect = a.url.includes("news.google.com") ? 1 : 0;
        const bDirect = b.url.includes("news.google.com") ? 1 : 0;
        if (aDirect !== bDirect) return aDirect - bDirect;
        return b.ts - a.ts;
      });

      const byOutlet = new Map();
      const seenTitles = new Set();
      for (const c of rawCandidates) {
        if (isPromoText(c.title, c.summary, c.url, c.outlet)) continue;
        const normT = c.title.toLowerCase().replace(/[^a-z0-9à-ÿ]+/g, " ").trim();
        if (normT && seenTitles.has(normT)) continue;
        const src = lookupOutletInDirectory(c.outlet, c.sourceUrl || c.url);
        const key = src.name.toLowerCase();
        if (byOutlet.has(key)) continue;
        if (normT) seenTitles.add(normT);
        byOutlet.set(key, { cand: c, source: src });
        if (byOutlet.size >= 16) break;
      }

      if (byOutlet.size === 0) {
        state.liveSearchError = "No recent press coverage found (or search proxy busy). Try broader keywords.";
        state.isGeneratingLive = false;
        renderSearch();
        return;
      }

      const selected = [...byOutlet.values()];
      const frCount = selected.filter((x) => x.cand.region === "fr").length;
      const dominantRegion = (isFrQuery || frCount > selected.length / 2) ? "fr" : "global";

      const articles = selected.map(({ cand, source }, idx) => ({
        id: `live-art-${Date.now()}-${idx}`,
        title: cand.title,
        summary: cand.summary,
        url: cand.url,
        publishedAt: cand.publishedAt,
        imageUrl: null,
        source
      }));

      const total = articles.length;
      const leftCount = articles.filter((a) => biasBucket(a.source.bias) === "left").length;
      const centerCount = articles.filter((a) => biasBucket(a.source.bias) === "center").length;
      const rightCount = articles.filter((a) => biasBucket(a.source.bias) === "right").length;
      const leftShare = leftCount / total;
      const centerShare = centerCount / total;
      const rightShare = rightCount / total;
      let isBlindspot = false;
      let blindspotLabel = null;
      if (total >= 4) {
        if (leftCount === 0 && rightShare >= 0.5) { isBlindspot = true; blindspotLabel = "Low Left Coverage"; }
        else if (rightCount === 0 && leftShare >= 0.5) { isBlindspot = true; blindspotLabel = "Low Right Coverage"; }
      }

      const resume = [];
      const seenParas = new Set();
      for (const art of articles) {
        const snip = (art.summary || "").trim();
        if (snip.length >= 45) {
          const sig = snip.slice(0, 50).toLowerCase();
          if (!seenParas.has(sig)) {
            seenParas.add(sig);
            resume.push(snip);
          }
        }
        if (resume.length >= 2) break;
      }
      if (!resume.length) {
        const names = articles.slice(0, 3).map((a) => a.source.name).join(", ");
        resume.push(
          dominantRegion === "fr"
            ? `Dossier en direct sur « ${trimmed} » regroupant ${total} articles récents publiés notamment par ${names}.`
            : `Live Sift dossier on “${trimmed}” synthesizing ${total} recent reports from ${names} and international press.`
        );
      }
      if (wiki.extract && resume.length < 3) {
        resume.push(wiki.extract);
      }
      if (resume.length < 3 && articles.length >= 2) {
        const digest = articles.slice(0, 3).map((a) => `${a.source.name} (${dominantRegion === "fr" ? `« ${a.title} »` : `“${a.title}”`})`).join("; ");
        resume.push(
          dominantRegion === "fr"
            ? `Principaux angles suivis : ${digest}.`
            : `Key angles highlighted across outlets: ${digest}.`
        );
      }

      const lead = articles[0];
      const leadSummary = resume[0] || lead.title;
      const leftArt = articles.find((a) => biasBucket(a.source.bias) === "left");
      const centerArt = articles.find((a) => biasBucket(a.source.bias) === "center");
      const rightArt = articles.find((a) => biasBucket(a.source.bias) === "right");

      const chronological = [...articles].sort((a, b) => Date.parse(a.publishedAt) - Date.parse(b.publishedAt));
      let timeline = null;
      if (chronological.length >= 2) {
        const picks = [chronological[0]];
        if (chronological.length >= 3) picks.push(chronological[Math.floor(chronological.length / 2)]);
        picks.push(chronological[chronological.length - 1]);
        const seenT = new Set();
        timeline = [];
        for (const a of picks) {
          const k = `${a.source.name}|${a.title}`;
          if (!seenT.has(k)) {
            seenT.add(k);
            timeline.push({ dateLabel: formatPublishedDate(a.publishedAt), text: a.title, outlet: a.source.name });
          }
        }
        if (timeline.length < 2) timeline = null;
      }

      const storyId = `live-${Date.now()}`;
      const story = {
        id: storyId,
        title: `${trimmed} — Live Sift Brief`,
        summary: leadSummary,
        resume,
        category: "world",
        region: dominantRegion,
        publishedAt: lead.publishedAt,
        imageUrl: wiki.imageUrl || null,
        leadSource: lead.source,
        articles,
        biasBreakdown: {
          leftCount, centerCount, rightCount,
          leftShare, centerShare, rightShare,
          totalSources: total,
          isBlindspot,
          blindspotLabel
        },
        visionComparison: {
          placedBias: lead.source.bias || "center",
          keyDifference: dominantRegion === "fr"
            ? `Dossier assemblé sur « ${trimmed} » à partir de ${total} médias — angle principal porté par ${lead.source.name}.`
            : `Live dossier assembled across ${total} outlets for “${trimmed}” — led by ${lead.source.name}.`,
          leftVision: leftArt ? `${leftArt.source.name}: “${leftArt.title}”` : null,
          centerVision: centerArt ? `${centerArt.source.name}: “${centerArt.title}”` : null,
          rightVision: rightArt ? `${rightArt.source.name}: “${rightArt.title}”` : null
        },
        timeline,
        isLiveSearch: true
      };
      story.framingComparison = buildFramingComparison(story);
      story.countryPerspectives = buildCountryPerspectives(story);
      story.primarySources = detectReferencedPrimarySources(story);

      state.liveStories = [
        story,
        ...state.liveStories.filter((s) => s.title.toLowerCase() !== story.title.toLowerCase())
      ].slice(0, 10);
      saveJSON(STORAGE_KEYS.liveStories, state.liveStories);

      state.isGeneratingLive = false;
      renderSearch();
      openStory(story.id);
    } catch {
      state.liveSearchError = "Could not assemble live brief right now. Please try again.";
      state.isGeneratingLive = false;
      renderSearch();
    }
  }

  // MARK: - On-Demand Research & Literature Confrontation

  const RESEARCH_STOP_WORDS = new Set([
    "that", "this", "with", "from", "have", "will", "what", "when", "where", "which",
    "about", "after", "amid", "into", "over", "says", "said", "warn", "warns", "slams",
    "slam", "more", "than", "their", "there", "they", "were", "been", "being", "also",
    "could", "would", "should", "live", "updates", "breaking", "latest", "report", "reports",
    "news", "today", "year", "years", "bill", "deal", "talks", "trump", "biden", "macron",
    "starmer", "merz", "dans", "pour", "avec", "plus", "vous", "nous", "elles", "sont",
    "cette", "apres", "avant", "contre", "fait", "face", "comme", "entre", "sous",
    "tout", "tous", "tres", "selon", "annonce", "accuse", "crise", "etat"
  ]);

  const RESEARCH_CONCEPT_BRIDGES = [
    ["droits de douane", "tariffs trade consumer prices"],
    ["tarifs douaniers", "tariffs trade consumer prices"],
    ["tariff", "tariffs trade inflation"],
    ["mercosur", "Mercosur EU trade agriculture"],
    ["smic", "minimum wage employment"],
    ["salaire minimum", "minimum wage employment"],
    ["retraites", "pension reform labor supply"],
    ["retraite", "pension reform retirement age"],
    ["immigration", "immigration labor market fiscal impact"],
    ["migrant", "migration labor market integration"],
    ["pouvoir d'achat", "inflation household purchasing power"],
    ["inflation", "inflation monetary policy prices"],
    ["dette", "public debt fiscal consolidation"],
    ["déficit", "fiscal deficit public spending"],
    ["budget", "fiscal policy government spending"],
    ["impôt", "taxation inequality redistribution"],
    ["fiscalité", "tax policy inequality"],
    ["nucléaire", "nuclear energy electricity decarbonization"],
    ["climat", "climate policy carbon emissions"],
    ["carbone", "carbon pricing emissions"],
    ["logement", "housing supply rent control affordability"],
    ["loyer", "rent affordability housing market"],
    ["éducation", "education inequality student achievement"],
    ["école", "schooling inequality education"],
    ["santé", "healthcare outcomes public health"],
    ["hôpital", "hospital funding healthcare outcomes"],
    ["grève", "labor strikes collective bargaining"],
    ["syndicat", "labor unions wages"],
    ["intelligence artificielle", "artificial intelligence labor productivity"],
    ["chômage", "unemployment labor market policy"],
    ["criminalité", "crime deterrence policing"],
    ["insécurité", "crime policing deterrence"],
    ["réseaux sociaux", "social media polarization mental health"],
    ["central bank", "monetary policy central bank interest rates"],
    ["interest rate", "monetary policy interest rates inflation"],
    ["bce", "European Central Bank monetary policy"],
    ["fed", "Federal Reserve monetary policy"]
  ];

  function buildAcademicQuery(story) {
    const combined = `${story.title || ""} ${story.summary || ""} ${(story.resume || [])[0] || ""}`.toLowerCase();
    const tokens = [];
    for (const [trigger, enTerms] of RESEARCH_CONCEPT_BRIDGES) {
      if (combined.includes(trigger)) {
        for (const t of enTerms.split(" ")) {
          if (t && !tokens.some((x) => x.toLowerCase() === t.toLowerCase())) {
            tokens.push(t);
          }
        }
        if (tokens.length >= 5) break;
      }
    }
    const cleanTitleWords = String(story.title || "")
      .normalize("NFD")
      .replace(/[\u0300-\u036f]/g, "")
      .toLowerCase()
      .split(/[^a-z0-9]+/)
      .filter((w) => w.length >= 4 && !RESEARCH_STOP_WORDS.has(w) && !/^\d+$/.test(w));

    for (const w of cleanTitleWords) {
      if (tokens.length >= 5) break;
      if (!tokens.some((x) => x.toLowerCase() === w)) tokens.push(w);
    }
    return (tokens.length ? tokens : cleanTitleWords).slice(0, 5).join(" ");
  }

  function reconstructOpenAlexAbstract(inv) {
    if (!inv || typeof inv !== "object") return "";
    const words = [];
    for (const [word, positions] of Object.entries(inv)) {
      if (!Array.isArray(positions)) continue;
      for (const pos of positions) {
        if (pos >= 0 && pos <= 420) words[pos] = word;
      }
    }
    return words.filter(Boolean).join(" ").replace(/\s+/g, " ").trim();
  }

  function mapAcademicDiscipline(field, title, abstract) {
    const hay = `${field || ""} ${title || ""} ${abstract || ""}`.toLowerCase();
    if (/econom|financ|tariff|inflation|wage|fiscal|trade/.test(hay)) return "Economics";
    if (/sociolog|inequalit|demograph|housing|migration/.test(hay)) return "Sociology";
    if (/medicin|health|epidemiolog|clinical|vaccine/.test(hay)) return "Public Health";
    if (/climate|environment|carbon|energy|ecolog/.test(hay)) return "Climate & Energy";
    if (/politic|elect|parliam|treaty|diplom/.test(hay)) return "Political Science";
    if (/psycholog|mental|cognit/.test(hay)) return "Psychology";
    if (/computer|artificial intelligence|machine learning/.test(hay)) return "AI & Computing";
    if (/law|legal|constitut|court/.test(hay)) return "Law & Policy";
    return field || "Empirical Science";
  }

  function extractResearchFinding(abstract, fallbackTitle) {
    const clean = String(abstract || "").replace(/\s+/g, " ").trim();
    if (!clean) return fallbackTitle;
    const sentences = clean.split(". ").map((s) => s.trim()).filter((s) => s.length >= 30);
    if (!sentences.length) return clean.slice(0, 260);
    const cues = ["find", "show", "evidence", "effect", "impact", "suggest", "associate", "increase", "reduce", "however", "conclude", "meta-analysis", "estimate", "result"];
    const scored = sentences.map((s, idx) => {
      const low = s.toLowerCase();
      const hits = cues.filter((c) => low.includes(c)).length;
      return { idx, score: hits * 3 + (idx > 0 ? 1 : 0) };
    });
    const bestIdxs = new Set(scored.sort((a, b) => b.score - a.score).slice(0, 2).map((x) => x.idx));
    let out = sentences
      .filter((_, idx) => bestIdxs.has(idx))
      .map((s) => (/[.?]$/.test(s) ? s : `${s}.`))
      .join(" ");
    if (out.length > 280) {
      const cut = out.slice(0, 276);
      const sp = cut.lastIndexOf(" ");
      out = `${sp > 100 ? cut.slice(0, sp) : cut}…`;
    }
    return out;
  }

  async function fetchOpenAlexWorksJS(query, filter, perPage, forceMeta) {
    try {
      const params = new URLSearchParams({
        search: query,
        filter,
        "per-page": String(perPage),
        mailto: "sift@example.org"
      });
      const res = await fetch(`https://api.openalex.org/works?${params.toString()}`);
      if (!res.ok) return [];
      const data = await res.json();
      return (data.results || []).map((w) => {
        const title = String(w.title || "").replace(/\s+/g, " ").trim();
        if (title.length < 6) return null;
        const abstract = reconstructOpenAlexAbstract(w.abstract_inverted_index);
        const typeStr = String(w.type || "").toLowerCase();
        const citations = Number(w.cited_by_count || 0);
        const year = w.publication_year || null;
        const auths = w.authorships || [];
        const names = auths.slice(0, 3).map((a) => a.author?.display_name).filter(Boolean);
        const authors = names.length ? (auths.length > names.length ? `${names[0]} et al.` : names.join(", ")) : "Scholarly Author";
        const institution = auths[0]?.institutions?.[0]?.display_name || w.primary_location?.source?.display_name || null;
        const fieldRaw = w.primary_topic?.field?.display_name || "";
        const discipline = mapAcademicDiscipline(fieldRaw, title, abstract);
        const lowCombined = `${title} ${abstract}`.toLowerCase();
        const instLow = String(institution || "").toLowerCase();

        let tier = "empirical_study";
        if (forceMeta || typeStr === "review" || lowCombined.includes("meta-analysis") || lowCombined.includes("systematic review") || lowCombined.includes("méta-analyse")) {
          tier = "meta_analysis";
        } else if (typeStr === "book" || typeStr === "monograph") {
          tier = "scholarly_book";
        } else if (typeStr === "report" || typeStr === "preprint" || /nber|national bureau|imf|oecd|world bank|cepr|brookings|iza/.test(instLow)) {
          tier = "policy_report";
        }

        const canonicalURL = [w.doi, w.primary_location?.landing_page_url, w.id].find((u) => typeof u === "string" && u.startsWith("https://"));
        if (!canonicalURL) return null;
        const oaRaw = w.open_access?.oa_url || w.best_oa_location?.pdf_url;
        const pdfURL = (typeof oaRaw === "string" && oaRaw.startsWith("https://") && oaRaw !== canonicalURL) ? oaRaw : null;

        return {
          id: `oa|${canonicalURL}`,
          title,
          authors,
          institution,
          year,
          tier,
          discipline,
          citationCount: citations,
          keyFinding: extractResearchFinding(abstract, title),
          url: canonicalURL,
          pdfURL
        };
      }).filter(Boolean);
    } catch {
      return [];
    }
  }

  async function fetchCrossRefWorksJS(query, rows) {
    try {
      const params = new URLSearchParams({
        query,
        rows: String(rows),
        filter: "type:report,type:monograph,type:book,type:journal-article"
      });
      const res = await fetch(`https://api.crossref.org/works?${params.toString()}`);
      if (!res.ok) return [];
      const data = await res.json();
      return (data.message?.items || []).map((item) => {
        const title = String((item.title || [])[0] || "").replace(/\s+/g, " ").trim();
        if (title.length < 6) return null;
        const abstract = String(item.abstract || "").replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim();
        if (abstract.length < 45) return null;
        const authList = item.author || [];
        const names = authList.slice(0, 3).map((a) => `${a.given || ""} ${a.family || ""}`.trim()).filter(Boolean);
        const authors = names.length ? (authList.length > names.length ? `${names[0]} et al.` : names.join(", ")) : (item.publisher || "Research Institution");
        const institution = (item["container-title"] || [])[0] || item.publisher || null;
        const year = item.issued?.["date-parts"]?.[0]?.[0] || null;
        const t = String(item.type || "").toLowerCase();
        const tier = /meta-analysis|systematic review/i.test(title) ? "meta_analysis" : (t.includes("book") || t === "monograph" ? "scholarly_book" : (t === "report" ? "policy_report" : "empirical_study"));
        const doi = item.DOI;
        if (!doi) return null;
        return {
          id: `cr|${doi}`,
          title,
          authors,
          institution,
          year,
          tier,
          discipline: mapAcademicDiscipline("", title, abstract),
          citationCount: Number(item["is-referenced-by-count"] || 0),
          keyFinding: extractResearchFinding(abstract, title),
          url: `https://doi.org/${doi}`,
          pdfURL: null
        };
      }).filter(Boolean);
    } catch {
      return [];
    }
  }

  async function fetchOpenLibraryBooksJS(query, limit) {
    try {
      const params = new URLSearchParams({
        q: query,
        limit: String(limit),
        fields: "key,title,author_name,first_publish_year,edition_count,subject,publisher"
      });
      const res = await fetch(`https://openlibrary.org/search.json?${params.toString()}`);
      if (!res.ok) return [];
      const data = await res.json();
      return (data.docs || []).map((doc) => {
        if (!doc.key || !doc.title || !(doc.author_name || []).length) return null;
        const title = String(doc.title).replace(/\s+/g, " ").trim();
        const editionCount = Number(doc.edition_count || 1);
        const subjects = (doc.subject || []).slice(0, 3).join(", ");
        const authors = doc.author_name.length > 2 ? `${doc.author_name[0]} et al.` : doc.author_name.join(", ");
        return {
          id: `ol|${doc.key}`,
          title,
          authors,
          institution: (doc.publisher || [])[0] || null,
          year: doc.first_publish_year || null,
          tier: "scholarly_book",
          discipline: mapAcademicDiscipline(subjects, title, subjects),
          citationCount: editionCount * 12,
          keyFinding: subjects
            ? `Published work (${editionCount} edition${editionCount === 1 ? "" : "s"}) covering ${subjects}.`
            : `Monograph (${editionCount} edition${editionCount === 1 ? "" : "s"}) examining structural drivers behind ${title}.`,
          url: `https://openlibrary.org${doc.key}`,
          pdfURL: null
        };
      }).filter(Boolean);
    } catch {
      return [];
    }
  }

  function rankAndSelectResearchWorks(works, query, limit = 8) {
    const qTokens = new Set(query.toLowerCase().split(/[^a-z0-9]+/).filter((w) => w.length >= 3));
    const seen = new Set();
    const tierWeight = { meta_analysis: 2.6, empirical_study: 1.9, policy_report: 1.8, scholarly_book: 1.2 };
    const scored = [];

    for (const w of works) {
      const norm = w.title.toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
      if (!norm || seen.has(norm)) continue;
      seen.add(norm);

      const hay = `${w.title} ${w.keyFinding}`.toLowerCase();
      let hits = 0;
      for (const tok of qTokens) if (hay.includes(tok)) hits += 1;
      if (qTokens.size > 0 && hits === 0) continue;

      const overlap = qTokens.size ? hits / qTokens.size : 0.5;
      const score = overlap * 3.2 + (tierWeight[w.tier] || 1.5) + Math.log10(Math.max(1, w.citationCount + 1)) * 0.7 + ((w.year || 2000) >= 2020 ? 0.6 : 0);
      scored.push({ score, w });
    }

    scored.sort((a, b) => b.score - a.score);
    const out = [];
    let books = 0;
    for (const { w } of scored) {
      if (w.tier === "scholarly_book") {
        if (books >= 2) continue;
        books += 1;
      }
      out.push(w);
      if (out.length >= limit) break;
    }
    return out;
  }

  function buildResearchConfrontationReport(story, query, works) {
    const isFr = story.region === "fr";
    const leadSummary = story.summary || story.title;
    const vc = story.visionComparison;
    let mediaStanceSummary;
    if (isFr) {
      mediaStanceSummary = (vc && vc.keyDifference)
        ? `${story.leadSource?.name || "La presse"} met en avant : « ${story.title} ». ${vc.keyDifference}`
        : `La couverture menée par ${story.leadSource?.name || "la presse"} (« ${story.title} ») se concentre sur : ${leadSummary}`;
    } else {
      mediaStanceSummary = (vc && vc.keyDifference)
        ? `${story.leadSource?.name || "Media"} frames this story around “${story.title}”. ${vc.keyDifference}`
        : `Media coverage led by ${story.leadSource?.name || "press"} focuses on immediate developments: ${leadSummary}`;
    }

    const cited = works.slice(0, 3).map((w) => {
      const firstAuth = w.authors.split(",")[0];
      return `(${firstAuth}, ${w.year || "n.d."}) ${w.keyFinding}`;
    }).join(" ");

    const researchConsensusSummary = isFr
      ? `Sur « ${query} », ${works.length} travaux académiques et ouvrages identifiés soulignent que : ${cited}`
      : `Across ${works.length} retrieved scholarly works on “${query}”, empirical literature highlights: ${cited}`;

    const hasAlarmistTerms = (story.framingComparison?.items || []).some((it) => (it.highlightedTerms || []).length > 0);
    const litHay = works.map((w) => `${w.title} ${w.keyFinding}`).join(" ").toLowerCase();
    const hasCaveats = /mixed|modest|little evidence|no significant|depends|heterogeneous|however|trade-off|ambiguous/.test(litHay);
    const hasMeta = works.some((w) => w.tier === "meta_analysis");
    const verdict = (hasAlarmistTerms && hasCaveats) ? "overstated" : (hasCaveats ? "nuanced" : (hasMeta ? "supported" : "nuanced"));

    const metaCount = works.filter((w) => w.tier === "meta_analysis").length;
    const bookCount = works.filter((w) => w.tier === "scholarly_book").length;
    const disciplines = [...new Set(works.map((w) => w.discipline))].slice(0, 3).join(", ");

    const nuancesAndOmissions = isFr ? [
      `Horizon temporel : la presse privilégie les déclarations immédiates, alors que la littérature (${disciplines}) mesure des effets différés sur plusieurs années.`,
      metaCount > 0 ? `${metaCount} méta-analyse(s) / revue(s) systématique(s) montrent souvent des effets conditionnels au contexte institutionnel plutôt que des résultats binaires.` : "Les études empiriques distinguent les effets moyens des impacts hétérogènes selon les ménages ou secteurs.",
      bookCount > 0 ? `${bookCount} ouvrage(s) de référence replacent l’événement dans des transformations économiques ou sociales de long terme.` : "Consultez directement les DOI et PDF en libre accès ci-dessous pour vérifier les échantillons et méthodologies."
    ] : [
      `Time horizon: headlines emphasize immediate political clashes, whereas ${disciplines} studies isolate multi-year causal effects.`,
      metaCount > 0 ? `${metaCount} meta-analysis / systematic review(s) indicate outcomes depend heavily on institutional design rather than binary headlines.` : "Empirical models separate short-run shocks from long-run distributional trade-offs often omitted in daily reporting.",
      bookCount > 0 ? `${bookCount} scholarly book(s) situate today’s debate inside deeper structural economic and social shifts.` : "Open the original DOIs and open-access PDFs below to inspect sample sizes and identification strategies."
    ];

    return {
      storyId: story.id,
      researchQuery: query,
      verdict,
      mediaStanceSummary,
      researchConsensusSummary,
      nuancesAndOmissions,
      works,
      generatedAt: new Date().toISOString()
    };
  }

  async function runResearchConfrontation(storyId, overrideQuery = "") {
    const story = findStory(storyId);
    if (!story || state.researchLoadingId) return;
    const q = String(overrideQuery || state.customResearchQuery || buildAcademicQuery(story)).trim();
    if (q.length < 2) {
      state.researchError = "Enter a topic or policy concept to query academic literature.";
      renderResearchSectionOnly(story);
      return;
    }

    state.researchLoadingId = storyId;
    state.researchError = "";
    state.researchFilter = "All";
    state.customResearchQuery = q;
    renderResearchSectionOnly(story);

    try {
      let candidates = (await Promise.all([
        fetchOpenAlexWorksJS(`${q} meta-analysis systematic review`, "has_abstract:true,type:article|review", 6, true),
        fetchOpenAlexWorksJS(q, "has_abstract:true,type:article|review|book|report,cited_by_count:>3", 12, false),
        fetchCrossRefWorksJS(q, 5),
        fetchOpenLibraryBooksJS(q, 5)
      ])).flat();

      if (candidates.length < 4) {
        const extra = await fetchOpenAlexWorksJS(q, "has_abstract:true,type:article|review|book|report|preprint", 8, false);
        candidates = candidates.concat(extra);
      }

      const ranked = rankAndSelectResearchWorks(candidates, q, 8);
      if (!ranked.length) {
        state.researchError = "No matching studies or books found. Try refining the query into broader economic, social, or scientific terms.";
        state.researchLoadingId = null;
        renderResearchSectionOnly(story);
        return;
      }

      const report = buildResearchConfrontationReport(story, q, ranked);
      state.researchCache[storyId] = report;
      const keys = Object.keys(state.researchCache);
      if (keys.length > 40) delete state.researchCache[keys[0]];
      saveJSON(STORAGE_KEYS.researchCache, state.researchCache);

      state.researchLoadingId = null;
      state.editingResearchQuery = false;
      renderResearchSectionOnly(story);
    } catch {
      state.researchError = "Could not fetch academic sources right now. Please try again.";
      state.researchLoadingId = null;
      renderResearchSectionOnly(story);
    }
  }

  function formatPublishedDate(iso) {
    const t = Date.parse(iso);
    if (Number.isNaN(t)) return "Published recently";
    const d = new Date(t);
    const datePart = d.toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric" });
    const timePart = d.toLocaleTimeString("en-GB", { hour: "2-digit", minute: "2-digit" });
    return `${datePart} · ${timePart}`;
  }

  function relativeTime(iso) {
    return formatPublishedDate(iso);
  }

  function applyTheme() {
    const theme = state.settings.theme || "auto";
    if (theme === "light" || theme === "dark") {
      document.documentElement.setAttribute("data-theme", theme);
    } else {
      document.documentElement.removeAttribute("data-theme");
    }
  }

  function formatTodayHeader() {
    return new Date().toLocaleDateString("en-US", {
      weekday: "long",
      month: "short",
      day: "numeric"
    }).toUpperCase();
  }

  function setupInstallBanner() {
    const banner = document.getElementById("install-banner");
    const isStandalone = window.navigator.standalone === true ||
      window.matchMedia("(display-mode: standalone)").matches;
    const isMobile = /iPhone|iPad|iPod|Android/i.test(navigator.userAgent);
    const dismissed = localStorage.getItem(STORAGE_KEYS.installDismissed) === "1";

    if (!isStandalone && isMobile && !dismissed) {
      const hint = document.getElementById("install-banner-hint");
      if (/Android/i.test(navigator.userAgent)) {
        hint.textContent = 'Tap menu (⋮), then "Install app" for full-screen reading.';
      }
      banner.classList.remove("hidden");
    }

    document.getElementById("dismiss-install").addEventListener("click", () => {
      banner.classList.add("hidden");
      localStorage.setItem(STORAGE_KEYS.installDismissed, "1");
    });
  }

  async function loadFeed(showSpinner = false) {
    const refreshBtn = document.getElementById("refresh-btn");
    if (showSpinner) refreshBtn.classList.add("spinning");

    const cached = loadJSON(STORAGE_KEYS.feedCache, null);
    if (cached && Array.isArray(cached.stories) && state.stories.length === 0) {
      state.stories = cached.stories;
      state.generatedAt = cached.generatedAt || "";
      renderAll();
    }

    const fetchFeedFrom = async (url) => {
      try {
        const res = await fetch(url, { cache: "no-store" });
        if (!res.ok) return null;
        const payload = await res.json();
        return payload && Array.isArray(payload.stories) && payload.stories.length > 0 ? payload : null;
      } catch {
        return null;
      }
    };

    try {
      const ts = Date.now();
      const candidates = await Promise.all([
        fetchFeedFrom(`https://raw.githubusercontent.com/xeroxprv/Sift/main/docs/feed.json?t=${ts}`),
        fetchFeedFrom(`./feed.json?t=${ts}`)
      ]);
      const valid = candidates.filter(Boolean);
      if (valid.length > 0) {
        valid.sort((a, b) => (Date.parse(b.generatedAt || 0) || 0) - (Date.parse(a.generatedAt || 0) || 0));
        const newest = valid[0];
        state.stories = newest.stories;
        state.generatedAt = newest.generatedAt || "";
        saveJSON(STORAGE_KEYS.feedCache, newest);
        renderAll();
      }
    } catch {
      // stay on cached feed offline
    } finally {
      refreshBtn.classList.remove("spinning");
    }
  }

  function availableFilters() {
    const base = ["All", "Perspectives", "World", "Business", "Tech"];
    if (state.settings.includeFrenchNews) base.push("France");
    if (!state.settings.includeFrenchNews && state.filter === "France") {
      state.filter = "All";
    }
    return base;
  }

  function visibleStories() {
    const regional = state.stories.filter((s) => state.settings.includeFrenchNews || s.region !== "fr");
    switch (state.filter) {
      case "Perspectives":
        return regional.filter((s) => (s.biasBreakdown?.totalSources || 1) >= 2);
      case "World":
      case "Business":
      case "Tech":
        return regional.filter((s) => (s.category || "").toLowerCase() === state.filter.toLowerCase());
      case "France":
        return regional.filter((s) => (s.category || "").toLowerCase() === "france" || s.region === "fr");
      default:
        return regional;
    }
  }

  function renderHeroImageHTML(imageUrl) {
    if (!imageUrl || !imageUrl.startsWith("https://")) return "";
    return `
      <div class="hero-img-wrap">
        <img src="${escapeHTML(imageUrl)}" alt="" loading="lazy"
          onerror="this.parentElement.remove()"
          onload="if(this.naturalWidth && this.naturalWidth < 440){ this.parentElement.remove(); }" />
      </div>
    `;
  }

  function renderStoryCardHTML(story, isHero = false) {
    const bd = story.biasBreakdown || { leftShare: 0, centerShare: 1, rightShare: 0, totalSources: 1 };
    const leadBias = story.leadSource?.bias || "center";
    const cat = (story.category || "world").toUpperCase();
    const rel = relativeTime(story.publishedAt);
    const blindspotTag = state.settings.showBiasInFeed && bd.isBlindspot
      ? `<span class="dot-sep">·</span><span>BLINDSPOT</span>`
      : "";

    let biasIndicator = "";
    if (state.settings.showBiasInFeed) {
      if (bd.totalSources >= 2) {
        const lPct = Math.max(4, Math.round((bd.leftShare || 0) * 100));
        const cPct = Math.max(4, Math.round((bd.centerShare || 0) * 100));
        const rPct = Math.max(4, Math.round((bd.rightShare || 0) * 100));
        biasIndicator = `
          <span class="muted">·</span>
          <span class="muted">${bd.totalSources} sources</span>
          <span class="micro-spectrum" aria-label="Coverage split">
            ${bd.leftShare > 0 ? `<span class="bg-left" style="width:${lPct}%"></span>` : ""}
            ${bd.centerShare > 0 ? `<span class="bg-center" style="width:${cPct}%"></span>` : ""}
            ${bd.rightShare > 0 ? `<span class="bg-right" style="width:${rPct}%"></span>` : ""}
          </span>
        `;
      } else {
        biasIndicator = `<span class="bias-dot" style="background:${biasColorVar(leadBias)}"></span>`;
      }
    }

    return `
      <article class="story-card ${isHero ? "hero" : ""}" data-story-id="${escapeHTML(story.id)}">
        ${isHero ? renderHeroImageHTML(story.imageUrl) : ""}
        <div class="story-meta">
          <span>${escapeHTML(cat)}</span>
          <span class="dot-sep">·</span>
          <span class="time">${escapeHTML(rel)}</span>
          ${blindspotTag}
        </div>
        <h2 class="story-headline">${escapeHTML(story.title)}</h2>
        ${story.summary ? `<p class="story-summary">${escapeHTML(story.summary)}</p>` : ""}
        <div class="story-footer">
          <span>${escapeHTML(story.leadSource?.name || "")}</span>
          ${biasIndicator}
        </div>
      </article>
    `;
  }

  function renderStoryList(container, stories, allowHero = false) {
    if (!stories.length) {
      container.innerHTML = `
        <div class="empty-state">
          <h3>No stories yet</h3>
          <p>Tap refresh to pull the latest edition.</p>
        </div>
      `;
      return;
    }

    container.innerHTML = stories.map((story, idx) => {
      const card = renderStoryCardHTML(story, allowHero && idx === 0);
      const divider = idx < stories.length - 1 ? `<div class="story-divider"></div>` : "";
      return card + divider;
    }).join("");
  }

  function getBriefEditionTitle() {
    const hr = new Date().getHours();
    if (hr < 12) return "Morning Brief";
    if (hr < 18) return "Afternoon Brief";
    return "Evening Brief";
  }

  function getBriefStories() {
    const pool = state.stories.filter((s) => state.settings.includeFrenchNews || s.region !== "fr");
    const sorted = [...pool].sort((a, b) => {
      const aMulti = (a.biasBreakdown?.totalSources || 1) >= 2 ? 1 : 0;
      const bMulti = (b.biasBreakdown?.totalSources || 1) >= 2 ? 1 : 0;
      if (aMulti !== bMulti) return bMulti - aMulti;
      const aHasBrief = (a.resume?.length || 0) >= 2 ? 1 : 0;
      const bHasBrief = (b.resume?.length || 0) >= 2 ? 1 : 0;
      if (aHasBrief !== bHasBrief) return bHasBrief - aHasBrief;
      return Date.parse(b.publishedAt || 0) - Date.parse(a.publishedAt || 0);
    });

    const chosen = [];
    const catCounts = {};
    for (const s of sorted) {
      const cat = (s.category || "world").toLowerCase();
      if ((catCounts[cat] || 0) >= 2) continue;
      chosen.push(s);
      catCounts[cat] = (catCounts[cat] || 0) + 1;
      if (chosen.length === 5) return chosen;
    }
    for (const s of sorted) {
      if (!chosen.some((c) => c.id === s.id)) {
        chosen.push(s);
        if (chosen.length === 5) break;
      }
    }
    return chosen;
  }

  function renderToday() {
    document.getElementById("today-date").textContent = formatTodayHeader();
    const strip = document.getElementById("filter-strip");
    strip.innerHTML = availableFilters().map((f) => `
      <button class="filter-tab ${state.filter === f ? "active" : ""}" data-filter="${escapeHTML(f)}">${escapeHTML(f)}</button>
    `).join("");

    const briefWrap = document.getElementById("brief-banner-wrap");
    const briefList = getBriefStories();
    if (state.filter === "All" && briefList.length > 0) {
      const doneCount = briefList.filter((s) => state.briefReadIds.includes(s.id)).length;
      const caughtUp = doneCount >= briefList.length;
      briefWrap.classList.remove("hidden");
      briefWrap.innerHTML = `
        <button id="open-brief-btn" class="brief-banner-card">
          <div class="brief-banner-top">
            <span>${caughtUp ? "✓" : "☀"} ${escapeHTML(getBriefEditionTitle().toUpperCase())}</span>
            <span style="color:var(--tertiary);">${caughtUp ? "Caught up" : `${doneCount}/${briefList.length} read · 5 min`}</span>
          </div>
          <div class="brief-banner-main">
            <span class="brief-banner-title">${caughtUp ? "You’ve read today’s 5 essential stories." : "Today’s 5 essential stories, summarized."}</span>
            <span style="color:var(--secondary);font-size:14px;">→</span>
          </div>
          <div class="brief-progress-bars">
            ${briefList.map((item) => `<span class="brief-bar ${state.briefReadIds.includes(item.id) ? "done" : ""}"></span>`).join("")}
          </div>
        </button>
      `;
    } else {
      briefWrap.classList.add("hidden");
      briefWrap.innerHTML = "";
    }

    renderStoryList(document.getElementById("today-list"), visibleStories(), state.filter === "All");
  }

  function renderSaved() {
    const rb = state.readingBalance;
    const total = (rb.left || 0) + (rb.center || 0) + (rb.right || 0);
    const lShare = total ? Math.round((rb.left / total) * 100) : 0;
    const cShare = total ? Math.round((rb.center / total) * 100) : 0;
    const rShare = total ? Math.max(0, 100 - lShare - cShare) : 0;

    document.getElementById("reading-balance-card").innerHTML = `
      <div class="surface-card">
        <div class="card-head-row">
          <span class="section-title">YOUR READING BALANCE</span>
          ${total > 0 ? `<button id="reset-balance-btn" class="text-link-btn">Reset</button>` : ""}
        </div>
        ${total === 0 ? `
          <p style="margin:0;font-size:12.5px;color:var(--tertiary);">
            Articles you open will quietly build your personal media spectrum here.
          </p>
        ` : `
          <div class="full-spectrum-bar" style="height:4px;">
            ${rb.left > 0 ? `<span class="bg-left" style="width:${lShare}%"></span>` : ""}
            ${rb.center > 0 ? `<span class="bg-center" style="width:${cShare}%"></span>` : ""}
            ${rb.right > 0 ? `<span class="bg-right" style="width:${rShare}%"></span>` : ""}
          </div>
          <div class="spectrum-legend">
            <span class="legend-item"><span class="bias-dot bg-left"></span>Left ${lShare}%</span>
            <span class="legend-item"><span class="bias-dot bg-center"></span>Center ${cShare}%</span>
            <span class="legend-item"><span class="bias-dot bg-right"></span>Right ${rShare}%</span>
          </div>
          <div style="margin-top:8px;font-size:11px;color:var(--tertiary);">${total} ${total === 1 ? "article" : "articles"} read</div>
        `}
      </div>
    `;

    const savedContainer = document.getElementById("saved-list");
    if (!state.savedStories.length) {
      savedContainer.innerHTML = `
        <div class="empty-state">
          <h3>No saved stories</h3>
          <p>Bookmark stories from Today or Search to read them later.</p>
        </div>
      `;
    } else {
      renderStoryList(savedContainer, state.savedStories, false);
    }
  }

  function renderSearch() {
    const angles = ["All", "Left", "Center", "Right"];
    document.getElementById("search-pills").innerHTML = angles.map((a) => `
      <button class="pill-btn ${state.searchAngle === a ? "active" : ""}" data-angle="${a}">${a}</button>
    `).join("");

    const trimmedQ = state.searchQuery.trim();
    const q = trimmedQ.toLowerCase();
    const base = state.stories.filter((s) => state.settings.includeFrenchNews || s.region !== "fr");
    const angled = base.filter((s) => {
      if (state.searchAngle === "All") return true;
      const target = state.searchAngle.toLowerCase();
      return (s.articles || []).some((a) => biasBucket(a.source?.bias) === target);
    });

    const results = !q ? angled : angled.filter((s) => {
      const hay = [
        s.title,
        s.summary,
        ...(s.resume || []),
        s.leadSource?.name,
        ...(s.articles || []).map((a) => a.source?.name)
      ].join(" ").toLowerCase();
      return hay.includes(q);
    });

    const liveMatches = !q
      ? state.liveStories
      : state.liveStories.filter((s) => (`${s.title} ${s.summary}`).toLowerCase().includes(q));

    const list = document.getElementById("search-list");
    let html = "";

    if (trimmedQ.length >= 2) {
      html += `
        <div class="live-dossier-cta-card">
          <div class="live-dossier-cta-top">
            <span>✦ ON-DEMAND WEB DOSSIER</span>
            <span>${state.isGeneratingLive ? "Scanning press…" : "Instant"}</span>
          </div>
          <h3 class="live-dossier-title">Build Live Sift Brief for “${escapeHTML(trimmedQ)}”</h3>
          <p class="live-dossier-sub">Scans global &amp; French press in real time to assemble the summary, Left/Center/Right stand, loaded-word framing, country lens &amp; primary sources.</p>
          ${state.liveSearchError ? `<p class="live-dossier-err">${escapeHTML(state.liveSearchError)}</p>` : ""}
          <button id="live-search-trigger-btn" class="live-dossier-btn" ${state.isGeneratingLive ? "disabled" : ""}>
            <span>${state.isGeneratingLive ? "Assembling live brief…" : "Generate Live Brief"}</span>
            <span>→</span>
          </button>
        </div>
      `;
    }

    if (liveMatches.length) {
      html += `<div class="live-subhead">RECENT LIVE DOSSIERS</div>`;
      html += liveMatches.map((s) => renderStoryCardHTML(s, false) + `<div class="story-divider"></div>`).join("");
    }

    if (!results.length && !liveMatches.length && trimmedQ.length < 2) {
      html += `
        <div class="empty-state">
          <h3>Search any topic</h3>
          <p>Type any subject—even if it isn’t in today’s feed—to build a live Sift brief with bias, framing, and sources.</p>
        </div>
      `;
    } else if (!results.length && trimmedQ.length >= 2) {
      html += `
        <div class="empty-state" style="padding:36px 24px;">
          <h3>Not in today’s edition</h3>
          <p>Tap above to pull live press coverage and build an instant brief for “${escapeHTML(trimmedQ)}”.</p>
        </div>
      `;
    } else {
      html += results.map((s, idx) => renderStoryCardHTML(s, false) + (idx < results.length - 1 ? `<div class="story-divider"></div>` : "")).join("");
    }

    list.innerHTML = html;
  }

  function isSaved(id) {
    return state.savedStories.some((s) => s.id === id);
  }

  function toggleSave(story) {
    if (!story) return;
    if (isSaved(story.id)) {
      state.savedStories = state.savedStories.filter((s) => s.id !== story.id);
    } else {
      state.savedStories = [story, ...state.savedStories];
    }
    saveJSON(STORAGE_KEYS.saved, state.savedStories);
    updateDetailBookmarkIcon();
    if (state.activeTab === "saved") renderSaved();
  }

  function updateDetailBookmarkIcon() {
    const icon = document.getElementById("detail-bookmark-icon");
    if (!icon || !state.activeStoryId) return;
    icon.setAttribute("fill", isSaved(state.activeStoryId) ? "currentColor" : "none");
  }

  function recordRead(bias) {
    const bucket = biasBucket(bias);
    state.readingBalance[bucket] = (state.readingBalance[bucket] || 0) + 1;
    saveJSON(STORAGE_KEYS.balance, state.readingBalance);
    if (state.activeTab === "saved") renderSaved();
  }

  function findStory(id) {
    return state.stories.find((s) => s.id === id)
      || state.liveStories.find((s) => s.id === id)
      || state.savedStories.find((s) => s.id === id);
  }

  function uniqueOutletsForBucket(story, bucket) {
    const seen = new Set();
    const out = [];
    for (const art of story.articles || []) {
      if (biasBucket(art.source?.bias) === bucket && !seen.has(art.source.name)) {
        seen.add(art.source.name);
        out.push(art.source.name);
      }
    }
    return out;
  }

  const VERDICT_LABELS = {
    supported: { en: "Largely Supported by Literature", fr: "Globalement appuyé par la littérature" },
    nuanced: { en: "More Nuanced Than Media Framing", fr: "Plus nuancé que le cadrage médiatique" },
    contested: { en: "Active Academic Debate", fr: "Débat académique ouvert" },
    overstated: { en: "Media Claim Outpaces Evidence", fr: "Affirmation médiatique au-delà des preuves" }
  };

  const TIER_BADGES = {
    meta_analysis: "META-ANALYSIS",
    empirical_study: "PEER-REVIEWED STUDY",
    policy_report: "WORKING PAPER / REPORT",
    scholarly_book: "BOOK"
  };

  function renderResearchInnerHTML(story) {
    const report = state.researchCache[story.id] || null;
    const isLoading = state.researchLoadingId === story.id;
    const activeQuery = state.customResearchQuery || report?.researchQuery || buildAcademicQuery(story);
    const isFr = story.region === "fr";

    const queryBarHTML = state.editingResearchQuery
      ? `
        <div class="research-query-edit">
          <input id="research-query-input" class="research-query-input" type="text" value="${escapeHTML(activeQuery)}" placeholder="Academic topic keywords" />
          <button id="research-run-btn" class="research-query-run" ${isLoading ? "disabled" : ""}>${isLoading ? "…" : "Run"}</button>
        </div>
      `
      : `
        <div class="research-query-bar">
          <span class="research-query-text">Query: “${escapeHTML(activeQuery)}”</span>
          <button id="research-refine-btn" class="text-link-btn" style="color:var(--secondary);">Refine query</button>
        </div>
      `;

    if (!report) {
      return `
        <div class="section-header">
          <span class="section-title">ACADEMIC &amp; EXPERT CONFRONTATION</span>
          ${isLoading ? `<span style="font-size:11.5px;color:var(--tertiary);">Searching…</span>` : ""}
        </div>
        <div class="surface-card">
          <h3 class="research-card-title">Confront Media Stance with Research &amp; Books</h3>
          <p class="research-card-sub">Searches peer-reviewed studies, meta-analyses, working papers &amp; books from economists, sociologists, and scientists—then compares their findings against this media coverage.</p>
          ${queryBarHTML}
          ${state.researchError ? `<p class="live-dossier-err" style="margin-bottom:8px;">${escapeHTML(state.researchError)}</p>` : ""}
          <button id="research-trigger-btn" class="live-dossier-btn" ${isLoading ? "disabled" : ""}>
            <span>${isLoading ? "Searching OpenAlex &amp; Open Library…" : "Build Research Confrontation"}</span>
            <span>→</span>
          </button>
        </div>
      `;
    }

    const vLabel = VERDICT_LABELS[report.verdict]?.[isFr ? "fr" : "en"] || VERDICT_LABELS.nuanced.en;
    const opts = ["All"];
    if (report.works.some((w) => w.tier === "meta_analysis")) opts.push("Meta-Analyses");
    for (const w of report.works) if (!opts.includes(w.discipline)) opts.push(w.discipline);
    if (report.works.some((w) => w.tier === "scholarly_book")) opts.push("Books");

    const displayed = report.works.filter((w) => {
      if (state.researchFilter === "All") return true;
      if (state.researchFilter === "Meta-Analyses") return w.tier === "meta_analysis";
      if (state.researchFilter === "Books") return w.tier === "scholarly_book";
      return w.discipline === state.researchFilter;
    });

    return `
      <div class="section-header">
        <span class="section-title">ACADEMIC &amp; EXPERT CONFRONTATION</span>
        ${isLoading ? `<span style="font-size:11.5px;color:var(--tertiary);">Updating…</span>` : ""}
      </div>
      <div class="surface-card">
        <div class="research-verdict-row">
          <span class="research-verdict-pill ${escapeHTML(report.verdict)}">
            <span class="bias-dot" style="background:currentColor;"></span>
            <span>${escapeHTML(vLabel)}</span>
          </span>
          <span style="font-size:11.5px;color:var(--tertiary);">${report.works.length} works</span>
        </div>
        ${queryBarHTML}
        ${state.researchError ? `<p class="live-dossier-err" style="margin-bottom:8px;">${escapeHTML(state.researchError)}</p>` : ""}

        <div class="confrontation-block">
          <h4>MEDIA STANCE &amp; FRAMING</h4>
          <p>${escapeHTML(report.mediaStanceSummary)}</p>
        </div>

        <div class="confrontation-block">
          <h4>WHAT STUDIES, REPORTS &amp; SCHOLARS SHOW</h4>
          <p>${escapeHTML(report.researchConsensusSummary)}</p>
        </div>

        ${report.nuancesAndOmissions?.length ? `
          <div class="confrontation-block">
            <h4>KEY NUANCES &amp; OMISSIONS</h4>
            <ul class="nuance-list">
              ${report.nuancesAndOmissions.map((b) => `<li>${escapeHTML(b)}</li>`).join("")}
            </ul>
          </div>
        ` : ""}
      </div>

      <div class="pill-strip" style="padding:12px 0 4px;">
        ${opts.map((opt) => `
          <button class="pill-btn ${state.researchFilter === opt ? "active" : ""}" data-research-filter="${escapeHTML(opt)}">${escapeHTML(opt)}</button>
        `).join("")}
      </div>

      <div class="study-list">
        ${displayed.map((w) => `
          <article class="study-card">
            <div class="study-badges">
              <span class="study-tier-pill">${escapeHTML(TIER_BADGES[w.tier] || "STUDY")}</span>
              <span>${escapeHTML((w.discipline || "").toUpperCase())}</span>
              ${w.citationCount > 0 ? `<span class="study-cites">Cited by ${w.citationCount}</span>` : ""}
            </div>
            <h4 class="study-title">${escapeHTML(w.title)}</h4>
            <div class="study-meta">${escapeHTML(w.authors)}${w.institution ? ` · ${escapeHTML(w.institution)}` : ""}${w.year ? ` · ${w.year}` : ""}</div>
            <p class="study-finding">${escapeHTML(w.keyFinding)}</p>
            <div class="study-actions">
              <a class="study-link-btn" href="${escapeHTML(w.url)}" target="_blank" rel="noopener">
                <span>${w.tier === "scholarly_book" ? "Book Page" : "Original Study"}</span>
                <span>↗</span>
              </a>
              ${w.pdfURL ? `
                <a class="study-link-btn pdf" href="${escapeHTML(w.pdfURL)}" target="_blank" rel="noopener">
                  <span>Open PDF</span>
                  <span>↗</span>
                </a>
              ` : ""}
            </div>
          </article>
        `).join("")}
      </div>
    `;
  }

  function renderResearchSectionOnly(story) {
    const el = document.getElementById("research-section");
    if (el && story) {
      el.innerHTML = renderResearchInnerHTML(story);
    }
  }

  function openStory(id, pushHistory = true) {
    const story = findStory(id);
    if (!story) return;
    state.activeStoryId = id;
    state.researchError = "";
    state.researchFilter = "All";
    state.editingResearchQuery = false;
    state.customResearchQuery = state.researchCache[id]?.researchQuery || buildAcademicQuery(story);

    if (pushHistory && location.hash !== `#story-${id}`) {
      history.pushState({ storyId: id }, "", `#story-${id}`);
    }

    const overlay = document.getElementById("story-detail");
    const container = document.getElementById("detail-scroll");
    const lead = (story.articles || [])[0];
    const paragraphs = (story.resume && story.resume.length)
      ? story.resume
      : (story.summary ? [story.summary] : []);

    const vc = story.visionComparison || {
      placedBias: story.leadSource?.bias || "center",
      keyDifference: story.summary || story.title,
      leftVision: null,
      centerVision: null,
      rightVision: null
    };
    const placedBias = vc.placedBias || story.leadSource?.bias || "center";
    const placedBucket = biasBucket(placedBias);

    const renderVisionBlock = (label, bucket, text, emptyMsg) => {
      const outlets = uniqueOutletsForBucket(story, bucket);
      const color = bucket === "left" ? "var(--bias-left)" : (bucket === "right" ? "var(--bias-right)" : "var(--bias-center)");
      const outletText = outlets.length
        ? `· ${outlets.slice(0, 2).join(", ")}${outlets.length > 2 ? ` +${outlets.length - 2}` : ""}`
        : "";
      const leadTag = placedBucket === bucket
        ? `<span class="lead-stand-tag" style="color:${color};background:color-mix(in srgb, ${color} 14%, transparent);">LEAD STAND</span>`
        : "";

      return `
        <div class="vision-block">
          <div class="vision-accent ${text ? "" : "dim"}" style="background:${color};"></div>
          <div style="flex:1;min-width:0;">
            <div class="vision-head">
              <span class="vision-label">${label}</span>
              ${leadTag}
              ${outletText ? `<span class="vision-outlets">${escapeHTML(outletText)}</span>` : ""}
            </div>
            ${text
              ? `<p class="vision-text">${escapeHTML(text)}</p>`
              : `<p class="vision-empty">${escapeHTML(emptyMsg)}</p>`}
          </div>
        </div>
      `;
    };

    const bd = story.biasBreakdown || { leftShare: 0, centerShare: 1, rightShare: 0, totalSources: 1 };
    const coverageHTML = bd.totalSources >= 2
      ? `
        <div class="full-spectrum-bar">
          ${bd.leftShare > 0 ? `<span class="bg-left" style="width:${Math.max(4, Math.round(bd.leftShare * 100))}%"></span>` : ""}
          ${bd.centerShare > 0 ? `<span class="bg-center" style="width:${Math.max(4, Math.round(bd.centerShare * 100))}%"></span>` : ""}
          ${bd.rightShare > 0 ? `<span class="bg-right" style="width:${Math.max(4, Math.round(bd.rightShare * 100))}%"></span>` : ""}
        </div>
        <div class="spectrum-legend">
          <span class="legend-item"><span class="bias-dot bg-left"></span>Left ${Math.round(bd.leftShare * 100)}%</span>
          <span class="legend-item"><span class="bias-dot bg-center"></span>Center ${Math.round(bd.centerShare * 100)}%</span>
          <span class="legend-item"><span class="bias-dot bg-right"></span>Right ${Math.round(bd.rightShare * 100)}%</span>
        </div>
        ${bd.blindspotLabel ? `<div style="margin-top:10px;font-size:12px;color:var(--secondary);">Coverage note: ${escapeHTML(bd.blindspotLabel)}</div>` : ""}
      `
      : `
        <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap;">
          <strong style="font-size:14px;font-weight:500;">${escapeHTML(story.leadSource?.name || "")}</strong>
          <div style="display:flex;gap:6px;">
            <span class="subtle-pill"><span class="bias-dot" style="background:${biasColorVar(story.leadSource?.bias)}"></span>${escapeHTML(BIAS_LABELS[story.leadSource?.bias] || "Center")}</span>
            <span class="subtle-pill">${escapeHTML(FACTUALITY_LABELS[story.leadSource?.factuality] || "Mostly Factual")}</span>
          </div>
        </div>
        ${story.leadSource?.ownership ? `<div class="ownership-label" style="margin-top:8px;margin-bottom:0;">🏛 ${escapeHTML(story.leadSource.ownership)}</div>` : ""}
      `;

    const timelineHTML = (story.timeline && story.timeline.length >= 2)
      ? `
        <div class="hairline-divider"></div>
        <div class="section-block">
          <div class="section-header">
            <span class="section-title">STORY SO FAR</span>
          </div>
          <div class="surface-card">
            <div class="timeline-list">
              ${story.timeline.map((m, idx) => {
                const isLatest = idx === story.timeline.length - 1;
                return `
                  <div class="timeline-item">
                    <div class="timeline-rail">
                      <span class="timeline-dot ${isLatest ? "latest" : ""}"></span>
                      ${idx < story.timeline.length - 1 ? `<span class="timeline-line"></span>` : ""}
                    </div>
                    <div class="timeline-content">
                      <div class="timeline-date ${isLatest ? "latest" : ""}">
                        ${escapeHTML(m.dateLabel)}${m.outlet ? ` <span style="font-weight:400;text-transform:none;color:var(--tertiary);">· ${escapeHTML(m.outlet)}</span>` : ""}
                      </div>
                      <p class="timeline-text" style="font-weight:${isLatest ? "500" : "400"};">${escapeHTML(m.text)}</p>
                    </div>
                  </div>
                `;
              }).join("")}
            </div>
          </div>
        </div>
      `
      : "";

    const primaryItems = (story.primarySources && story.primarySources.length)
      ? story.primarySources
      : detectReferencedPrimarySources(story);

    const primarySourcesHTML = primaryItems.length
      ? `
        <div class="section-block" style="margin-top:8px;">
          <div class="section-header">
            <span class="section-title">PRIMARY SOURCES &amp; DOCUMENTS</span>
          </div>
          <div class="surface-card" style="padding:4px 14px;">
            <div class="primary-source-list">
              ${primaryItems.map((item) => `
                <a class="primary-source-row" href="${escapeHTML(item.url)}" target="_blank" rel="noopener">
                  <span style="font-size:14px;color:var(--secondary);flex-shrink:0;">${item.isDirectLink ? "📄" : "🏛"}</span>
                  <div style="flex:1;min-width:0;">
                    <div class="primary-source-title">${escapeHTML(item.title)}</div>
                    <div class="primary-source-meta">
                      <span class="primary-kind-pill">${escapeHTML(item.kind)}</span>
                      <span>· ${escapeHTML(item.domain)}</span>
                    </div>
                  </div>
                  <span style="color:var(--tertiary);font-size:12px;">↗</span>
                </a>
              `).join("")}
            </div>
          </div>
        </div>
      `
      : "";

    const framing = story.framingComparison || buildFramingComparison(story);
    const framingHTML = (framing && framing.items && framing.items.length)
      ? `
        <div class="hairline-divider"></div>
        <div class="section-block">
          <div class="section-header">
            <span class="section-title">HOW WORDS SHIFT</span>
          </div>
          <div class="surface-card">
            <p class="key-difference">${escapeHTML(framing.overview)}</p>
            <div class="framing-list">
              ${framing.items.map((it) => `
                <div class="framing-item">
                  <div class="framing-head">
                    <span class="framing-source">
                      <span class="bias-dot" style="background:${biasColorVar(it.bias)}"></span>
                      ${it.country ? `<span>${escapeHTML(countryFlag(it.country))}</span>` : ""}
                      <span>${escapeHTML(it.sourceName)}</span>
                    </span>
                    <span class="framing-cue-tag">${escapeHTML(it.framingCue)}</span>
                  </div>
                  <p class="framing-quote">“${escapeHTML(it.quote)}”</p>
                  ${it.highlightedTerms && it.highlightedTerms.length ? `
                    <div class="framing-terms">
                      <span>Framing words:</span>
                      ${it.highlightedTerms.map((term) => `
                        <span class="framing-term-pill" style="color:${biasColorVar(it.bias)};background:color-mix(in srgb, ${biasColorVar(it.bias)} 12%, transparent);">${escapeHTML(term)}</span>
                      `).join("")}
                    </div>
                  ` : ""}
                </div>
              `).join("")}
            </div>
          </div>
        </div>
      `
      : "";

    const countries = (story.countryPerspectives && story.countryPerspectives.length >= 2)
      ? story.countryPerspectives
      : buildCountryPerspectives(story);
    const countryLensHTML = (countries && countries.length >= 2)
      ? `
        <div class="hairline-divider"></div>
        <div class="section-block">
          <div class="section-header">
            <span class="section-title">INTERNATIONAL LENS</span>
            <span style="font-size:12px;color:var(--tertiary);">${countries.length} countries</span>
          </div>
          <div class="surface-card">
            <div class="country-lens-list">
              ${countries.map((c) => `
                <div class="country-lens-item">
                  <div class="country-head">
                    <span>${escapeHTML(c.flag)}</span>
                    <span>${escapeHTML(c.country)} Press</span>
                    <span class="country-outlets">· ${escapeHTML(c.outlets.slice(0, 2).join(", "))}${c.outlets.length > 2 ? ` +${c.outlets.length - 2}` : ""}</span>
                  </div>
                  <p class="country-summary">${escapeHTML(c.angleSummary)}</p>
                </div>
              `).join("")}
            </div>
          </div>
        </div>
      `
      : "";

    const allSourcesHTML = (story.articles || []).length > 1
      ? `
        <div class="section-block">
          <div class="section-header">
            <span class="section-title">ALL SOURCES (${story.articles.length})</span>
          </div>
          <div>
            ${story.articles.map((art) => {
              const c = art.source?.country || inferCountry(art.source?.domain, art.source?.name, story.region);
              return `
              <a class="source-row" href="${escapeHTML(art.url)}" target="_blank" rel="noopener" data-read-bias="${escapeHTML(art.source?.bias || "center")}">
                <div style="min-width:0;flex:1;">
                  <div class="source-row-top">
                    <span class="bias-dot" style="background:${biasColorVar(art.source?.bias)}"></span>
                    <span>${escapeHTML(countryFlag(c))}</span>
                    <span class="source-row-name">${escapeHTML(art.source?.name || "")}</span>
                    <span style="color:var(--tertiary);">·</span>
                    <span style="color:var(--secondary);">${escapeHTML(BIAS_LABELS[art.source?.bias] || "Center")}</span>
                    <span style="margin-left:auto;color:var(--tertiary);font-size:11px;">${escapeHTML(relativeTime(art.publishedAt))}</span>
                  </div>
                  ${art.source?.ownership ? `<div class="ownership-label">🏛 ${escapeHTML(art.source.ownership)}</div>` : ""}
                  <p class="source-row-title">${escapeHTML(art.title)}</p>
                </div>
                <span style="color:var(--tertiary);font-size:12px;padding-top:2px;">↗</span>
              </a>
            `;
            }).join("")}
          </div>
        </div>
      `
      : "";

    container.innerHTML = `
      <div class="story-meta">
        ${story.isLiveSearch ? `<span class="live-badge">LIVE DOSSIER</span>` : ""}
        <span>${escapeHTML((story.category || "world").toUpperCase())}</span>
        <span class="dot-sep">·</span>
        <span class="time">${escapeHTML(relativeTime(story.publishedAt))}</span>
        <span class="dot-sep">·</span>
        <span class="time">${escapeHTML(story.leadSource?.name || "")}</span>
      </div>
      <h1 class="detail-headline">${escapeHTML(story.title)}</h1>

      ${renderHeroImageHTML(story.imageUrl)}

      <div class="section-header" style="margin-top:4px;">
        <span class="section-title">STORY BRIEF</span>
      </div>
      <div class="brief-paragraphs">
        ${paragraphs.map((p) => `<p>${escapeHTML(p)}</p>`).join("")}
      </div>

      ${lead ? `
        <a class="read-original-btn" href="${escapeHTML(lead.url)}" target="_blank" rel="noopener" data-read-bias="${escapeHTML(lead.source?.bias || "center")}">
          <span>Read full original at ${escapeHTML(lead.source?.name || "")}</span>
          <span>↗</span>
        </a>
      ` : ""}

      ${primarySourcesHTML}

      ${timelineHTML}

      <div class="hairline-divider"></div>

      <div class="section-block">
        <div class="section-header">
          <span class="section-title">ARTICLE STAND &amp; PERSPECTIVES</span>
          <button id="detail-guide-btn" class="text-link-btn" style="color:var(--secondary);">ⓘ Guide</button>
        </div>
        <div class="surface-card">
          <div class="placement-header">
            <span>${escapeHTML(story.leadSource?.name || "")} Stand</span>
            <span class="subtle-pill"><span class="bias-dot" style="background:${biasColorVar(placedBias)}"></span>${escapeHTML(BIAS_LABELS[placedBias] || "Center")}</span>
          </div>
          <div class="placement-track">
            ${BIAS_ORDER.map((b) => {
              const active = b === placedBias;
              return `<span class="placement-step ${active ? "active" : ""}" style="${active ? `background:${biasColorVar(b)}` : ""}"></span>`;
            }).join("")}
          </div>
          <div class="placement-labels">
            <span>Left</span><span>Center</span><span>Right</span>
          </div>

          <p class="key-difference">${escapeHTML(vc.keyDifference || "")}</p>

          <div class="vision-blocks">
            ${renderVisionBlock("LEFT", "left", vc.leftVision, "No Left-leaning source in this cluster yet.")}
            ${renderVisionBlock("CENTER", "center", vc.centerVision, "No Center source in this cluster yet.")}
            ${renderVisionBlock("RIGHT", "right", vc.rightVision, "No Right-leaning source in this cluster yet.")}
          </div>
        </div>
      </div>

      ${framingHTML}

      ${countryLensHTML}

      <div class="hairline-divider"></div>

      <section id="research-section" class="section-block">
        ${renderResearchInnerHTML(story)}
      </section>

      <div class="hairline-divider"></div>

      <div class="section-block">
        <div class="section-header">
          <span class="section-title">COVERAGE</span>
          ${bd.totalSources >= 2 ? `<span style="font-size:12px;color:var(--tertiary);">${bd.totalSources} outlets</span>` : ""}
        </div>
        <div class="surface-card">${coverageHTML}</div>
      </div>

      ${allSourcesHTML}
    `;

    overlay.classList.remove("hidden");
    overlay.setAttribute("aria-hidden", "false");
    container.scrollTop = 0;
    updateDetailBookmarkIcon();
  }

  function openBrief(index = 0) {
    state.briefOpen = true;
    state.briefIndex = index;
    const overlay = document.getElementById("brief-overlay");
    overlay.classList.remove("hidden");
    overlay.setAttribute("aria-hidden", "false");
    renderBriefPage();
  }

  function closeBrief() {
    state.briefOpen = false;
    const overlay = document.getElementById("brief-overlay");
    overlay.classList.add("hidden");
    overlay.setAttribute("aria-hidden", "true");
    renderToday();
  }

  function renderBriefPage() {
    const briefList = getBriefStories();
    const total = briefList.length;
    const idx = Math.max(0, Math.min(state.briefIndex, total));
    state.briefIndex = idx;

    document.getElementById("brief-edition-label").textContent = getBriefEditionTitle().toUpperCase();
    document.getElementById("brief-step-label").textContent = idx < total ? `Story ${idx + 1} of ${total}` : "Edition Complete";
    document.getElementById("brief-progress-bars").innerHTML = briefList.map((_, i) =>
      `<span class="brief-bar ${i <= idx ? "done" : ""}"></span>`
    ).join("");

    const body = document.getElementById("brief-body");
    const prevBtn = document.getElementById("brief-prev");
    const nextBtn = document.getElementById("brief-next");
    prevBtn.style.visibility = idx > 0 ? "visible" : "hidden";

    if (idx >= total) {
      nextBtn.style.display = "none";
      body.innerHTML = `
        <div class="empty-state" style="padding:80px 24px;">
          <div style="font-size:36px;margin-bottom:12px;">✓</div>
          <h3 style="font-size:24px;font-weight:600;margin-bottom:10px;">You’re all caught up</h3>
          <p style="margin-bottom:24px;">You’ve read today’s ${total} essential stories—with full context across perspectives.</p>
          <button id="brief-done-cta" class="pill-cta">Back to Today</button>
        </div>
      `;
      return;
    }

    const story = briefList[idx];
    markBriefRead(story.id);
    nextBtn.style.display = "inline-block";
    nextBtn.textContent = idx === total - 1 ? "Finish Brief ✓" : "Next Story ›";

    const paragraphs = (story.resume && story.resume.length) ? story.resume : (story.summary ? [story.summary] : []);
    const placedBias = story.visionComparison?.placedBias || story.leadSource?.bias || "center";
    const bd = story.biasBreakdown || { leftShare: 0, centerShare: 1, rightShare: 0, totalSources: 1 };

    body.innerHTML = `
      <div class="story-meta">
        <span>${escapeHTML((story.category || "world").toUpperCase())}</span>
        <span class="dot-sep">·</span>
        <span class="time">${escapeHTML(relativeTime(story.publishedAt))}</span>
      </div>
      <h1 class="detail-headline">${escapeHTML(story.title)}</h1>
      <div style="display:flex;align-items:center;gap:8px;flex-wrap:wrap;margin:-8px 0 14px;">
        <strong style="font-size:12.5px;color:var(--secondary);">${escapeHTML(story.leadSource?.name || "")}</strong>
        ${story.leadSource?.ownership ? `<span class="ownership-label" style="margin:0;">🏛 ${escapeHTML(story.leadSource.ownership)}</span>` : ""}
      </div>
      ${renderHeroImageHTML(story.imageUrl)}
      <div class="brief-paragraphs">
        ${paragraphs.map((p) => `<p>${escapeHTML(p)}</p>`).join("")}
      </div>
      <div class="surface-card" style="display:flex;align-items:center;justify-content:space-between;gap:10px;flex-wrap:wrap;">
        <div style="display:flex;align-items:center;gap:8px;">
          <span class="subtle-pill"><span class="bias-dot" style="background:${biasColorVar(placedBias)}"></span>${escapeHTML(BIAS_LABELS[placedBias] || "Center")}</span>
          ${bd.totalSources >= 2 ? `<span style="font-size:12px;color:var(--tertiary);">${bd.totalSources} sources</span>` : ""}
        </div>
        <button class="text-link-btn" style="color:var(--ink);font-weight:600;font-size:13px;" data-open-full-from-brief="${escapeHTML(story.id)}">Full Analysis →</button>
      </div>
    `;
    body.scrollTop = 0;
  }

  function closeStory(fromPopstate = false) {
    const overlay = document.getElementById("story-detail");
    overlay.classList.add("hidden");
    overlay.setAttribute("aria-hidden", "true");
    state.activeStoryId = null;
    if (!fromPopstate && location.hash.startsWith("#story-")) {
      history.back();
    }
  }

  function switchTab(tab) {
    state.activeTab = tab;
    document.querySelectorAll(".tab-view").forEach((el) => el.classList.remove("active"));
    document.getElementById(`view-${tab}`).classList.add("active");
    document.querySelectorAll(".tab-btn").forEach((btn) => {
      btn.classList.toggle("active", btn.dataset.tab === tab);
    });
    if (tab === "saved") renderSaved();
    if (tab === "search") renderSearch();
  }

  function renderAll() {
    renderToday();
    if (state.activeTab === "saved") renderSaved();
    if (state.activeTab === "search") renderSearch();
    document.getElementById("status-count").textContent = String(state.stories.length);
    document.getElementById("status-updated").textContent = state.generatedAt ? relativeTime(state.generatedAt) : "—";
  }

  function wireEvents() {
    document.querySelectorAll(".tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => switchTab(btn.dataset.tab));
    });

    document.getElementById("filter-strip").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-filter]");
      if (!btn) return;
      state.filter = btn.dataset.filter;
      renderToday();
    });

    document.getElementById("search-pills").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-angle]");
      if (!btn) return;
      state.searchAngle = btn.dataset.angle;
      renderSearch();
    });

    const searchInput = document.getElementById("search-input");
    const searchClear = document.getElementById("search-clear");
    searchInput.placeholder = "Any topic, headline, or outlet";
    searchInput.addEventListener("input", () => {
      state.searchQuery = searchInput.value;
      state.liveSearchError = "";
      searchClear.classList.toggle("hidden", !searchInput.value);
      renderSearch();
    });
    searchInput.addEventListener("keydown", (e) => {
      if (e.key === "Enter") {
        e.preventDefault();
        generateLiveTopicDossier(searchInput.value);
      }
    });
    searchClear.addEventListener("click", () => {
      searchInput.value = "";
      state.searchQuery = "";
      state.liveSearchError = "";
      searchClear.classList.add("hidden");
      renderSearch();
    });

    document.body.addEventListener("click", (e) => {
      if (e.target.closest("#research-trigger-btn")) {
        if (state.activeStoryId) runResearchConfrontation(state.activeStoryId);
        return;
      }
      if (e.target.closest("#research-refine-btn")) {
        state.editingResearchQuery = true;
        if (state.activeStoryId) renderResearchSectionOnly(findStory(state.activeStoryId));
        return;
      }
      if (e.target.closest("#research-run-btn")) {
        const inp = document.getElementById("research-query-input");
        if (inp) state.customResearchQuery = inp.value;
        state.editingResearchQuery = false;
        if (state.activeStoryId) runResearchConfrontation(state.activeStoryId, state.customResearchQuery);
        return;
      }
      const rFilter = e.target.closest("[data-research-filter]");
      if (rFilter) {
        state.researchFilter = rFilter.dataset.researchFilter;
        if (state.activeStoryId) renderResearchSectionOnly(findStory(state.activeStoryId));
        return;
      }
      if (e.target.closest("#live-search-trigger-btn")) {
        generateLiveTopicDossier(state.searchQuery);
        return;
      }
      if (e.target.closest("#open-brief-btn")) {
        openBrief(0);
        return;
      }
      if (e.target.id === "brief-done-cta") {
        closeBrief();
        return;
      }
      const fullBtn = e.target.closest("[data-open-full-from-brief]");
      if (fullBtn) {
        const sid = fullBtn.dataset.openFullFromBrief;
        closeBrief();
        openStory(sid);
        return;
      }
      const card = e.target.closest("[data-story-id]");
      if (card) {
        openStory(card.dataset.storyId);
        return;
      }
      const link = e.target.closest("[data-read-bias]");
      if (link) {
        recordRead(link.dataset.readBias);
        return;
      }
      if (e.target.id === "reset-balance-btn") {
        state.readingBalance = { left: 0, center: 0, right: 0 };
        saveJSON(STORAGE_KEYS.balance, state.readingBalance);
        renderSaved();
        return;
      }
      if (e.target.id === "detail-guide-btn") {
        openModal("guide-modal");
      }
    });

    document.getElementById("brief-close").addEventListener("click", closeBrief);
    document.getElementById("brief-prev").addEventListener("click", () => {
      state.briefIndex = Math.max(0, state.briefIndex - 1);
      renderBriefPage();
    });
    document.getElementById("brief-next").addEventListener("click", () => {
      state.briefIndex += 1;
      renderBriefPage();
    });

    document.getElementById("detail-back").addEventListener("click", () => closeStory(false));
    document.getElementById("detail-bookmark").addEventListener("click", () => {
      if (state.activeStoryId) toggleSave(findStory(state.activeStoryId));
    });
    document.getElementById("detail-share").addEventListener("click", async () => {
      const story = findStory(state.activeStoryId);
      if (!story) return;
      const url = (story.articles && story.articles[0]?.url) || location.href;
      if (navigator.share) {
        try { await navigator.share({ title: story.title, url }); } catch {}
      } else if (navigator.clipboard) {
        await navigator.clipboard.writeText(url);
      }
    });

    document.getElementById("refresh-btn").addEventListener("click", () => loadFeed(true));
    document.getElementById("settings-btn").addEventListener("click", () => openModal("settings-modal"));
    document.getElementById("settings-close").addEventListener("click", () => closeModal("settings-modal"));
    document.getElementById("guide-close").addEventListener("click", () => closeModal("guide-modal"));
    document.getElementById("open-guide-from-settings").addEventListener("click", () => {
      closeModal("settings-modal");
      openModal("guide-modal");
    });

    document.getElementById("share-app-btn").addEventListener("click", async () => {
      const shareURL = location.href.split("#")[0];
      if (navigator.share) {
        try { await navigator.share({ title: "Sift News", text: "Read Sift on your phone", url: shareURL }); } catch {}
      } else if (navigator.clipboard) {
        await navigator.clipboard.writeText(shareURL);
      }
    });

    const toggleBias = document.getElementById("toggle-bias");
    const toggleFrench = document.getElementById("toggle-french");
    const themeSelect = document.getElementById("theme-select");

    toggleBias.checked = state.settings.showBiasInFeed;
    toggleFrench.checked = state.settings.includeFrenchNews;
    themeSelect.value = state.settings.theme || "auto";

    toggleBias.addEventListener("change", () => {
      state.settings.showBiasInFeed = toggleBias.checked;
      saveJSON(STORAGE_KEYS.settings, state.settings);
      renderAll();
    });
    toggleFrench.addEventListener("change", () => {
      state.settings.includeFrenchNews = toggleFrench.checked;
      saveJSON(STORAGE_KEYS.settings, state.settings);
      renderAll();
    });
    themeSelect.addEventListener("change", () => {
      state.settings.theme = themeSelect.value;
      saveJSON(STORAGE_KEYS.settings, state.settings);
      applyTheme();
    });

    document.querySelectorAll(".sheet-backdrop").forEach((backdrop) => {
      backdrop.addEventListener("click", (e) => {
        if (e.target === backdrop) closeModal(backdrop.id);
      });
    });

    document.body.addEventListener("keydown", (e) => {
      if (e.key === "Enter" && e.target && e.target.id === "research-query-input") {
        e.preventDefault();
        state.customResearchQuery = e.target.value;
        state.editingResearchQuery = false;
        if (state.activeStoryId) runResearchConfrontation(state.activeStoryId, state.customResearchQuery);
      }
    });

    window.addEventListener("popstate", () => {
      if (state.activeStoryId && !location.hash.startsWith("#story-")) {
        closeStory(true);
      }
    });
  }

  function openModal(id) {
    const el = document.getElementById(id);
    el.classList.remove("hidden");
    el.setAttribute("aria-hidden", "false");
  }

  function closeModal(id) {
    const el = document.getElementById(id);
    el.classList.add("hidden");
    el.setAttribute("aria-hidden", "true");
  }

  function registerSW() {
    if ("serviceWorker" in navigator) {
      navigator.serviceWorker.register("./sw.js").catch(() => {});
    }
  }

  async function loadOutletDirectory() {
    try {
      const res = await fetch("./outlet_directory.json");
      if (res.ok) {
        state.outletDirectory = await res.json();
      }
    } catch {}
  }

  applyTheme();
  setupInstallBanner();
  wireEvents();
  registerSW();
  renderAll();
  loadOutletDirectory();
  loadFeed(false);

  setInterval(() => loadFeed(false), 15 * 60 * 1000);
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "visible") {
      loadFeed(false);
    }
  });
})();
