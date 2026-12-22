(() => {
  "use strict";

  const STORAGE_KEYS = {
    feedCache: "sift.pwa.feedCache.v6",
    saved: "sift.pwa.savedStories.v1",
    liveStories: "sift.pwa.liveStories.v1",
    researchCache: "sift.pwa.researchCache.v2",
    balance: "sift.pwa.readingBalance.v1",
    settings: "sift.pwa.settings.v1",
    installDismissed: "sift.pwa.installDismissed.v1",
    briefDate: "sift.pwa.briefDate.v1",
    briefReadIds: "sift.pwa.briefReadIds.v1",
    readIds: "sift.pwa.readStoryIds.v1",
    whatsNewV15: "sift.pwa.seenUpdate.1.6.0",
    onboardingDone: "sift.pwa.onboardingDone.v1",
    openCount: "sift.pwa.openCount.v1",
    politicsFr: "sift.pwa.politicsFr.v16",
    savedProposals: "sift.pwa.savedProposals.v1",
    anonId: "sift.pwa.anonInstallId.v1",
    lastPingDate: "sift.pwa.lastPingDate.v1"
  };

  // Set to your deployed Cloudflare Worker URL (e.g. "https://sift-telemetry.<subdomain>.workers.dev")
  const SIFT_TELEMETRY_URL = "https://script.google.com/macros/s/AKfycbzcI1yCwDMknFXjF8XY2jwzZIMHOeApxgUVjDDrOqRgXMixL_WAIPHV4qZBTz-FDvzl/exec";
  const SIFT_GITHUB_ISSUES_URL = "https://github.com/xeroxprv/Sift/issues/new";

  const POLITICS_THEMES = [
    "All",
    "Économie",
    "Institutions & société",
    "Écologie",
    "Europe",
    "Santé & social",
    "Éducation",
    "Sécurité",
    "Immigration"
  ];

  const COUNTRY_FLAGS = {
    US: "🇺🇸", UK: "🇬🇧", France: "🇫🇷", Germany: "🇩🇪", Qatar: "🇶🇦",
    EU: "🇪🇺", Canada: "🇨🇦", Japan: "🇯🇵", Israel: "🇮🇱", Australia: "🇦🇺",
    India: "🇮🇳", "Hong Kong": "🇭🇰", Ireland: "🇮🇪", Spain: "🇪🇸", Italy: "🇮🇹",
    Switzerland: "🇨🇭", Belgium: "🇧🇪", Brazil: "🇧🇷", Argentina: "🇦🇷",
    Portugal: "🇵🇹", International: "🌐"
  };

  const BIAS_ORDER = ["left", "lean_left", "center", "lean_right", "right"];
  const BIAS_LABELS_EN = {
    left: "Left",
    lean_left: "Lean Left",
    center: "Center",
    lean_right: "Lean Right",
    right: "Right"
  };
  const BIAS_LABELS_FR = {
    left: "Gauche",
    lean_left: "Centre-gauche",
    center: "Centre",
    lean_right: "Centre-droit",
    right: "Droite"
  };
  const FACTUALITY_LABELS_EN = {
    high: "High Factuality",
    mostly_factual: "Mostly Factual",
    mixed: "Mixed Factuality"
  };
  const FACTUALITY_LABELS_FR = {
    high: "Haute fiabilité",
    mostly_factual: "Plutôt factuel",
    mixed: "Fiabilité mixte"
  };
  const BIAS_LABELS = new Proxy(BIAS_LABELS_EN, {
    get(target, prop) {
      const map = (typeof state !== "undefined" && state.settings?.language === "fr") ? BIAS_LABELS_FR : BIAS_LABELS_EN;
      return prop in map ? map[prop] : target[prop];
    }
  });
  const FACTUALITY_LABELS = new Proxy(FACTUALITY_LABELS_EN, {
    get(target, prop) {
      const map = (typeof state !== "undefined" && state.settings?.language === "fr") ? FACTUALITY_LABELS_FR : FACTUALITY_LABELS_EN;
      return prop in map ? map[prop] : target[prop];
    }
  });

  function localizeBlindspotLabel(lbl) {
    if (!lbl) return "";
    const s = String(lbl);
    if (state.settings?.language !== "fr") return s;
    return s
      .replace(/Low Left Coverage/gi, "Faible couverture à gauche")
      .replace(/Low Right Coverage/gi, "Faible couverture à droite")
      .replace(/No Left Coverage/gi, "Aucune couverture à gauche")
      .replace(/No Right Coverage/gi, "Aucune couverture à droite")
      .replace(/Left Blindspot/gi, "Angle mort à gauche")
      .replace(/Right Blindspot/gi, "Angle mort à droite");
  }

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
    archiveScope: "all",
    archiveDays: 14,
    archiveVisibleCount: 25,
    isGeneratingLive: false,
    liveSearchError: "",
    researchLoadingId: null,
    researchError: "",
    researchFilter: "All",
    editingResearchQuery: false,
    customResearchQuery: "",
    activeStoryId: null,
    politicsData: loadJSON(STORAGE_KEYS.politicsFr, null),
    politicsMode: "party",
    politicsTheme: "All",
    politicsSearch: "",
    politicsSavedOnly: false,
    savedProposalIds: loadJSON(STORAGE_KEYS.savedProposals, []),
    politicsCompareA: "melenchon",
    politicsCompareB: "le-pen",
    politicsHemicyclePartyId: null,
    activeProposal: null,
    liveProposalStudies: {},
    briefIndex: 0,
    briefOpen: false,
    hasAnimatedInitialFeed: false,
    animateNextTodayList: false,
    briefReadIds: loadTodayBriefIds(),
    readStoryIds: loadJSON(STORAGE_KEYS.readIds, []),
    savedStories: loadJSON(STORAGE_KEYS.saved, []),
    readingBalance: loadJSON(STORAGE_KEYS.balance, { left: 0, center: 0, right: 0 }),
    openCount: 1,
    welcomeHeaderDismissedSession: false,
    storyOriginalOverrides: {},
    settings: Object.assign(
      {
        showBiasInFeed: true,
        includeFrenchNews: true,
        translateEnglishToFrench: true,
        theme: "auto",
        language: "en",
        preferredCategories: [],
        followedKeywords: [],
        mutedKeywords: [],
        morningBriefLength: 5,
        forYouOnly: false
      },
      loadJSON(STORAGE_KEYS.settings, {})
    )
  };

  const WELCOME_HEADER_MAX_OPENS = 10;

  function hasFrenchTranslation(story) {
    return Boolean(story && story.region !== "fr" && story.fr && typeof story.fr.title === "string" && story.fr.title.trim());
  }

  function shouldTranslateStory(story) {
    if (!hasFrenchTranslation(story)) return false;
    if (Object.prototype.hasOwnProperty.call(state.storyOriginalOverrides, story.id)) {
      return !state.storyOriginalOverrides[story.id];
    }
    return (state.settings?.language || "en") === "fr" && state.settings?.translateEnglishToFrench !== false;
  }

  function getStoryTitle(story) {
    if (shouldTranslateStory(story) && story.fr?.title) return story.fr.title;
    return story?.title || "";
  }

  function getStorySummary(story) {
    if (shouldTranslateStory(story) && story.fr?.summary) return story.fr.summary;
    return story?.summary || "";
  }

  function getStoryTldr(story) {
    if (shouldTranslateStory(story) && Array.isArray(story.fr?.tldr) && story.fr.tldr.length) {
      return story.fr.tldr;
    }
    return Array.isArray(story?.tldr) ? story.tldr : [];
  }

  function getStoryResume(story) {
    if (shouldTranslateStory(story) && Array.isArray(story.fr?.resume) && story.fr.resume.length) {
      return story.fr.resume;
    }
    if (Array.isArray(story?.resume) && story.resume.length) return story.resume;
    const sum = getStorySummary(story);
    return sum ? [sum] : [];
  }

  function getStoryVision(story) {
    const baseVc = story?.visionComparison || {
      placedBias: story?.leadSource?.bias || "center",
      keyDifference: getStorySummary(story) || getStoryTitle(story),
      leftVision: null,
      centerVision: null,
      rightVision: null
    };
    if (!shouldTranslateStory(story) || !story?.fr?.visionComparison) return baseVc;
    const frVc = story.fr.visionComparison;
    return {
      placedBias: baseVc.placedBias,
      placementReason: frVc.placementReason || baseVc.placementReason,
      keyDifference: frVc.keyDifference || baseVc.keyDifference,
      leftVision: baseVc.leftVision ? (frVc.leftVision || baseVc.leftVision) : null,
      centerVision: baseVc.centerVision ? (frVc.centerVision || baseVc.centerVision) : null,
      rightVision: baseVc.rightVision ? (frVc.rightVision || baseVc.rightVision) : null,
      isAIGenerated: baseVc.isAIGenerated
    };
  }

  function computeStoryBiasBreakdown(story) {
    const articles = Array.isArray(story?.articles) ? story.articles : [];
    if (articles.length > 0) {
      let leftCount = 0;
      let centerCount = 0;
      let rightCount = 0;
      for (const art of articles) {
        const b = biasBucket(art?.source?.bias || "center");
        if (b === "left") leftCount += 1;
        else if (b === "right") rightCount += 1;
        else centerCount += 1;
      }
      const total = articles.length;
      const leftShare = leftCount / total;
      const centerShare = centerCount / total;
      const rightShare = rightCount / total;
      let isBlindspot = false;
      let blindspotLabel = null;
      if (total >= 4) {
        if (leftShare === 0 && rightShare >= 0.5) {
          isBlindspot = true;
          blindspotLabel = "Low Left Coverage";
        } else if (rightShare === 0 && leftShare >= 0.5) {
          isBlindspot = true;
          blindspotLabel = "Low Right Coverage";
        }
      }
      return { leftCount, centerCount, rightCount, leftShare, centerShare, rightShare, totalSources: total, isBlindspot, blindspotLabel };
    }
    const bd = story?.biasBreakdown || { leftShare: 0, centerShare: 1, rightShare: 0, totalSources: 1 };
    const sum = (bd.leftShare || 0) + (bd.centerShare || 0) + (bd.rightShare || 0);
    if (sum > 2) {
      return Object.assign({}, bd, {
        leftShare: (bd.leftShare || 0) / sum,
        centerShare: (bd.centerShare || 0) / sum,
        rightShare: (bd.rightShare || 0) / sum
      });
    }
    return bd;
  }

  function shouldShowWelcomeHeader() {
    if (state.welcomeHeaderDismissedSession) return false;
    if ((state.openCount || 1) > WELCOME_HEADER_MAX_OPENS) return false;
    try {
      if (localStorage.getItem(STORAGE_KEYS.onboardingDone) === "1") return false;
    } catch {}
    return true;
  }

  function renderWelcomeTourHeader() {
    const el = document.getElementById("welcome-tour-header");
    if (!el) return;
    if (!shouldShowWelcomeHeader()) {
      el.classList.add("hidden");
      el.innerHTML = "";
      return;
    }
    el.classList.remove("hidden");
    el.innerHTML = `
      <div class="welcome-tour-inner">
        <div class="welcome-tour-copy">
          <span class="welcome-tour-kicker">${escapeHTML(tr("WELCOME TO SIFT", "BIENVENUE SUR SIFT"))}</span>
          <span class="welcome-tour-text">${escapeHTML(tr(
            "See how we compare outlets across Left, Center & Right and track 2027 French programs.",
            "Découvrez comment comparer Gauche, Centre & Droite et les programmes 2027."
          ))}</span>
        </div>
        <div class="welcome-tour-actions">
          <button id="welcome-header-start" type="button" class="welcome-tour-cta">${escapeHTML(tr("Take tour", "Découvrir Sift"))}</button>
          <button id="welcome-header-close" type="button" class="welcome-tour-close" aria-label="${escapeHTML(tr("Hide for this session", "Masquer pour cette session"))}" title="${escapeHTML(tr("Hide for this session", "Masquer pour cette session"))}">×</button>
        </div>
      </div>
    `;
  }

  function tr(en, fr) {
    return (state.settings.language || "en") === "fr" ? fr : en;
  }

  function applyLanguage() {
    const lang = state.settings.language === "fr" ? "fr" : "en";
    document.documentElement.lang = lang === "fr" ? "fr-FR" : "en";
    document.querySelectorAll("[data-i18n-en]").forEach((el) => {
      const val = lang === "fr" ? el.getAttribute("data-i18n-fr") : el.getAttribute("data-i18n-en");
      if (val) el.textContent = val;
    });
    document.querySelectorAll("[data-i18n-placeholder-en]").forEach((el) => {
      const val = lang === "fr" ? el.getAttribute("data-i18n-placeholder-fr") : el.getAttribute("data-i18n-placeholder-en");
      if (val) el.setAttribute("placeholder", val);
    });
    const filterStrip = document.getElementById("filter-strip");
    if (filterStrip) filterStrip.dataset.filtersKey = "";
    const tabMap = {
      today: tr("Today", "À la une"),
      politics: tr("Politics", "Politique"),
      saved: tr("Saved", "Enregistrés"),
      search: tr("Search", "Recherche")
    };
    document.querySelectorAll(".tab-btn[data-tab]").forEach((btn) => {
      const span = btn.querySelector("span");
      const label = tabMap[btn.dataset.tab];
      if (span && label) span.textContent = label;
    });
    const settingsTitle = document.querySelector("#settings-modal .sheet-header h2");
    if (settingsTitle) settingsTitle.textContent = tr("Settings", "Réglages");
    const settingsClose = document.getElementById("settings-close");
    if (settingsClose) settingsClose.textContent = tr("Done", "OK");
    renderWelcomeTourHeader();
  }

  function todayDateKey() {
    return new Date().toISOString().slice(0, 10);
  }

  const layerHideTimers = new WeakMap();

  function prefersReducedMotion() {
    return Boolean(window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches);
  }

  function revealLoadedHeroImages(root) {
    if (!root) return;
    root.querySelectorAll(".hero-img-wrap img, .card-feature-img-wrap img, .story-thumb-wrap img").forEach((img) => {
      if (img.complete && img.naturalWidth >= 260) {
        img.classList.add("is-loaded");
      }
    });
  }

  function showAnimatedLayer(el) {
    if (!el) return;
    const pending = layerHideTimers.get(el);
    if (pending) {
      clearTimeout(pending);
      layerHideTimers.delete(el);
    }
    el.classList.remove("hidden");
    el.setAttribute("aria-hidden", "false");
    if (prefersReducedMotion()) {
      el.classList.add("is-open");
      return;
    }
    el.classList.remove("is-open");
    requestAnimationFrame(() => {
      requestAnimationFrame(() => {
        el.classList.add("is-open");
      });
    });
  }

  function hideAnimatedLayer(el, durationMs = 280, onHidden = null) {
    if (!el) return;
    const pending = layerHideTimers.get(el);
    if (pending) {
      clearTimeout(pending);
      layerHideTimers.delete(el);
    }
    el.setAttribute("aria-hidden", "true");
    el.classList.remove("is-open");
    if (prefersReducedMotion() || el.classList.contains("hidden")) {
      el.classList.add("hidden");
      if (onHidden) onHidden();
      return;
    }
    const timer = setTimeout(() => {
      layerHideTimers.delete(el);
      if (!el.classList.contains("is-open")) {
        el.classList.add("hidden");
        if (onHidden) onHidden();
      }
    }, durationMs);
    layerHideTimers.set(el, timer);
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

  function clampBriefLength(n) {
    return Math.min(10, Math.max(5, Math.round(Number(n) || 5)));
  }

  function isStoryRead(id) {
    return Boolean(id && Array.isArray(state.readStoryIds) && state.readStoryIds.includes(id));
  }

  function markStoryRead(id) {
    if (!id) return;
    if (!Array.isArray(state.readStoryIds)) state.readStoryIds = [];
    if (!state.readStoryIds.includes(id)) {
      state.readStoryIds.push(id);
      if (state.readStoryIds.length > 500) {
        state.readStoryIds = state.readStoryIds.slice(-500);
      }
      saveJSON(STORAGE_KEYS.readIds, state.readStoryIds);
    }
  }

  function estimateReadMinutes(story) {
    if (story && typeof story.estimatedReadMinutes === "number" && story.estimatedReadMinutes > 0) {
      return Math.max(1, Math.round(story.estimatedReadMinutes));
    }
    const text = [
      story?.title || "",
      story?.summary || "",
      ...(Array.isArray(story?.resume) ? story.resume : [])
    ].join(" ").trim();
    if (!text) return 1;
    const words = text.split(/\s+/).filter(Boolean).length;
    return Math.max(1, Math.round(words / 200));
  }

  function storyHaystack(story) {
    return [
      story?.title || "",
      story?.summary || "",
      story?.category || "",
      ...(Array.isArray(story?.resume) ? story.resume : []),
      story?.fr?.title || "",
      story?.fr?.summary || "",
      ...(Array.isArray(story?.fr?.resume) ? story.fr.resume : [])
    ].join(" ").toLowerCase();
  }

  function countKeywordMatches(story, keywords) {
    if (!Array.isArray(keywords) || !keywords.length) return 0;
    const hay = storyHaystack(story);
    let matches = 0;
    for (const kw of keywords) {
      const needle = String(kw || "").trim().toLowerCase();
      if (needle && hay.includes(needle)) matches += 1;
    }
    return matches;
  }

  function isStoryMuted(story) {
    return countKeywordMatches(story, state.settings.mutedKeywords) > 0;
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

  const SAFE_ENTITY_MAP = {
    eacute: "é", egrave: "è", ecirc: "ê", euml: "ë",
    agrave: "à", acirc: "â", auml: "ä",
    igrave: "ì", icirc: "î", iuml: "ï",
    ograve: "ò", ocirc: "ô", ouml: "ö",
    ugrave: "ù", ucirc: "û", uuml: "ü",
    ccedil: "ç", oelig: "œ", aelig: "æ",
    Eacute: "É", Egrave: "È", Ecirc: "Ê", Agrave: "À", Ccedil: "Ç", OElig: "Œ",
    laquo: "«", raquo: "»", rsquo: "’", lsquo: "‘", ldquo: "“", rdquo: "”",
    nbsp: " ", hellip: "…", ndash: "–", mdash: "—",
    quot: '"', apos: "'", amp: "&"
  };

  function decodeSafeEntities(str) {
    let cur = String(str || "");
    if (!cur.includes("&")) return cur;
    for (let pass = 0; pass < 2; pass++) {
      const next = cur
        .replace(/&#(\d{2,5});/g, (m, code) => {
          const n = Number(code);
          return n >= 32 && n <= 1114111 ? String.fromCodePoint(n) : m;
        })
        .replace(/&#x([0-9a-fA-F]{2,5});/g, (m, hex) => {
          const n = parseInt(hex, 16);
          return n >= 32 && n <= 1114111 ? String.fromCodePoint(n) : m;
        })
        .replace(/&([a-zA-Z]{2,8});/g, (m, name) => (SAFE_ENTITY_MAP[name] !== undefined ? SAFE_ENTITY_MAP[name] : m));
      if (next === cur) break;
      cur = next;
    }
    return cur;
  }

  function escapeHTML(str) {
    return decodeSafeEntities(str)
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

  const PAYWALL_TEASER_RE = /réservé à nos abonnés|réservé aux abonnés|cet article est réservé|subscribe to continue reading|already a subscriber|pour lire la suite|subscriber[- ]only|abonnés uniquement/i;

  function inferAccess(domain = "", name = "") {
    const d = String(domain || "").toLowerCase().trim();
    const n = String(name || "").toLowerCase().trim();
    const hay = `${d} ${n}`;
    if (
      /wsj|wall street journal|ft\.com|financial times|economist|lesechos|les échos|les echos|mediapart|bloomberg|lepoint|le point|telegraph|thetimes\.co\.uk|thetimes\.com|barrons|barron's|lexpress|l'express|challenges\.fr/.test(hay) ||
      n === "the times"
    ) {
      return "paywall";
    }
    if (/nytimes|new york times|washingtonpost|washington post|\bwapo\b|lemonde|le monde|lefigaro|le figaro|la-croix|la croix|liberation\.fr|libération|humanite\.fr|l'humanité/.test(hay)) {
      return "metered";
    }
    return "free";
  }

  function getArticleAccess(art) {
    if (!art) return "free";
    if (art.isPaywalled === true) return "paywall";
    const srcAccess = art.source?.access;
    if (srcAccess === "paywall" || srcAccess === "metered" || srcAccess === "free") {
      return srcAccess;
    }
    return inferAccess(art.source?.domain, art.source?.name);
  }

  function isArticlePaywalled(art) {
    if (!art) return false;
    if (art.isPaywalled === true || art.source?.access === "paywall") return true;
    if (typeof art.isPaywalled === "boolean") return art.isPaywalled;
    return getArticleAccess(art) === "paywall";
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
      country: entry.country || inferCountry(entry.domain, entry.name),
      access: entry.access || inferAccess(entry.domain, entry.name) || "free"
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
      country: inferCountry(domain, clean),
      access: inferAccess(domain, clean)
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

      const articles = selected.map(({ cand, source }, idx) => {
        const access = source.access || inferAccess(source.domain, source.name);
        const enrichedSource = { ...source, access };
        const isPaywalled = access === "paywall" || PAYWALL_TEASER_RE.test(cand.summary || "");
        return {
          id: `live-art-${Date.now()}-${idx}`,
          title: cand.title,
          summary: cand.summary,
          url: cand.url,
          publishedAt: cand.publishedAt,
          imageUrl: null,
          isPaywalled,
          source: enrichedSource
        };
      });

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

      const accessPriority = (art) => {
        if (!art.isPaywalled && art.source.access === "free") return 0;
        if (!art.isPaywalled && art.source.access !== "paywall") return 1;
        return 2;
      };
      const prioritizedForBrief = [...articles].sort((a, b) => accessPriority(a) - accessPriority(b));

      const resume = [];
      const seenParas = new Set();
      let briefSourceName = null;
      for (const art of prioritizedForBrief) {
        const snip = (art.summary || "").trim();
        if (snip.length >= 45) {
          const sig = snip.slice(0, 50).toLowerCase();
          if (!seenParas.has(sig)) {
            seenParas.add(sig);
            resume.push(snip);
            if (!briefSourceName) briefSourceName = art.source.name;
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

      const freeCandidates = articles.filter((a) => !a.isPaywalled && a.source.access !== "paywall");
      const bestFreeArticle =
        freeCandidates.find((a) => a.source.access === "free" && a.source.factuality === "high") ||
        freeCandidates.find((a) => a.source.access === "free") ||
        freeCandidates[0] ||
        null;
      const freeArticleUrl = bestFreeArticle ? bestFreeArticle.url : null;
      const freeArticleSourceName = bestFreeArticle ? bestFreeArticle.source.name : null;

      const lead = articles[0];
      if (!briefSourceName) briefSourceName = lead?.source?.name || null;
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
        briefSourceName,
        briefIsFullText: false,
        freeArticleUrl,
        freeArticleSourceName,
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

  // MARK: - On-Demand Research & Literature Confrontation (v2)

  const RESEARCH_STOP_WORDS = new Set([
    "that", "this", "with", "from", "have", "will", "what", "when", "where", "which",
    "about", "after", "amid", "into", "over", "says", "said", "warn", "warns", "slams",
    "slam", "more", "than", "their", "there", "they", "were", "been", "being", "also",
    "could", "would", "should", "live", "updates", "breaking", "latest", "report", "reports",
    "reportedly", "according", "news", "today", "year", "years", "month", "months", "week",
    "weeks", "day", "days", "first", "second", "third", "losing", "faces", "face", "taking",
    "makes", "make", "shows", "show", "leaving", "leaves", "almost", "nothing", "everything",
    "ships", "shipped", "found", "inflict", "greatest", "century", "nearly", "across", "among",
    "billion", "million", "percent", "back", "backed", "dans", "pour", "avec", "plus", "vous",
    "nous", "elles", "sont", "cette", "apres", "avant", "contre", "fait", "face", "comme",
    "entre", "sous", "tout", "tous", "tres", "selon", "annonce", "accuse", "etat", "cinq",
    "deux", "trois", "quatre", "appel", "direct", "sait", "discrete", "etendue", "connait",
    "decede", "proximite", "prend", "dessus", "change", "devient", "pourrait", "avait",
    "frere", "ex", "ancien", "ancienne", "nouveau", "nouvelle", "vers", "chez", "peut", "etre"
  ]);

  const BLOCKED_HARD_SCIENCE_FIELDS = new Set([
    "Dentistry", "Veterinary", "Nursing", "Pharmacology, Toxicology and Pharmaceutics",
    "Materials Science", "Chemical Engineering", "Chemistry", "Immunology and Microbiology",
    "Physics and Astronomy", "Earth and Planetary Sciences", "Agricultural and Biological Sciences"
  ]);

  const RESEARCH_PHENOMENA = [
    {
      must: ["nvidia", "semiconductor", "semiconductors", "chip ", "chips", "gpu", "gpus", "huawei", "asml", "puces"],
      ctx: ["export", "china", "chine", "malaysia", "singapore", "smuggl", "sanction", "ban", "server", "taiwan"],
      subEN: "Semiconductor Export Controls & Technology Diversion",
      subFR: "Contrôles aux exportations de puces & contournement technologique",
      qEN: "How effective are unilateral semiconductor export controls when intermediaries can reroute hardware across third-country supply chains?",
      qFR: "Quelle est l’efficacité réelle des contrôles d’exportation de semi-conducteurs face au réacheminement par des pays tiers ?",
      oa1: "export controls semiconductor China",
      oa2: "technology sanctions evasion supply chain trade",
      bq: "semiconductor geopolitics export controls",
      insEN: "Trade economists show that unilateral export bans frequently trigger transshipment through neutral hubs (like Malaysia or Singapore) unless enforcement tracks end-users rather than borders.",
      insFR: "Les économistes du commerce montrent que les embargos unilatéraux génèrent souvent des contournements logistiques via des pays tiers lorsque le contrôle s’arrête aux douanes.",
      sci: false
    },
    {
      must: ["financement", "campagne", "campaign finance", "corruption", "malfaiteurs", "bribery", "embezzlement", "détournement", "libyen"],
      ctx: ["sarkozy", "président", "president", "condamné", "procès", "appel", "cassation", "election", "prison", "judicial", "court"],
      subEN: "Illicit Campaign Finance & Judicial Accountability of Leaders",
      subFR: "Financement illicite des campagnes & responsabilité pénale des dirigeants",
      qEN: "How do campaign finance enforcement and criminal trials of former heads of state affect institutional trust and political deterrence?",
      qFR: "Comment la répression du financement occulte des campagnes et les procès d’ex-dirigeants affectent-ils la confiance démocratique et la dissuasion ?",
      oa1: "campaign finance corruption political accountability",
      oa2: "prosecution heads of state judicial independence democracy",
      bq: "political corruption campaign finance democracy",
      insEN: "Political science literature distinguishes legal deterrence (penalizing covert money) from public-opinion backlash, which often splits along partisan lines regardless of verdicts.",
      insFR: "La science politique distingue la dissuasion juridique des financements occultes de l’effet partisan sur l’opinion, souvent polarisé autour de la légitimité des juges.",
      sci: false
    },
    {
      must: ["kim jong", "corée du nord", "north korea", "pyongyang"],
      ctx: ["xi jinping", "chine", "china", "beijing", "pékin", "visite", "summit", "nuclear", "sanction", "russia"],
      subEN: "China–North Korea Diplomacy & Sanctions Enforcement",
      subFR: "Relations Chine–Corée du Nord & diplomatie sous sanctions",
      qEN: "What strategic incentives govern Beijing’s willingness to shield or constrain Pyongyang under international sanctions?",
      qFR: "Quels intérêts stratégiques dictent le soutien ou les limites de Pékin vis-à-vis de Pyongyang sous régime de sanctions ?",
      oa1: "North Korea China relations sanctions diplomacy",
      oa2: "North Korea nuclear deterrence China strategic stability",
      bq: "China North Korea diplomacy nuclear",
      insEN: "International relations scholars emphasize Beijing’s dual dilemma: preventing regime collapse on its border while avoiding nuclear escalation that justifies stronger US alliances in East Asia.",
      insFR: "Les spécialistes des relations internationales soulignent le dilemme chinois : éviter un effondrement nord-coréen à sa frontière sans déclencher une escalade nucléaire régionale.",
      sci: false
    },
    {
      must: ["cyberattaque", "cyberattack", "ransomware", "rançongiciel", "pirates", "hackers", "data breach", "exfiltrées"],
      ctx: ["chu", "hôpital", "hospital", "santé", "healthcare", "patient", "medical", "clinique"],
      subEN: "Hospital Cyberattacks, Ransomware & Patient Safety",
      subFR: "Cyberattaques hospitalières, rançongiciels & sécurité des soins",
      qEN: "What are the clinical mortality, operational disruption, and privacy consequences of ransomware attacks on public hospitals?",
      qFR: "Quels impacts concrets ont les rançongiciels hospitaliers sur la mortalité clinique, les soins et la fuite des données de santé ?",
      oa1: "hospital cyberattack ransomware healthcare",
      oa2: "healthcare data breach patient safety mortality",
      bq: "healthcare cybersecurity ransomware",
      insEN: "Medical informatics studies link hospital ransomware incidents not just to data theft, but to measurable emergency-diversion delays and elevated mortality during downtime.",
      insFR: "Les études en santé publique montrent que les cyberattaques hospitalières entraînent des retards d’urgence et une hausse mesurable des complications cliniques au-delà du vol de données.",
      sci: true
    },
    {
      must: ["crypto", "bitcoin", "defi", "token", "stablecoin", "blockchain", "ethereum", "wlfi", "usd1"],
      ctx: ["pool", "lenders", "withdraw", "crash", "tumbled", "liquidity", "collapse", "investor", "loss", "bailout"],
      subEN: "DeFi Liquidity Runs, Stablecoin Fragility & Investor Risk",
      subFR: "Crises de liquidité DeFi, fragilité des jetons crypto & pertes",
      qEN: "Why do decentralized liquidity pools and lightly regulated crypto lending protocols suffer sudden bank-style runs?",
      qFR: "Pourquoi les protocoles de finance décentralisée et les jetons adossés subissent-ils des retraits massifs comparables aux paniques bancaires ?",
      oa1: "decentralized finance liquidity run risk",
      oa2: "cryptocurrency crash stablecoin contagion retail investors",
      bq: "cryptocurrency decentralized finance financial stability",
      insEN: "Financial economists compare DeFi liquidity drains to classic Diamond–Dybvig bank runs without deposit insurance, where governance token volatility amplifies collateral wipeouts.",
      insFR: "Les économistes financiers rapprochent les crises de liquidité DeFi des paniques bancaires classiques sans assurance des dépôts, aggravées par l’effet de levier des jetons.",
      sci: false
    },
    {
      must: ["wall st", "nasdaq", "s&p", "stock", "stocks", "bourse", "cac 40", "equities"],
      ctx: ["a.i.", " ai ", "artificial intelligence", "losing", "rally", "unravel", "bubble", "valuation", "tech"],
      subEN: "AI Equity Valuations, Tech Volatility & Market Bubbles",
      subFR: "Valorisation boursière de l’IA, volatilité technologique & bulles",
      qEN: "Do sharp equity pullbacks in AI stocks reflect classic technological over-investment bubbles or rational repricing of capital intensity?",
      qFR: "Les corrections boursières sur les valeurs d’IA relèvent-elles d’une bulle d’investissement historique ou d’une réévaluation rationnelle de la rentabilité ?",
      oa1: "artificial intelligence stock market valuation volatility",
      oa2: "technology asset bubble equity returns capital investment",
      bq: "financial bubbles technology stock market",
      insEN: "Financial history (Perez, Shiller) notes that major general-purpose technologies routinely trigger front-loaded capital booms and multi-month drawdowns before productivity gains materialize.",
      insFR: "L’histoire financière montre que les grandes vagues d’innovation entraînent presque toujours une phase d’euphorie suivie de fortes corrections avant les gains de productivité réels.",
      sci: false
    },
    {
      must: ["iran", "tehran", "téhéran", "hormuz", "ormuz"],
      ctx: ["sanction", "strike", "economic crisis", "retaliation", "oil", "nuclear", "conflict", "family", "military"],
      subEN: "Geopolitical Retaliation, Energy Chokepoints & Sanctions Shocks",
      subFR: "Représailles géopolitiques, risques énergétiques & chocs de sanctions",
      qEN: "How severely do Middle East conflict escalation and energy supply threats transmit into global inflation and household purchasing power?",
      qFR: "Dans quelle mesure les tensions géopolitiques autour de l’Iran et de l’énergie se répercutent-elles sur l’inflation mondiale et les ménages ?",
      oa1: "oil price shock geopolitical risk inflation",
      oa2: "Iran economic sanctions global energy markets",
      bq: "oil shocks geopolitics inflation economy",
      insEN: "Macroeconomic models find that geopolitical threats cause immediate oil-price volatility spikes, though sustained household inflation requires physical supply disruption rather than rhetoric alone.",
      insFR: "Les modèles macroéconomiques indiquent que la rhétorique militaire provoque une prime de risque immédiate sur le pétrole, mais qu’une inflation durable exige une rupture physique d’approvisionnement.",
      sci: false
    },
    {
      must: ["coalition", "gouvernement d'union", "motion de censure", "dissolution", "unity government"],
      ctx: ["israël", "israel", "assemblée", "parliament", "knesset", "parti", "elections", "prime minister"],
      subEN: "Coalition Bargaining, Minority Cabinets & Political Stability",
      subFR: "Négociations de coalition, gouvernements d’union & stabilité parlementaire",
      qEN: "Under fragmented parliamentary systems, when do broad unity coalitions stabilize governance versus paralyze policy decision-making?",
      qFR: "Dans les systèmes parlementaires fragmentés, quand les gouvernements d’union stabilisent-ils l’exécutif et quand paralysent-ils l’action publique ?",
      oa1: "coalition formation parliamentary democracy stability",
      oa2: "Israel coalition politics proportional representation governance",
      bq: "coalition government parliamentary democracy politics",
      insEN: "Comparative politics shows oversized or crisis unity coalitions extend cabinet survival in the short run but sharpen veto-player gridlock on fiscal and security choices.",
      insFR: "La science politique comparée montre que les coalitions d’union réduisent le risque de chute immédiate mais accroissent les blocages entre partenaires aux agendas divergents.",
      sci: false
    },
    {
      must: ["présidentielle", "sondage", "primaires", "candidature unique"],
      ctx: ["droite", "gauche", "centre", "élysée", "second tour", "poll", "lisnard", "philippe", "attal"],
      subEN: "Candidate Selection, Polling Dynamics & Strategic Voting",
      subFR: "Sélection des candidats, dynamique des sondages & vote stratégique",
      qEN: "How reliably do early primary polls and multi-candidate coordination predict general election viability in two-round systems?",
      qFR: "Dans quelle mesure les sondages précoces et les primaires prédisent-ils la victoire dans un scrutin majoritaire à deux tours ?",
      oa1: "two round election primary polling strategic voting",
      oa2: "electoral coordination political parties polls voter behavior",
      bq: "electoral systems voting behavior polling",
      insEN: "Electoral studies demonstrate that polls taken 12–18 months out measure name recognition far more than coalition-building capacity or second-round voter transfers.",
      insFR: "La sociologie électorale montre que les sondages à plus d’un an mesurent surtout la notoriété et prédisent mal les reports de voix d’un scrutin à deux tours.",
      sci: false
    },
    {
      must: ["tariff", "tariffs", "droits de douane", "tarifs douaniers", "trade war", "guerre commerciale"],
      ctx: ["import", "trade", "inflation", "prices", "china", "mexico", "canada", "eu", "ue", "export", "customs"],
      subEN: "Import Tariffs, Trade Wars & Consumer Price Pass-Through",
      subFR: "Droits de douane, guerres commerciales & inflation des prix",
      qEN: "Who actually bears the cost of import tariffs—foreign exporters or domestic consumers and firms?",
      qFR: "Qui supporte réellement le coût des droits de douane : les exportateurs étrangers ou les consommateurs et entreprises domestiques ?",
      oa1: "tariffs pass-through consumer prices welfare",
      oa2: "trade war import tariffs employment manufacturing",
      bq: "international trade tariffs protectionism economics",
      insEN: "Recent empirical studies (Amiti, Redding & Weinstein; Fajgelbaum et al.) find near-complete pass-through of US tariffs onto domestic import prices, raising consumer and input costs.",
      insFR: "Les études empiriques récentes montrent une répercussion quasi totale des hausses tarifaires sur les prix payés par les importateurs et consommateurs domestiques.",
      sci: false
    },
    {
      must: ["mercosur"],
      ctx: ["agricult", "farmer", "éleveur", "viande", "beef", "bovine", "trade", "accord", "deal", "ue", "eu", "macron", "bresil", "brazil"],
      subEN: "EU–Mercosur Trade Agreement & Agricultural Impacts",
      subFR: "Accord UE–Mercosur, agriculture & normes environnementales",
      qEN: "What do economic and environmental models estimate for EU–Mercosur trade gains, farm income, and deforestation risk?",
      qFR: "Qu’estiment les modèles économiques et environnementaux sur l’accord UE–Mercosur pour les agriculteurs européens et la déforestation ?",
      oa1: "Mercosur European Union trade agriculture deforestation",
      oa2: "regional trade agreements agricultural standards environment",
      bq: "international trade agriculture globalization environment",
      insEN: "CGE trade models generally project modest aggregate GDP gains alongside concentrated income pressure on European beef/poultry producers and heightened Amazon deforestation risk without mirror clauses.",
      insFR: "Les modèles d’équilibre général prévoient des gains macroéconomiques limités mais une pression ciblée sur certaines filières d’élevage et un risque accru de déforestation sans clauses miroirs.",
      sci: false
    },
    {
      must: ["smic", "salaire minimum", "minimum wage", "pouvoir d'achat", "prime de noël"],
      ctx: ["inflation", "gaz", "prix", "emploi", "employment", "ménages", "décembre", "revalorisation"],
      subEN: "Minimum Wage Policy, Household Purchasing Power & Employment",
      subFR: "Salaire minimum (SMIC), pouvoir d’achat & dynamique de l’emploi",
      qEN: "Do minimum wage adjustments and targeted household transfers protect low-income purchasing power without hurting employment?",
      qFR: "Comment les revalorisations du salaire minimum et les aides ciblées affectent-elles le pouvoir d’achat et l’emploi ?",
      oa1: "minimum wage employment meta-analysis",
      oa2: "minimum wage inflation purchasing power low-wage workers France",
      bq: "minimum wage labor economics inequality",
      insEN: "Modern labor meta-analyses (Dube; Neumark & Shirley) debate employment elasticities around low margins, while highlighting strong wage-compression benefits for the bottom decile.",
      insFR: "Les méta-analyses récentes en économie du travail confirment une réduction des inégalités salariales dans le bas de l’échelle, avec des effets sur l’emploi très sensibles au niveau relatif du salaire médian.",
      sci: false
    },
    {
      must: ["retraite", "retraites", "pension", "pensions", "13e mois"],
      ctx: ["cotisation", "âge", "déficit", "réforme", "retirement", "coûterait", "financement", "senior"],
      subEN: "Pension Reform, Retirement Spending & Fiscal Sustainability",
      subFR: "Systèmes de retraite, soutenabilité financière & niveau de vie des seniors",
      qEN: "How do pension benefit expansions versus retirement-age reforms alter fiscal deficits, inequality among retirees, and labor supply?",
      qFR: "Quels effets ont les hausses de pensions ou les réformes de l’âge de départ sur le déficit public, les inégalités et l’emploi ?",
      oa1: "pension reform fiscal sustainability labor supply",
      oa2: "public pension inequality elderly poverty redistribution",
      bq: "economics pensions aging population social security",
      insEN: "Public economics research shows demographic aging creates structural pay-as-you-go pressure, where flat pension increases raise fiscal outlays unevenly depending on indexation rules.",
      insFR: "L’économie publique souligne le dilemme entre adéquation des petites pensions et soutenabilité par répartition face au vieillissement démographique et aux taux d’emploi des seniors.",
      sci: false
    },
    {
      must: ["dette publique", "déficit public", "sovereign debt", "austérité", "budget ", "loi de finances"],
      ctx: ["pib", "gdp", "spending", "bond", "emprunt", "tax", "impôt", "cour des comptes", "fmi", "imf"],
      subEN: "Public Debt, Fiscal Consolidation & Economic Growth",
      subFR: "Dette publique, consolidation budgétaire & multiplicateurs économiques",
      qEN: "When does deficit reduction stabilize borrowing costs versus trigger recessionary fiscal multipliers?",
      qFR: "Dans quelles conditions la réduction des déficits publics stabilise-t-elle la dette plutôt que de freiner la croissance ?",
      oa1: "fiscal consolidation debt GDP multiplier empirical",
      oa2: "sovereign debt interest rates austerity economic growth",
      bq: "public debt austerity fiscal policy economics",
      insEN: "Post-2010 empirical research (Blanchard & Leigh; Auerbach & Gorodnichenko) found fiscal multipliers exceed 1.0 during weak demand, making front-loaded cuts counterproductive.",
      insFR: "Les travaux empiriques post-2010 montrent que les multiplicateurs budgétaires sont plus élevés en phase de ralentissement, pouvant alourdir le ratio dette/PIB à court terme.",
      sci: false
    },
    {
      must: ["impôt", "wealth tax", "isf", "ultra-riches", "billionaire", "taxe zucman", "taxation", "évasion fiscale"],
      ctx: ["inégalités", "inequality", "redistribution", "fiscal", "fortune", "rich", "patrimoine", "budget"],
      subEN: "Wealth Taxation, Top-Income Redistribution & Capital Mobility",
      subFR: "Fiscalité du patrimoine, inégalités & mobilité du capital",
      qEN: "What does empirical evidence show about revenue yield, tax avoidance, and inequality reduction from taxing top wealth?",
      qFR: "Que mesurent les études économiques sur le rendement fiscal, l’exil fiscal et la réduction des inégalités par l’imposition des hauts patrimoines ?",
      oa1: "wealth tax capital mobility inequality empirical",
      oa2: "progressive taxation tax evasion top wealth inequality",
      bq: "capital inequality wealth taxation economics Piketty",
      insEN: "Economists (Saez & Zucman; Jakobsen et al.) find measurable behavioral asset shifting under porous wealth taxes, while highlighting sharp drops in effective tax rates at the top 0.1% without minimum wealth floors.",
      insFR: "Les économistes (Saez, Zucman, Bach) observent un taux effectif d’imposition souvent dégressif tout en haut de l’échelle, tout en mesurant l’élasticité d’évitement fiscal.",
      sci: false
    },
    {
      must: ["bce", "ecb", "federal reserve", "fomc", "taux d'intérêt", "interest rate", "banque centrale", "central bank"],
      ctx: ["inflation", "monetary", "rate cut", "powell", "lagarde", "credit", "growth"],
      subEN: "Central Bank Monetary Policy, Rates & Inflation Transmission",
      subFR: "Politique monétaire, taux directeurs & transmission à l’inflation",
      qEN: "With what lags and distributional trade-offs do central bank rate changes curb inflation versus slow employment?",
      qFR: "Avec quels délais et coûts sur l’activité et les ménages les variations de taux directeurs agissent-elles sur l’inflation ?",
      oa1: "monetary policy interest rates inflation transmission mechanism",
      oa2: "central bank rate cuts employment inequality households",
      bq: "monetary policy central banking inflation economics",
      insEN: "Monetary research places peak policy transmission at 12–18 months, with rate hikes curbing demand unevenly across mortgage-indebted households and interest-sensitive sectors.",
      insFR: "La recherche monétaire situe le plein effet des taux entre 12 et 18 mois, avec des impacts asymétriques sur l’investissement et les ménages emprunteurs.",
      sci: false
    },
    {
      must: ["immigration", "migrants", "asile", "asylum", "oqtf", "expulsion", "deportation", "sans-papiers"],
      ctx: ["frontière", "border", "emploi", "labor", "visa", "intégration", "budget", "crime", "refugees"],
      subEN: "Immigration Policy, Labor Markets & Fiscal Impact",
      subFR: "Politiques migratoires, marché du travail & impact budgétaire",
      qEN: "What do meta-analyses and longitudinal datasets show regarding immigration’s net fiscal impact, wages, and native employment?",
      qFR: "Que montrent les méta-analyses économiques sur l’effet réel de l’immigration sur les salaires, l’emploi et les finances publiques ?",
      oa1: "immigration labor market wages native employment meta-analysis",
      oa2: "fiscal impact immigration OECD assimilation",
      bq: "economics of immigration migration labor markets",
      insEN: "Empirical syntheses across OECD economies consistently find minimal average wage depression for native workers and near-zero net fiscal impacts, varying mainly with immigrant employment rates.",
      insFR: "Les méta-analyses dans les pays de l’OCDE concluent généralement à un effet très faible sur le salaire moyen des natifs et à un impact budgétaire dépendant surtout du taux d’emploi.",
      sci: false
    },
    {
      must: ["prison", "incarcération", "récidive", "narcotrafic", "délinquance", "criminalité"],
      ctx: ["justice", "peine", "condamné", "deterrence", "police", "sentencing", "surpopulation"],
      subEN: "Criminal Sentencing, Deterrence & Recidivism Outcomes",
      subFR: "Politiques pénales, détention, dissuasion & récidive",
      qEN: "Do longer custodial sentences deter crime and reduce recidivism compared to swift certainty of punishment and rehabilitation?",
      qFR: "L’allongement des peines de prison réduit-il la délinquance et la récidive comparé à la certitude de la sanction et aux alternatives ?",
      oa1: "incarceration recidivism deterrence meta-analysis criminology",
      oa2: "prison sentencing alternatives crime rates empirical",
      bq: "criminology incarceration deterrence crime policy",
      insEN: "Criminological meta-analyses (Nagin; Loeffler) find certainty of apprehension deters far more effectively than sentence severity, while prison crowding often increases post-release reoffending.",
      insFR: "Les méta-analyses en criminologie montrent que la certitude d’être sanctionné dissuade davantage que la durée de peine, l’incarcération pouvant même accroître la récidive.",
      sci: false
    },
    {
      must: ["logement", "loyer", "loyers", "immobilier", "rent control", "housing crisis", "crise du logement"],
      ctx: ["prix", "construction", "mortgage", "hlm", "affordability", "supply", "tenant", "locataire"],
      subEN: "Housing Supply Constraints, Rent Regulation & Affordability",
      subFR: "Crise du logement, encadrement des loyers & offre immobilière",
      qEN: "How do rent caps and zoning restrictions compare with supply expansion in addressing urban housing affordability?",
      qFR: "Quel est l’impact réel de l’encadrement des loyers et des règles d’urbanisme sur l’accessibilité et l’offre de logements ?",
      oa1: "rent control housing supply affordability empirical",
      oa2: "zoning land use regulation housing prices",
      bq: "urban economics housing policy rent affordability",
      insEN: "Urban economists (Diamond et al.) show strict rent controls shield incumbent tenants in the short run but reduce rental supply over time unless paired with new construction.",
      insFR: "L’économie urbaine observe que le plafonnement protège les locataires en place à court terme mais tend à contracter l’offre locative s’il n’est pas couplé à la construction.",
      sci: false
    },
    {
      must: ["climat", "carbone", "émissions", "greenhouse", "climate change", "réchauffement", "cop30", "cop29", "cop31"],
      ctx: ["transition", "fossil", "taxe", "emissions", "carbon pricing", "energy", "warming"],
      subEN: "Climate Policy, Carbon Pricing & Decarbonization Economics",
      subFR: "Politiques climatiques, tarification carbone & transition énergétique",
      qEN: "What combination of carbon pricing, subsidies, and regulation achieves fastest emissions reductions with lowest social backlash?",
      qFR: "Quelle combinaison entre prix du carbone, subventions et normes réduit le plus efficacement les émissions sans fracture sociale ?",
      oa1: "carbon pricing emissions reduction empirical policy",
      oa2: "climate policy distributional impact green transition",
      bq: "climate economics carbon pricing transition",
      insEN: "Climate-policy evaluations highlight that carbon pricing cuts emissions effectively but proves politically fragile unless revenues are visibly rebated to lower-income households.",
      insFR: "Les évaluations montrent l’efficacité environnementale du prix du carbone, mais sa fragilité sociale et politique sans redistribution transparente des recettes aux ménages.",
      sci: true
    },
    {
      must: ["nucléaire", "nuclear", "epr", "reactors", "reactor"],
      ctx: ["électricité", "edf", "energy", "cost", "grid", "decarbonization", "renewables"],
      subEN: "Nuclear Energy Economics, Grid Reliability & Decarbonization",
      subFR: "Économie du nucléaire, stabilité du réseau & décarbonation",
      qEN: "How do levelized and system-integration costs of nuclear power compare against renewables plus storage for low-carbon grids?",
      qFR: "Comment se comparent les coûts complets du nucléaire et des énergies renouvelables pilotables pour décarboner le système électrique ?",
      oa1: "nuclear power decarbonization grid cost renewables",
      oa2: "nuclear energy construction cost overruns electricity markets",
      bq: "energy transition nuclear power economics",
      insEN: "Energy-systems modeling contrasts high upfront construction-overrun risks in new reactors against lower marginal balancing and storage costs in deeply decarbonized grids.",
      insFR: "La modélisation énergétique oppose les risques de dérive de coûts initiaux des réacteurs aux économies de système (réseau et stockage) qu’apporte une base pilotable décarbonée.",
      sci: true
    },
    {
      must: ["intelligence artificielle", "generative ai", "chatgpt", "llm", "artificial intelligence"],
      ctx: ["emploi", "jobs", "workers", "productivity", "automation", "labor", "wages", "salaries"],
      subEN: "AI Automation, Labor Productivity & Workforce Displacement",
      subFR: "IA générative, productivité du travail & transformation des emplois",
      qEN: "Does generative AI primarily augment high-skill productivity or displace routine cognitive employment across firms?",
      qFR: "L’IA générative augmente-t-elle d’abord la productivité des salariés ou détruit-elle des emplois cognitifs ?",
      oa1: "generative artificial intelligence labor productivity employment",
      oa2: "automation AI inequality wages tasks economics",
      bq: "artificial intelligence work economics automation",
      insEN: "Early firm-level RCTs (Brynjolfsson et al.; Noy & Zhang) find 14–35% task productivity gains concentrated among less-experienced workers, whereas economy-wide GDP effects lag.",
      insFR: "Les premières études expérimentales en entreprise montrent de forts gains de productivité sur des tâches ciblées, surtout chez les profils juniors, avant un effet macroéconomique global.",
      sci: false
    },
    {
      must: ["rumeurs", "désinformation", "cyberharcèlement", "fake news", "transphob", "complot", "conspiracy"],
      ctx: ["réseaux sociaux", "social media", "viral", "harassment", "platform", "misinformation", "jean-michel", "brigitte"],
      subEN: "Online Disinformation, Conspiracy Theories & Viral Harassment",
      subFR: "Désinformation en ligne, complotisme & harcèlement viral",
      qEN: "What psychological and algorithmic dynamics drive political conspiracy rumors to persist despite judicial and factual debunking?",
      qFR: "Quels mécanismes psychologiques et algorithmiques permettent aux rumeurs complotistes virales de persister malgré les démentis judiciaires ?",
      oa1: "misinformation conspiracy theories social media persistence",
      oa2: "online harassment defamation social networks polarization",
      bq: "misinformation social media conspiracy psychology",
      insEN: "Communication and psychology research shows conspiracy narratives spread rapidly via identity-protective cognition and algorithmic outrage, making purely factual corrections less effective on committed believers.",
      insFR: "La psychologie sociale montre que les récits complotistes se diffusent par biais identitaire et amplification algorithmique, limitant l’effet des seuls démentis factuels sur les convaincus.",
      sci: false
    },
    {
      must: ["grève", "syndicat", "strike", "strikes", "labor union", "trade union"],
      ctx: ["salaires", "sncf", "fonctionnaires", "wages", "protest", "negotiation", "collective"],
      subEN: "Labor Unions, Strike Action & Collective Bargaining",
      subFR: "Syndicalisme, grèves & négociations salariales collectives",
      qEN: "How do union density and industrial action shape real wage growth, inflation dynamics, and workplace inequality?",
      qFR: "Comment le pouvoir de négociation syndical et les grèves influencent-ils les salaires réels, les inégalités et le dialogue social ?",
      oa1: "labor unions collective bargaining wages inequality",
      oa2: "strikes industrial relations public sector economic impact",
      bq: "labor unions collective bargaining economics",
      insEN: "Empirical labor research finds collective bargaining significantly compresses wage inequality across firms, though centralized versus sectoral bargaining shapes macro wage-price pass-through.",
      insFR: "L’économie du travail montre que la négociation collective réduit fortement les écarts salariaux internes, avec des effets variables selon le degré de centralisation.",
      sci: false
    },
    {
      must: ["antitrust", "monopole", "digital markets act", "dma", "concurrence"],
      ctx: ["google", "apple", "meta", "amazon", "microsoft", "commission", "doj", "ftc", "platform"],
      subEN: "Big Tech Antitrust, Platform Power & Market Competition",
      subFR: "Régulation antitrust des géants du numérique & concurrence",
      qEN: "Does structural antitrust enforcement against digital gatekeepers foster innovation or degrade consumer platform integration?",
      qFR: "Le démantèlement ou l’encadrement antitrust des plateformes numériques stimule-t-il l’innovation et la concurrence réelle ?",
      oa1: "antitrust digital platforms competition innovation",
      oa2: "big tech regulation Digital Markets Act consumer welfare",
      bq: "antitrust digital platforms monopoly economics",
      insEN: "Competition economists note that zero-price platform markets break traditional price-based antitrust tests, shifting scrutiny toward killer acquisitions, self-preferencing, and data lock-in.",
      insFR: "Les économistes de la concurrence soulignent que la gratuité apparente des services impose d’évaluer la captation des données, l’auto-préférence et le rachat de concurrents.",
      sci: false
    },
    {
      must: ["ukraine", "russie", "russia", "otan", "nato", "poutine", "putin", "zelensky"],
      ctx: ["front", "armes", "weapons", "aid", "sanctions", "ceasefire", "cease-fire", "war", "guerre", "trêve"],
      subEN: "War Attrition, Western Sanctions & Defense Industrial Capacity",
      subFR: "Guerre d’attrition, sanctions économiques & économie de défense",
      qEN: "How do economic sanctions and military-industrial bottlenecks alter conflict duration and bargaining leverage in interstate wars?",
      qFR: "Comment les sanctions économiques et la capacité industrielle de défense influencent-elles la durée et l’issue des conflits interétatiques ?",
      oa1: "economic sanctions interstate war effectiveness",
      oa2: "Russia Ukraine war sanctions energy trade defense",
      bq: "economic sanctions warfare geopolitics",
      insEN: "Security studies emphasize that financial and export sanctions rarely compel rapid battlefield capitulation alone, instead eroding long-run fiscal and high-tech industrial capacity.",
      insFR: "La recherche en stratégie montre que les sanctions économiques imposent rarement une capitulation rapide, mais dégradent dans la durée la base industrielle et technologique.",
      sci: false
    },
    {
      must: ["accident", "crash", "écrasé", "ecrase"],
      ctx: ["ulm", "avion", "aircraft", "pilote", "aviation", "vol", "hélicoptère", "train", "railway"],
      subEN: "General & Light Aviation Safety Factors & Accident Risk",
      subFR: "Sécurité aérienne, aviation légère (ULM) & facteurs d’accidents",
      qEN: "What primary human, mechanical, and weather risk factors drive fatal accidents in ultralight and general aviation?",
      qFR: "Quels facteurs humains, météorologiques et techniques expliquent la majorité des accidents mortels en aviation légère et ULM ?",
      oa1: "general aviation ultralight aircraft accident risk factors",
      oa2: "aviation safety human factors weather fatal crash",
      bq: "aviation safety human factors",
      insEN: "Aviation safety studies consistently attribute over 70% of general and ultralight fatalities to loss of control, spatial disorientation, or adverse weather decisions rather than airframe failure.",
      insFR: "Les études de sécurité aérienne attribuent plus de 70 % des accidents mortels en aviation légère au facteur humain, à la perte de contrôle ou aux conditions météorologiques.",
      sci: true
    }
  ];

  function matchPhenomenonJS(story) {
    const artTitles = (story.articles || []).slice(0, 6).map((a) => a.title || "").join(" ");
    const hay = ` ${story.title || ""} ${story.summary || ""} ${(story.resume || []).join(" ")} ${artTitles} `.toLowerCase();
    for (const p of RESEARCH_PHENOMENA) {
      if (p.must.some((m) => hay.includes(m)) && p.ctx.some((c) => hay.includes(c))) {
        return p;
      }
    }
    return null;
  }

  function extractFallbackKeywordsJS(story) {
    let text = `${story.title || ""} ${story.summary || ""} ${(story.resume || [])[0] || ""}`;
    text = text.replace(/\bA\.I\.?/gi, "artificial intelligence").replace(/\bU\.S\.?/gi, "united states").replace(/\bE\.U\.?/gi, "european union");
    const ascii = text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    const rawTokens = ascii.split(/[^a-z0-9]+/).filter((w) => w.length >= 4 && !RESEARCH_STOP_WORDS.has(w) && !/^\d+$/.test(w));

    const counts = new Map();
    rawTokens.forEach((tok, idx) => {
      const cur = counts.get(tok);
      if (cur) cur.count += 1;
      else counts.set(tok, { tok, idx, count: 1 });
    });
    return [...counts.values()]
      .sort((a, b) => (b.count - a.count) || (a.idx - b.idx))
      .map((x) => x.tok)
      .slice(0, 5);
  }

  function buildAcademicQuery(story) {
    const matched = matchPhenomenonJS(story);
    if (matched) return matched.oa1;
    return extractFallbackKeywordsJS(story).slice(0, 4).join(" ");
  }

  function cleanSearchTermsJS(raw) {
    return String(raw || "").replace(/,/g, " ").replace(/["']/g, "").replace(/\s+/g, " ").trim();
  }

  async function bridgeFrenchToEnglishWikiJS(query) {
    try {
      const sUrl = `https://fr.wikipedia.org/w/api.php?action=query&list=search&srsearch=${encodeURIComponent(query)}&srlimit=2&format=json&origin=*`;
      const sRes = await fetch(sUrl);
      if (!sRes.ok) return null;
      const sData = await sRes.json();
      const hits = sData?.query?.search || [];
      if (!hits.length) return null;
      const titles = hits.map((h) => h.title).join("|");
      const lUrl = `https://fr.wikipedia.org/w/api.php?action=query&titles=${encodeURIComponent(titles)}&prop=langlinks&lllang=en&format=json&origin=*`;
      const lRes = await fetch(lUrl);
      if (!lRes.ok) return null;
      const lData = await lRes.json();
      const pages = Object.values(lData?.query?.pages || {});
      for (const p of pages) {
        const ll = (p.langlinks || [])[0];
        if (ll && ll["*"]) {
          return cleanSearchTermsJS(ll["*"]).split(" ").slice(0, 4).join(" ");
        }
      }
    } catch {}
    return null;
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
    if (/sociolog|inequalit|demograph|housing|migration|misinformation/.test(hay)) return "Sociology";
    if (/medicin|health|epidemiolog|clinical|hospital|ransomware/.test(hay)) return "Public Health";
    if (/climate|environment|carbon|energy|nuclear/.test(hay)) return "Climate & Energy";
    if (/politic|elect|parliam|treaty|diplom|coalition|sanction/.test(hay)) return "Political Science";
    if (/psycholog|mental|cognit|conspirac/.test(hay)) return "Psychology";
    if (/computer|artificial intelligence|machine learning|cyber/.test(hay)) return "AI & Computing";
    if (/law|legal|constitut|court|campaign finance|corruption/.test(hay)) return "Law & Policy";
    return field || "Social Science";
  }

  function extractResearchFinding(abstract, fallbackTitle) {
    const clean = String(abstract || "").replace(/\s+/g, " ").trim();
    if (!clean) return fallbackTitle;
    const sentences = clean.split(". ").map((s) => s.trim()).filter((s) => s.length >= 35);
    if (!sentences.length) return clean.slice(0, 260);
    const skipPrefixes = ["this paper examines", "in this paper we", "in this article", "this study explores", "this chapter discusses", "the purpose of this", "little is known"];
    const cues = ["we find", "results show", "results indicate", "evidence shows", "findings suggest", "meta-analysis", "leads to", "reduces", "increases", "significantly", "however", "in contrast", "fail to", "estimate", "conclude", "suggests that"];
    const scored = sentences.map((s, idx) => {
      const low = s.toLowerCase();
      const skipPen = skipPrefixes.some((p) => low.includes(p)) ? -4 : 0;
      const hits = cues.filter((c) => low.includes(c)).length;
      const hasNum = /\d/.test(low) ? 2 : 0;
      return { idx, score: hits * 3 + hasNum + (idx > 0 ? 1 : 0) + skipPen };
    });
    const bestIdxs = new Set(scored.sort((a, b) => b.score - a.score).slice(0, 2).map((x) => x.idx));
    let out = sentences
      .filter((_, idx) => bestIdxs.has(idx))
      .map((s) => (/[.?]$/.test(s) ? s : `${s}.`))
      .join(" ");
    if (out.length > 290) {
      const cut = out.slice(0, 286);
      const sp = cut.lastIndexOf(" ");
      out = `${sp > 100 ? cut.slice(0, sp) : cut}…`;
    }
    return out;
  }

  async function fetchOpenAlexWorksJS(query, minCitations, perPage, forceMeta) {
    try {
      const sanitized = cleanSearchTermsJS(query);
      if (sanitized.length < 3) return [];
      const filters = ["has_abstract:true", "type:article|review|book|report"];
      if (minCitations > 0) filters.push(`cited_by_count:>${minCitations}`);
      filters.push(`title_and_abstract.search:${sanitized}`);

      const params = new URLSearchParams({
        filter: filters.join(","),
        sort: "cited_by_count:desc",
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
        const discipline = BLOCKED_HARD_SCIENCE_FIELDS.has(fieldRaw) ? fieldRaw : mapAcademicDiscipline(fieldRaw, title, abstract);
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
        "query.title": cleanSearchTermsJS(query),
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
        q: cleanSearchTermsJS(query),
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
        const subjArr = doc.subject || [];
        const subjLow = subjArr.join(" ").toLowerCase();
        if (/juvenile fiction|poetry|romance/.test(subjLow)) return null;
        const subjects = subjArr.slice(0, 4).join(", ");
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
            ? `Scholarly book (${editionCount} edition${editionCount === 1 ? "" : "s"}) examining ${subjects}.`
            : `Published monograph (${editionCount} edition${editionCount === 1 ? "" : "s"}) analyzing ${title}.`,
          url: `https://openlibrary.org${doc.key}`,
          pdfURL: null
        };
      }).filter(Boolean);
    } catch {
      return [];
    }
  }

  function rankAndSelectResearchWorks(works, query, allowHardScience, limit = 8) {
    const ignore = new Set(["meta", "analysis", "systematic", "review", "empirical", "evidence", "impact", "effects"]);
    const qTokens = [...new Set(query.toLowerCase().split(/[^a-z0-9]+/).filter((w) => w.length >= 4 && !ignore.has(w)))];
    const stems = qTokens.map((t) => t.slice(0, Math.min(t.length, 5)));
    const seen = new Set();
    const tierWeight = { meta_analysis: 2.4, empirical_study: 1.9, policy_report: 1.8, scholarly_book: 1.1 };
    const scored = [];

    for (const w of works) {
      if (!allowHardScience && BLOCKED_HARD_SCIENCE_FIELDS.has(w.discipline)) continue;
      const norm = w.title.toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
      if (!norm || seen.has(norm)) continue;
      seen.add(norm);

      const titleLow = w.title.toLowerCase();
      const hay = `${titleLow} ${w.keyFinding.toLowerCase()}`;
      const titleHits = new Set(stems.filter((s) => titleLow.includes(s))).size;
      const totalHits = new Set(stems.filter((s) => hay.includes(s))).size;
      const reqHits = stems.length >= 2 ? 2 : 1;

      if (w.tier === "scholarly_book") {
        if (titleHits < 1 || totalHits < reqHits) continue;
      } else {
        if (totalHits < reqHits && titleHits < 2) continue;
      }

      const tRatio = stems.length ? titleHits / stems.length : 0.5;
      const bRatio = stems.length ? totalHits / stems.length : 0.5;
      const score = tRatio * 4.5 + bRatio * 2.5 + (tierWeight[w.tier] || 1.5) + Math.log10(Math.max(1, w.citationCount + 1)) * 0.75 + ((w.year || 2000) >= 2018 ? 0.7 : 0);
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

  function buildResearchConfrontationReport(story, plan, works) {
    const isFr = story.region === "fr";
    const leftArt = (story.articles || []).find((a) => biasBucket(a.source?.bias) === "left");
    const rightArt = (story.articles || []).find((a) => biasBucket(a.source?.bias) === "right");
    const loadedWords = (story.framingComparison?.items || []).flatMap((it) => it.highlightedTerms || []);

    let mediaStanceSummary;
    if (leftArt && rightArt) {
      mediaStanceSummary = isFr
        ? `Les médias traitent ce fait à travers des angles contrastés — de ${leftArt.source.name} (« ${leftArt.title} ») à ${rightArt.source.name} (« ${rightArt.title} ») — autour d’un événement immédiat plus que de ses mécanismes structurels.`
        : `Media coverage frames the event through competing lenses—from ${leftArt.source.name} (“${leftArt.title}”) to ${rightArt.source.name} (“${rightArt.title}”)—focusing on immediate developments rather than structural evidence.`;
    } else if (loadedWords.length) {
      const vocab = [...new Set(loadedWords)].slice(0, 3).join(", ");
      mediaStanceSummary = isFr
        ? `${story.leadSource?.name || "La presse"} adopte un cadrage événementiel appuyé par des termes saillants (${vocab}), en posant implicitement la question : ${plan.coreQuestion}`
        : `${story.leadSource?.name || "Press"} frames this development with charged emphasis (${vocab}), implicitly raising the empirical test: ${plan.coreQuestion}`;
    } else {
      mediaStanceSummary = isFr
        ? `Le traitement mené par ${story.leadSource?.name || "la presse"} (« ${story.title} ») reste factuel sur l’événement immédiat, sans trancher la question de fond : ${plan.coreQuestion}`
        : `Coverage led by ${story.leadSource?.name || "press"} reports the immediate facts (“${story.title}”) without testing the underlying mechanism: ${plan.coreQuestion}`;
    }

    const cited = works.slice(0, 3).map((w) => {
      const firstAuth = w.authors.split(",")[0];
      return `(${firstAuth}, ${w.year || "n.d."}): ${w.keyFinding}`;
    }).join(" ");

    const researchConsensusSummary = (isFr
      ? `Face à l’angle médiatique sur « ${plan.subjectLabel} », les ${works.length} travaux retenus indiquent — `
      : `Testing this coverage against ${works.length} studies and books on ${plan.subjectLabel} — `) + cited;

    const litHay = works.map((w) => `${w.title} ${w.keyFinding}`).join(" ").toLowerCase();
    const hasCaveats = /mixed|modest|little evidence|no significant|depends|heterogeneous|however|trade-off|ambiguous|fail to|limited/.test(litHay);
    const hasMeta = works.some((w) => w.tier === "meta_analysis");
    const verdict = (loadedWords.length && hasCaveats) ? "overstated" : (hasCaveats ? "nuanced" : (hasMeta ? "supported" : "nuanced"));

    const nuancesAndOmissions = [];
    if (plan.domainInsight) nuancesAndOmissions.push(plan.domainInsight);
    const condStudy = works.find((w) => /however|depend|not |limit|risk/.test(w.keyFinding.toLowerCase())) || works[0];
    if (condStudy) {
      const auth = condStudy.authors.split(",")[0];
      nuancesAndOmissions.push(isFr
        ? `Point d’appui empirique (${auth}, ${condStudy.year || "n.d."}) : ${condStudy.keyFinding}`
        : `Key empirical benchmark (${auth}, ${condStudy.year || "n.d."}): ${condStudy.keyFinding}`);
    }
    const bookWork = works.find((w) => w.tier === "scholarly_book");
    const maxCited = [...works].sort((a, b) => b.citationCount - a.citationCount)[0];
    if (bookWork) {
      nuancesAndOmissions.push(isFr
        ? `Mise en perspective d’ouvrage : « ${bookWork.title} » (${bookWork.authors}${bookWork.year ? `, ${bookWork.year}` : ""}) replace cet événement dans ses dynamiques de long terme.`
        : `Longer-horizon perspective: “${bookWork.title}” (${bookWork.authors}${bookWork.year ? `, ${bookWork.year}` : ""}) situates this headline within structural institutional forces.`);
    } else if (maxCited && maxCited.citationCount > 0) {
      const auth = maxCited.authors.split(",")[0];
      nuancesAndOmissions.push(isFr
        ? `Référence la plus citée : ${auth} (${maxCited.year || "n.d."}, ${maxCited.citationCount} citations) dans « ${maxCited.title} ».`
        : `Highest-impact benchmark in this set: ${auth} (${maxCited.year || "n.d."}, cited ${maxCited.citationCount} times) — “${maxCited.title}”.`);
    }

    return {
      storyId: story.id,
      subjectLabel: plan.subjectLabel,
      coreQuestion: plan.coreQuestion,
      researchQuery: plan.primaryQuery,
      verdict,
      mediaStanceSummary,
      researchConsensusSummary,
      nuancesAndOmissions: nuancesAndOmissions.slice(0, 3),
      works,
      generatedAt: new Date().toISOString()
    };
  }

  async function runResearchConfrontation(storyId, overrideQuery = "") {
    const story = findStory(storyId);
    if (!story || state.researchLoadingId) return;
    const isFr = story.region === "fr";
    const matched = matchPhenomenonJS(story);
    const autoDefault = buildAcademicQuery(story);
    const rawCustom = String(overrideQuery || state.customResearchQuery || "").trim();
    const isCustomOverride = Boolean(rawCustom) && rawCustom.toLowerCase() !== autoDefault.toLowerCase();

    let plan;
    if (isCustomOverride) {
      if (rawCustom.length < 2) {
        state.researchError = "Enter a topic or policy concept to query academic literature.";
        renderResearchSectionOnly(story);
        return;
      }
      const bridged = isFr ? ((await bridgeFrenchToEnglishWikiJS(rawCustom)) || rawCustom) : rawCustom;
      plan = {
        subjectLabel: matched ? (isFr ? matched.subFR : matched.subEN) : rawCustom,
        coreQuestion: matched ? (isFr ? matched.qFR : matched.qEN) : (isFr ? `Que montrent les travaux académiques empiriques sur « ${rawCustom} » face au traitement médiatique ?` : `What does empirical scholarship show regarding “${rawCustom}” compared to news framing?`),
        primaryQuery: bridged,
        secondaryQuery: rawCustom,
        bookQuery: bridged,
        domainInsight: matched ? (isFr ? matched.insFR : matched.insEN) : null,
        allowHardScience: true
      };
    } else if (matched) {
      plan = {
        subjectLabel: isFr ? matched.subFR : matched.subEN,
        coreQuestion: isFr ? matched.qFR : matched.qEN,
        primaryQuery: matched.oa1,
        secondaryQuery: matched.oa2,
        bookQuery: matched.bq,
        domainInsight: isFr ? matched.insFR : matched.insEN,
        allowHardScience: matched.sci
      };
    } else {
      const fallbackWords = extractFallbackKeywordsJS(story);
      const baseQ = fallbackWords.slice(0, 4).join(" ");
      let bridgedQ = baseQ;
      if (isFr && fallbackWords.length) {
        bridgedQ = (await bridgeFrenchToEnglishWikiJS(baseQ)) || baseQ;
      }
      plan = {
        subjectLabel: story.title,
        coreQuestion: isFr
          ? "Quels mécanismes économiques, politiques ou scientifiques identifient les chercheurs derrière ce sujet d’actualité ?"
          : "What underlying economic, political, or scientific findings emerge in scholarly research on this topic?",
        primaryQuery: bridgedQ,
        secondaryQuery: fallbackWords.slice(0, 3).join(" "),
        bookQuery: bridgedQ,
        domainInsight: null,
        allowHardScience: (story.category || "").toLowerCase() === "tech"
      };
    }

    state.researchLoadingId = storyId;
    state.researchError = "";
    state.researchFilter = "All";
    state.customResearchQuery = plan.primaryQuery;
    renderResearchSectionOnly(story);

    try {
      let candidates = (await Promise.all([
        fetchOpenAlexWorksJS(plan.primaryQuery, 3, 10, false),
        fetchOpenAlexWorksJS(plan.secondaryQuery, 2, 8, false),
        fetchOpenAlexWorksJS(`${plan.primaryQuery} meta-analysis systematic review`, 2, 5, true),
        fetchCrossRefWorksJS(plan.primaryQuery, 5),
        fetchOpenLibraryBooksJS(plan.bookQuery, 6)
      ])).flat();

      if (candidates.length < 4) {
        const extra = await fetchOpenAlexWorksJS(plan.primaryQuery, 0, 8, false);
        candidates = candidates.concat(extra);
      }

      const ranked = rankAndSelectResearchWorks(candidates, `${plan.primaryQuery} ${plan.secondaryQuery}`, plan.allowHardScience, 8);
      if (!ranked.length) {
        state.researchError = "No matching studies or books found. Try refining the query into broader economic, social, or scientific terms.";
        state.researchLoadingId = null;
        renderResearchSectionOnly(story);
        return;
      }

      const report = buildResearchConfrontationReport(story, plan, ranked);
      state.researchCache[storyId] = report;
      const keys = Object.keys(state.researchCache);
      if (keys.length > 40) delete state.researchCache[keys[0]];
      saveJSON(STORAGE_KEYS.researchCache, state.researchCache);

      state.researchLoadingId = null;
      state.editingResearchQuery = false;
      renderResearchSectionOnly(story, true);
    } catch {
      state.researchError = "Could not fetch academic sources right now. Please try again.";
      state.researchLoadingId = null;
      renderResearchSectionOnly(story);
    }
  }

  function formatPublishedDate(iso) {
    const t = Date.parse(iso);
    if (Number.isNaN(t)) return tr("Published recently", "Publié récemment");
    const d = new Date(t);
    const loc = state.settings.language === "fr" ? "fr-FR" : "en-GB";
    const datePart = d.toLocaleDateString(loc, { day: "numeric", month: "short", year: "numeric" });
    const timePart = d.toLocaleTimeString(loc, { hour: "2-digit", minute: "2-digit" });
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
    const isFr = state.settings.language === "fr";
    const loc = isFr ? "fr-FR" : "en-US";
    const dateStr = new Date().toLocaleDateString(loc, {
      weekday: "short",
      day: "numeric",
      month: "short"
    }).replace(/\.$/, "");
    let editionSuffix = "";
    if (state.generatedAt) {
      const dt = new Date(state.generatedAt);
      if (!Number.isNaN(dt.getTime())) {
        const hh = String(dt.getHours()).padStart(2, "0");
        const mm = String(dt.getMinutes()).padStart(2, "0");
        editionSuffix = isFr ? ` · Édition ${hh}h${mm}` : ` · ${hh}:${mm} Edition`;
      }
    }
    return `${dateStr}${editionSuffix}`.toUpperCase();
  }

  let deferredInstallPrompt = null;
  let initialHashHandled = false;

  const GLOSSARY_TERMS = [
    { key: "49.3", pattern: /\b49\.3\b/g, en: "Article 49.3: French constitutional tool allowing the government to pass a bill without a vote unless a no-confidence motion passes.", fr: "Article 49.3 : outil constitutionnel permettant d’adopter un texte sans vote, sauf adoption d’une motion de censure." },
    { key: "CSG", pattern: /\bCSG\b/g, en: "Contribution Sociale Généralisée: broad French social tax on wages, pensions, and capital income.", fr: "Contribution Sociale Généralisée : impôt prélevé sur les revenus d’activité, de remplacement et du capital pour financer la protection sociale." },
    { key: "OQTF", pattern: /\bOQTF\b/g, en: "Obligation de Quitter le Territoire Français: administrative order requiring a foreign national to leave France.", fr: "Obligation de Quitter le Territoire Français : mesure administrative enjoignant à un étranger en situation irrégulière de quitter la France." },
    { key: "PLF", pattern: /\bPLF\b/g, en: "Projet de Loi de Finances: France’s annual national budget bill.", fr: "Projet de Loi de Finances : budget annuel de l’État français débattu chaque automne au Parlement." },
    { key: "PLFSS", pattern: /\bPLFSS\b/g, en: "Projet de Loi de Financement de la Sécurité Sociale: annual French social security budget.", fr: "Projet de Loi de Financement de la Sécurité Sociale : budget annuel des branches maladie, retraite et famille." },
    { key: "BCE", pattern: /\b(BCE|ECB)\b/g, en: "European Central Bank: sets eurozone interest rates and monetary policy.", fr: "Banque Centrale Européenne : fixe les taux directeurs et la politique monétaire de la zone euro." },
    { key: "Fed", pattern: /\bFed\b/g, en: "Federal Reserve: the US central bank setting benchmark dollar interest rates.", fr: "Réserve fédérale américaine : banque centrale des États-Unis pilotant les taux directeurs du dollar." },
    { key: "PIB", pattern: /\b(PIB|GDP)\b/g, en: "Gross Domestic Product: total value of goods and services produced in an economy.", fr: "Produit Intérieur Brut : richesse totale produite par un pays sur une période donnée." },
    { key: "SMIC", pattern: /\bSMIC\b/g, en: "Salaire Minimum Interprofessionnel de Croissance: France’s statutory minimum wage.", fr: "Salaire Minimum Interprofessionnel de Croissance : salaire horaire minimum légal en France." },
    { key: "TVA", pattern: /\b(TVA|VAT)\b/g, en: "Value-Added Tax: consumption tax applied at each stage of production and sale.", fr: "Taxe sur la Valeur Ajoutée : impôt indirect sur la consommation collecté par les entreprises." },
    { key: "IFI", pattern: /\bIFI\b/g, en: "Impôt sur la Fortune Immobilière: French wealth tax on real estate assets above €1.3M.", fr: "Impôt sur la Fortune Immobilière : impôt français sur le patrimoine immobilier net supérieur à 1,3 M€." },
    { key: "ISF", pattern: /\bISF\b/g, en: "Impôt de Solidarité sur la Fortune: former French wealth tax covering all assets, replaced by IFI in 2018.", fr: "Impôt de Solidarité sur la Fortune : ancien impôt sur l’ensemble du patrimoine, remplacé par l’IFI en 2018." },
    { key: "RIC", pattern: /\bRIC\b/g, en: "Référendum d’Initiative Citoyenne: citizen-triggered referendum mechanism.", fr: "Référendum d’Initiative Citoyenne : mécanisme permettant aux citoyens de déclencher un vote populaire sur une loi ou révision." },
    { key: "RSA", pattern: /\bRSA\b/g, en: "Revenu de Solidarité Active: French minimum income benefit for low- or zero-income households.", fr: "Revenu de Solidarité Active : allocation garantissant un revenu minimum aux foyers sans ou avec faibles ressources." },
    { key: "OAT", pattern: /\bOAT\b/g, en: "Obligations Assimilables du Trésor: French sovereign government bonds.", fr: "Obligations Assimilables du Trésor : titres de dette émis par l’État français sur les marchés." },
    { key: "ZFE", pattern: /\bZFE\b/g, en: "Zone à Faibles Émissions: urban low-emission zone restricting older, higher-polluting vehicles.", fr: "Zone à Faibles Émissions : périmètre urbain restreignant la circulation des véhicules les plus polluants." },
    { key: "DPE", pattern: /\bDPE\b/g, en: "Diagnostic de Performance Énergétique: mandatory French home energy-efficiency rating (A to G).", fr: "Diagnostic de Performance Énergétique : étiquette évaluant la consommation énergétique et les émissions d’un logement (A à G)." },
    { key: "Mercosur", pattern: /\bMercosur\b/g, en: "South American trade bloc (Brazil, Argentina, Uruguay, Paraguay) negotiating an EU trade agreement.", fr: "Marché commun du Sud (Brésil, Argentine, Uruguay, Paraguay) au cœur d’un accord commercial débattu avec l’UE." },
    { key: "Schengen", pattern: /\bSchengen\b/g, en: "European border-free travel area of 29 countries.", fr: "Espace européen de libre circulation sans contrôles aux frontières intérieures." },
    { key: "OTAN", pattern: /\b(OTAN|NATO)\b/g, en: "North Atlantic Treaty Organization: collective defense alliance of 32 member states.", fr: "Organisation du Traité de l’Atlantique Nord : alliance militaire de défense collective de 32 États." },
    { key: "tariffs", pattern: /\btariffs?\b/gi, en: "Customs duties imposed on imported goods, raising import prices to protect domestic producers or retaliate.", fr: "Droits de douane appliqués aux importations, renchérissant les produits étrangers." },
    { key: "inflation", pattern: /\binflation\b/gi, en: "Sustained rise in general consumer prices, reducing purchasing power over time.", fr: "Hausse durable et générale des prix à la consommation, réduisant le pouvoir d’achat." }
  ];

  function annotateGlossaryHTML(rawText) {
    const escaped = escapeHTML(rawText || "");
    let result = escaped;
    const seen = new Set();
    for (const entry of GLOSSARY_TERMS) {
      if (seen.has(entry.key)) continue;
      let matched = false;
      result = result.replace(entry.pattern, (m) => {
        if (matched) return m;
        matched = true;
        seen.add(entry.key);
        return `<button type="button" class="glossary-term" data-glossary-key="${escapeHTML(entry.key)}">${m}</button>`;
      });
    }
    return result;
  }

  function showToast(msg) {
    let toast = document.getElementById("sift-toast");
    if (!toast) {
      toast = document.createElement("div");
      toast.id = "sift-toast";
      toast.className = "sift-toast";
      document.body.appendChild(toast);
    }
    toast.textContent = msg;
    toast.classList.add("show");
    clearTimeout(toast._timer);
    toast._timer = setTimeout(() => toast.classList.remove("show"), 2600);
  }

  function formatAPACitation(s) {
    const authors = Array.isArray(s.authors) && s.authors.length ? s.authors.join(", ") : (s.publisherOrJournal || "Author");
    const year = s.year ? `(${s.year})` : "(n.d.)";
    const title = s.title || "";
    const journal = s.publisherOrJournal || "";
    const doi = s.doi ? ` https://doi.org/${s.doi}` : (s.url ? ` ${s.url}` : "");
    return `${authors} ${year}. ${title}. ${journal}.${doi}`.replace(/\s+/g, " ").trim();
  }

  function formatBibTeXCitation(s) {
    const firstAuthor = (Array.isArray(s.authors) && s.authors[0] ? s.authors[0] : (s.publisherOrJournal || "source"))
      .toLowerCase().replace(/[^a-z0-9]+/g, "");
    const key = `${firstAuthor || "ref"}${s.year || "2027"}`;
    const authors = Array.isArray(s.authors) && s.authors.length ? s.authors.join(" and ") : (s.publisherOrJournal || "");
    const lines = [
      `@article{${key},`,
      `  title = {${s.title || ""}},`,
      authors ? `  author = {${authors}},` : null,
      s.publisherOrJournal ? `  journal = {${s.publisherOrJournal}},` : null,
      s.year ? `  year = {${s.year}},` : null,
      s.doi ? `  doi = {${s.doi}},` : null,
      s.url ? `  url = {${s.url}}` : null,
      `}`
    ].filter(Boolean);
    return lines.join("\n");
  }

  async function generateVisualShareCard(opts) {
    const canvas = document.createElement("canvas");
    canvas.width = 1200;
    canvas.height = 630;
    const ctx = canvas.getContext("2d");
    if (!ctx) return null;

    ctx.fillStyle = "#FAF9F6";
    ctx.fillRect(0, 0, 1200, 630);
    ctx.strokeStyle = "#E5E2DC";
    ctx.lineWidth = 2;
    ctx.strokeRect(24, 24, 1152, 582);

    ctx.fillStyle = "#121212";
    ctx.font = "700 34px Georgia, serif";
    ctx.fillText("Sift", 68, 86);

    ctx.fillStyle = "#6E6B64";
    ctx.font = "600 18px -apple-system, sans-serif";
    ctx.fillText(String(opts.eyebrow || "").toUpperCase(), 68, 134);

    ctx.fillStyle = "#121212";
    ctx.font = "700 44px Georgia, serif";
    const words = String(opts.title || "").split(/\s+/);
    let line = "";
    let y = 205;
    let linesDrawn = 0;
    for (const w of words) {
      const test = line ? `${line} ${w}` : w;
      if (ctx.measureText(test).width > 1060 && line) {
        ctx.fillText(line, 68, y);
        line = w;
        y += 56;
        linesDrawn += 1;
        if (linesDrawn >= 4) break;
      } else {
        line = test;
      }
    }
    if (line && linesDrawn < 4) ctx.fillText(line, 68, y);

    if (opts.kind === "story" && opts.bd) {
      const barY = 470;
      const barW = 1060;
      const lW = Math.round(barW * (opts.bd.leftShare || 0));
      const cW = Math.round(barW * (opts.bd.centerShare || 0));
      const rW = Math.max(0, barW - lW - cW);
      ctx.fillStyle = "#3B6FD8";
      ctx.fillRect(68, barY, lW, 18);
      ctx.fillStyle = "#8B8880";
      ctx.fillRect(68 + lW, barY, cW, 18);
      ctx.fillStyle = "#C94A4A";
      ctx.fillRect(68 + lW + cW, barY, rW, 18);
      ctx.fillStyle = "#52504B";
      ctx.font = "500 20px -apple-system, sans-serif";
      ctx.fillText(opts.footerLeft || "", 68, 524);
    } else if (opts.subtitle) {
      ctx.fillStyle = "#52504B";
      ctx.font = "400 24px -apple-system, sans-serif";
      ctx.fillText(String(opts.subtitle).slice(0, 92), 68, 496);
    }

    ctx.fillStyle = "#8B8880";
    ctx.font = "500 18px -apple-system, sans-serif";
    ctx.fillText("xeroxprv.github.io/Sift", 68, 574);

    return new Promise((resolve) => canvas.toBlob(resolve, "image/png"));
  }

  async function shareVisualCard(opts) {
    const blob = await generateVisualShareCard(opts);
    if (!blob) return;
    const file = new File([blob], opts.filename || "sift-card.png", { type: "image/png" });
    if (navigator.share && navigator.canShare && navigator.canShare({ files: [file] })) {
      try {
        await navigator.share({ title: opts.title, text: opts.title, url: opts.url, files: [file] });
        return;
      } catch {}
    }
    const dlUrl = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = dlUrl;
    a.download = opts.filename || "sift-card.png";
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(dlUrl), 1500);
    showToast(tr("Card image downloaded!", "Carte PNG téléchargée !"));
  }

  function handleInitialHash() {
    if (initialHashHandled) return;
    const h = location.hash || "";
    if (!h || h === "#") return;
    if (h.startsWith("#story-")) {
      const sid = decodeURIComponent(h.slice("#story-".length));
      if (findStory(sid)) {
        initialHashHandled = true;
        openStory(sid, false);
      }
    } else if (h.startsWith("#proposal-")) {
      const rest = h.slice("#proposal-".length);
      const parts = rest.split("--");
      if (parts.length >= 2) {
        const partyId = decodeURIComponent(parts[0]);
        const proposalId = decodeURIComponent(parts.slice(1).join("--"));
        if (state.politicsData) {
          const { party, proposal } = findPartyAndProposal(partyId, proposalId);
          if (party && proposal) {
            initialHashHandled = true;
            switchTab("politics");
            openProposal(partyId, proposalId, false);
          }
        }
      }
    } else if (h === "#brief") {
      if (state.stories.length > 0) {
        initialHashHandled = true;
        openBrief(0);
      }
    } else if (h === "#politics") {
      initialHashHandled = true;
      switchTab("politics");
    } else if (h === "#quiz") {
      initialHashHandled = true;
      state.politicsMode = "quiz";
      switchTab("politics");
    } else if (h === "#blindspots") {
      initialHashHandled = true;
      state.filter = "Blindspots";
      renderToday();
    } else if (h === "#saved") {
      initialHashHandled = true;
      switchTab("saved");
    } else if (h === "#search") {
      initialHashHandled = true;
      switchTab("search");
    }
  }

  function setupInstallBanner() {
    const banner = document.getElementById("install-banner");
    const titleEl = document.getElementById("install-banner-title");
    const hint = document.getElementById("install-banner-hint");
    const actionBtn = document.getElementById("install-action-btn");
    const isStandalone = window.navigator.standalone === true ||
      window.matchMedia("(display-mode: standalone)").matches;
    const ua = navigator.userAgent || "";
    const isInAppBrowser = /Telegram|Instagram|FBAN|FBAV|Line|MicroMessenger/i.test(ua);
    const isMobile = /iPhone|iPad|iPod|Android/i.test(ua);
    const dismissed = localStorage.getItem(STORAGE_KEYS.installDismissed) === "1";

    window.addEventListener("beforeinstallprompt", (e) => {
      e.preventDefault();
      deferredInstallPrompt = e;
      if (!isStandalone && !dismissed && !isInAppBrowser) {
        if (actionBtn) actionBtn.classList.remove("hidden");
        banner.classList.remove("hidden");
      }
    });

    if (actionBtn) {
      actionBtn.addEventListener("click", async () => {
        if (!deferredInstallPrompt) return;
        deferredInstallPrompt.prompt();
        try { await deferredInstallPrompt.userChoice; } catch {}
        deferredInstallPrompt = null;
        banner.classList.add("hidden");
      });
    }

    if (!isStandalone && isMobile && !dismissed) {
      if (isInAppBrowser) {
        if (titleEl) titleEl.textContent = tr("Open in Safari or Chrome", "Ouvrir dans Safari ou Chrome");
        if (hint) {
          hint.textContent = tr(
            "You are in an in-app browser. Open in Safari/Chrome for full reading & Home Screen install.",
            "Vous êtes dans le navigateur intégré. Ouvrez dans Safari/Chrome pour installer l’app."
          );
        }
        banner.classList.remove("hidden");
      } else if (/Android/i.test(ua)) {
        if (hint) {
          hint.textContent = tr(
            'Tap menu (⋮), then "Install app" for full-screen reading.',
            'Touchez le menu (⋮) puis « Installer l’application ».'
          );
        }
        banner.classList.remove("hidden");
      } else {
        banner.classList.remove("hidden");
      }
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
      state.isFeedLoading = false;
      renderAll();
      handleInitialHash();
    } else if (state.stories.length === 0) {
      state.isFeedLoading = true;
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
      }
    } catch {
      // stay on cached feed offline
    } finally {
      state.isFeedLoading = false;
      renderAll();
      handleInitialHash();
      refreshBtn.classList.remove("spinning");
    }
  }

  function availableFilters() {
    const base = ["All", "Perspectives", "Blindspots", "World", "Business", "Tech"];
    if (state.settings.includeFrenchNews) base.push("France");
    if (!state.settings.includeFrenchNews && state.filter === "France") {
      state.filter = "All";
    }
    return base;
  }

  function dedupeCrossRegionForLanguage(list) {
    if (!Array.isArray(list) || list.length <= 1) return list;
    const prefRegion = state.settings?.language === "fr" ? "fr" : "global";
    const regionsByPair = new Map();
    for (const s of list) {
      if (!s.crossRegionPairId) continue;
      let set = regionsByPair.get(s.crossRegionPairId);
      if (!set) {
        set = new Set();
        regionsByPair.set(s.crossRegionPairId, set);
      }
      set.add(s.region);
    }
    if (!regionsByPair.size) return list;
    return list.filter((s) => {
      if (!s.crossRegionPairId) return true;
      const set = regionsByPair.get(s.crossRegionPairId);
      if (!set || set.size < 2) return true;
      return s.region === prefRegion;
    });
  }

  function visibleStories() {
    let regional = state.stories.filter((s) => (state.settings.includeFrenchNews || s.region !== "fr") && !isStoryMuted(s));

    if (state.settings.forYouOnly) {
      const prefs = Array.isArray(state.settings.preferredCategories)
        ? state.settings.preferredCategories.map((c) => String(c).toLowerCase())
        : [];
      const followed = Array.isArray(state.settings.followedKeywords) ? state.settings.followedKeywords : [];
      if (prefs.length > 0 || followed.length > 0) {
        regional = regional.filter((s) => {
          const cat = (s.category || "").toLowerCase();
          const inPref = prefs.includes(cat) || (prefs.includes("france") && s.region === "fr");
          return inPref || countKeywordMatches(s, followed) > 0;
        });
      }
      regional = [...regional].sort((a, b) => {
        const aKw = countKeywordMatches(a, followed);
        const bKw = countKeywordMatches(b, followed);
        if (aKw !== bKw) return bKw - aKw;
        const aCat = prefs.includes((a.category || "").toLowerCase()) ? 1 : 0;
        const bCat = prefs.includes((b.category || "").toLowerCase()) ? 1 : 0;
        if (aCat !== bCat) return bCat - aCat;
        return Date.parse(b.publishedAt || 0) - Date.parse(a.publishedAt || 0);
      });
    }

    switch (state.filter) {
      case "Perspectives":
        return dedupeCrossRegionForLanguage(regional.filter((s) => (computeStoryBiasBreakdown(s).totalSources || 1) >= 2));
      case "Blindspots":
        return dedupeCrossRegionForLanguage(regional.filter((s) => {
          const bd = computeStoryBiasBreakdown(s);
          return Boolean(bd.isBlindspot) || ((bd.totalSources || 1) >= 3 && ((bd.leftShare || 0) === 0 || (bd.rightShare || 0) === 0));
        }));
      case "World":
      case "Business":
      case "Tech":
        return dedupeCrossRegionForLanguage(regional.filter((s) => (s.category || "").toLowerCase() === state.filter.toLowerCase()));
      case "France":
        return regional.filter((s) => (s.category || "").toLowerCase() === "france");
      default:
        return dedupeCrossRegionForLanguage(regional);
    }
  }

  function renderHeroImageHTML(imageUrl) {
    if (!imageUrl || !imageUrl.startsWith("https://")) return "";
    return `
      <div class="hero-img-wrap">
        <img src="${escapeHTML(imageUrl)}" alt="" loading="lazy"
          onerror="this.parentElement.remove()"
          onload="if(this.naturalWidth && this.naturalWidth < 440){ this.parentElement.remove(); } else { this.classList.add('is-loaded'); }" />
      </div>
    `;
  }

  function localizeCategoryUpper(cat) {
    const raw = String(cat || "world").toLowerCase();
    if (state.settings?.language !== "fr") return raw.toUpperCase();
    if (raw === "world") return "MONDE";
    if (raw === "business") return "ÉCO";
    return raw.toUpperCase();
  }

  function renderStoryCardHTML(story, isHero = false, staggerIdx = -1, mediaMode = "thumb") {
    const bd = computeStoryBiasBreakdown(story);
    const leadBias = story.leadSource?.bias || "center";
    const cat = localizeCategoryUpper(story.category);
    const rel = relativeTime(story.publishedAt);
    const readMins = estimateReadMinutes(story);
    const isRead = isStoryRead(story.id);
    const displayTitle = getStoryTitle(story);
    const displaySummary = getStorySummary(story);
    const blindspotTag = state.settings.showBiasInFeed && bd.isBlindspot
      ? `<span class="dot-sep">·</span><span>${escapeHTML(tr("BLINDSPOT", "ANGLE MORT"))}</span>`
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

    const enterClass = staggerIdx >= 0 && staggerIdx < 8 ? " story-card-enter" : "";
    const enterStyle = staggerIdx >= 0 && staggerIdx < 8 ? ` style="--stagger-delay:${staggerIdx * 45}ms"` : "";
    const readClass = isRead ? " is-read" : "";

    const bodyHTML = `
      <div class="story-meta">
        <span>${escapeHTML(cat)}</span>
        <span class="dot-sep">·</span>
        <span class="time">${escapeHTML(rel)}</span>
        ${blindspotTag}
      </div>
      <h2 class="story-headline">${escapeHTML(displayTitle)}</h2>
      ${displaySummary ? `<p class="story-summary">${escapeHTML(displaySummary)}</p>` : ""}
      <div class="story-footer">
        <span>${escapeHTML(story.leadSource?.name || "")}</span>
        ${biasIndicator}
      </div>
    `;

    if (isHero) {
      return `
        <article class="story-card hero${readClass}${enterClass}"${enterStyle} data-story-id="${escapeHTML(story.id)}">
          ${renderHeroImageHTML(story.imageUrl)}
          <div class="story-hero-text">
            ${bodyHTML}
          </div>
        </article>
      `;
    }

    const hasImg = Boolean(story.imageUrl && story.imageUrl.startsWith("https://"));
    if (hasImg && mediaMode === "feature") {
      const featureImgHTML = `
        <div class="card-feature-img-wrap">
          <img src="${escapeHTML(story.imageUrl)}" alt="" loading="lazy"
            onerror="this.parentElement.remove()"
            onload="if(this.naturalWidth && this.naturalWidth < 320){ this.parentElement.remove(); } else { this.classList.add('is-loaded'); }" />
        </div>
      `;
      return `
        <article class="story-card${readClass}${enterClass}"${enterStyle} data-story-id="${escapeHTML(story.id)}">
          ${featureImgHTML}
          ${bodyHTML}
        </article>
      `;
    }

    const hasThumb = hasImg && mediaMode !== "none";
    const thumbHTML = hasThumb
      ? `<div class="story-thumb-wrap"><img src="${escapeHTML(story.imageUrl)}" alt="" loading="lazy" onerror="this.parentElement.remove()" onload="if(this.naturalWidth && this.naturalWidth < 260){ this.parentElement.remove(); } else { this.classList.add('is-loaded'); }" /></div>`
      : "";

    return `
      <article class="story-card${readClass}${enterClass}"${enterStyle} data-story-id="${escapeHTML(story.id)}">
        <div class="${hasThumb ? "story-row-with-thumb" : ""}">
          <div class="${hasThumb ? "story-row-text" : ""}">
            ${bodyHTML}
          </div>
          ${thumbHTML}
        </div>
      </article>
    `;
  }

  function renderStoryList(container, stories, allowHero = false, animateStagger = false) {
    if (!stories.length) {
      if (state.isFeedLoading && container && container.id === "today-list") {
        container.innerHTML = Array.from({ length: 4 }, (_, i) => `
          <div class="skeleton-card${i === 0 ? " hero" : ""}" aria-hidden="true">
            ${i === 0 ? `<div class="skeleton-line skeleton-hero-img"></div>` : ""}
            <div class="skeleton-line skeleton-meta"></div>
            <div class="skeleton-line skeleton-title"></div>
            <div class="skeleton-line skeleton-title short"></div>
            <div class="skeleton-line skeleton-sub"></div>
          </div>
        `).join("");
        return;
      }
      container.innerHTML = `
        <div class="empty-state">
          <h3>${escapeHTML(tr("No stories yet", "Aucun article pour l’instant"))}</h3>
          <p>${escapeHTML(tr("Tap refresh to pull the latest edition.", "Touchez actualiser pour charger la dernière édition."))}</p>
        </div>
      `;
      return;
    }

    container.innerHTML = stories.map((story, idx) => {
      const isHero = allowHero && idx === 0;
      const mediaMode = (allowHero && idx > 0 && idx % 4 === 0) ? "feature" : "thumb";
      const card = renderStoryCardHTML(story, isHero, animateStagger ? idx : -1, mediaMode);
      const divider = idx < stories.length - 1 ? `<div class="story-divider"></div>` : "";
      return card + divider;
    }).join("");
    revealLoadedHeroImages(container);
  }

  function getBriefEditionTitle() {
    const hr = new Date().getHours();
    if (hr < 12) return tr("Morning Edition", "L’essentiel du matin");
    if (hr < 18) return tr("Midday Edition", "L’essentiel de la mi-journée");
    return tr("Evening Edition", "L’essentiel du soir");
  }

  function getBriefStories() {
    const targetCount = clampBriefLength(state.settings.morningBriefLength);
    const prefs = Array.isArray(state.settings.preferredCategories)
      ? state.settings.preferredCategories.map((c) => String(c).toLowerCase())
      : [];
    const followed = Array.isArray(state.settings.followedKeywords) ? state.settings.followedKeywords : [];

    const pool = dedupeCrossRegionForLanguage(
      state.stories.filter((s) => (state.settings.includeFrenchNews || s.region !== "fr") && !isStoryMuted(s))
    );
    const sorted = [...pool].sort((a, b) => {
      const aKw = countKeywordMatches(a, followed);
      const bKw = countKeywordMatches(b, followed);
      if (aKw !== bKw) return bKw - aKw;
      if (prefs.length > 0) {
        const aPref = prefs.includes((a.category || "").toLowerCase()) ? 1 : 0;
        const bPref = prefs.includes((b.category || "").toLowerCase()) ? 1 : 0;
        if (aPref !== bPref) return bPref - aPref;
      }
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
    const maxPerCat = targetCount <= 6 ? 2 : 3;
    for (const s of sorted) {
      const cat = (s.category || "world").toLowerCase();
      if ((catCounts[cat] || 0) >= maxPerCat) continue;
      chosen.push(s);
      catCounts[cat] = (catCounts[cat] || 0) + 1;
      if (chosen.length === targetCount) return chosen;
    }
    for (const s of sorted) {
      if (!chosen.some((c) => c.id === s.id)) {
        chosen.push(s);
        if (chosen.length === targetCount) break;
      }
    }
    return chosen;
  }

  function renderToday() {
    document.getElementById("today-date").textContent = formatTodayHeader();
    const strip = document.getElementById("filter-strip");
    const filters = availableFilters();
    const filterLabelMap = {
      All: tr("All", "Tout"),
      Perspectives: tr("Perspectives", "Perspectives"),
      Blindspots: tr("Blindspots", "Angles morts"),
      World: tr("World", "Monde"),
      Business: tr("Business", "Éco"),
      Tech: tr("Tech", "Tech"),
      France: tr("France", "France")
    };
    const filtersKey = `${filters.join("|")}:${state.settings.language || "en"}`;
    if (strip.dataset.filtersKey !== filtersKey) {
      strip.dataset.filtersKey = filtersKey;
      strip.innerHTML = `
        <button id="for-you-pill" class="for-you-tab ${state.settings.forYouOnly ? "active" : ""}" type="button" aria-pressed="${state.settings.forYouOnly ? "true" : "false"}">
          <span class="for-you-dot" aria-hidden="true"></span>
          <span>${escapeHTML(tr("For You", "Pour vous"))}</span>
        </button>
        <span class="filter-strip-sep" aria-hidden="true"></span>
        ${filters.map((f) => `
          <button class="filter-tab ${state.filter === f ? "active" : ""}" data-filter="${escapeHTML(f)}">${escapeHTML(filterLabelMap[f] || f)}</button>
        `).join("")}
      `;
    } else {
      const forYouPill = document.getElementById("for-you-pill");
      if (forYouPill) {
        forYouPill.classList.toggle("active", Boolean(state.settings.forYouOnly));
        forYouPill.setAttribute("aria-pressed", state.settings.forYouOnly ? "true" : "false");
      }
      strip.querySelectorAll(".filter-tab").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.filter === state.filter);
      });
    }

    renderWelcomeTourHeader();
    const briefWrap = document.getElementById("brief-banner-wrap");
    const briefList = getBriefStories();
    const welcomeHTML = "";
    let dietNudgeHTML = "";
    if (!state.dietNudgeDismissed && state.filter === "All") {
      const rb = state.readingBalance || {};
      const rbTotal = (rb.left || 0) + (rb.center || 0) + (rb.right || 0);
      if (rbTotal >= 5) {
        const lPct = Math.round(((rb.left || 0) / rbTotal) * 100);
        const cPct = Math.round(((rb.center || 0) / rbTotal) * 100);
        const rPct = Math.max(0, 100 - lPct - cPct);
        if ((lPct < 15 && rPct >= 45) || (rPct < 15 && lPct >= 45)) {
          const missingSide = lPct < 15 ? tr("Left", "Gauche") : tr("Right", "Droite");
          dietNudgeHTML = `
            <div class="diet-nudge-card">
              <div style="min-width:0;flex:1;">
                <div class="meta-label tracked" style="color:var(--tertiary);margin-bottom:3px;">${escapeHTML(tr("YOUR READING BALANCE", "VOTRE DIÈTE MÉDIA"))}</div>
                <div style="font-size:12.5px;color:var(--ink);line-height:1.4;">
                  ${escapeHTML(tr(
                    `${lPct}% Left · ${cPct}% Center · ${rPct}% Right — very few ${missingSide} perspectives.`,
                    `${lPct}% Gauche · ${cPct}% Centre · ${rPct}% Droite — peu d’angles ${missingSide}.`
                  ))}
                </div>
              </div>
              <button id="diet-nudge-open" type="button" class="diet-nudge-cta">${escapeHTML(tr("See Blindspots →", "Angles morts →"))}</button>
              <button id="diet-nudge-dismiss" type="button" class="icon-close-btn" aria-label="Dismiss" style="font-size:16px;">×</button>
            </div>
          `;
        }
      }
    }

    if (state.filter === "All" && briefList.length > 0) {
      const doneCount = briefList.filter((s) => state.briefReadIds.includes(s.id)).length;
      const caughtUp = doneCount >= briefList.length;
      const previewItems = briefList.slice(0, 3);
      const remainingCount = Math.max(0, briefList.length - previewItems.length);
      const statusLabel = caughtUp
        ? tr("Read", "Lu")
        : (doneCount > 0 ? tr(`${doneCount}/${briefList.length} read`, `${doneCount}/${briefList.length} lus`) : tr(`${briefList.length} stories`, `${briefList.length} sujets`));

      briefWrap.classList.remove("hidden");
      briefWrap.innerHTML = `
        ${welcomeHTML}
        ${dietNudgeHTML}
        <button id="open-brief-btn" class="editorial-brief-box" type="button">
          <div class="editorial-brief-head">
            <span>${escapeHTML(getBriefEditionTitle().toUpperCase())}</span>
            <span>${escapeHTML(statusLabel)}</span>
          </div>
          <div class="editorial-brief-index">
            ${previewItems.map((item, idx) => {
              const isRead = state.briefReadIds.includes(item.id);
              return `
                <div class="editorial-brief-item ${isRead ? "is-read" : ""}">
                  <span class="editorial-brief-num">0${idx + 1}</span>
                  <span class="editorial-brief-headline">${escapeHTML(getStoryTitle(item))}</span>
                </div>
              `;
            }).join("")}
          </div>
          <div class="editorial-brief-foot">
            <span class="editorial-brief-more">${remainingCount > 0 ? escapeHTML(tr(`+ ${remainingCount} more`, `+ ${remainingCount} autres sujets`)) : ""}</span>
            <span class="editorial-brief-cta">${escapeHTML(caughtUp ? tr("Review edition →", "Relire l’édition →") : tr(`Read all ${briefList.length} stories →`, `Lire les ${briefList.length} sujets →`))}</span>
          </div>
        </button>
      `;
    } else {
      briefWrap.classList.add("hidden");
      briefWrap.innerHTML = "";
    }

    const stories = visibleStories();
    const shouldAnimate = stories.length > 0 && (!state.hasAnimatedInitialFeed || state.animateNextTodayList);
    renderStoryList(document.getElementById("today-list"), stories, state.filter === "All", shouldAnimate);
    if (stories.length > 0) {
      state.hasAnimatedInitialFeed = true;
      state.animateNextTodayList = false;
    }

    const colophon = document.getElementById("today-colophon");
    if (colophon) {
      colophon.innerHTML = `
        <div class="editorial-colophon-brand">Sift</div>
        <div class="editorial-colophon-meta">${escapeHTML(tr("Independent, ad-free edition · 95 French & international newsrooms", "Édition indépendante, sans publicité · 95 rédactions françaises et internationales"))}</div>
        <div class="editorial-colophon-links">
          <button type="button" data-colophon-guide="1">${escapeHTML(tr("Methodology", "Méthodologie"))}</button>
          <span>·</span>
          <button type="button" data-colophon-feedback="1">${escapeHTML(tr("Report an issue", "Signaler une erreur"))}</button>
        </div>
      `;
    }
  }

  function renderSaved() {
    const rb = state.readingBalance;
    const total = (rb.left || 0) + (rb.center || 0) + (rb.right || 0);
    const lShare = total ? Math.round((rb.left / total) * 100) : 0;
    const cShare = total ? Math.round((rb.center / total) * 100) : 0;
    const rShare = total ? Math.max(0, 100 - lShare - cShare) : 0;

    document.getElementById("reading-balance-card").innerHTML = `
      <div class="editorial-balance-box">
        <div class="card-head-row">
          <span class="section-title">${escapeHTML(tr("YOUR READING BALANCE", "VOTRE DIÈTE MÉDIA"))}</span>
          ${total > 0 ? `<button id="reset-balance-btn" class="text-link-btn">${escapeHTML(tr("Reset", "Réinitialiser"))}</button>` : ""}
        </div>
        ${total === 0 ? `
          <p style="margin:0;font-size:12.5px;color:var(--tertiary);">
            ${escapeHTML(tr(
              "Articles you open will quietly build your personal media spectrum here.",
              "Les articles que vous consultez construisent ici votre équilibre de lecture."
            ))}
          </p>
        ` : `
          <div class="full-spectrum-bar" style="height:4px;">
            ${rb.left > 0 ? `<span class="bg-left" style="width:${lShare}%"></span>` : ""}
            ${rb.center > 0 ? `<span class="bg-center" style="width:${cShare}%"></span>` : ""}
            ${rb.right > 0 ? `<span class="bg-right" style="width:${rShare}%"></span>` : ""}
          </div>
          <div class="spectrum-legend">
            <span class="legend-item"><span class="bias-dot bg-left"></span>${escapeHTML(tr("Left", "Gauche"))} ${lShare}%</span>
            <span class="legend-item"><span class="bias-dot bg-center"></span>${escapeHTML(tr("Center", "Centre"))} ${cShare}%</span>
            <span class="legend-item"><span class="bias-dot bg-right"></span>${escapeHTML(tr("Right", "Droite"))} ${rShare}%</span>
          </div>
          <div style="margin-top:8px;font-size:11px;color:var(--tertiary);">${escapeHTML(tr(
            `${total} ${total === 1 ? "article" : "articles"} read`,
            `${total} ${total === 1 ? "article lu" : "articles lus"}`
          ))}</div>
        `}
      </div>
    `;

    const savedContainer = document.getElementById("saved-list");
    if (!state.savedStories.length) {
      savedContainer.innerHTML = `
        <div class="empty-state">
          <h3>${escapeHTML(tr("No saved stories", "Aucun article enregistré"))}</h3>
          <p>${escapeHTML(tr("Bookmark stories from Today or Search to read them later.", "Enregistrez des articles depuis À la une ou Recherche pour les lire plus tard."))}</p>
        </div>
      `;
    } else {
      renderStoryList(savedContainer, state.savedStories, false);
    }
  }

  function normalizeSearchText(str) {
    return String(str || "")
      .normalize("NFD")
      .replace(/[\u0300-\u036f]/g, "")
      .toLowerCase();
  }

  function archiveItemId(a) {
    if (!a) return "";
    if (a.id) return String(a.id);
    const base = `${a.title || ""}|${a.publishedAt || ""}`;
    let h = 0;
    for (let i = 0; i < base.length; i += 1) {
      h = ((h << 5) - h + base.charCodeAt(i)) | 0;
    }
    return `arch-${Math.abs(h)}`;
  }

  function formatArchiveDayLabel(iso) {
    if (!iso) return tr("Earlier", "Plus tôt");
    const dt = new Date(iso);
    if (Number.isNaN(dt.getTime())) return tr("Earlier", "Plus tôt");
    const now = new Date();
    const todayKey = `${now.getFullYear()}-${now.getMonth()}-${now.getDate()}`;
    const yest = new Date(now.getTime() - 86400000);
    const yestKey = `${yest.getFullYear()}-${yest.getMonth()}-${yest.getDate()}`;
    const twoDays = new Date(now.getTime() - 2 * 86400000);
    const twoKey = `${twoDays.getFullYear()}-${twoDays.getMonth()}-${twoDays.getDate()}`;
    const dtKey = `${dt.getFullYear()}-${dt.getMonth()}-${dt.getDate()}`;
    if (dtKey === todayKey) return tr("Today", "Aujourd’hui");
    if (dtKey === yestKey) return tr("Yesterday", "Hier");
    if (dtKey === twoKey) return tr("2 days ago", "Avant-hier");
    return dt.toLocaleDateString(state.settings?.language === "fr" ? "fr-FR" : "en-US", {
      weekday: "short",
      day: "numeric",
      month: "short"
    });
  }

  function archiveEntryToStory(a) {
    const id = archiveItemId(a);
    const outletName = a.outlet || "Archive";
    const bias = a.bias || "center";
    const srcList = Array.isArray(a.sources) ? a.sources : [];
    const articles = srcList.length
      ? srcList.map((s, idx) => ({
          id: `${id}-src-${idx}`,
          title: s.t || a.title,
          summary: "",
          url: s.u || a.url || "",
          publishedAt: a.publishedAt,
          imageUrl: null,
          source: {
            id: `arch-src-${idx}`,
            name: s.o || outletName,
            domain: "",
            bias: s.b || bias,
            factuality: "mostly_factual",
            country: a.region === "fr" ? "France" : "US",
            access: "free"
          },
          isPaywalled: false
        })).filter((x) => x.url)
      : (a.url
        ? [{
            id: `${id}-src-0`,
            title: a.title,
            summary: a.summary || "",
            url: a.url,
            publishedAt: a.publishedAt,
            imageUrl: null,
            source: {
              id: "arch-src-0",
              name: outletName,
              domain: "",
              bias,
              factuality: "mostly_factual",
              country: a.region === "fr" ? "France" : "US",
              access: "free"
            },
            isPaywalled: false
          }]
        : []);
    const totalSources = Number(a.totalSources) || Math.max(1, articles.length);
    const leftShare = Number(a.leftShare) || 0;
    const centerShare = Number(a.centerShare) || 0;
    const rightShare = Number(a.rightShare) || 0;
    const hasShares = (leftShare + centerShare + rightShare) > 0;
    const bucket = biasBucket(bias);
    return {
      id,
      isArchived: true,
      title: a.title || "",
      summary: a.summary || a.tldr || "",
      tldr: a.tldr ? [a.tldr] : null,
      resume: a.summary ? [a.summary] : (a.tldr ? [a.tldr] : []),
      briefSourceName: outletName,
      briefIsFullText: null,
      category: a.category || (a.region === "fr" ? "france" : "world"),
      region: a.region || "global",
      publishedAt: a.publishedAt,
      imageUrl: null,
      leadSource: {
        id: "archive-lead",
        name: outletName,
        domain: "",
        bias,
        factuality: "mostly_factual",
        country: a.region === "fr" ? "France" : "US",
        access: "free"
      },
      articles,
      biasBreakdown: {
        leftCount: 0,
        centerCount: 0,
        rightCount: 0,
        leftShare: hasShares ? leftShare : (bucket === "left" ? 100 : 0),
        centerShare: hasShares ? centerShare : (bucket === "center" ? 100 : 0),
        rightShare: hasShares ? rightShare : (bucket === "right" ? 100 : 0),
        totalSources,
        isBlindspot: false,
        blindspotLabel: null
      },
      perspective: {
        neutralOverview: a.tldr || a.summary || a.title || "",
        leftAngle: null,
        centerAngle: null,
        rightAngle: null
      },
      visionComparison: null,
      timeline: null,
      framingComparison: null,
      countryPerspectives: null,
      primarySources: null
    };
  }

  function renderArchiveRowHTML(a) {
    const id = archiveItemId(a);
    const totalSources = Number(a.totalSources) || (Array.isArray(a.sources) ? a.sources.length : 1) || 1;
    const leftS = Number(a.leftShare) || 0;
    const centerS = Number(a.centerShare) || 0;
    const rightS = Number(a.rightShare) || 0;
    const sumS = leftS + centerS + rightS;
    const snippet = a.tldr || a.summary || "";
    const biasBar = sumS > 0
      ? `<span class="archive-bias-mini" aria-hidden="true">${leftS > 0 ? `<span style="width:${leftS}%;background:var(--bias-left);"></span>` : ""}${centerS > 0 ? `<span style="width:${centerS}%;background:var(--bias-center);"></span>` : ""}${rightS > 0 ? `<span style="width:${rightS}%;background:var(--bias-right);"></span>` : ""}</span>`
      : "";
    return `
      <button type="button" class="archive-result-row" data-archive-id="${escapeHTML(id)}">
        <div style="min-width:0;flex:1;">
          <div class="archive-row-meta">
            ${a.outlet ? `<span style="font-weight:600;color:var(--ink);">${escapeHTML(a.outlet)}</span>` : ""}
            ${totalSources > 1 ? `<span>·</span><span>${escapeHTML(tr(`${totalSources} sources`, `${totalSources} sources`))}</span>` : ""}
            ${biasBar}
            <span style="margin-left:auto;">${escapeHTML(relativeTime(a.publishedAt))}</span>
          </div>
          <div class="archive-row-title">${escapeHTML(a.title)}</div>
          ${snippet ? `<div class="archive-snippet">${escapeHTML(snippet)}</div>` : ""}
        </div>
        <span style="color:var(--tertiary);font-size:13px;align-self:center;">→</span>
      </button>
    `;
  }

  function renderSearch() {
    const angles = [
      { key: "All", label: tr("All", "Tout") },
      { key: "Left", label: tr("Left", "Gauche") },
      { key: "Center", label: tr("Center", "Centre") },
      { key: "Right", label: tr("Right", "Droite") }
    ];
    const searchPills = document.getElementById("search-pills");
    searchPills.innerHTML = angles.map((a) => `
      <button class="filter-tab search-angle-tab ${state.searchAngle === a.key ? "active" : ""}" data-angle="${a.key}">${escapeHTML(a.label)}</button>
    `).join("");

    const trimmedQ = state.searchQuery.trim();
    const q = normalizeSearchText(trimmedQ);
    const base = state.stories.filter((s) => state.settings.includeFrenchNews || s.region !== "fr");
    const angled = base.filter((s) => {
      if (state.searchAngle === "All") return true;
      const target = state.searchAngle.toLowerCase();
      return (s.articles || []).some((a) => biasBucket(a.source?.bias) === target);
    });

    const results = !q ? angled : angled.filter((s) => {
      const hay = normalizeSearchText([
        s.title,
        s.summary,
        ...(Array.isArray(s.tldr) ? s.tldr : [s.tldr || ""]),
        ...(s.resume || []),
        s.leadSource?.name,
        ...(s.articles || []).map((a) => a.source?.name)
      ].join(" "));
      return hay.includes(q);
    });

    const liveMatches = !q
      ? state.liveStories
      : state.liveStories.filter((s) => normalizeSearchText(`${s.title} ${s.summary}`).includes(q));

    const list = document.getElementById("search-list");
    let html = "";

    if (trimmedQ.length >= 2) {
      html += `
        <div class="live-dossier-cta-card">
          <div class="live-dossier-cta-top">
            <span>${escapeHTML(tr("PRESS DOSSIER", "DOSSIER PRESSE"))}</span>
            <span>${escapeHTML(state.isGeneratingLive ? tr("Scanning press…", "Analyse en cours…") : tr("Instant", "Instantané"))}</span>
          </div>
          <h3 class="live-dossier-title">${escapeHTML(tr(`Build Live Sift Brief for “${trimmedQ}”`, `Créer un dossier Sift en direct sur « ${trimmedQ} »`))}</h3>
          <p class="live-dossier-sub">${escapeHTML(tr(
            "Scans global & French press in real time to assemble the summary, Left/Center/Right stand, loaded-word framing, country lens & primary sources.",
            "Parcourt la presse française et internationale en direct pour assembler le résumé, l’équilibre Gauche/Centre/Droite, le cadrage et les sources primaires."
          ))}</p>
          ${state.liveSearchError ? `<p class="live-dossier-err">${escapeHTML(state.liveSearchError)}</p>` : ""}
          <button id="live-search-trigger-btn" class="live-dossier-btn" ${state.isGeneratingLive ? "disabled" : ""}>
            <span>${escapeHTML(state.isGeneratingLive ? tr("Assembling live brief…", "Création du dossier…") : tr("Generate Live Brief", "Générer le dossier en direct"))}</span>
            <span>→</span>
          </button>
        </div>
      `;
    }

    if (liveMatches.length) {
      html += `<div class="live-subhead">${escapeHTML(tr("RECENT LIVE DOSSIERS", "DOSSIERS EN DIRECT RÉCENTS"))}</div>`;
      html += liveMatches.map((s) => renderStoryCardHTML(s, false) + `<div class="story-divider"></div>`).join("");
    }

    if (!results.length && trimmedQ.length >= 2) {
      html += `
        <div class="empty-state" style="padding:28px 20px;">
          <h3>${escapeHTML(tr("Not in today’s edition", "Absent de l’édition du jour"))}</h3>
          <p>${escapeHTML(tr(
            `Tap above to pull live press coverage or check the 14-day archive below for “${trimmedQ}”.`,
            `Touchez ci-dessus pour un dossier en direct ou consultez les archives 14 jours ci-dessous pour « ${trimmedQ} ».`
          ))}</p>
        </div>
      `;
    } else if (results.length) {
      const displayResults = trimmedQ.length >= 2 ? results : results.slice(0, 12);
      html += displayResults.map((s, idx) => renderStoryCardHTML(s, false) + (idx < displayResults.length - 1 ? `<div class="story-divider"></div>` : "")).join("");
    }

    let archiveHTML = "";
    const archList = Array.isArray(state.archiveStories) ? state.archiveStories : [];
    const activeIds = new Set(results.map((s) => s.id));
    const activeUrls = new Set(results.flatMap((s) => (s.articles || []).map((x) => x.url).filter(Boolean)));
    const activeTitles = new Set(results.map((s) => normalizeSearchText(s.title)));
    const nowMs = Date.now();
    const maxAgeMs = state.archiveDays * 86400000;

    const filteredArchive = archList.filter((a) => {
      if (!a || !a.title) return false;
      if (!state.settings.includeFrenchNews && a.region === "fr") return false;
      if (state.archiveScope === "fr" && a.region !== "fr") return false;
      if (state.archiveScope === "global" && a.region === "fr") return false;
      if (a.publishedAt) {
        const dtMs = Date.parse(a.publishedAt);
        if (!Number.isNaN(dtMs)) {
          if (dtMs > nowMs + 7200000) return false;
          if (nowMs - dtMs > maxAgeMs) return false;
        }
      }
      if (state.searchAngle !== "All") {
        const target = state.searchAngle.toLowerCase();
        const shareKey = target === "left" ? "leftShare" : (target === "right" ? "rightShare" : "centerShare");
        const hasShare = Number(a[shareKey] || 0) > 0;
        const hasSource = Array.isArray(a.sources) && a.sources.some((s) => biasBucket(s.b) === target);
        const matchesLead = biasBucket(a.bias) === target;
        if (!hasShare && !hasSource && !matchesLead) return false;
      }
      const normT = normalizeSearchText(a.title);
      if (trimmedQ.length >= 2) {
        if (activeIds.has(a.id) || (a.url && activeUrls.has(a.url)) || activeTitles.has(normT)) return false;
        const srcText = Array.isArray(a.sources) ? a.sources.map((s) => `${s.o || ""} ${s.t || ""}`).join(" ") : "";
        const hay = normalizeSearchText(`${a.title} ${a.tldr || ""} ${a.summary || ""} ${a.outlet || ""} ${srcText}`);
        return hay.includes(q);
      }
      if (activeIds.has(a.id) || activeTitles.has(normT)) return false;
      return true;
    });

    if (trimmedQ.length >= 2) {
      const archMatches = filteredArchive.slice(0, 30);
      if (archMatches.length > 0) {
        archiveHTML = `
          <div class="live-subhead" style="margin-top:18px;">${escapeHTML(tr(`14-DAY ARCHIVE (${archMatches.length})`, `ARCHIVES 14 JOURS (${archMatches.length})`))}</div>
          <div>${archMatches.map(renderArchiveRowHTML).join("")}</div>
        `;
      }
    } else {
      const scopeBtns = [
        { k: "all", l: tr("All", "Tout") },
        { k: "fr", l: tr("France", "France") },
        { k: "global", l: tr("World", "Monde") }
      ].map((x) => `<button type="button" class="archive-chip ${state.archiveScope === x.k ? "active" : ""}" data-archive-scope="${x.k}">${escapeHTML(x.l)}</button>`).join("");
      const dayBtns = [7, 14].map((d) => `<button type="button" class="archive-chip ${state.archiveDays === d ? "active" : ""}" data-archive-days="${d}">${d}${tr("d", "j")}</button>`).join("");

      const visible = filteredArchive.slice(0, state.archiveVisibleCount);
      let groupedRows = "";
      let lastDay = "";
      for (const a of visible) {
        const dayLbl = formatArchiveDayLabel(a.publishedAt);
        if (dayLbl !== lastDay) {
          groupedRows += `<div class="archive-day-heading">${escapeHTML(dayLbl)}</div>`;
          lastDay = dayLbl;
        }
        groupedRows += renderArchiveRowHTML(a);
      }
      const hasMore = filteredArchive.length > visible.length;
      archiveHTML = `
        <div class="live-subhead" style="margin-top:22px;display:flex;align-items:center;justify-content:space-between;gap:8px;">
          <span>${escapeHTML(tr(`HISTORY · LAST ${state.archiveDays} DAYS`, `HISTORIQUE · ${state.archiveDays} DERNIERS JOURS`))}</span>
          <span style="color:var(--tertiary);font-weight:500;">${filteredArchive.length}</span>
        </div>
        <div class="archive-controls">
          <div class="archive-chip-group">${scopeBtns}</div>
          <div class="archive-chip-group">${dayBtns}</div>
        </div>
        ${visible.length
          ? `<div>${groupedRows}</div>`
          : `<p style="padding:14px 2px;font-size:13px;color:var(--secondary);">${escapeHTML(
              state.archiveStories ? tr("No archived stories for this filter.", "Aucune archive pour ce filtre.") : tr("Loading 14-day history…", "Chargement de l’historique 14 jours…")
            )}</p>`}
        ${hasMore ? `<button type="button" id="archive-load-more" class="archive-load-more-btn">${escapeHTML(tr(`Show more (${filteredArchive.length - visible.length} older)`, `Afficher plus (${filteredArchive.length - visible.length} plus anciens)`))}</button>` : ""}
      `;
    }

    list.innerHTML = html + archiveHTML;
    revealLoadedHeroImages(list);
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
    const direct = state.stories.find((s) => s.id === id)
      || state.liveStories.find((s) => s.id === id)
      || state.savedStories.find((s) => s.id === id);
    if (direct) return direct;
    if (Array.isArray(state.archiveStories)) {
      const arch = state.archiveStories.find((a) => archiveItemId(a) === id);
      if (arch) return archiveEntryToStory(arch);
    }
    return null;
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

  const TIER_BADGES_EN = {
    meta_analysis: "META-ANALYSIS",
    empirical_study: "PEER-REVIEWED STUDY",
    policy_report: "WORKING PAPER / REPORT",
    scholarly_book: "BOOK"
  };
  const TIER_BADGES_FR = {
    meta_analysis: "MÉTA-ANALYSE",
    empirical_study: "ÉTUDE ÉVALUÉE PAR LES PAIRS",
    policy_report: "RAPPORT / WORKING PAPER",
    scholarly_book: "OUVRAGE"
  };
  const TIER_BADGES = new Proxy(TIER_BADGES_EN, {
    get(target, prop) {
      const map = (typeof state !== "undefined" && state.settings?.language === "fr") ? TIER_BADGES_FR : TIER_BADGES_EN;
      return prop in map ? map[prop] : target[prop];
    }
  });

  function renderResearchInnerHTML(story, animateReport = false) {
    const report = state.researchCache[story.id] || null;
    const isLoading = state.researchLoadingId === story.id;
    const activeQuery = state.customResearchQuery || report?.researchQuery || buildAcademicQuery(story);
    const uiFr = state.settings.language === "fr";

    const queryBarHTML = state.editingResearchQuery
      ? `
        <div class="research-query-edit">
          <input id="research-query-input" class="research-query-input" type="text" value="${escapeHTML(activeQuery)}" placeholder="${escapeHTML(tr("Academic topic keywords", "Mots-clés académiques"))}" />
          <button id="research-run-btn" class="research-query-run" ${isLoading ? "disabled" : ""}>${isLoading ? "…" : escapeHTML(tr("Run", "Lancer"))}</button>
        </div>
      `
      : `
        <div class="research-query-bar">
          <span class="research-query-text">${escapeHTML(tr("Query:", "Requête :"))} “${escapeHTML(activeQuery)}”</span>
          <button id="research-refine-btn" class="text-link-btn" style="color:var(--secondary);">${escapeHTML(tr("Refine query", "Affiner"))}</button>
        </div>
      `;

    if (!report) {
      return `
        <div class="section-header">
          <span class="section-title">${escapeHTML(tr("ACADEMIC & EXPERT CONFRONTATION", "CONFRONTATION ACADÉMIQUE & EXPERTE"))}</span>
          ${isLoading ? `<span style="font-size:11.5px;color:var(--tertiary);">${escapeHTML(tr("Searching…", "Recherche…"))}</span>` : ""}
        </div>
        <div class="surface-card">
          <h3 class="research-card-title">${escapeHTML(tr("Confront Media Stance with Research & Books", "Confronter l’angle médiatique aux études & ouvrages"))}</h3>
          <p class="research-card-sub">${escapeHTML(tr(
            "Searches peer-reviewed studies, meta-analyses, working papers & books from economists, sociologists, and scientists—then compares their findings against this media coverage.",
            "Interroge les études évaluées par les pairs, méta-analyses, rapports et ouvrages d’économistes, sociologues et chercheurs pour les confronter au traitement médiatique."
          ))}</p>
          ${queryBarHTML}
          ${state.researchError ? `<p class="live-dossier-err" style="margin-bottom:8px;">${escapeHTML(state.researchError)}</p>` : ""}
          <button id="research-trigger-btn" class="live-dossier-btn" ${isLoading ? "disabled" : ""}>
            <span>${escapeHTML(isLoading ? tr("Searching OpenAlex & Open Library…", "Recherche OpenAlex & Open Library…") : tr("Build Research Confrontation", "Lancer la confrontation académique"))}</span>
            <span>→</span>
          </button>
        </div>
      `;
    }

    const vLabel = VERDICT_LABELS[report.verdict]?.[uiFr ? "fr" : "en"] || VERDICT_LABELS.nuanced.en;
    const opts = ["All"];
    if (report.works.some((w) => w.tier === "meta_analysis")) opts.push("Meta-Analyses");
    for (const w of report.works) if (!opts.includes(w.discipline)) opts.push(w.discipline);
    if (report.works.some((w) => w.tier === "scholarly_book")) opts.push("Books");
    const optLabels = {
      All: tr("All", "Tout"),
      "Meta-Analyses": tr("Meta-Analyses", "Méta-analyses"),
      Books: tr("Books", "Ouvrages")
    };

    const displayed = report.works.filter((w) => {
      if (state.researchFilter === "All") return true;
      if (state.researchFilter === "Meta-Analyses") return w.tier === "meta_analysis";
      if (state.researchFilter === "Books") return w.tier === "scholarly_book";
      return w.discipline === state.researchFilter;
    });

    return `
      <div class="section-header">
        <span class="section-title">${escapeHTML(tr("ACADEMIC & EXPERT CONFRONTATION", "CONFRONTATION ACADÉMIQUE & EXPERTE"))}</span>
        ${isLoading ? `<span style="font-size:11.5px;color:var(--tertiary);">${escapeHTML(tr("Updating…", "Mise à jour…"))}</span>` : ""}
      </div>
      <div class="surface-card${animateReport ? " research-report-enter" : ""}">
        <div class="research-verdict-row">
          <span class="research-verdict-pill ${escapeHTML(report.verdict)}">
            <span class="bias-dot" style="background:currentColor;"></span>
            <span>${escapeHTML(vLabel)}</span>
          </span>
          <span style="font-size:11.5px;color:var(--tertiary);">${report.works.length} ${escapeHTML(tr("works", "travaux"))}</span>
        </div>
        ${report.subjectLabel || report.coreQuestion ? `
          <div class="research-subject-block">
            ${report.subjectLabel ? `<div class="research-subject-kicker">${escapeHTML(tr("SUBJECT ANALYZED", "SUJET ANALYSÉ"))} · ${escapeHTML(report.subjectLabel)}</div>` : ""}
            ${report.coreQuestion ? `<p class="research-core-question">${escapeHTML(report.coreQuestion)}</p>` : ""}
          </div>
        ` : ""}
        ${queryBarHTML}
        ${state.researchError ? `<p class="live-dossier-err" style="margin-bottom:8px;">${escapeHTML(state.researchError)}</p>` : ""}

        <div class="confrontation-block">
          <h4>${escapeHTML(tr("MEDIA STANCE & FRAMING", "ANGLE & CADRAGE MÉDIATIQUE"))}</h4>
          <p>${escapeHTML(report.mediaStanceSummary)}</p>
        </div>

        <div class="confrontation-block">
          <h4>${escapeHTML(tr("WHAT STUDIES, REPORTS & SCHOLARS SHOW", "CE QUE MONTRENT LES ÉTUDES & CHERCHEURS"))}</h4>
          <p>${escapeHTML(report.researchConsensusSummary)}</p>
        </div>

        ${report.nuancesAndOmissions?.length ? `
          <div class="confrontation-block">
            <h4>${escapeHTML(tr("KEY NUANCES & OMISSIONS", "NUANCES CLÉS & ANGLES MORTS"))}</h4>
            <ul class="nuance-list">
              ${report.nuancesAndOmissions.map((b) => `<li>${escapeHTML(b)}</li>`).join("")}
            </ul>
          </div>
        ` : ""}
      </div>

      <div class="pill-strip" style="padding:12px 0 4px;">
        ${opts.map((opt) => `
          <button class="pill-btn ${state.researchFilter === opt ? "active" : ""}" data-research-filter="${escapeHTML(opt)}">${escapeHTML(optLabels[opt] || opt)}</button>
        `).join("")}
      </div>

      <div class="study-list${animateReport ? " research-report-enter" : ""}">
        ${displayed.map((w) => `
          <article class="study-card">
            <div class="study-badges">
              <span class="study-tier-pill">${escapeHTML(TIER_BADGES[w.tier] || tr("STUDY", "ÉTUDE"))}</span>
              <span>${escapeHTML((w.discipline || "").toUpperCase())}</span>
              ${w.citationCount > 0 ? `<span class="study-cites">${escapeHTML(tr(`Cited by ${w.citationCount}`, `Cité ${w.citationCount} fois`))}</span>` : ""}
            </div>
            <h4 class="study-title">${escapeHTML(w.title)}</h4>
            <div class="study-meta">${escapeHTML(w.authors)}${w.institution ? ` · ${escapeHTML(w.institution)}` : ""}${w.year ? ` · ${w.year}` : ""}</div>
            <p class="study-finding">${escapeHTML(w.keyFinding)}</p>
            <div class="study-actions">
              <a class="study-link-btn" href="${escapeHTML(w.url)}" target="_blank" rel="noopener">
                <span>${escapeHTML(w.tier === "scholarly_book" ? tr("Book Page", "Voir l’ouvrage") : tr("Original Study", "Étude originale"))}</span>
                <span>↗</span>
              </a>
              ${w.pdfURL ? `
                <a class="study-link-btn pdf" href="${escapeHTML(w.pdfURL)}" target="_blank" rel="noopener">
                  <span>${escapeHTML(tr("Open PDF", "Ouvrir le PDF"))}</span>
                  <span>↗</span>
                </a>
              ` : ""}
            </div>
          </article>
        `).join("")}
      </div>
    `;
  }

  function renderResearchSectionOnly(story, animateReport = false) {
    const el = document.getElementById("research-section");
    if (el && story) {
      el.innerHTML = renderResearchInnerHTML(story, animateReport);
    }
  }

  function openStory(id, pushHistory = true) {
    const story = findStory(id);
    if (!story) return;
    markStoryRead(id);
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
    const progressBar = document.getElementById("detail-progress-bar");
    if (progressBar) progressBar.style.width = "0%";
    const articles = story.articles || [];
    const lead = articles[0] || null;
    const isTranslated = shouldTranslateStory(story);
    const hasTranslation = hasFrenchTranslation(story);
    const displayTitle = getStoryTitle(story);
    const displaySummary = getStorySummary(story);
    const paragraphs = getStoryResume(story);

    const vc = getStoryVision(story);
    const placedBias = vc.placedBias || story.leadSource?.bias || "center";
    const placedBucket = biasBucket(placedBias);

    const cleanKeyDifference = String(vc.keyDifference || "")
      .replace(/^(?:Positionné à [^:]+ d[’']après son propos\s*:\s*|Placed in [^:]+ based on what it states\s*:\s*)/i, "")
      .trim();

    const populatedVisionRows = [];
    const missingBuckets = [];
    const bucketDefs = [
      { label: tr("LEFT", "GAUCHE"), short: tr("Left", "gauche"), bucket: "left", text: vc.leftVision },
      { label: tr("CENTER", "CENTRE"), short: tr("Center", "centre"), bucket: "center", text: vc.centerVision },
      { label: tr("RIGHT", "DROITE"), short: tr("Right", "droite"), bucket: "right", text: vc.rightVision }
    ];
    for (const b of bucketDefs) {
      const outlets = uniqueOutletsForBucket(story, b.bucket);
      const cleanTxt = String(b.text || "").trim();
      if (cleanTxt && outlets.length > 0) {
        const color = b.bucket === "left" ? "var(--bias-left)" : (b.bucket === "right" ? "var(--bias-right)" : "var(--bias-center)");
        const outletText = `· ${outlets.slice(0, 3).join(", ")}${outlets.length > 3 ? ` +${outlets.length - 3}` : ""}`;
        populatedVisionRows.push(`
          <div class="vision-block">
            <div class="vision-accent" style="background:${color};"></div>
            <div style="flex:1;min-width:0;">
              <div class="vision-head">
                <span class="vision-label">${b.label}</span>
                ${outletText ? `<span class="vision-outlets">${escapeHTML(outletText)}</span>` : ""}
              </div>
              <p class="vision-text">${escapeHTML(cleanTxt)}</p>
            </div>
          </div>
        `);
      } else {
        missingBuckets.push(b.short);
      }
    }
    const missingBucketsNoteHTML = (missingBuckets.length > 0 && missingBuckets.length < 3)
      ? `<p class="vision-empty" style="margin:4px 0 0;font-size:12.5px;">${escapeHTML(
          tr(
            `Not yet covered by ${missingBuckets.join(" or ")}-leaning outlets in this cluster.`,
            `Non couvert pour l’instant par les rédactions classées au/à ${missingBuckets.join(" ou ")} dans ce regroupement.`
          )
        )}</p>`
      : "";

    const bd = computeStoryBiasBreakdown(story);
    const twinStory = story.crossRegionPairId
      ? state.stories.find((s) => s.crossRegionPairId === story.crossRegionPairId && s.id !== story.id)
      : null;
    const twinLinkHTML = twinStory
      ? (() => {
          const twinCount = (twinStory.articles || []).length || twinStory.biasBreakdown?.totalSources || 1;
          const twinLabel = twinStory.region === "fr"
            ? tr(`See French coverage (${twinCount} outlets) →`, `Voir la couverture française (${twinCount} sources) →`)
            : tr(`See international coverage (${twinCount} outlets) →`, `Voir la couverture internationale (${twinCount} sources) →`);
          return `<div class="twin-coverage-row"><button type="button" class="twin-coverage-btn" data-open-related-story="${escapeHTML(twinStory.id)}">${escapeHTML(twinLabel)}</button></div>`;
        })()
      : "";
    const coverageHTML = bd.totalSources >= 2
      ? `
        <div class="full-spectrum-bar">
          ${bd.leftShare > 0 ? `<span class="bg-left" style="width:${Math.max(4, Math.round(bd.leftShare * 100))}%"></span>` : ""}
          ${bd.centerShare > 0 ? `<span class="bg-center" style="width:${Math.max(4, Math.round(bd.centerShare * 100))}%"></span>` : ""}
          ${bd.rightShare > 0 ? `<span class="bg-right" style="width:${Math.max(4, Math.round(bd.rightShare * 100))}%"></span>` : ""}
        </div>
        <div class="spectrum-legend">
          <span class="legend-item"><span class="bias-dot bg-left"></span>${escapeHTML(tr("Left", "Gauche"))} ${Math.round(bd.leftShare * 100)}%</span>
          <span class="legend-item"><span class="bias-dot bg-center"></span>${escapeHTML(tr("Center", "Centre"))} ${Math.round(bd.centerShare * 100)}%</span>
          <span class="legend-item"><span class="bias-dot bg-right"></span>${escapeHTML(tr("Right", "Droite"))} ${Math.round(bd.rightShare * 100)}%</span>
        </div>
        ${bd.blindspotLabel ? `<div style="margin-top:10px;font-size:12px;color:var(--secondary);">${escapeHTML(tr("Coverage note:", "Note de couverture :"))} ${escapeHTML(localizeBlindspotLabel(bd.blindspotLabel))}</div>` : ""}
        ${twinLinkHTML}
      `
      : `
        <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap;">
          <strong style="font-size:14px;font-weight:500;">${escapeHTML(story.leadSource?.name || "")}</strong>
          <div style="display:flex;gap:6px;">
            <span class="subtle-pill"><span class="bias-dot" style="background:${biasColorVar(story.leadSource?.bias)}"></span>${escapeHTML(BIAS_LABELS[story.leadSource?.bias] || "Center")}</span>
            <span class="subtle-pill">${escapeHTML(FACTUALITY_LABELS[story.leadSource?.factuality] || "Mostly Factual")}</span>
          </div>
        </div>
        ${story.leadSource?.ownership ? `<div class="ownership-label" style="margin-top:8px;margin-bottom:0;">${escapeHTML(story.leadSource.ownership)}</div>` : ""}
        ${twinLinkHTML}
      `;

    const timelineDrawerHTML = (story.timeline && story.timeline.length >= 2)
      ? `
        <details class="editorial-drawer">
          <summary class="editorial-drawer-summary">
            <span>${escapeHTML(tr("Timeline", "Chronologie"))}</span>
            <span class="drawer-meta">${story.timeline.length} ${escapeHTML(tr("dates", "repères"))}</span>
          </summary>
          <div class="editorial-drawer-body">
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
        </details>
      `
      : "";

    const primaryItems = (story.primarySources && story.primarySources.length)
      ? story.primarySources
      : detectReferencedPrimarySources(story);

    const primaryDrawerHTML = primaryItems.length
      ? `
        <details class="editorial-drawer">
          <summary class="editorial-drawer-summary">
            <span>${escapeHTML(tr("Primary Sources & Documents", "Sources primaires & documents"))}</span>
            <span class="drawer-meta">${primaryItems.length}</span>
          </summary>
          <div class="editorial-drawer-body">
            <div class="primary-source-list">
              ${primaryItems.map((item) => `
                <a class="primary-source-row" href="${escapeHTML(item.url)}" target="_blank" rel="noopener">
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
        </details>
      `
      : "";

    const framing = story.framingComparison || buildFramingComparison(story);
    const framingDrawerHTML = (framing && framing.items && framing.items.length)
      ? `
        <details id="sec-framing" class="editorial-drawer">
          <summary class="editorial-drawer-summary">
            <span>${escapeHTML(tr("How Words Shift", "Glissement de vocabulaire"))}</span>
            <span class="drawer-meta">${framing.items.length} ${escapeHTML(tr("outlets", "médias"))}</span>
          </summary>
          <div class="editorial-drawer-body">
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
                      <span>${escapeHTML(tr("Framing words:", "Mots de cadrage :"))}</span>
                      ${it.highlightedTerms.map((term) => `
                        <span class="framing-term-pill" style="color:${biasColorVar(it.bias)};background:color-mix(in srgb, ${biasColorVar(it.bias)} 12%, transparent);">${escapeHTML(term)}</span>
                      `).join("")}
                    </div>
                  ` : ""}
                </div>
              `).join("")}
            </div>
          </div>
        </details>
      `
      : "";

    const countries = (story.countryPerspectives && story.countryPerspectives.length >= 2)
      ? story.countryPerspectives
      : buildCountryPerspectives(story);
    const countryDrawerHTML = (countries && countries.length >= 2)
      ? `
        <details class="editorial-drawer">
          <summary class="editorial-drawer-summary">
            <span>${escapeHTML(tr("International Lens", "Regard international"))}</span>
            <span class="drawer-meta">${countries.length} ${escapeHTML(tr("countries", "pays"))}</span>
          </summary>
          <div class="editorial-drawer-body">
            <div class="country-lens-list">
              ${countries.map((c) => `
                <div class="country-lens-item">
                  <div class="country-head">
                    <span>${escapeHTML(c.flag)}</span>
                    <span>${escapeHTML(tr(`${c.country} Press`, `Presse · ${c.country}`))}</span>
                    <span class="country-outlets">· ${escapeHTML(c.outlets.slice(0, 2).join(", "))}${c.outlets.length > 2 ? ` +${c.outlets.length - 2}` : ""}</span>
                  </div>
                  <p class="country-summary">${escapeHTML(c.angleSummary)}</p>
                </div>
              `).join("")}
            </div>
          </div>
        </details>
      `
      : "";

    const leadIsPaywalled = lead ? isArticlePaywalled(lead) : (story.leadSource?.access === "paywall");
    const freeSiblingArt = articles.find((a) => !isArticlePaywalled(a) && getArticleAccess(a) !== "paywall");
    const freeUrl = story.freeArticleUrl || (freeSiblingArt ? freeSiblingArt.url : null);
    const matchedFreeArt = freeUrl ? articles.find((a) => a.url === freeUrl) : freeSiblingArt;
    const freeSourceName = story.freeArticleSourceName || matchedFreeArt?.source?.name || freeSiblingArt?.source?.name || "";
    const freeBias = matchedFreeArt?.source?.bias || freeSiblingArt?.source?.bias || "center";
    const hasDistinctFreeSibling = Boolean(freeUrl && (!lead || freeUrl !== lead.url));

    const briefSource = story.briefSourceName || story.leadSource?.name || lead?.source?.name || "";
    const briefArt = articles.find((a) => a.source?.name === briefSource) || lead;
    const briefSourcePaywalled = briefArt ? isArticlePaywalled(briefArt) : leadIsPaywalled;
    let briefAttributionHTML = "";
    if (briefSource) {
      const isExcerptPaywalled = story.briefIsFullText === false && briefSourcePaywalled;
      const readMin = story.estimatedReadMinutes || Math.max(1, Math.round(paragraphs.join(" ").split(/\s+/).filter(Boolean).length / 200));
      const bylineText = tr(`By ${briefSource}`, `Par ${briefSource}`);
      const readText = tr(`${readMin} min read`, `${readMin} min de lecture`);
      const suffix = isExcerptPaywalled ? tr(" · Subscriber", " · Abonnés") : "";
      briefAttributionHTML = `
        <div class="brief-attribution${isExcerptPaywalled ? " excerpt paywalled" : ""}">
          <span>${escapeHTML(bylineText)}${escapeHTML(suffix)}</span>
          <span style="color:var(--tertiary);">${escapeHTML(readText)}</span>
        </div>
      `;
    }

    let readActionsHTML = "";
    if (leadIsPaywalled && hasDistinctFreeSibling) {
      const freeOutletLabel = freeSourceName || tr("Free Outlet", "Source gratuite");
      readActionsHTML = `
        <a class="free-article-btn" href="${escapeHTML(freeUrl)}" target="_blank" rel="noopener" data-read-bias="${escapeHTML(freeBias)}">
          <span>${escapeHTML(tr(`Read Free Full Article at ${freeOutletLabel}`, `Lire l’article complet gratuit sur ${freeOutletLabel}`))}</span>
          <span>↗</span>
        </a>
        ${lead ? `
          <a class="read-original-btn" href="${escapeHTML(lead.url)}" target="_blank" rel="noopener" data-read-bias="${escapeHTML(lead.source?.bias || "center")}">
            <span>${escapeHTML(tr(`Original at ${lead.source?.name || ""} (Subscriber)`, `Article original sur ${lead.source?.name || ""} (Abonnés)`))}</span>
            <span>↗</span>
          </a>
        ` : ""}
      `;
    } else if (lead) {
      const leadName = lead.source?.name || "";
      readActionsHTML = `
        <a class="read-original-btn" href="${escapeHTML(lead.url)}" target="_blank" rel="noopener" data-read-bias="${escapeHTML(lead.source?.bias || "center")}">
          <span>${escapeHTML(leadIsPaywalled ? tr(`Original at ${leadName} (Subscriber)`, `Article original sur ${leadName} (Abonnés)`) : tr(`Read full original at ${leadName}`, `Lire l’original complet sur ${leadName}`))}</span>
          <span>↗</span>
        </a>
      `;
    }

    const allSourcesHTML = articles.length > 1
      ? `
        <div id="sec-sources" class="section-block">
          <div class="section-header">
            <span class="section-title">${escapeHTML(tr(`ALL SOURCES (${articles.length})`, `TOUTES LES SOURCES (${articles.length})`))}</span>
          </div>
          <div>
            ${articles.map((art) => {
              const c = art.source?.country || inferCountry(art.source?.domain, art.source?.name, story.region);
              const artPaywalled = isArticlePaywalled(art);
              const artAccess = getArticleAccess(art);
              const accessLabel = artPaywalled
                ? tr("Subscriber", "Abonnés")
                : (artAccess === "metered"
                  ? tr("Metered", "Limité")
                  : tr("Free", "Accès libre"));
              const accessPillHTML = `<span class="source-access-note">· ${escapeHTML(accessLabel)}</span>`;
              return `
              <a class="source-row" href="${escapeHTML(art.url)}" target="_blank" rel="noopener" data-read-bias="${escapeHTML(art.source?.bias || "center")}">
                <div style="min-width:0;flex:1;">
                  <div class="source-row-top">
                    <span class="bias-dot" style="background:${biasColorVar(art.source?.bias)}"></span>
                    <span>${escapeHTML(countryFlag(c))}</span>
                    <span class="source-row-name">${escapeHTML(art.source?.name || "")}</span>
                    <span style="color:var(--tertiary);">·</span>
                    <span style="color:var(--secondary);">${escapeHTML(BIAS_LABELS[art.source?.bias] || "Center")}</span>
                    ${accessPillHTML}
                    <span style="margin-left:auto;color:var(--tertiary);font-size:11px;">${escapeHTML(relativeTime(art.publishedAt))}</span>
                  </div>
                  ${art.source?.ownership ? `<div class="ownership-label">${escapeHTML(art.source.ownership)}</div>` : ""}
                  <p class="source-row-title">${escapeHTML(art.title)}</p>
                </div>
                <span role="button" tabindex="0" class="outlet-info-trigger" data-outlet-info="${escapeHTML(art.source?.name || "")}" title="${escapeHTML(tr("Media ownership & transparency", "Actionnariat & transparence"))}" style="align-self:flex-start;">ⓘ</span>
              </a>
            `;
            }).join("")}
          </div>
        </div>
      `
      : "";

    let chapoItems = getStoryTldr(story).map((x) => String(x || "").trim()).filter(Boolean);
    if (!chapoItems.length && displaySummary && String(displaySummary).trim() !== String(paragraphs[0] || "").trim()) {
      chapoItems = [String(displaySummary).trim()];
    }
    const chapoBodyHTML = chapoItems.length === 1
      ? `<p class="editorial-chapo-single">${annotateGlossaryHTML(chapoItems[0])}</p>`
      : `<ol class="editorial-chapo-list">
          ${chapoItems.map((item, idx) => `
            <li>
              <span class="editorial-chapo-num" aria-hidden="true">${String(idx + 1).padStart(2, "0")}</span>
              <span class="editorial-chapo-text">${annotateGlossaryHTML(item)}</span>
            </li>
          `).join("")}
        </ol>`;
    const chapoHTML = chapoItems.length
      ? `
        <aside class="editorial-chapo" aria-label="${escapeHTML(tr("Summary", "Résumé"))}">
          <div class="editorial-chapo-header">
            <span class="editorial-chapo-kicker">${escapeHTML(tr("KEY TAKEAWAYS", "L’ESSENTIEL"))}</span>
            <span class="editorial-chapo-tag">${escapeHTML(tr("SUMMARY", "RÉSUMÉ"))}</span>
          </div>
          ${chapoBodyHTML}
        </aside>
      `
      : "";

    const translationBarHTML = hasTranslation
      ? `
        <div class="story-translation-bar">
          <span class="story-translation-status">${escapeHTML(
            isTranslated
              ? tr("Translated from English", "Traduit de l’anglais")
              : tr("Original English edition", "Version originale (EN)")
          )}</span>
          <span class="dot-sep">·</span>
          <button type="button" class="story-translation-btn" data-toggle-story-lang="${escapeHTML(story.id)}">
            ${escapeHTML(
              isTranslated
                ? tr("View original (EN)", "Voir l’original (VO)")
                : tr("Translate to French", "Traduire en français")
            )}
          </button>
        </div>
      `
      : "";

    container.innerHTML = `
      <div class="story-meta">
        ${story.isLiveSearch ? `<span class="live-badge">${escapeHTML(tr("PRESS DOSSIER", "DOSSIER PRESSE"))}</span>` : ""}
        ${story.isArchived ? `<span class="archive-badge">${escapeHTML(tr("ARCHIVE", "ARCHIVE"))}</span>` : ""}
        <span>${escapeHTML(localizeCategoryUpper(story.category))}</span>
        <span class="dot-sep">·</span>
        <span class="time">${escapeHTML(relativeTime(story.publishedAt))}</span>
        <span class="dot-sep">·</span>
        <button type="button" class="outlet-info-trigger" data-outlet-info="${escapeHTML(story.leadSource?.name || "")}">${escapeHTML(story.leadSource?.name || "")}${story.leadSource?.ownership ? ` · ${escapeHTML(story.leadSource.ownership)}` : ""} ⓘ</button>
      </div>
      <h1 class="detail-headline">${escapeHTML(displayTitle)}</h1>
      ${translationBarHTML}

      ${renderHeroImageHTML(story.imageUrl)}

      ${chapoHTML}

      <div id="sec-brief" class="brief-section">
        ${briefAttributionHTML}
        <div class="brief-paragraphs">
          ${paragraphs.slice(0, 4).map((p) => `<p>${annotateGlossaryHTML(p)}</p>`).join("")}
          ${paragraphs.length > 4 ? `
            <div id="brief-extra" hidden>
              ${paragraphs.slice(4).map((p) => `<p>${annotateGlossaryHTML(p)}</p>`).join("")}
            </div>
            <button id="brief-expand-btn" class="editorial-expand-btn" data-extra-count="${paragraphs.length - 4}">
              <span>${escapeHTML(tr(`Read full article (${paragraphs.length - 4} more paragraphs)`, `Lire tout l’article (${paragraphs.length - 4} paragraphes de plus)`))}</span>
              <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" style="transition:transform 0.25s ease;"><polyline points="6 9 12 15 18 9"></polyline></svg>
            </button>
          ` : ""}
        </div>
      </div>

      ${readActionsHTML}
      ${story.isArchived ? `
        <button type="button" id="archive-refresh-live-btn" class="read-original-btn" data-archive-refresh-title="${escapeHTML(story.title)}" style="margin-top:8px;">
          <span>${escapeHTML(tr("Refresh with a Live Brief", "Actualiser avec un dossier en direct"))}</span>
          <span>→</span>
        </button>
      ` : ""}

      <div class="hairline-divider"></div>

      <div id="sec-perspectives" class="section-block newsroom-comparison">
        <div class="section-header">
          <span class="section-title">${escapeHTML(tr("ACROSS NEWSROOMS", "D’UNE RÉDACTION À L’AUTRE"))}</span>
          <button id="detail-guide-btn" class="text-link-btn" style="color:var(--secondary);">${escapeHTML(tr("Method ⓘ", "Méthode ⓘ"))}</button>
        </div>
        <div class="newsroom-spectrum-strip">
          ${coverageHTML}
        </div>
        <div class="newsroom-body">
          ${cleanKeyDifference ? `<p class="key-difference">${escapeHTML(cleanKeyDifference)}</p>` : ""}
          <div class="vision-blocks">
            ${populatedVisionRows.join("")}
          </div>
          ${missingBucketsNoteHTML}
        </div>
      </div>

      <section id="related-2027-section">${renderStoryRelatedProposalsHTML(story)}</section>

      ${allSourcesHTML ? `<div class="hairline-divider"></div>${allSourcesHTML}` : ""}

      <div class="hairline-divider"></div>
      <div class="section-block">
        <div class="section-header">
          <span class="section-title">${escapeHTML(tr("FURTHER CONTEXT", "ANALYSE & CONTEXTE"))}</span>
        </div>
        <div class="editorial-drawers">
          ${framingDrawerHTML}
          ${countryDrawerHTML}
          ${timelineDrawerHTML}
          ${primaryDrawerHTML}
          <details class="editorial-drawer">
            <summary class="editorial-drawer-summary">
              <span>${escapeHTML(tr("Academic Literature", "Travaux de recherche"))}</span>
              <span class="drawer-meta">${escapeHTML(tr("OpenAlex · Semantic Scholar", "OpenAlex · Semantic Scholar"))}</span>
            </summary>
            <div class="editorial-drawer-body">
              <section id="research-section">${renderResearchInnerHTML(story)}</section>
            </div>
          </details>
        </div>
      </div>

      <div class="hairline-divider"></div>
      <div style="padding:8px 0 18px;">
        <button id="story-feedback-btn" type="button" class="text-link-btn" style="color:var(--secondary);font-size:12.5px;">
          ${escapeHTML(tr("Report an issue or send feedback on this story", "Signaler une erreur ou donner un avis sur cet article"))}
        </button>
      </div>
    `;

    const storyFbBtn = document.getElementById("story-feedback-btn");
    if (storyFbBtn) {
      storyFbBtn.addEventListener("click", () => {
        openFeedbackModal({ type: "story", id: story.id, title: story.title });
      });
    }

    revealLoadedHeroImages(container);
    showAnimatedLayer(overlay);
    container.scrollTop = 0;
    updateDetailBookmarkIcon();
    if (!state.politicsData) loadPolitics();
  }

  function openBrief(index = 0) {
    state.briefOpen = true;
    state.briefIndex = index;
    const overlay = document.getElementById("brief-overlay");
    renderBriefPage(0);
    showAnimatedLayer(overlay);
  }

  function closeBrief() {
    state.briefOpen = false;
    const overlay = document.getElementById("brief-overlay");
    hideAnimatedLayer(overlay, 290, renderToday);
  }

  function renderBriefPage(direction = 0) {
    const briefList = getBriefStories();
    const total = briefList.length;
    const idx = Math.max(0, Math.min(state.briefIndex, total));
    state.briefIndex = idx;

    document.getElementById("brief-edition-label").textContent = getBriefEditionTitle().toUpperCase();
    document.getElementById("brief-step-label").textContent = idx < total
      ? tr(`Story ${idx + 1} of ${total}`, `Sujet ${idx + 1} sur ${total}`)
      : tr("Edition Complete", "Édition terminée");
    const barsEl = document.getElementById("brief-progress-bars");
    if (barsEl.children.length !== total) {
      barsEl.innerHTML = briefList.map((_, i) =>
        `<span class="brief-bar ${i <= idx ? "done" : ""}"></span>`
      ).join("");
    } else {
      Array.from(barsEl.children).forEach((bar, i) => {
        bar.classList.toggle("done", i <= idx);
      });
    }

    const body = document.getElementById("brief-body");
    const prevBtn = document.getElementById("brief-prev");
    const nextBtn = document.getElementById("brief-next");
    prevBtn.style.visibility = idx > 0 ? "visible" : "hidden";

    const dirClass = direction > 0
      ? "brief-slide-next"
      : (direction < 0 ? "brief-slide-prev" : "brief-slide-fade");

    if (idx >= total) {
      nextBtn.style.display = "none";
      body.innerHTML = `
        <div class="brief-page-content ${dirClass}">
          <div class="empty-state" style="padding:80px 24px;">
            <div style="font-size:36px;margin-bottom:12px;">✓</div>
            <h3 style="font-size:24px;font-weight:600;margin-bottom:10px;">${escapeHTML(tr("You’re all caught up", "Vous êtes à jour"))}</h3>
            <p style="margin-bottom:24px;">${escapeHTML(tr(
              `You’ve read today’s ${total} essential stories—with full context across perspectives.`,
              `Vous avez lu les ${total} sujets essentiels du jour avec le contexte complet.`
            ))}</p>
            <div style="display:flex;flex-direction:column;align-items:center;gap:12px;">
              <button id="brief-done-cta" class="pill-cta">${escapeHTML(tr("Back to Today", "Retour à la une"))}</button>
              <button id="brief-feedback-cta" type="button" class="text-link-btn" style="font-size:12.5px;color:var(--secondary);">${escapeHTML(tr("Send feedback on today’s brief", "Donner votre avis sur ce brief"))}</button>
            </div>
          </div>
        </div>
      `;
      body.scrollTop = 0;
      return;
    }

    const story = briefList[idx];
    markBriefRead(story.id);
    markStoryRead(story.id);
    nextBtn.style.display = "inline-block";
    nextBtn.textContent = idx === total - 1 ? tr("Finish Brief ✓", "Terminer ✓") : tr("Next Story ›", "Suivant ›");

    const paragraphs = getStoryResume(story);
    const vc = getStoryVision(story);
    const placedBias = vc?.placedBias || story.leadSource?.bias || "center";
    const bd = computeStoryBiasBreakdown(story);

    body.innerHTML = `
      <div class="brief-page-content ${dirClass}">
        <div class="story-meta">
          <span>${escapeHTML(localizeCategoryUpper(story.category))}</span>
          <span class="dot-sep">·</span>
          <span class="time">${escapeHTML(relativeTime(story.publishedAt))}</span>
        </div>
        <h1 class="detail-headline">${escapeHTML(getStoryTitle(story))}</h1>
        <div style="display:flex;align-items:center;gap:8px;flex-wrap:wrap;margin:-8px 0 14px;">
          <strong style="font-size:12.5px;color:var(--secondary);">${escapeHTML(story.leadSource?.name || "")}</strong>
          ${story.leadSource?.ownership ? `<span class="ownership-label" style="margin:0;">${escapeHTML(story.leadSource.ownership)}</span>` : ""}
        </div>
        ${renderHeroImageHTML(story.imageUrl)}
        <div class="brief-paragraphs">
          ${paragraphs.map((p) => `<p>${escapeHTML(p)}</p>`).join("")}
        </div>
        <div class="brief-analysis-strip">
          <div style="display:flex;align-items:center;gap:8px;">
            <span class="subtle-pill"><span class="bias-dot" style="background:${biasColorVar(placedBias)}"></span>${escapeHTML(BIAS_LABELS[placedBias] || "Center")}</span>
            <button type="button" class="brief-guide-btn" data-brief-guide="${escapeHTML(story.id)}" aria-label="Classification details">i</button>
            ${bd.totalSources >= 2 ? `<span style="font-size:12px;color:var(--tertiary);">${bd.totalSources} sources</span>` : ""}
          </div>
          <button class="text-link-btn" style="color:var(--ink);font-weight:600;font-size:13px;" data-open-full-from-brief="${escapeHTML(story.id)}">${escapeHTML(tr("Full Analysis →", "Analyse complète →"))}</button>
        </div>
      </div>
    `;
    revealLoadedHeroImages(body);
    body.scrollTop = 0;
  }

  function closeStory(fromPopstate = false) {
    const overlay = document.getElementById("story-detail");
    hideAnimatedLayer(overlay, 290, renderAll);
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
    if (tab === "politics") {
      renderPolitics();
      if (!state.politicsData) loadPolitics();
    }
    if (tab === "saved") renderSaved();
    if (tab === "search") {
      renderSearch();
      if (!state.archiveStories) loadArchive();
    }
  }

  function renderAll() {
    renderToday();
    if (state.activeTab === "politics") renderPolitics();
    if (state.activeTab === "saved") renderSaved();
    if (state.activeTab === "search") renderSearch();
    document.getElementById("status-count").textContent = String(state.stories.length);
    document.getElementById("status-updated").textContent = state.generatedAt ? relativeTime(state.generatedAt) : "—";
  }

  // ==================== ARCHIVE, NEWS <-> 2027 BRIDGE, OUTLET SHEET & BLIND-TEST ====================

  let archiveLoadingPromise = null;
  async function loadArchive() {
    if (state.archiveStories || archiveLoadingPromise) return archiveLoadingPromise;
    archiveLoadingPromise = (async () => {
      try {
        const res = await fetch(`./archive.json?t=${Date.now()}`);
        if (!res.ok) return;
        const data = await res.json();
        if (Array.isArray(data)) {
          state.archiveStories = data;
          if (state.activeTab === "search") renderSearch();
        }
      } catch {} finally {
        archiveLoadingPromise = null;
      }
    })();
    return archiveLoadingPromise;
  }

  const BRIDGE_STOPWORDS = new Set([
    "avec", "dans", "pour", "plus", "sous", "vers", "sans", "entre", "cette", "leur", "leurs",
    "tout", "tous", "toute", "toutes", "apres", "avant", "contre", "etre", "avoir", "faire",
    "comme", "mais", "donc", "alors", "aussi", "meme", "france", "francais", "francaise",
    "pays", "etat", "gouvernement", "projet", "mesure", "mesures", "programme", "candidat", "parti",
    "place", "mettre", "mise", "points", "point", "maitrise", "maitriser", "premier", "premiere",
    "nouvelle", "nouveau", "nouveaux", "grand", "grande", "grands", "partout", "former",
    "publique", "public", "publics", "publiques", "nationale", "national", "conseil",
    "pouvoir", "achat", "societe", "environ", "actuellement", "trois", "rendre", "adopter",
    "secteur", "secteurs", "prive", "accord", "ministre", "notre", "moyens", "aucune",
    "choisi", "porter", "passant", "facilitant", "davantage", "confiance", "global", "zones",
    "enquete", "controle", "identite", "interdiction", "interdire", "suspendu", "administration",
    "ouverte", "politique", "republique", "presidentielle", "campagne", "sondage", "sondages",
    "meeting", "militants", "annee", "annees", "depuis", "selon", "autres", "autre",
    "with", "from", "that", "this", "have", "will", "into", "over", "after", "before", "about",
    "their", "they", "them", "been", "more", "most", "some", "what", "when", "where", "which",
    "french", "government", "policy", "minister", "president", "year", "years", "new"
  ]);

  const NON_POLICY_STORY_RE = /\b(ligue [12]|champions league|premier league|bundesliga|serie a|liga|top 14|roland-garros|tour de france|grand prix|formule 1|nba|nfl|nhl|mlb|mercato|stade rennais|psg|olympique|fc [a-z]+|championnat|coupe de france|coupe d'europe|victoire .{0,30} face a|defaite .{0,30} face a|match nul|buteur|entraineur|ballon d'or|drummer|guitarist|singer|actor|actress|acteur|actrice|chanteur|chanteuse|rappeur|box-office|festival de cannes|bande-annonce|sur france [2345]|serie documentaire|dies at \d+|dead at \d+|decede a (?:l'age de )?\d+|meurt a \d+|mort de l'acteur|mort du chanteur|disparition de [a-z]+ [a-z]+|evasion .{0,35} prison de|embarque clandestinement)\b/;
  const POLICY_BILL_EXCEPTION_RE = /\b(projet de loi|proposition de loi|assemblee nationale|ministre des sports)\b/;
  const FR_EU_SCOPE_RE = /\b(france|francais|francaise|paris|gouvernement|assemblee nationale|senat|matignon|elysee|macron|attal|le pen|bardella|melenchon|glucksmann|retailleau|philippe|lisnard|ruffin|tondelier|roussel|zemmour|bertrand|villepin|cazeneuve|union europeenne|europeen|europeenne|bruxelles|commission europeenne|zone euro|bce|schengen|49\.3|mayotte)\b/;
  const PARTY_LEADER_STRIP_RE = /dans le programme de [^,]+,|nouvelle energie|place publique|lutte ouvriere|france insoumise|rassemblement national|debout la france|nous france|la convention|france humaniste|les ecologistes|renaissance|horizons|reconquete|gabriel attal|david lisnard|marine le pen|jordan bardella|jean-luc melenchon|raphael glucksmann|xavier bertrand|edouard philippe|bruno retailleau|laurent wauquiez|marine tondelier|fabien roussel|nathalie arthaud|eric zemmour|nicolas dupont-aignan|francois ruffin|dominique de villepin|bernard cazeneuve/g;

  const POLICY_TOPIC_RULES = [
    { id: "budget_fiscalite", allowGlobal: false, themes: new Set(["Économie"]), regex: /\b(budget|plf|plfss|deficit public|dette publique|impots?|fiscalite|isf|ifi|csg|tva|flat tax|cotisations|finances publiques)\b/g },
    { id: "art_49_3_parlement", allowGlobal: false, themes: new Set(["Institutions & société"]), regex: /\b(49\.3|article 49|motion de censure|votes? forces?)\b/g },
    { id: "retraites", allowGlobal: false, themes: new Set(["Santé & social", "Économie"]), regex: /\b(retraites?|64 ans|62 ans|60 ans|annuites|pensions? de retraite)\b/g },
    { id: "pouvoir_achat_salaires", allowGlobal: false, themes: new Set(["Économie", "Santé & social"]), regex: /\b(smic|pouvoir d'achat|hausse des salaires|indexation des salaires|prix des carburants|blocage des prix)\b/g },
    { id: "emploi_travail", allowGlobal: false, themes: new Set(["Économie", "Santé & social"]), regex: /\b(assurance[- ]chomage|chomage|rsa|licenciements?|code du travail|35 heures|32 heures|semaine de 4 jours)\b/g },
    { id: "immigration_asile", allowGlobal: false, themes: new Set(["Immigration"]), regex: /\b(immigration|immigres?|politique migratoire|oqtf|droit d'asile|demandeurs? d'asile|titres? de sejour|regularisation|droit du sol|regroupement familial)\b/g },
    { id: "securite_penal", allowGlobal: false, themes: new Set(["Sécurité"]), regex: /\b(police municipale|police de proximite|narcotrafic|trafic de drogue|delinquance|insecurite|majorite penale|surpopulation carcerale|places de prison|comparution immediate|recidive|peines? planchers?)\b/g },
    { id: "education_jeunesse", allowGlobal: false, themes: new Set(["Éducation"]), regex: /\b(education nationale|enseignants?|professeurs?|lycees?|colleges?|universites?|parcoursup|programmes? scolaires|uniforme a l'ecole|harcelement scolaire)\b/g },
    { id: "sante_social", allowGlobal: false, themes: new Set(["Santé & social"]), regex: /\b(hopital public|hopitaux|urgences hospitalieres|deserts? medicaux|soignants?|securite sociale|assurance maladie|sante publique|fertilite|natalite|fin de vie|aide active a mourir)\b/g },
    { id: "logement", allowGlobal: false, themes: new Set(["Santé & social", "Économie"]), regex: /\b(logement social|crise du logement|encadrement des loyers|hlm|dpe|renovation thermique)\b/g },
    { id: "energie_nucleaire", allowGlobal: false, themes: new Set(["Écologie", "Économie"]), regex: /\b(nucleaire|epr|edf|energies? renouvelables?|eolien|solaire|prix de l'electricite|transition energetique)\b/g },
    { id: "ecologie_agri", allowGlobal: false, themes: new Set(["Écologie", "Économie", "Europe"]), regex: /\b(rechauffement climatique|changement climatique|climate change|emissions? de carbone|gaz a effet de serre|pesticides|pfas|polluants eternels|zfe|agriculteurs?|agriculture)\b/g },
    { id: "institutions_democratie", allowGlobal: false, themes: new Set(["Institutions & société"]), regex: /\b(referendum|ric|proportionnelle|6e republique|sixieme republique|decentralisation)\b/g },
    { id: "ia_numerique", allowGlobal: false, themes: new Set(["Économie", "Institutions & société", "Europe"]), regex: /\b(intelligence artificielle|regulation numerique|cybersecurite|souverainete numerique)\b/g },
    { id: "ukraine_defense", allowGlobal: true, themes: new Set(["Europe", "Institutions & société"]), regex: /\b(ukraine|zelensky|zelenskyy|guerre en ukraine|missile russe|otan|nato|defense europeenne|rearmement militaire|armee europeenne)\b/g },
    { id: "proche_orient", allowGlobal: true, themes: new Set(["Europe", "Institutions & société"]), regex: /\b(gaza|cisjordanie|palestine|netanyahou|netanyahu|tirs israeliens|relations avec israel|diplomatie israelienne|etat palestinien)\b/g },
    { id: "commerce_ue", allowGlobal: true, themes: new Set(["Europe", "Économie"]), regex: /\b(mercosur|droits de douane|customs tariffs|protectionnisme|accord de libre[- ]echange|elargissement de l'union|traites europeens)\b/g }
  ];

  function foldForBridge(text) {
    return String(text || "")
      .normalize("NFD")
      .replace(/[\u0300-\u036f]/g, "")
      .toLowerCase()
      .replace(/\s+/g, " ")
      .trim();
  }

  function canonicalBridgeAnchor(term, topicId) {
    if (topicId === "ukraine_defense") {
      if (term === "zelensky" || term === "zelenskyy" || term === "guerre en ukraine") return "ukraine";
      if (term === "nato") return "otan";
    }
    if (topicId === "proche_orient") {
      if (term === "netanyahu") return "netanyahou";
      if (term === "tirs israeliens" || term === "relations avec israel" || term === "diplomatie israelienne") return "israel_palestine";
      if (term === "gaza" || term === "cisjordanie" || term === "palestine" || term === "etat palestinien") return "israel_palestine";
    }
    if (topicId === "commerce_ue") {
      if (term === "customs tariffs") return "droits de douane";
    }
    return term;
  }

  function tokenizeForBridge(text) {
    const cleaned = foldForBridge(text).replace(PARTY_LEADER_STRIP_RE, " ").replace(/[^a-z0-9\s.]/g, " ");
    const out = new Set();
    for (const raw of cleaned.split(/\s+/)) {
      const w = raw.replace(/^\.+|\.+$/g, "");
      if (w.length >= 5 && !BRIDGE_STOPWORDS.has(w)) {
        out.add(w);
      }
    }
    return out;
  }

  function extractStoryBridgeProfile(story) {
    if (!story) return null;
    const core = foldForBridge(`${story.title || ""} ${story.summary || ""}`);
    if (!core) return null;
    if (story.category === "sports" || (NON_POLICY_STORY_RE.test(core) && !POLICY_BILL_EXCEPTION_RE.test(core))) {
      return null;
    }
    const hasFrEuScope =
      (story.region === "fr" && ["france", "business", "tech", "science"].includes(story.category)) ||
      FR_EU_SCOPE_RE.test(core);

    const matchedTopics = new Map();
    for (const rule of POLICY_TOPIC_RULES) {
      if (!hasFrEuScope && !rule.allowGlobal) continue;
      if (rule.id === "commerce_ue" && !hasFrEuScope && !/\b(mercosur|europe|eu|union europeenne|france)\b/.test(core)) {
        continue;
      }
      const hits = core.match(rule.regex);
      if (hits && hits.length) {
        matchedTopics.set(
          rule.id,
          new Set(hits.map((h) => canonicalBridgeAnchor(h, rule.id)))
        );
      }
    }
    if (!matchedTopics.size) return null;
    return {
      core,
      tokens: tokenizeForBridge(core),
      matchedTopics
    };
  }

  function scoreStoryProposalMatch(profile, proposal) {
    if (!profile || !proposal) return 0;
    const theme = proposal.theme || "";
    const pTitle = foldForBridge(proposal.title || "").replace(PARTY_LEADER_STRIP_RE, " ");
    const pSummary = foldForBridge(proposal.summary || "").replace(PARTY_LEADER_STRIP_RE, " ");
    const pCore = `${pTitle} ${pSummary}`.trim();

    let bestAnchorBonus = 0;
    let anchorInTitle = false;

    for (const rule of POLICY_TOPIC_RULES) {
      const storyAnchors = profile.matchedTopics.get(rule.id);
      if (!storyAnchors || !rule.themes.has(theme)) continue;

      const titleHits = (pTitle.match(rule.regex) || []).map((h) => canonicalBridgeAnchor(h, rule.id));
      const allHits = (pCore.match(rule.regex) || []).map((h) => canonicalBridgeAnchor(h, rule.id));
      const sharedAll = allHits.filter((h) => storyAnchors.has(h));
      const sharedTitle = titleHits.filter((h) => storyAnchors.has(h));

      if (sharedTitle.length > 0 || (rule.id !== "proche_orient" && titleHits.length > 0)) {
        anchorInTitle = true;
        bestAnchorBonus = Math.max(bestAnchorBonus, sharedTitle.length > 0 ? 5 : 4);
      } else if (sharedAll.length > 0) {
        bestAnchorBonus = Math.max(bestAnchorBonus, 3);
      }
    }

    if (bestAnchorBonus === 0) return 0;

    const pTokens = tokenizeForBridge(pCore);
    let sharedTokCount = 0;
    for (const tok of profile.tokens) {
      if (pTokens.has(tok)) sharedTokCount += 1;
    }

    if (!anchorInTitle && sharedTokCount < 2) return 0;
    const totalScore = bestAnchorBonus + sharedTokCount;
    return totalScore >= 6 ? totalScore : 0;
  }

  function findRelatedProposalsForStory(story, limit = 4) {
    const parties = state.politicsData?.parties || [];
    if (!story || !parties.length) return [];
    const profile = extractStoryBridgeProfile(story);
    if (!profile) return [];

    const scored = [];
    for (const party of parties) {
      for (const pr of party.proposals || []) {
        const score = scoreStoryProposalMatch(profile, pr);
        if (score >= 6) {
          scored.push({ party, proposal: pr, score });
        }
      }
    }
    scored.sort((a, b) => b.score - a.score);

    const picked = [];
    const seenParties = new Set();
    for (const item of scored) {
      if (seenParties.has(item.party.id)) continue;
      seenParties.add(item.party.id);
      picked.push(item);
      if (picked.length >= limit) break;
    }
    return picked;
  }

  function renderStoryRelatedProposalsHTML(story) {
    const matches = findRelatedProposalsForStory(story, 4);
    if (!matches.length) return "";
    return `
      <div class="hairline-divider"></div>
      <div class="section-block">
        <div class="section-header">
          <span class="section-title">${escapeHTML(tr("WHAT 2027 CANDIDATES PROPOSE", "CE QUE PROPOSENT LES CANDIDATS 2027"))}</span>
          <span style="font-size:11.5px;color:var(--tertiary);">${matches.length} ${escapeHTML(tr("programs", "programmes"))}</span>
        </div>
        <div class="crosslink-card-list">
          ${matches.map(({ party, proposal }) => `
            <button type="button" class="crosslink-card" data-open-proposal-party="${escapeHTML(party.id)}" data-open-proposal-id="${escapeHTML(proposal.id)}">
              <div class="crosslink-card-top">
                <span class="crosslink-party-badge">
                  <span class="bias-dot" style="background:${hemicyclePartyColor(party)};width:6px;height:6px;"></span>
                  <span>${escapeHTML(party.shortName || party.name)} · ${escapeHTML(party.leader || "")}</span>
                </span>
                <span>${escapeHTML(proposal.theme || "")} →</span>
              </div>
              <div class="crosslink-title">${escapeHTML(proposal.title || "")}</div>
              <div class="crosslink-sub">${escapeHTML(proposal.summary || "")}</div>
            </button>
          `).join("")}
        </div>
      </div>
    `;
  }

  function findRelatedStoriesForProposal(proposal, limit = 3) {
    if (!proposal || !Array.isArray(state.stories) || !state.stories.length) return [];
    const scored = [];
    for (const s of state.stories) {
      const profile = extractStoryBridgeProfile(s);
      if (!profile) continue;
      const score = scoreStoryProposalMatch(profile, proposal);
      if (score >= 6) {
        scored.push({ story: s, score });
      }
    }
    scored.sort((a, b) => b.score - a.score);
    return scored.slice(0, limit).map((x) => x.story);
  }

  function renderProposalRelatedStoriesHTML(proposal) {
    const stories = findRelatedStoriesForProposal(proposal, 3);
    if (!stories.length) return "";
    return `
      <div class="hairline-divider" style="margin:20px 0;"></div>
      <section class="detail-section" style="margin-top:0;">
        <h2 class="section-kicker" style="margin-bottom:10px;">${escapeHTML(tr("IN THE NEWS RIGHT NOW", "DANS L’ACTUALITÉ EN CE MOMENT"))}</h2>
        <div class="crosslink-card-list">
          ${stories.map((s) => `
            <button type="button" class="crosslink-card" data-open-related-story="${escapeHTML(s.id)}">
              <div class="crosslink-card-top">
                <span class="crosslink-party-badge">${escapeHTML(s.leadSource?.name || "Sift")}</span>
                <span>${escapeHTML(relativeTime(s.publishedAt))} · ${(s.biasBreakdown?.totalSources || 1)} sources →</span>
              </div>
              <div class="crosslink-title">${escapeHTML(s.title || "")}</div>
            </button>
          `).join("")}
        </div>
      </section>
    `;
  }

  function openOutletModal(outletName) {
    if (!outletName) return;
    const dirEntry = lookupOutletInDirectory(outletName, "") || {};
    let sampleSource = null;
    const outletStories = [];
    for (const s of state.stories) {
      const matchArt = (s.articles || []).find((a) => (a.source?.name || "").toLowerCase() === outletName.toLowerCase());
      if (matchArt) {
        if (!sampleSource) sampleSource = matchArt.source;
        outletStories.push(s);
      } else if ((s.leadSource?.name || "").toLowerCase() === outletName.toLowerCase()) {
        if (!sampleSource) sampleSource = s.leadSource;
        outletStories.push(s);
      }
    }
    const merged = Object.assign({}, dirEntry, sampleSource || {});
    const ownership = merged.ownership || dirEntry.ownership || tr("Independent / Unlisted", "Indépendant / Non renseigné");
    const bias = merged.bias || "center";
    const factuality = FACTUALITY_LABELS[merged.factuality] || "High Factuality";
    const access = (merged.access || "free").toUpperCase();
    const country = merged.country || "Global";

    const sameOwnerStories = ownership && !/independent|indépendant|non-profit/i.test(ownership)
      ? state.stories.filter((s) =>
          !outletStories.includes(s) &&
          (s.articles || []).some((a) => (a.source?.ownership || "").toLowerCase() === ownership.toLowerCase())
        ).slice(0, 4)
      : [];

    const titleEl = document.getElementById("outlet-modal-title");
    if (titleEl) titleEl.textContent = `${countryFlag(country)} ${merged.name || outletName}`;

    const accessMapFr = { FREE: "Accès libre", METERED: "Limité", PAYWALL: "Abonnés" };
    const accessLabel = state.language === "fr" ? (accessMapFr[access] || access) : access;
    const biasLabel = state.language === "fr"
      ? ({ left: "Gauche", lean_left: "Centre gauche", center: "Centre", lean_right: "Centre droit", right: "Droite" }[bias] || "Centre")
      : (BIAS_LABELS[bias] || "Center");

    const bodyEl = document.getElementById("outlet-modal-body");
    if (bodyEl) {
      bodyEl.innerHTML = `
        <div class="outlet-ownership-block">
          <div class="meta-label tracked" style="color:var(--tertiary);margin-bottom:4px;">${escapeHTML(tr("OWNERSHIP & SHAREHOLDERS", "ACTIONNARIAT & PROPRIÉTAIRE"))}</div>
          <div style="font-family:var(--serif);font-size:20px;font-weight:700;line-height:1.22;color:var(--ink);">${escapeHTML(ownership)}</div>
          ${merged.domain ? `<div style="font-size:12px;color:var(--secondary);margin-top:4px;">${escapeHTML(merged.domain)}</div>` : ""}
        </div>
        <div class="outlet-meta-grid">
          <div class="outlet-meta-box">
            <div class="outlet-meta-label">${escapeHTML(tr("Editorial Stand", "Positionnement"))}</div>
            <div class="outlet-meta-val"><span class="bias-dot" style="background:${biasColorVar(bias)};margin-right:6px;"></span>${escapeHTML(biasLabel)}</div>
          </div>
          <div class="outlet-meta-box">
            <div class="outlet-meta-label">${escapeHTML(tr("Factuality", "Fiabilité factuelle"))}</div>
            <div class="outlet-meta-val">${escapeHTML(factuality)}</div>
          </div>
          <div class="outlet-meta-box">
            <div class="outlet-meta-label">${escapeHTML(tr("Access Model", "Accès"))}</div>
            <div class="outlet-meta-val">${escapeHTML(accessLabel)}</div>
          </div>
          <div class="outlet-meta-box">
            <div class="outlet-meta-label">${escapeHTML(tr("Country", "Pays"))}</div>
            <div class="outlet-meta-val">${escapeHTML(countryFlag(country))} ${escapeHTML(country)}</div>
          </div>
        </div>
        ${outletStories.length ? `
          <div class="sheet-group-label">${escapeHTML(tr(`COVERED BY ${(merged.name || outletName).toUpperCase()} TODAY (${outletStories.length})`, `COUVERT PAR ${(merged.name || outletName).toUpperCase()} AUJOURD’HUI (${outletStories.length})`))}</div>
          <div class="crosslink-card-list" style="margin-bottom:14px;">
            ${outletStories.slice(0, 5).map((s) => `
              <button type="button" class="crosslink-card" data-open-related-story="${escapeHTML(s.id)}">
                <div class="crosslink-title">${escapeHTML(s.title)}</div>
                <div class="crosslink-card-top"><span>${escapeHTML(relativeTime(s.publishedAt))}</span><span>${s.biasBreakdown?.totalSources || 1} sources →</span></div>
              </button>
            `).join("")}
          </div>
        ` : ""}
        ${sameOwnerStories.length ? `
          <div class="sheet-group-label">${escapeHTML(tr(`OTHER STORIES FROM ${ownership.toUpperCase()}`, `AUTRES SUJETS DU GROUPE ${ownership.toUpperCase()}`))}</div>
          <div class="crosslink-card-list">
            ${sameOwnerStories.map((s) => `
              <button type="button" class="crosslink-card" data-open-related-story="${escapeHTML(s.id)}">
                <div class="crosslink-title">${escapeHTML(s.title)}</div>
                <div class="crosslink-card-top"><span>${escapeHTML(s.leadSource?.name || "")}</span><span>→</span></div>
              </button>
            `).join("")}
          </div>
        ` : ""}
      `;
    }
    openModal("outlet-modal");
  }

  const quizState = {
    questions: [],
    index: 0,
    answers: []
  };

  function anonymizeQuizText(text, party) {
    let out = String(text || "");
    const terms = [party.shortName, party.name, party.leader]
      .filter((x) => x && String(x).trim().length >= 3);
    for (const term of terms) {
      const escaped = String(term).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
      out = out.replace(new RegExp(escaped, "gi"), tr("the candidate", "le candidat"));
    }
    return out;
  }

  function initBlindQuiz(parties) {
    if (!Array.isArray(parties) || !parties.length) return;
    const pool = [];
    for (const party of parties) {
      for (const pr of party.proposals || []) {
        if (pr.title && pr.summary && pr.summary.length >= 50) {
          pool.push({ party, proposal: pr });
        }
      }
    }
    for (let i = pool.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      [pool[i], pool[j]] = [pool[j], pool[i]];
    }
    const picked = [];
    const partyCounts = {};
    const themeCounts = {};
    for (const item of pool) {
      const pCount = partyCounts[item.party.id] || 0;
      const tCount = themeCounts[item.proposal.theme] || 0;
      if (pCount >= 1 || tCount >= 2) continue;
      partyCounts[item.party.id] = pCount + 1;
      themeCounts[item.proposal.theme] = tCount + 1;
      picked.push(item);
      if (picked.length >= 10) break;
    }
    if (picked.length < 10) {
      for (const item of pool) {
        if (!picked.includes(item)) picked.push(item);
        if (picked.length >= 10) break;
      }
    }
    quizState.questions = picked;
    quizState.index = 0;
    quizState.answers = [];
  }

  function renderBlindQuizHTML(parties) {
    if (!quizState.questions.length) {
      initBlindQuiz(parties);
    }
    const total = quizState.questions.length;
    if (!total) return "";

    if (quizState.index >= total) {
      const partyScores = {};
      for (const p of parties) {
        partyScores[p.id] = { party: p, points: 0, maxPoints: 0 };
      }
      quizState.questions.forEach((q, idx) => {
        const vote = quizState.answers[idx] || 0;
        const qPos = hemicyclePosition(q.party);
        for (const p of parties) {
          const pPos = hemicyclePosition(p);
          const dist = Math.abs(pPos - qPos);
          const weight = p.id === q.party.id ? 1.0 : Math.max(0, 1 - dist / 95);
          if (weight > 0.15 && vote !== 0) {
            partyScores[p.id].maxPoints += weight;
            if (vote > 0) partyScores[p.id].points += weight;
            else partyScores[p.id].points -= weight * 0.5;
          }
        }
      });

      const ranked = Object.values(partyScores)
        .map((entry) => {
          const pct = entry.maxPoints > 0
            ? Math.max(0, Math.min(100, Math.round(((entry.points + entry.maxPoints * 0.5) / (entry.maxPoints * 1.5)) * 100)))
            : 50;
          return { party: entry.party, pct };
        })
        .sort((a, b) => b.pct - a.pct);

      const topMatch = ranked[0];
      quizState.lastTopMatch = topMatch;
      quizState.lastTopThree = ranked.slice(0, 3);

      return `
        <div class="quiz-shell">
          <div class="quiz-card">
            <span class="quiz-blind-badge">${escapeHTML(tr("BLIND-TEST COMPLETE", "RÉSULTAT DU BLIND-TEST 2027"))}</span>
            <h2 class="quiz-question-title">${escapeHTML(tr("Your closest policy match:", "Votre affinité sur les mesures à l’aveugle :"))} ${escapeHTML(topMatch.party.leader || topMatch.party.name)} (${topMatch.pct}%)</h2>
            <p class="quiz-question-summary">${escapeHTML(tr(
              "Ranked strictly from your blind votes on 10 concrete 2027 proposals, without party labels.",
              "Calculé uniquement à partir de vos votes à l’aveugle sur 10 mesures concrètes, sans étiquette partisane."
            ))}</p>

            <div style="margin:14px 0 18px;">
              ${ranked.slice(0, 5).map(({ party, pct }) => `
                <div class="quiz-match-row">
                  <div style="display:flex;justify-content:space-between;font-size:13px;font-weight:600;">
                    <span><span class="bias-dot" style="background:${hemicyclePartyColor(party)};margin-right:6px;"></span>${escapeHTML(party.leader || party.name)} (${escapeHTML(party.shortName)})</span>
                    <span>${pct}%</span>
                  </div>
                  <div class="quiz-match-bar">
                    <div class="quiz-match-fill" style="width:${pct}%;background:${hemicyclePartyColor(party)};"></div>
                  </div>
                </div>
              `).join("")}
            </div>

            <div style="display:flex;gap:10px;flex-wrap:wrap;margin-bottom:18px;">
              <button id="quiz-share-btn" type="button" class="pill-cta">${escapeHTML(tr("Share Result Card (PNG)", "Partager ma carte résultat"))}</button>
              <button id="quiz-restart-btn" type="button" class="diet-nudge-cta">${escapeHTML(tr("New 10-question Blind-Test", "Refaire avec 10 autres mesures"))}</button>
            </div>

            <div class="meta-label tracked" style="color:var(--tertiary);margin-bottom:8px;">${escapeHTML(tr("REVEAL: WHO PROPOSED EACH MEASURE", "RÉVÉLATION DES 10 MESURES VOTÉES"))}</div>
            <div class="crosslink-card-list">
              ${quizState.questions.map((q, idx) => {
                const v = quizState.answers[idx];
                const vLabel = v > 0 ? tr("Voted For", "Voté Pour") : (v < 0 ? tr("Voted Against", "Voté Contre") : tr("Neutral", "Neutre"));
                return `
                  <button type="button" class="crosslink-card" data-open-proposal-party="${escapeHTML(q.party.id)}" data-open-proposal-id="${escapeHTML(q.proposal.id)}">
                    <div class="crosslink-card-top">
                      <span class="crosslink-party-badge">
                        <span class="bias-dot" style="background:${hemicyclePartyColor(q.party)};width:6px;height:6px;"></span>
                        <span>${escapeHTML(q.party.shortName)} · ${escapeHTML(q.party.leader || "")}</span>
                      </span>
                      <span>${escapeHTML(vLabel)} →</span>
                    </div>
                    <div class="crosslink-title">${escapeHTML(q.proposal.title)}</div>
                  </button>
                `;
              }).join("")}
            </div>
          </div>
        </div>
      `;
    }

    const current = quizState.questions[quizState.index];
    const cleanTitle = anonymizeQuizText(current.proposal.title, current.party);
    const cleanSummary = anonymizeQuizText(current.proposal.summary, current.party);
    const verdict = current.proposal.academicAnalysis?.normativeVerdict || "";
    const studyCount = (current.proposal.sources || []).filter((s) => s.kind === "study").length;
    const progressPct = Math.round(((quizState.index) / total) * 100);

    return `
      <div class="quiz-shell">
        <div class="quiz-card">
          <div style="display:flex;justify-content:space-between;align-items:center;">
            <span class="quiz-blind-badge">${escapeHTML(tr("PARTY HIDDEN", "CANDIDAT MASQUÉ"))} · ${escapeHTML(current.proposal.theme || "")}</span>
            <span style="font-size:12px;font-weight:600;color:var(--secondary);">${quizState.index + 1} / ${total}</span>
          </div>
          <div class="quiz-progress-track"><div class="quiz-progress-fill" style="width:${progressPct}%;"></div></div>

          <h2 class="quiz-question-title">${escapeHTML(cleanTitle)}</h2>
          <p class="quiz-question-summary">${escapeHTML(cleanSummary)}</p>

          ${(verdict || studyCount > 0) ? `
            <div class="quiz-verdict-note">
              <strong>${escapeHTML(tr("Academic context:", "Repère académique :"))}</strong>
              ${verdict ? `${escapeHTML(verdict)}` : ""}
              ${studyCount > 0 ? ` (${studyCount} ${escapeHTML(tr("linked studies", "études liées"))})` : ""}
            </div>
          ` : ""}

          <div class="quiz-vote-row">
            <button type="button" class="quiz-vote-btn disagree" data-quiz-vote="-1">${escapeHTML(tr("Against", "Contre"))}</button>
            <button type="button" class="quiz-vote-btn neutral" data-quiz-vote="0">${escapeHTML(tr("Neutral", "Neutre"))}</button>
            <button type="button" class="quiz-vote-btn agree" data-quiz-vote="1">${escapeHTML(tr("For", "Pour"))}</button>
          </div>
        </div>
      </div>
    `;
  }

  // ==================== POLITICS (FRANCE) ====================

  let politicsLoadingPromise = null;
  async function loadPolitics() {
    if (politicsLoadingPromise) return politicsLoadingPromise;
    politicsLoadingPromise = (async () => {
      try {
        const res = await fetch(`./politics_fr.json?t=${Date.now()}`);
        if (!res.ok) return;
        const data = await res.json();
        if (data && Array.isArray(data.parties)) {
          state.politicsData = data;
          saveJSON(STORAGE_KEYS.politicsFr, data);
          if (state.activeTab === "politics") renderPolitics();
          if (state.activeProposal) {
            renderProposalDetail(state.activeProposal.partyId, state.activeProposal.proposalId);
          }
          if (state.activeStoryId) {
            const relSec = document.getElementById("related-2027-section");
            const st = findStory(state.activeStoryId);
            if (relSec && st) relSec.innerHTML = renderStoryRelatedProposalsHTML(st);
          }
          handleInitialHash();
        }
      } catch {} finally {
        politicsLoadingPromise = null;
      }
    })();
    return politicsLoadingPromise;
  }

  function findPartyAndProposal(partyId, proposalId) {
    const parties = state.politicsData?.parties || [];
    const party = parties.find((p) => p.id === partyId);
    if (party) {
      const proposal = (party.proposals || []).find((pr) => pr.id === proposalId) || null;
      return { party, proposal };
    }
    const thinkers = state.politicsData?.thinkers || [];
    const thinker = thinkers.find((t) => t.id === partyId);
    if (thinker) {
      const synthetic = {
        id: thinker.id,
        name: thinker.name,
        shortName: thinker.name,
        leader: thinker.role,
        spectrumLabel: "Research",
        officialProgramUrl: thinker.videos?.[0]?.url || thinker.studies?.[0]?.url || "",
      };
      const proposal = (thinker.coreIdeas || []).find((pr) => pr.id === proposalId) || null;
      return { party: synthetic, proposal };
    }
    return { party: null, proposal: null };
  }

  function themeIconSVG(theme) {
    const t = String(theme || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    if (t === "all") {
      return `<svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/></svg>`;
    }
    if (t.includes("econom")) {
      return `<svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="22 7 13.5 15.5 8.5 10.5 2 17"/><polyline points="16 7 22 7 22 13"/></svg>`;
    }
    if (t.includes("institut") || t.includes("societe")) {
      return `<svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 21h18"/><path d="M5 21V10"/><path d="M19 21V10"/><path d="M9 21V10"/><path d="M15 21V10"/><path d="M2 10l10-7 10 7"/></svg>`;
    }
    if (t.includes("ecolog") || t.includes("energ") || t.includes("climat")) {
      return `<svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11 20A7 7 0 0 1 9.8 6.1C15.5 5 17 4.48 19 2c1 2 2 4.18 2 8 0 5.5-4.78 10-10 10Z"/><path d="M2 21c0-3 1.85-5.36 5.08-6C9.5 14.52 12 13 13 12"/></svg>`;
    }
    if (t.includes("europe") || t.includes("inter")) {
      return `<svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><line x1="2" y1="12" x2="22" y2="12"/><path d="M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10 15.3 15.3 0 0 1 4-10z"/></svg>`;
    }
    if (t.includes("sante") || t.includes("social") || t.includes("retrait")) {
      return `<svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20.42 4.58a5.4 5.4 0 0 0-7.65 0l-.77.78-.77-.78a5.4 5.4 0 0 0-7.65 0C1.46 6.7 1.33 10.28 4 13l8 8 8-8c2.67-2.72 2.54-6.3.42-8.42z"/></svg>`;
    }
    if (t.includes("educat")) {
      return `<svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M22 10v6M2 10l10-5 10 5-10 5z"/><path d="M6 12v5c3 3 9 3 12 0v-5"/></svg>`;
    }
    if (t.includes("securit")) {
      return `<svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/></svg>`;
    }
    if (t.includes("immigr")) {
      return `<svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><polygon points="16.24 7.76 14.12 14.12 7.76 16.24 9.88 9.88 16.24 7.76"/></svg>`;
    }
    return `<svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2v20"/><path d="M2 12h20"/></svg>`;
  }

  function shortSpectrumLabel(label) {
    const n = String(label || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    if (n.includes("extreme gauche")) return "Ext. gauche";
    if (n.includes("gauche radicale")) return "G. radicale";
    if (n.includes("ecologiste")) return "Écologiste";
    if (n.includes("centre gauche")) return "C. gauche";
    if (n.includes("gauche")) return "Gauche";
    if (n.includes("centre droit")) return "C. droit";
    if (n.includes("centre")) return "Centre";
    if (n.includes("droite souverainiste")) return "D. souverain.";
    if (n.includes("droite radicale")) return "D. radicale";
    if (n.includes("extreme droite")) return "Ext. droite";
    if (n.includes("droite")) return "Droite";
    return label || "";
  }

  function cleanHost(urlStr) {
    try {
      return new URL(urlStr).hostname.replace(/^www\./, "");
    } catch {
      return "";
    }
  }

  function renderPoliticsThemeChips() {
    const wrap = document.getElementById("politics-theme-chips");
    if (!wrap) return;
    wrap.innerHTML = POLITICS_THEMES.map((theme) => {
      const active = state.politicsTheme === theme ? "active" : "";
      const label = theme === "All" ? tr("All", "Tous") : theme;
      return `<button class="filter-tab politics-theme-tab ${active}" data-politics-theme="${escapeHTML(theme)}" type="button">${escapeHTML(label)}</button>`;
    }).join("");
  }

  function isProposalSaved(proposalId) {
    return Array.isArray(state.savedProposalIds) && state.savedProposalIds.includes(proposalId);
  }

  function toggleProposalSaved(proposalId) {
    if (!proposalId) return;
    const set = new Set(state.savedProposalIds || []);
    if (set.has(proposalId)) set.delete(proposalId);
    else set.add(proposalId);
    state.savedProposalIds = Array.from(set);
    saveJSON(STORAGE_KEYS.savedProposals, state.savedProposalIds);
    updatePoliticsSavedPill();
    if (state.activeTab === "politics") renderPolitics();
    if (state.activeProposal && state.activeProposal.proposalId === proposalId) {
      renderProposalDetail(state.activeProposal.partyId, state.activeProposal.proposalId);
    } else if (state.activePartyView) {
      const scroll = document.getElementById("proposal-detail-scroll");
      const prevTop = scroll ? scroll.scrollTop : 0;
      openParty(state.activePartyView.partyId, state.activePartyView.theme);
      if (scroll) scroll.scrollTop = prevTop;
    }
  }

  function updatePoliticsSavedPill() {
    const pill = document.getElementById("politics-saved-pill");
    const label = document.getElementById("politics-saved-label");
    if (!pill) return;
    const count = (state.savedProposalIds || []).length;
    pill.classList.toggle("active", state.politicsSavedOnly);
    pill.setAttribute("aria-pressed", state.politicsSavedOnly ? "true" : "false");
    if (label) {
      const base = tr("Saved", "Favoris");
      label.textContent = count > 0 ? `${base} (${count})` : base;
    }
  }

  function politicsSpectrumColor(label) {
    const n = String(label || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    if (n.includes("extreme gauche")) return "#A8202D";
    if (n.includes("gauche radicale")) return "#C72940";
    if (n.includes("ecologiste")) return "#368F61";
    if (n.includes("centre gauche")) return "#D96B8A";
    if (n.includes("gauche")) return "var(--bias-left)";
    if (n.includes("centre droit")) return "#4D82B8";
    if (n.includes("centre")) return "var(--bias-center)";
    if (n.includes("droite souverainiste")) return "#24467C";
    if (n.includes("droite radicale")) return "#1E3A6E";
    if (n.includes("extreme droite")) return "#183153";
    if (n.includes("droite")) return "var(--bias-right)";
    return "var(--secondary)";
  }

  function hemicyclePartyColor(party) {
    switch (party?.id) {
      case "arthaud": return "#A8202D";
      case "melenchon": return "#C72940";
      case "roussel": return "#D94554";
      case "tondelier": return "#368F61";
      case "glucksmann":
      case "cazeneuve": return "#D96B8A";
      case "attal": return "#6B5CA5";
      case "villepin": return "#5E6A9E";
      case "philippe": return "#4D82B8";
      case "retailleau":
      case "bertrand": return "#295999";
      case "lisnard": return "#224A82";
      case "dupont-aignan": return "#183153";
      case "le-pen": return "#1C3863";
      case "zemmour": return "#122442";
      default: return politicsSpectrumColor(party?.spectrumLabel);
    }
  }

  function evaluateFeasibilitySignals(f) {
    const budgetText = String(f?.budget || "").toLowerCase();
    let budgetColor = "#4D82B8";
    let budgetStatus = tr("Moderate", "Modéré");
    if (/milliard|coût élevé|lourd|massif|déficit|forte hausse/.test(budgetText)) {
      budgetColor = "#C72940";
      budgetStatus = tr("High impact", "Fort impact");
    } else if (/faible|neutre|recette|autofinanc|économ/.test(budgetText)) {
      budgetColor = "#368F61";
      budgetStatus = tr("Contained", "Maîtrisé");
    }

    const legalText = String(f?.legalAndEU || "").toLowerCase();
    let legalColor = "#368F61";
    let legalStatus = tr("National law", "Loi nationale");
    if (/constitution|traité|ue|européen|incompatib|référendum|conflit|cour/.test(legalText)) {
      legalColor = "#C72940";
      legalStatus = tr("Const. / EU", "Constit. / UE");
    } else if (/décret|directive|négociation|majorité/.test(legalText)) {
      budgetColor = budgetColor;
      legalColor = "#C88A2B";
      legalStatus = tr("Complex", "Complexe");
    }

    const timeText = String(f?.timeline || "").toLowerCase();
    let timeColor = "#C88A2B";
    let timeStatus = tr("Medium term", "Moyen terme");
    if (/immédiat|100 jours|décret|rapide|mois|1 an/.test(timeText)) {
      timeColor = "#368F61";
      timeStatus = tr("Short term", "Court terme");
    } else if (/long|10 ans|15 ans|2035|2040|2050|décennie|pluriannuel/.test(timeText)) {
      timeColor = "#C72940";
      timeStatus = tr("Long term", "Long terme");
    }

    return [
      { label: tr("Budget / Impact", "Budget / Impact"), status: budgetStatus, color: budgetColor },
      { label: tr("Legal & EU", "Cadre Légal & UE"), status: legalStatus, color: legalColor },
      { label: tr("Timeline", "Horizon / Délai"), status: timeStatus, color: timeColor }
    ];
  }

  function renderBookmarkIconBtn(proposalId) {
    const saved = isProposalSaved(proposalId);
    return `
      <button type="button" class="politics-bookmark-btn ${saved ? "is-saved" : ""}" data-toggle-proposal-save="${escapeHTML(proposalId)}" aria-label="${saved ? tr("Remove bookmark", "Retirer des favoris") : tr("Save proposal", "Enregistrer la mesure")}">
        <svg viewBox="0 0 24 24" width="15" height="15" fill="${saved ? "currentColor" : "none"}" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
          <path d="M19 21l-7-5-7 5V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2z" />
        </svg>
      </button>
    `;
  }

  const VOTONS_2027_LEANING = {
    arthaud: -95,
    melenchon: -85,
    roussel: -70,
    tondelier: -55,
    glucksmann: -35,
    cazeneuve: -30,
    villepin: 10,
    attal: 15,
    philippe: 25,
    bertrand: 45,
    retailleau: 55,
    lisnard: 64,
    "dupont-aignan": 72,
    "le-pen": 85,
    zemmour: 90
  };

  function partyLeaning(party) {
    if (typeof party?.leaning === "number") return party.leaning;
    return VOTONS_2027_LEANING[party?.id] ?? 0;
  }

  function buildMiniHemicycleSVG(party, width = 46) {
    const leaning = partyLeaning(party);
    const color = hemicyclePartyColor(party);
    const cx = width / 2;
    const outerR = width / 2 - 3;
    const height = Math.round(outerR + 8);
    const baseY = height - 3;
    const targetDeg = 180 - ((leaning + 100) / 200) * 180;
    const dotR = Math.max(1.35, width * 0.022).toFixed(2);
    const dots = [];
    for (let row = 0; row < 4; row++) {
      const r = outerR * (0.42 + (0.58 * row) / 3);
      const seats = 11 + 4 * row;
      for (let i = 0; i < seats; i++) {
        const deg = 180 - (i / (seats - 1)) * 180;
        const rad = (deg * Math.PI) / 180;
        const x = (cx + r * Math.cos(rad)).toFixed(2);
        const y = (baseY - r * Math.sin(rad)).toFixed(2);
        const inGroup = Math.abs(deg - targetDeg) <= 16;
        const fill = inGroup ? color : "currentColor";
        const opacity = inGroup ? "1" : "0.22";
        dots.push(`<circle cx="${x}" cy="${y}" r="${dotR}" fill="${fill}" fill-opacity="${opacity}"/>`);
      }
    }
    return `<svg width="${width}" height="${height}" viewBox="0 0 ${width} ${height}" aria-hidden="true" style="display:block;flex-shrink:0;color:var(--tertiary);">
      <line x1="${(cx - outerR - 1).toFixed(1)}" y1="${(baseY + 0.5).toFixed(1)}" x2="${(cx + outerR + 1).toFixed(1)}" y2="${(baseY + 0.5).toFixed(1)}" stroke="var(--hairline)" stroke-width="0.8" stroke-linecap="round"/>
      <rect x="${(cx - 3).toFixed(1)}" y="${(baseY - 1).toFixed(1)}" width="6" height="1.5" rx="0.75" fill="var(--hairline)"/>
      ${dots.join("")}
    </svg>`;
  }

  function buildHemicycleHTML(parties) {
    if (!parties || !parties.length) return "";
    parties = [...parties].sort((a, b) => partyLeaning(a) - partyLeaning(b));
    const count = parties.length;
    const selectedId = state.politicsHemicyclePartyId;
    const selectedParty = selectedId ? parties.find((p) => p.id === selectedId) : null;

    const cx = 180;
    const cy = 152;
    const outerR = 140;
    const innerR = 52;
    const rows = 5;
    const rowGap = 3.2;
    const ringThick = (outerR - innerR - (rows - 1) * rowGap) / rows;
    const centerAisleDeg = 3.4;
    const sectorGapDeg = 1.6;
    const usableDeg = 180 - centerAisleDeg - Math.max(0, count - 2) * sectorGapDeg;
    const sectorDeg = usableDeg / count;

    const toXY = (r, deg) => {
      const rad = (deg * Math.PI) / 180;
      return [cx + r * Math.cos(rad), cy - r * Math.sin(rad)];
    };

    const sectorsSVG = parties.map((party, index) => {
      const isSelected = !selectedId || selectedId === party.id;
      const opacity = isSelected ? 0.92 : 0.28;
      const fill = hemicyclePartyColor(party);
      const aisleOffset = index >= Math.floor(count / 2) ? centerAisleDeg : 0;
      const startDeg = 180 - (index * (sectorDeg + sectorGapDeg) + aisleOffset);
      const endDeg = startDeg - sectorDeg;

      const paths = [];
      for (let row = 0; row < rows; row++) {
        const r0 = innerR + row * (ringThick + rowGap);
        const r1 = r0 + ringThick;
        const [x1, y1] = toXY(r1, startDeg);
        const [x2, y2] = toXY(r1, endDeg);
        const [x3, y3] = toXY(r0, endDeg);
        const [x4, y4] = toXY(r0, startDeg);
        paths.push(
          `<path d="M ${x1.toFixed(1)} ${y1.toFixed(1)} A ${r1.toFixed(1)} ${r1.toFixed(1)} 0 0 1 ${x2.toFixed(1)} ${y2.toFixed(1)} L ${x3.toFixed(1)} ${y3.toFixed(1)} A ${r0.toFixed(1)} ${r0.toFixed(1)} 0 0 0 ${x4.toFixed(1)} ${y4.toFixed(1)} Z" fill="${fill}" fill-opacity="${opacity}" />`
        );
      }

      return `<g class="hemicycle-sector" data-hemicycle-id="${escapeHTML(party.id)}" role="button" tabindex="0" aria-label="${escapeHTML(party.shortName)} (${escapeHTML(party.spectrumLabel || "")})"><title>${escapeHTML(party.shortName)} · ${escapeHTML(party.spectrumLabel || "")}</title>${paths.join("")}</g>`;
    }).join("");

    const previewHTML = selectedParty
      ? `
        <div class="hemicycle-preview">
          <div class="hemicycle-preview-left">
            <span class="bias-dot" style="background:${hemicyclePartyColor(selectedParty)};width:9px;height:9px;"></span>
            <div>
              <div class="hemicycle-preview-title">
                <strong>${escapeHTML(selectedParty.shortName)}</strong>
                <span>· ${escapeHTML(selectedParty.spectrumLabel || "")}</span>
              </div>
              <div class="hemicycle-preview-sub">${escapeHTML(selectedParty.leader || selectedParty.name || "")}</div>
            </div>
          </div>
          <div class="hemicycle-preview-actions">
            <button type="button" class="hemicycle-compare-btn" data-hemicycle-compare="${escapeHTML(selectedParty.id)}">${tr("Compare", "Comparer")}</button>
            <button type="button" class="hemicycle-open-btn" data-party-id="${escapeHTML(selectedParty.id)}">${tr("Program →", "Programme →")}</button>
          </div>
        </div>
      `
      : `<div class="hemicycle-hint">${tr("Tap any sector of the hemicycle to explore a group.", "Touchez un secteur de l’hémicycle pour explorer un groupe.")}</div>`;

    return `
      <div class="politics-hemicycle-card">
        <div class="hemicycle-head">
          <span class="meta-label tracked">${tr("HEMICYCLE · NATIONAL ASSEMBLY", "HÉMICYCLE · ASSEMBLÉE NATIONALE")}</span>
          <button type="button" class="text-link-btn" data-hemicycle-methodology="1" style="display:inline-flex;align-items:center;gap:4px;font-size:11px;color:var(--secondary);" aria-label="Méthodologie de placement des partis">
            <span>${tr("Votons 2027 · Hemicycle", "Votons 2027 · Hémicycle")}</span>
            <span class="brief-guide-btn" style="width:18px;height:18px;font-size:11px;">i</span>
          </button>
        </div>
        <div class="hemicycle-svg-wrap">
          <svg viewBox="0 0 360 166" class="hemicycle-svg" aria-label="Hémicycle Assemblée nationale">
            ${sectorsSVG}
            <rect x="${cx - 22}" y="${cy - 10}" width="44" height="14" rx="4" fill="none" stroke="var(--tertiary)" stroke-opacity="0.45" stroke-width="1.1" />
          </svg>
          <div class="hemicycle-axis">
            <span>EXG · GAUCHE</span>
            <span>CENTRE</span>
            <span>DROITE · EXD</span>
          </div>
        </div>
        ${previewHTML}
      </div>
    `;
  }

  function renderPolitics() {
    renderPoliticsThemeChips();
    updatePoliticsSavedPill();
    const toggleWrap = document.getElementById("politics-mode-toggle");
    if (toggleWrap) {
      toggleWrap.querySelectorAll(".politics-mode-btn").forEach((btn) => {
        btn.classList.toggle("active", btn.dataset.mode === state.politicsMode);
      });
    }

    const searchBarWrap = document.getElementById("politics-search-wrap-bar");
    if (searchBarWrap) {
      searchBarWrap.classList.toggle("hidden", state.politicsMode === "quiz");
    }
    const themeChipsWrap = document.getElementById("politics-theme-chips");
    if (themeChipsWrap) {
      const showThemes = state.politicsMode === "theme" || state.politicsMode === "compare";
      themeChipsWrap.classList.toggle("hidden", !showThemes);
    }

    const container = document.getElementById("politics-list");
    if (!container) return;

    const parties = state.politicsData?.parties || [];
    if (!parties.length) {
      container.innerHTML = `
        <div class="empty-state">
          <div class="empty-state-title">${tr("Loading French political programs…", "Chargement des programmes politiques…")}</div>
          <p class="empty-state-sub">${tr("Neutral comparison across parties, concrete feasibility, and scientific evidence.", "Comparaison neutre entre partis, faisabilité concrète et études scientifiques.")}</p>
        </div>
      `;
      return;
    }

    const q = (state.politicsSearch || "").trim().toLowerCase();
    const selectedTheme = state.politicsTheme;
    const savedOnly = state.politicsSavedOnly;

    const proposalMatches = (party, pr) => {
      if (selectedTheme !== "All" && pr.theme !== selectedTheme) return false;
      if (savedOnly && !isProposalSaved(pr.id)) return false;
      if (!q) return true;
      return (
        String(party.name || "").toLowerCase().includes(q) ||
        String(party.shortName || "").toLowerCase().includes(q) ||
        String(party.leader || "").toLowerCase().includes(q) ||
        String(pr.title || "").toLowerCase().includes(q) ||
        String(pr.summary || "").toLowerCase().includes(q) ||
        String(pr.theme || "").toLowerCase().includes(q)
      );
    };

    const thinkers = (state.politicsData?.thinkers || []).filter((t) => {
      if (savedOnly) {
        return (t.coreIdeas || []).some((idea) => isProposalSaved(idea.id));
      }
      if (!q) return true;
      return (
        String(t.name || "").toLowerCase().includes(q) ||
        String(t.role || "").toLowerCase().includes(q) ||
        String(t.bio || "").toLowerCase().includes(q) ||
        (t.coreIdeas || []).some((idea) => String(idea.title || "").toLowerCase().includes(q))
      );
    });

    // MODE 0: BLIND-TEST QUIZ
    if (state.politicsMode === "quiz") {
      container.innerHTML = renderBlindQuizHTML(parties);
      return;
    }

    // MODE 4: ANALYSES (Cahier Idées)
    if (state.politicsMode === "analyses") {
      const sectionHead = `
        <div class="editorial-section-head">
          <span>${tr("THINKERS & ECONOMIC RESEARCH", "CAHIER IDÉES · RECHERCHE ÉCONOMIQUE")}</span>
          <span>${thinkers.length} ${thinkers.length === 1 ? tr("dossier", "dossier") : tr("dossiers", "dossiers")}</span>
        </div>
      `;
      const rowsHTML = thinkers.map((t) => {
        const hasVid = (t.videos || []).length > 0;
        return `
          <button class="editorial-thinker-row" data-thinker-id="${escapeHTML(t.id)}" type="button">
            <div class="editorial-thinker-meta">
              <span>${escapeHTML((t.focusLabel || "Analyse").toUpperCase())}</span>
              ${hasVid ? `<span class="dot-sep">·</span><span>${tr("Video interview", "Entretien vidéo")}</span>` : ""}
            </div>
            <div class="editorial-thinker-name">${escapeHTML(t.name)}</div>
            <div class="editorial-thinker-role">${escapeHTML(t.role)}</div>
            <p class="editorial-thinker-bio">${escapeHTML(t.bio)}</p>
            <div class="editorial-thinker-foot">
              <span>${(t.coreIdeas || []).length} ${tr("ideas", "idées")} · ${(t.studies || []).length} ${tr("studies", "études")}${hasVid ? ` · ${t.videos.length} ${tr("video", "vidéo")}` : ""}</span>
              <span>${tr("Read dossier →", "Lire le dossier →")}</span>
            </div>
          </button>
        `;
      }).join("");
      container.innerHTML = sectionHead + (rowsHTML ? `<div class="editorial-dossier-list">${rowsHTML}</div>` : `
        <div class="empty-state">
          <div class="empty-state-title">${tr("No matching research dossier", "Aucun dossier correspondant")}</div>
        </div>
      `);
      return;
    }

    // MODE 1: BY PARTY
    if (state.politicsMode === "party") {
      const showHemicycle = !q && !savedOnly;
      const hemicycleHTML = showHemicycle ? buildHemicycleHTML(parties) : "";

      const matchingParties = parties.map((party) => {
        const partyMatch = q && (
          String(party.name || "").toLowerCase().includes(q) ||
          String(party.shortName || "").toLowerCase().includes(q) ||
          String(party.leader || "").toLowerCase().includes(q)
        );
        const proposals = (party.proposals || []).filter((pr) => {
          if (savedOnly && !isProposalSaved(pr.id)) return false;
          if (!q || partyMatch) return true;
          return proposalMatches(party, pr);
        });
        return proposals.length ? { party, proposals } : null;
      }).filter(Boolean);

      const sectionHead = matchingParties.length ? `
        <div class="editorial-section-head">
          <span>${tr("PARTIES & CANDIDATES", "PARTIS & CANDIDATS")}</span>
          <span>${matchingParties.length} ${matchingParties.length === 1 ? tr("program", "programme") : tr("programs", "programmes")}</span>
        </div>
      ` : "";

      const rowsHTML = matchingParties.map(({ party, proposals }) => `
        <button class="editorial-party-row" data-party-id="${escapeHTML(party.id)}" type="button">
          <span class="editorial-party-bar" style="background:${hemicyclePartyColor(party)};" aria-hidden="true"></span>
          <div class="editorial-party-body">
            <div class="editorial-party-spec">${escapeHTML((party.spectrumLabel || "").toUpperCase())}</div>
            <div class="editorial-party-name">${escapeHTML(party.name || "")}</div>
            ${party.leader ? `<div class="editorial-party-leader">${escapeHTML(party.leader)}</div>` : ""}
          </div>
          <div class="editorial-party-right">
            <span class="editorial-party-count">${proposals.length} ${proposals.length === 1 ? tr("measure", "mesure") : tr("measures", "mesures")}</span>
            ${buildMiniHemicycleSVG(party, 44)}
            <svg class="ios-chevron" viewBox="0 0 24 24" width="13" height="13" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="9 18 15 12 9 6"/></svg>
          </div>
        </button>
      `).join("");

      container.innerHTML = hemicycleHTML + sectionHead + (rowsHTML ? `<div class="editorial-party-list">${rowsHTML}</div>` : `
        <div class="empty-state">
          <div class="empty-state-title">${savedOnly ? tr("No saved proposals yet", "Aucune mesure enregistrée") : tr("No matching candidates", "Aucun candidat correspondant")}</div>
          <p class="empty-state-sub">${savedOnly ? tr("Tap the bookmark icon on any proposal to save it here.", "Touchez le marque-page sur une mesure pour la retrouver ici.") : tr("Try another keyword.", "Essayez un autre mot-clé.")}</p>
        </div>
      `);
      return;
    }

    // MODE 2: COMPARE 1v1
    if (state.politicsMode === "compare") {
      if (!parties.some((p) => p.id === state.politicsCompareA)) {
        state.politicsCompareA = parties[0].id;
      }
      if (!parties.some((p) => p.id === state.politicsCompareB)) {
        state.politicsCompareB = parties[parties.length - 1].id;
      }
      const partyA = parties.find((p) => p.id === state.politicsCompareA) || parties[0];
      const partyB = parties.find((p) => p.id === state.politicsCompareB) || parties[parties.length - 1];

      const optionsHTML = (selectedId) => parties.map((p) =>
        `<option value="${escapeHTML(p.id)}" ${p.id === selectedId ? "selected" : ""}>${escapeHTML(p.shortName)} · ${escapeHTML(p.leader || "")}</option>`
      ).join("");

      const themesToRender = selectedTheme === "All" ? POLITICS_THEMES.slice(1) : [selectedTheme];
      const renderSideRow = (party, pr) => {
        const signals = evaluateFeasibilitySignals(pr.feasibility);
        return `
          <div class="editorial-compare-item">
            <div class="editorial-compare-item-top">
              <span class="editorial-compare-party">
                <span class="bias-dot" style="background:${hemicyclePartyColor(party)};width:6px;height:6px;"></span>
                <span>${escapeHTML(party.shortName)}</span>
              </span>
              ${renderBookmarkIconBtn(pr.id)}
            </div>
            <button type="button" class="editorial-compare-btn" data-party-id="${escapeHTML(party.id)}" data-proposal-id="${escapeHTML(pr.id)}">
              <div class="editorial-compare-title">${escapeHTML(pr.title || "")}</div>
              <div class="editorial-compare-summary">${escapeHTML(pr.summary || "")}</div>
              <div class="editorial-compare-signals">
                <span><span class="bias-dot" style="background:${signals[0].color}"></span>${escapeHTML(signals[0].status)}</span>
                <span>·</span>
                <span><span class="bias-dot" style="background:${signals[1].color}"></span>${escapeHTML(signals[1].status)}</span>
              </div>
            </button>
          </div>
        `;
      };

      const sectionsHTML = themesToRender.map((theme) => {
        const aProps = (partyA.proposals || []).filter((pr) => pr.theme === theme && proposalMatches(partyA, pr));
        const bProps = (partyB.proposals || []).filter((pr) => pr.theme === theme && proposalMatches(partyB, pr));
        if (!aProps.length && !bProps.length) return "";
        return `
          <section class="editorial-compare-section">
            <div class="editorial-section-head">
              <span>${escapeHTML(theme.toUpperCase())}</span>
              <span>${aProps.length} vs ${bProps.length}</span>
            </div>
            <div class="editorial-compare-grid">
              <div class="editorial-compare-col">
                ${aProps.length ? aProps.map((pr) => renderSideRow(partyA, pr)).join("") : `<div class="compare-empty-slot">${escapeHTML(partyA.shortName)} · ${tr("No measure in filter", "Aucune mesure")}</div>`}
              </div>
              <div class="editorial-compare-col">
                ${bProps.length ? bProps.map((pr) => renderSideRow(partyB, pr)).join("") : `<div class="compare-empty-slot">${escapeHTML(partyB.shortName)} · ${tr("No measure in filter", "Aucune mesure")}</div>`}
              </div>
            </div>
          </section>
        `;
      }).join("");

      container.innerHTML = `
        <div class="editorial-compare-bar">
          <div class="editorial-compare-select">
            <span class="bias-dot" style="background:${hemicyclePartyColor(partyA)};width:7px;height:7px;"></span>
            <select id="politics-compare-a" aria-label="Party A">${optionsHTML(partyA.id)}</select>
          </div>
          <button id="politics-compare-swap" class="editorial-compare-swap" type="button" aria-label="Swap parties">⇄</button>
          <div class="editorial-compare-select">
            <span class="bias-dot" style="background:${hemicyclePartyColor(partyB)};width:7px;height:7px;"></span>
            <select id="politics-compare-b" aria-label="Party B">${optionsHTML(partyB.id)}</select>
          </div>
        </div>
        ${sectionsHTML || `
          <div class="empty-state">
            <div class="empty-state-title">${tr("No proposals to compare for this filter", "Aucune mesure à comparer pour ce filtre")}</div>
          </div>
        `}
      `;
      return;
    }

    // MODE 3: BY THEME
    const themeItems = [];
    parties.forEach((party) => {
      (party.proposals || []).forEach((pr) => {
        if (proposalMatches(party, pr)) {
          themeItems.push({ party, pr });
        }
      });
    });

    const themeHeaderHTML = themeItems.length ? `
      <div class="editorial-section-head">
        <span>${selectedTheme === "All" ? tr("ALL PROPOSALS", "TOUTES LES MESURES") : escapeHTML(selectedTheme.toUpperCase())}</span>
        <span>${themeItems.length} ${themeItems.length === 1 ? tr("proposal", "mesure") : tr("proposals", "mesures")}</span>
      </div>
    ` : "";

    const themeRowsHTML = themeItems.map(({ party, pr }) => `
      <div class="editorial-proposal-row">
        <span class="editorial-party-bar" style="background:${hemicyclePartyColor(party)};" aria-hidden="true"></span>
        <div class="editorial-proposal-inner">
          <div class="editorial-proposal-top">
            <span class="editorial-proposal-meta">
              <strong>${escapeHTML(party.shortName || party.name || "")}</strong>
              ${party.leader ? `<span>· ${escapeHTML(party.leader)}</span>` : ""}
              <span>·</span>
              <span>${escapeHTML((pr.theme || "").toUpperCase())}</span>
            </span>
            ${renderBookmarkIconBtn(pr.id)}
          </div>
          <button class="editorial-proposal-btn" data-party-id="${escapeHTML(party.id)}" data-proposal-id="${escapeHTML(pr.id)}" type="button">
            <div class="editorial-proposal-title">${escapeHTML(pr.title || "")}</div>
            <div class="editorial-proposal-summary">${escapeHTML(pr.summary || "")}</div>
            <div class="editorial-proposal-foot">
              <span>${(pr.sources || []).length} ${tr("sources · Feasibility & evidence", "sources · Faisabilité & études")}</span>
              <span>→</span>
            </div>
          </button>
        </div>
      </div>
    `).join("");

    container.innerHTML = themeHeaderHTML + (themeRowsHTML ? `<div class="editorial-proposal-list">${themeRowsHTML}</div>` : `
      <div class="empty-state">
        <div class="empty-state-title">${savedOnly ? tr("No saved proposals yet", "Aucune mesure enregistrée") : tr("No proposals in this theme", "Aucune mesure dans ce thème")}</div>
      </div>
    `);
  }

  function setProposalOverlayChrome(mode) {
    const overlay = document.getElementById("proposal-detail");
    if (!overlay) return;
    const labelEl = overlay.querySelector(".detail-topbar .meta-label");
    if (labelEl) {
      if (mode === "party") labelEl.textContent = tr("PARTY PROGRAM", "PROGRAMME");
      else if (mode === "thinker") labelEl.textContent = tr("ECONOMIC RESEARCH", "CAHIER IDÉES");
      else labelEl.textContent = tr("POLICY ANALYSIS", "ANALYSE DE MESURE");
    }
    const shareBtn = document.getElementById("proposal-share");
    const cardBtn = document.getElementById("proposal-card-share");
    if (shareBtn) shareBtn.classList.toggle("hidden", mode !== "proposal");
    if (cardBtn) cardBtn.classList.toggle("hidden", mode !== "proposal");
  }

  function openParty(partyId, activeTheme = null, restoreFromChild = false) {
    const party = (state.politicsData?.parties || []).find((p) => p.id === partyId);
    const container = document.getElementById("proposal-detail-scroll");
    if (!party || !container) return;

    const chosenTheme = activeTheme !== null ? activeTheme : state.politicsTheme;
    state.activeProposal = null;
    state.activePartyView = { partyId, theme: chosenTheme };
    state.activeThinkerView = null;
    state.politicsOverlayParent = null;
    setProposalOverlayChrome("party");
    const allProposals = party.proposals || [];
    const proposals = allProposals.filter(
      (pr) => chosenTheme === "All" || pr.theme === chosenTheme
    );
    const distinctShort = party.shortName && party.shortName.toLowerCase() !== (party.name || "").toLowerCase();
    const host = cleanHost(party.officialProgramUrl || "");

    const programLink = party.officialProgramUrl
      ? `
        <a class="editorial-source-link" href="${escapeHTML(party.officialProgramUrl)}" target="_blank" rel="noopener noreferrer">
          <span>${tr("Official program", "Programme officiel")}${host ? ` · ${escapeHTML(host)}` : ""}</span>
          <span aria-hidden="true">↗</span>
        </a>
      `
      : "";

    const themeStripHTML = `
      <div class="editorial-party-theme-strip">
        ${POLITICS_THEMES.map((theme) => {
          const count = theme === "All" ? allProposals.length : allProposals.filter((p) => p.theme === theme).length;
          if (theme !== "All" && count === 0) return "";
          const active = chosenTheme === theme ? "active" : "";
          const label = theme === "All" ? tr("All", "Tous") : theme;
          return `<button type="button" class="filter-tab politics-theme-tab ${active}" data-party-detail-id="${escapeHTML(party.id)}" data-party-detail-theme="${escapeHTML(theme)}">${escapeHTML(label)} <span class="editorial-tab-count">${count}</span></button>`;
        }).join("")}
      </div>
    `;

    const renderProposalCard = (pr) => `
      <div class="editorial-proposal-row">
        <span class="editorial-party-bar" style="background:${hemicyclePartyColor(party)};" aria-hidden="true"></span>
        <div class="editorial-proposal-inner">
          <div class="editorial-proposal-top">
            <span class="editorial-proposal-meta">${escapeHTML((pr.theme || "").toUpperCase())}</span>
            ${renderBookmarkIconBtn(pr.id)}
          </div>
          <button class="editorial-proposal-btn" data-party-id="${escapeHTML(party.id)}" data-proposal-id="${escapeHTML(pr.id)}" type="button">
            <div class="editorial-proposal-title">${escapeHTML(pr.title || "")}</div>
            <div class="editorial-proposal-summary">${escapeHTML(pr.summary || "")}</div>
            <div class="editorial-proposal-foot">
              <span>${(pr.sources || []).length} ${tr("sources · Feasibility & evidence", "sources · Faisabilité & études")}</span>
              <span>→</span>
            </div>
          </button>
        </div>
      </div>
    `;

    let proposalsHTML = "";
    if (chosenTheme === "All") {
      const grouped = new Map();
      POLITICS_THEMES.slice(1).forEach((t) => grouped.set(t, []));
      allProposals.forEach((pr) => {
        const key = pr.theme || "Autre";
        if (!grouped.has(key)) grouped.set(key, []);
        grouped.get(key).push(pr);
      });
      const sections = [];
      grouped.forEach((items, theme) => {
        if (!items.length) return;
        sections.push(`
          <div class="ios-party-theme-group">
            <div class="editorial-section-head">
              <span>${escapeHTML(theme.toUpperCase())}</span>
              <span>${items.length}</span>
            </div>
            <div class="editorial-proposal-list">
              ${items.map(renderProposalCard).join("")}
            </div>
          </div>
        `);
      });
      proposalsHTML = sections.join("");
    } else {
      proposalsHTML = proposals.length
        ? `<div class="editorial-proposal-list">${proposals.map(renderProposalCard).join("")}</div>`
        : "";
    }

    container.innerHTML = `
      <div class="detail-body">
        <div class="editorial-detail-eyebrow">
          <span>
            <span class="bias-dot" style="background:${hemicyclePartyColor(party)};width:6px;height:6px;margin-right:5px;"></span>
            <span>${escapeHTML((party.spectrumLabel || "").toUpperCase())}</span>
            ${distinctShort ? `<span class="dot-sep">·</span><span>${escapeHTML(party.shortName.toUpperCase())}</span>` : ""}
          </span>
          <span>${allProposals.length} ${tr("proposals", "mesures")}</span>
        </div>
        <div style="display:flex;align-items:center;justify-content:space-between;gap:12px;margin:8px 0 4px;">
          <h1 class="detail-headline" style="margin:0;">${escapeHTML(party.name || "")}</h1>
          ${buildMiniHemicycleSVG(party, 52)}
        </div>
        ${party.leader ? `<div style="font-size:15px;color:var(--secondary);margin-bottom:12px;">${escapeHTML(party.leader)}</div>` : ""}
        ${programLink}
        ${themeStripHTML}
        <div style="margin-top:8px;">
          ${proposalsHTML || `<div class="empty-state"><div class="empty-state-title">${tr("No proposals in this theme", "Aucune mesure dans ce thème")}</div></div>`}
        </div>
      </div>
    `;
    const overlay = document.getElementById("proposal-detail");
    if (activeTheme === null || restoreFromChild) {
      container.scrollTop = 0;
      if (!overlay.classList.contains("is-open")) {
        showAnimatedLayer(overlay);
      }
    }
  }

  function openThinker(thinkerId, restoreFromChild = false) {
    const thinker = (state.politicsData?.thinkers || []).find((t) => t.id === thinkerId);
    const container = document.getElementById("proposal-detail-scroll");
    if (!thinker || !container) return;
    state.activeProposal = null;
    state.activePartyView = null;
    state.activeThinkerView = thinkerId;
    state.politicsOverlayParent = null;
    setProposalOverlayChrome("thinker");

    const videosHTML = (thinker.videos || []).map((v) => `
      <div class="editorial-analysis-note" style="border-left-color:var(--ink);margin-bottom:16px;">
        <div class="editorial-analysis-label">${escapeHTML(v.channel)} · ${escapeHTML(v.timestampLabel)}</div>
        <h3 style="font-family:var(--serif);font-size:18px;margin:4px 0 8px;">${escapeHTML(v.title)}</h3>
        <p style="font-size:14px;line-height:1.55;margin:0 0 10px;">${escapeHTML(v.summary)}</p>
        <ul style="margin:0 0 10px;padding-left:18px;font-size:13.5px;line-height:1.5;">
          ${(v.keyTakeaways || []).map((pt) => `<li style="margin-bottom:5px;">${escapeHTML(pt)}</li>`).join("")}
        </ul>
        <a class="editorial-source-link" href="${escapeHTML(v.url)}" target="_blank" rel="noopener noreferrer">
          <span>${tr("Watch interview on YouTube", "Voir l’entretien sur YouTube")}</span>
          <span aria-hidden="true">↗</span>
        </a>
      </div>
    `).join("");

    const ideasHTML = (thinker.coreIdeas || []).map((idea) => `
      <button class="editorial-proposal-btn editorial-thinker-idea-row" data-party-id="${escapeHTML(thinker.id)}" data-proposal-id="${escapeHTML(idea.id)}" type="button">
        <div class="editorial-proposal-title">${escapeHTML(idea.title)}</div>
        <div class="editorial-proposal-summary">${escapeHTML(idea.summary)}</div>
        <div class="editorial-proposal-foot"><span>${tr("Feasibility & studies", "Faisabilité & études")}</span><span>→</span></div>
      </button>
    `).join("");

    const studiesHTML = (thinker.studies || []).map((src) => `
      <div class="editorial-bib-item">
        <a class="editorial-bib-link" href="${escapeHTML(src.url)}" target="_blank" rel="noopener noreferrer">
          <div class="editorial-bib-title">${escapeHTML(src.title)}</div>
          <div class="editorial-bib-meta">${escapeHTML(src.publisherOrJournal || "")}${src.year ? ` · ${src.year}` : ""} ↗</div>
        </a>
      </div>
    `).join("");

    container.innerHTML = `
      <div class="detail-body">
        <div class="editorial-detail-eyebrow">
          <span>${tr("ANALYSIS · ECONOMIC RESEARCH", "CAHIER IDÉES · RECHERCHE ÉCONOMIQUE")}</span>
          <span>${escapeHTML(thinker.focusLabel || "")}</span>
        </div>
        <h1 class="detail-headline" style="margin-top:8px;">${escapeHTML(thinker.name)}</h1>
        <div style="font-size:14px;color:var(--secondary);margin:-4px 0 14px;">${escapeHTML(thinker.role)}</div>
        <p style="font-size:15.5px;line-height:1.58;margin:0 0 18px;">${escapeHTML(thinker.bio)}</p>

        ${videosHTML ? `<div class="editorial-section-head"><span>${tr("FEATURED INTERVIEW", "ENTRETIEN VIDÉO")}</span></div>${videosHTML}` : ""}

        <div class="editorial-section-head"><span>${tr("KEY PROPOSALS & FEASIBILITY", "PROPOSITIONS CLÉS & FAISABILITÉ")}</span></div>
        <div class="editorial-proposal-list" style="margin-bottom:20px;">${ideasHTML}</div>

        <div class="editorial-section-head"><span>${tr("ECONOMIC DEBATES & LIMITS", "DÉBATS ÉCONOMIQUES & LIMITES")}</span></div>
        <div class="editorial-analysis-note" style="border-left-color:var(--secondary);margin-bottom:20px;">
          <div class="editorial-analysis-text">${escapeHTML(thinker.academicDebates || "")}</div>
        </div>

        <div class="editorial-section-head"><span>${tr("PEER-REVIEWED STUDIES & SOURCES", "ÉTUDES ACADÉMIQUES & SOURCES")}</span></div>
        <div class="editorial-bib-list">${studiesHTML}</div>
      </div>
    `;

    const overlay = document.getElementById("proposal-detail");
    container.scrollTop = 0;
    if (!restoreFromChild || !overlay.classList.contains("is-open")) {
      showAnimatedLayer(overlay);
    }
  }

  function openProposal(partyId, proposalId, pushHistory = true) {
    const { party, proposal } = findPartyAndProposal(partyId, proposalId);
    if (!party || !proposal) return;
    if (state.activePartyView) {
      state.politicsOverlayParent = { type: "party", ...state.activePartyView };
    } else if (state.activeThinkerView) {
      state.politicsOverlayParent = { type: "thinker", id: state.activeThinkerView };
    } else if (!state.activeProposal) {
      state.politicsOverlayParent = null;
    }
    state.activePartyView = null;
    state.activeThinkerView = null;
    state.activeProposal = { partyId, proposalId };
    setProposalOverlayChrome("proposal");
    if (pushHistory) {
      const targetHash = `#proposal-${encodeURIComponent(partyId)}--${encodeURIComponent(proposalId)}`;
      if (location.hash !== targetHash) {
        history.pushState({ proposal: { partyId, proposalId } }, "", targetHash);
      }
    }
    renderProposalDetail(partyId, proposalId);
    const overlay = document.getElementById("proposal-detail");
    const scroll = document.getElementById("proposal-detail-scroll");
    if (scroll) scroll.scrollTop = 0;
    if (!overlay.classList.contains("is-open")) {
      showAnimatedLayer(overlay);
    }
  }

  function closeProposal(fromPopstate = false) {
    if (!fromPopstate && state.activeProposal && state.politicsOverlayParent) {
      const parent = state.politicsOverlayParent;
      state.activeProposal = null;
      state.politicsOverlayParent = null;
      if (location.hash.startsWith("#proposal-")) {
        history.replaceState(null, "", location.pathname + location.search);
      }
      if (parent.type === "party") {
        openParty(parent.partyId, parent.theme, true);
        return;
      }
      if (parent.type === "thinker") {
        openThinker(parent.id, true);
        return;
      }
    }
    const overlay = document.getElementById("proposal-detail");
    hideAnimatedLayer(overlay, 290);
    state.activeProposal = null;
    state.activePartyView = null;
    state.activeThinkerView = null;
    state.politicsOverlayParent = null;
    if (!fromPopstate && location.hash.startsWith("#proposal-")) {
      history.back();
    }
  }

  function renderProposalDetail(partyId, proposalId) {
    const { party, proposal } = findPartyAndProposal(partyId, proposalId);
    const container = document.getElementById("proposal-detail-scroll");
    if (!party || !proposal || !container) return;

    const f = proposal.feasibility || {};
    const officialUrl = proposal.officialSourceUrl || party.officialProgramUrl || "";
    const sources = Array.isArray(proposal.sources) ? proposal.sources : [];
    const evidenceBlocks = [
      { label: "Recherche & Données Empiriques", text: proposal.evidenceSummary, accent: "var(--bias-left)" },
      { label: "Études & Arguments Pour", text: proposal.supportingEvidence, accent: "#3D8561" },
      { label: "Études & Arguments Contre / Limites", text: proposal.contradictingEvidence, accent: "var(--bias-right)" }
    ].filter((b) => Boolean(b.text && String(b.text).trim()));
    const evidenceHTML = evidenceBlocks.length
      ? `<div class="editorial-analysis-stack">
          ${evidenceBlocks.map((b) => `
            <div class="editorial-analysis-note" style="border-left-color:${b.accent};">
              <div class="editorial-analysis-label" style="color:${b.accent};">${escapeHTML(b.label)}</div>
              <div class="editorial-analysis-text">${escapeHTML(b.text)}</div>
            </div>
          `).join("")}
        </div>`
      : "";
    const academic = proposal.academicAnalysis || null;
    const rawVerdict = String(academic?.normativeVerdict || "").trim();
    const normVerdict = rawVerdict.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    let verdictColor = "var(--secondary)";
    if (normVerdict.includes("favorable")) verdictColor = "#3D8561";
    else if (normVerdict.includes("nuance")) verdictColor = "#C2872E";
    else if (normVerdict.includes("critique") || normVerdict.includes("defavorable")) verdictColor = "var(--bias-right)";

    const normalizeForDedupe = (txt) =>
      String(txt || "")
        .normalize("NFD")
        .replace(/[\u0300-\u036f]/g, "")
        .toLowerCase()
        .replace(/[^a-z0-9\s]/g, " ")
        .replace(/\s+/g, " ")
        .trim();

    const isRedundantEvidence = (candidate, againstList) => {
      const normCand = normalizeForDedupe(candidate);
      if (!normCand) return true;
      const combined = normalizeForDedupe(againstList.filter(Boolean).join(" "));
      if (!combined) return false;
      if (combined.includes(normCand)) return true;
      const candWords = normCand.split(" ").filter((w) => w.length >= 5);
      if (candWords.length === 0) return false;
      const combinedSet = new Set(combined.split(" "));
      const hits = candWords.filter((w) => combinedSet.has(w)).length;
      return hits / candWords.length >= 0.6;
    };

    const academicBaseTexts = [
      academic?.authorsAndThinkers,
      academic?.empiricalStudies,
      academic?.normativeAssessment
    ];

    const academicBlocks = academic
      ? [
          { label: "Auteurs & Penseurs", text: academic.authorsAndThinkers, accent: "var(--bias-center)" },
          { label: "Études & Données Empiriques", text: academic.empiricalStudies, accent: "var(--bias-left)" },
          !isRedundantEvidence(proposal.supportingEvidence, academicBaseTexts)
            ? { label: "Études & Arguments Pour", text: proposal.supportingEvidence, accent: "#3D8561" }
            : null,
          !isRedundantEvidence(proposal.contradictingEvidence, academicBaseTexts)
            ? { label: "Études & Arguments Contre / Limites", text: proposal.contradictingEvidence, accent: "var(--bias-right)" }
            : null,
          { label: "Évaluation Normative (Effets & Moralité)", text: academic.normativeAssessment, accent: verdictColor }
        ].filter((b) => Boolean(b && b.text && String(b.text).trim()))
      : [];

    const hasAcademic = academicBlocks.length > 0;
    const analysisCardsHTML = hasAcademic
      ? `<div class="editorial-analysis-stack">
          ${academicBlocks.map((b) => `
            <div class="editorial-analysis-note" style="border-left-color:${b.accent};">
              <div class="editorial-analysis-label" style="color:${b.accent};">${escapeHTML(b.label)}</div>
              <div class="editorial-analysis-text">${escapeHTML(b.text)}</div>
            </div>
          `).join("")}
        </div>`
      : evidenceHTML;

    const liveKey = `${partyId}:${proposalId}`;
    const liveState = state.liveProposalStudies[liveKey] || { loading: false, error: "", items: null };

    const sourcesHTML = sources.length
      ? sources.map((s, sIdx) => {
          const isStudy = s.kind === "study";
          const authorsLine = Array.isArray(s.authors) && s.authors.length ? s.authors.join(", ") : "";
          return `
            <div class="editorial-bib-item">
              <a class="editorial-bib-link" href="${escapeHTML(s.url || "#")}" target="_blank" rel="noopener noreferrer">
                <div class="editorial-bib-head">
                  <span>${escapeHTML((s.kind || "source").toUpperCase())}</span>
                  ${s.methodology ? `<span>· ${escapeHTML(s.methodology)}</span>` : ""}
                  ${s.isOpenAccess ? `<span>· Open Access</span>` : ""}
                  ${typeof s.citedByCount === "number" && s.citedByCount > 0 ? `<span>· ${s.citedByCount} cit.</span>` : ""}
                  ${s.year ? `<span style="margin-left:auto;">${escapeHTML(String(s.year))}</span>` : ""}
                </div>
                <div class="editorial-bib-title">${escapeHTML(s.title || s.url || "")}</div>
                ${(authorsLine || s.publisherOrJournal) ? `<div class="editorial-bib-meta">${escapeHTML([authorsLine, s.publisherOrJournal].filter(Boolean).join(" · "))}</div>` : ""}
              </a>
              ${isStudy ? `
                <div class="citation-copy-row">
                  <button type="button" class="citation-copy-btn" data-copy-citation="apa" data-study-idx="${sIdx}">APA</button>
                  <button type="button" class="citation-copy-btn" data-copy-citation="bibtex" data-study-idx="${sIdx}">BibTeX</button>
                </div>
              ` : ""}
            </div>
          `;
        }).join("")
      : `<p class="politics-muted-copy">${tr("No pre-linked sources for this proposal yet.", "Aucune source pré-associée pour cette mesure.")}</p>`;

    let liveHTML = "";
    if (liveState.error) {
      liveHTML = `<p class="politics-error-copy">${escapeHTML(liveState.error)}</p>`;
    } else if (Array.isArray(liveState.items)) {
      if (liveState.items.length === 0) {
        liveHTML = `<p class="politics-muted-copy">${tr("No additional OpenAlex or Crossref studies matched this query.", "Aucune étude OpenAlex ou Crossref supplémentaire trouvée.")}</p>`;
      } else {
        liveHTML = `
          <div class="editorial-bib-list" style="margin-top:12px;">
            <div class="editorial-section-head"><span>LIVE OPENALEX &amp; CROSSREF</span><span>${liveState.items.length}</span></div>
            ${liveState.items.map((item) => `
              <div class="editorial-bib-item">
                <a class="editorial-bib-link" href="${escapeHTML(item.url)}" target="_blank" rel="noopener noreferrer">
                  <div class="editorial-bib-head">
                    <span>${escapeHTML(item.sourceLabel)}</span>
                    ${item.year ? `<span style="margin-left:auto;">${escapeHTML(String(item.year))}</span>` : ""}
                  </div>
                  <div class="editorial-bib-title">${escapeHTML(item.title)}</div>
                  <div class="editorial-bib-meta">${escapeHTML([item.authors, item.institution].filter(Boolean).join(" · "))}</div>
                  ${item.keyFinding ? `<div class="editorial-bib-finding">${escapeHTML(item.keyFinding)}</div>` : ""}
                </a>
              </div>
            `).join("")}
          </div>
        `;
      }
    }

    const signals = evaluateFeasibilitySignals(f);
    const scorecardHTML = `
      <div class="editorial-scorecard-table">
        ${signals.map((sig) => `
          <div class="editorial-scorecard-cell">
            <div class="editorial-scorecard-label">${escapeHTML(sig.label)}</div>
            <div class="editorial-scorecard-val"><span class="bias-dot" style="background:${sig.color}"></span><span>${escapeHTML(sig.status)}</span></div>
          </div>
        `).join("")}
      </div>
    `;
    const officialHost = cleanHost(officialUrl);
    const feasibilityRows = [
      { label: tr("Budget", "Budget"), val: f.budget },
      { label: tr("Legal & EU Framework", "Cadre Légal & UE"), val: f.legalAndEU },
      { label: tr("Timeline", "Horizon / Délai"), val: f.timeline },
      { label: tr("Concrete Reality", "Réalité concrète"), val: f.concreteReality }
    ].filter((r) => r.val && String(r.val).trim());

    container.innerHTML = `
      <div class="detail-body">
        <div class="editorial-detail-eyebrow">
          <span>
            <span class="bias-dot" style="background:${hemicyclePartyColor(party)};width:6px;height:6px;margin-right:5px;"></span>
            <span>${escapeHTML((party.shortName || party.name || "").toUpperCase())}</span>
            ${party.spectrumLabel ? `<span class="dot-sep">·</span><span>${escapeHTML(party.spectrumLabel)}</span>` : ""}
          </span>
          ${renderBookmarkIconBtn(proposal.id)}
        </div>

        <div class="editorial-proposal-detail-party">${escapeHTML(party.name || "")}${party.leader ? ` · ${escapeHTML(party.leader)}` : ""}</div>
        <div class="editorial-detail-kicker">${escapeHTML((proposal.theme || "").toUpperCase())}</div>
        <h1 class="detail-headline" style="margin:6px 0 10px;">${escapeHTML(proposal.title || "")}</h1>
        <p class="politics-detail-summary">${annotateGlossaryHTML(proposal.summary || "")}</p>

        ${officialUrl ? `
          <a class="editorial-source-link" href="${escapeHTML(officialUrl)}" target="_blank" rel="noopener noreferrer">
            <span>${tr("Official program source", "Source du programme officiel")}${officialHost ? ` · ${escapeHTML(officialHost)}` : ""}</span>
            <span aria-hidden="true">↗</span>
          </a>
        ` : ""}

        ${renderProposalRelatedStoriesHTML(proposal)}

        <div class="hairline-divider" style="margin:20px 0;"></div>

        <section class="detail-section" style="margin-top:0;">
          <h2 class="section-kicker" style="margin-bottom:12px;">${tr("CONCRETE FEASIBILITY", "FAISABILITÉ CONCRÈTE")}</h2>
          ${scorecardHTML}
          <div class="editorial-feasibility-table">
            ${feasibilityRows.map((r) => `
              <div class="editorial-feasibility-row">
                <div class="editorial-feasibility-label">${escapeHTML(r.label)}</div>
                <div class="editorial-feasibility-val">${escapeHTML(r.val)}</div>
              </div>
            `).join("")}
          </div>
        </section>

        <div class="hairline-divider" style="margin:20px 0;"></div>

        <section class="detail-section" style="margin-top:0;">
          <div class="editorial-academic-head">
            <h2 class="section-kicker" style="margin:0;">${hasAcademic ? "ANALYSE ACADÉMIQUE &amp; NORMATIVE" : tr("SCIENTIFIC & INSTITUTIONAL EVIDENCE", "RECHERCHE & PREUVES SCIENTIFIQUES")}</h2>
            ${(hasAcademic && rawVerdict) ? `<span class="editorial-verdict-inline" style="color:${verdictColor};"><span class="bias-dot" style="background:${verdictColor};width:6px;height:6px;"></span>${escapeHTML(rawVerdict)}</span>` : ""}
          </div>
          ${analysisCardsHTML}
          <div class="editorial-bib-list">
            ${sourcesHTML}
          </div>

          <button id="check-live-studies-btn" class="editorial-live-link-btn" data-party-id="${escapeHTML(partyId)}" data-proposal-id="${escapeHTML(proposalId)}" type="button" ${liveState.loading ? "disabled" : ""}>
            ${liveState.loading ? tr("Querying OpenAlex & Crossref…", "Recherche OpenAlex & Crossref…") : tr("Check Live Studies (OpenAlex & Crossref) →", "Vérifier les études en direct (OpenAlex & Crossref) →")}
          </button>
          ${liveHTML}
        </section>
      </div>
    `;
  }

  async function checkLiveStudiesForProposal(partyId, proposalId) {
    const { proposal } = findPartyAndProposal(partyId, proposalId);
    if (!proposal) return;
    const key = `${partyId}:${proposalId}`;
    state.liveProposalStudies[key] = { loading: true, error: "", items: null };
    if (state.activeProposal && state.activeProposal.partyId === partyId && state.activeProposal.proposalId === proposalId) {
      renderProposalDetail(partyId, proposalId);
    }

    const query = proposal.searchQuery || proposal.title || "";
    try {
      const [oaWorks, crWorks] = await Promise.all([
        fetchOpenAlexWorksJS(query, 0, 5, false),
        fetchCrossRefWorksJS(query, 5)
      ]);
      const seen = new Set();
      const merged = [];
      oaWorks.forEach((w) => {
        const norm = (w.url || w.title || "").toLowerCase();
        if (norm && !seen.has(norm)) {
          seen.add(norm);
          merged.push({ ...w, sourceLabel: "OpenAlex" });
        }
      });
      crWorks.forEach((w) => {
        const norm = (w.url || w.title || "").toLowerCase();
        if (norm && !seen.has(norm)) {
          seen.add(norm);
          merged.push({ ...w, sourceLabel: "Crossref" });
        }
      });
      state.liveProposalStudies[key] = { loading: false, error: "", items: merged.slice(0, 8) };
    } catch {
      state.liveProposalStudies[key] = { loading: false, error: "Could not reach OpenAlex or Crossref right now.", items: [] };
    }

    if (state.activeProposal && state.activeProposal.partyId === partyId && state.activeProposal.proposalId === proposalId) {
      renderProposalDetail(partyId, proposalId);
    }
  }

  function wireEvents() {
    document.querySelectorAll(".tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => switchTab(btn.dataset.tab));
    });

    document.getElementById("filter-strip").addEventListener("click", (e) => {
      if (e.target.closest("#for-you-pill")) {
        state.settings.forYouOnly = !state.settings.forYouOnly;
        saveJSON(STORAGE_KEYS.settings, state.settings);
        const toggleForYou = document.getElementById("toggle-for-you");
        if (toggleForYou) toggleForYou.checked = state.settings.forYouOnly;
        state.animateNextTodayList = true;
        renderToday();
        return;
      }
      const btn = e.target.closest("[data-filter]");
      if (!btn) return;
      if (state.filter !== btn.dataset.filter) {
        state.filter = btn.dataset.filter;
        state.animateNextTodayList = true;
        renderToday();
      }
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
        if (state.activeStoryId) renderResearchSectionOnly(findStory(state.activeStoryId), true);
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
        openBiasGuide(findStory(state.activeStoryId));
        return;
      }
      const briefGuideBtn = e.target.closest("[data-brief-guide]");
      if (briefGuideBtn) {
        const story = findStory(briefGuideBtn.dataset.briefGuide);
        openBiasGuide(story);
        return;
      }
      const expandBtn = e.target.closest("#brief-expand-btn");
      if (expandBtn) {
        const extra = document.getElementById("brief-extra");
        if (extra) {
          const opening = extra.hidden;
          extra.hidden = !opening;
          const label = expandBtn.querySelector("span");
          const icon = expandBtn.querySelector("svg");
          const count = expandBtn.dataset.extraCount || "";
          if (label) label.textContent = opening ? tr("Show less", "Réduire") : tr(`Read full article (${count} more paragraphs)`, `Lire tout l’article (${count} paragraphes de plus)`);
          if (icon) icon.style.transform = opening ? "rotate(180deg)" : "rotate(0deg)";
        }
      }
    });

    document.getElementById("brief-close").addEventListener("click", closeBrief);
    const briefCustomizeBtn = document.getElementById("brief-customize-btn");
    if (briefCustomizeBtn) {
      briefCustomizeBtn.addEventListener("click", () => {
        closeBrief();
        renderCustomizationSettings();
        openModal("settings-modal");
        const target = document.getElementById("settings-customize-section");
        if (target) {
          requestAnimationFrame(() => target.scrollIntoView({ behavior: "smooth", block: "start" }));
        }
      });
    }
    document.getElementById("brief-prev").addEventListener("click", () => {
      state.briefIndex = Math.max(0, state.briefIndex - 1);
      renderBriefPage(-1);
    });
    document.getElementById("brief-next").addEventListener("click", () => {
      state.briefIndex += 1;
      renderBriefPage(1);
    });

    const briefOverlay = document.getElementById("brief-overlay");
    const briefBody = document.getElementById("brief-body");
    if (briefOverlay) {
      let touchStartX = 0;
      let touchStartY = 0;
      let touchStartTime = 0;
      briefOverlay.addEventListener("touchstart", (e) => {
        if (!state.briefOpen || !e.touches || e.touches.length !== 1) return;
        touchStartX = e.touches[0].clientX;
        touchStartY = e.touches[0].clientY;
        touchStartTime = Date.now();
      }, { passive: true });
      briefOverlay.addEventListener("touchend", (e) => {
        if (!state.briefOpen || !e.changedTouches || !e.changedTouches[0]) return;
        if (e.target.closest("input, select")) return;
        const dx = e.changedTouches[0].clientX - touchStartX;
        const dy = e.changedTouches[0].clientY - touchStartY;
        const dt = Date.now() - touchStartTime;
        if (dt < 800 && Math.abs(dx) > 30 && Math.abs(dx) > Math.abs(dy) * 1.15) {
          if (dx < 0) {
            state.briefIndex += 1;
            renderBriefPage(1);
          } else if (state.briefIndex > 0) {
            state.briefIndex -= 1;
            renderBriefPage(-1);
          }
        }
      }, { passive: true });
    }
    if (briefBody) {
      briefBody.addEventListener("click", (e) => {
        if (e.target.closest("button, a, input, select")) return;
        const rect = briefBody.getBoundingClientRect();
        const x = e.clientX - rect.left;
        if (x < rect.width * 0.22 && state.briefIndex > 0) {
          state.briefIndex -= 1;
          renderBriefPage(-1);
        } else if (x > rect.width * 0.78) {
          state.briefIndex += 1;
          renderBriefPage(1);
        }
      });
    }

    document.getElementById("detail-back").addEventListener("click", () => closeStory(false));
    document.getElementById("detail-bookmark").addEventListener("click", () => {
      if (state.activeStoryId) toggleSave(findStory(state.activeStoryId));
    });
    document.getElementById("detail-share").addEventListener("click", async () => {
      const story = findStory(state.activeStoryId);
      if (!story) return;
      const siftUrl = `${location.origin}${location.pathname}#story-${encodeURIComponent(story.id)}`;
      if (navigator.share) {
        try { await navigator.share({ title: story.title, url: siftUrl }); return; } catch {}
      }
      if (navigator.clipboard) {
        await navigator.clipboard.writeText(siftUrl);
        showToast(tr("Sift link copied!", "Lien Sift copié !"));
      }
    });
    const detailCardShareBtn = document.getElementById("detail-card-share");
    if (detailCardShareBtn) {
      detailCardShareBtn.addEventListener("click", () => {
        const story = findStory(state.activeStoryId);
        if (!story) return;
        const siftUrl = `${location.origin}${location.pathname}#story-${encodeURIComponent(story.id)}`;
        const bd = computeStoryBiasBreakdown(story);
        shareVisualCard({
          kind: "story",
          eyebrow: `${(story.category || "world").toUpperCase()} · ${story.leadSource?.name || "Sift"}`,
          title: story.title,
          bd,
          footerLeft: `${bd.totalSources || 1} sources · L ${Math.round((bd.leftShare || 0) * 100)}% / C ${Math.round((bd.centerShare || 0) * 100)}% / R ${Math.round((bd.rightShare || 0) * 100)}%`,
          url: siftUrl,
          filename: `sift-${story.id}.png`
        });
      });
    }
    const proposalShareBtn = document.getElementById("proposal-share");
    if (proposalShareBtn) {
      proposalShareBtn.addEventListener("click", async () => {
        if (!state.activeProposal) return;
        const { party, proposal } = findPartyAndProposal(state.activeProposal.partyId, state.activeProposal.proposalId);
        if (!party || !proposal) return;
        const siftUrl = `${location.origin}${location.pathname}#proposal-${encodeURIComponent(party.id)}--${encodeURIComponent(proposal.id)}`;
        const title = `${party.shortName} · ${proposal.title}`;
        if (navigator.share) {
          try { await navigator.share({ title, url: siftUrl }); return; } catch {}
        }
        if (navigator.clipboard) {
          await navigator.clipboard.writeText(siftUrl);
          showToast(tr("Proposal link copied!", "Lien de la proposition copié !"));
        }
      });
    }
    const proposalCardShareBtn = document.getElementById("proposal-card-share");
    if (proposalCardShareBtn) {
      proposalCardShareBtn.addEventListener("click", () => {
        if (!state.activeProposal) return;
        const { party, proposal } = findPartyAndProposal(state.activeProposal.partyId, state.activeProposal.proposalId);
        if (!party || !proposal) return;
        const siftUrl = `${location.origin}${location.pathname}#proposal-${encodeURIComponent(party.id)}--${encodeURIComponent(proposal.id)}`;
        const verdict = proposal.academicAnalysis?.normativeVerdict || party.spectrumLabel || "";
        shareVisualCard({
          kind: "proposal",
          eyebrow: `${party.shortName} · ${party.leader || ""} · ${(proposal.theme || "").toUpperCase()}`,
          title: proposal.title,
          subtitle: verdict ? `Verdict académique : ${verdict}` : (proposal.summary || ""),
          url: siftUrl,
          filename: `sift-${party.id}-${proposal.id}.png`
        });
      });
    }

    document.getElementById("refresh-btn").addEventListener("click", () => loadFeed(true));
    document.getElementById("settings-btn").addEventListener("click", () => openModal("settings-modal"));
    document.getElementById("settings-close").addEventListener("click", () => closeModal("settings-modal"));
    document.getElementById("guide-close").addEventListener("click", () => closeModal("guide-modal"));
    document.getElementById("whats-new-close").addEventListener("click", () => closeUpdateHistory());
    document.getElementById("whats-new-prev").addEventListener("click", () => {
      if (historyIndex > 0) goToHistorySlide(historyIndex - 1);
    });
    document.getElementById("whats-new-continue").addEventListener("click", () => {
      if (historyIndex < UPDATE_RELEASES.length - 1) {
        goToHistorySlide(historyIndex + 1);
      } else {
        closeUpdateHistory();
      }
    });
    const historyDots = document.getElementById("whats-new-dots");
    if (historyDots) {
      historyDots.addEventListener("click", (e) => {
        const dot = e.target.closest("[data-history-dot]");
        if (!dot) return;
        goToHistorySlide(Number(dot.dataset.historyDot) || 0);
      });
    }
    const historyOverlay = document.getElementById("whats-new-modal");
    if (historyOverlay) {
      let hx = 0;
      let hy = 0;
      historyOverlay.addEventListener("touchstart", (e) => {
        if (!e.touches || !e.touches[0]) return;
        hx = e.touches[0].clientX;
        hy = e.touches[0].clientY;
      }, { passive: true });
      historyOverlay.addEventListener("touchend", (e) => {
        if (!e.changedTouches || !e.changedTouches[0]) return;
        const dx = e.changedTouches[0].clientX - hx;
        const dy = e.changedTouches[0].clientY - hy;
        if (Math.abs(dx) > 42 && Math.abs(dx) > Math.abs(dy) * 1.2) {
          if (dx < 0) goToHistorySlide(historyIndex + 1);
          else goToHistorySlide(historyIndex - 1);
        }
      }, { passive: true });
    }
    document.getElementById("open-guide-from-settings").addEventListener("click", () => {
      closeModal("settings-modal");
      openBiasGuide(null);
    });
    document.getElementById("replay-onboarding-btn").addEventListener("click", () => {
      closeModal("settings-modal");
      openOnboarding(0);
    });
    const openHistoryBtn = document.getElementById("open-history-from-settings");
    if (openHistoryBtn) {
      openHistoryBtn.addEventListener("click", () => {
        closeModal("settings-modal");
        openUpdateHistory(0, true);
      });
    }
    const openFeedbackBtn = document.getElementById("open-feedback-from-settings");
    if (openFeedbackBtn) {
      openFeedbackBtn.addEventListener("click", () => {
        closeModal("settings-modal");
        openFeedbackModal(null);
      });
    }
    const fbClose = document.getElementById("feedback-close");
    if (fbClose) fbClose.addEventListener("click", () => closeModal("feedback-modal"));
    const fbModal = document.getElementById("feedback-modal");
    if (fbModal) {
      fbModal.addEventListener("click", (e) => {
        if (e.target === fbModal) closeModal("feedback-modal");
      });
    }
    const fbCatPills = document.getElementById("feedback-cat-pills");
    if (fbCatPills) {
      fbCatPills.addEventListener("click", (e) => {
        const btn = e.target.closest("[data-fb-cat]");
        if (!btn) return;
        feedbackState.category = btn.dataset.fbCat || "feature";
        fbCatPills.querySelectorAll("[data-fb-cat]").forEach((b) => {
          b.classList.toggle("active", b === btn);
        });
      });
    }
    const fbSubmit = document.getElementById("feedback-submit-btn");
    if (fbSubmit) fbSubmit.addEventListener("click", submitFeedbackTicket);
    document.getElementById("onboarding-skip").addEventListener("click", () => {
      const overlay = document.getElementById("onboarding-overlay");
      if (overlay) hideAnimatedLayer(overlay, 280);
    });
    document.getElementById("onboarding-prev").addEventListener("click", () => goToOnboardingSlide(onboardingIndex - 1));
    document.getElementById("onboarding-next").addEventListener("click", () => {
      const maxIndex = Math.max(0, document.querySelectorAll("#onboarding-track .onboarding-slide").length - 1);
      if (onboardingIndex >= maxIndex) completeOnboarding();
      else goToOnboardingSlide(onboardingIndex + 1);
    });
    document.getElementById("onboarding-dots").addEventListener("click", (e) => {
      const dot = e.target.closest("[data-dot]");
      if (!dot) return;
      goToOnboardingSlide(Number(dot.dataset.dot));
    });
    const obTrack = document.getElementById("onboarding-track");
    let obTouchStartX = 0;
    let obTouchStartY = 0;
    obTrack.addEventListener("touchstart", (e) => {
      if (!e.touches || !e.touches.length) return;
      obTouchStartX = e.touches[0].clientX;
      obTouchStartY = e.touches[0].clientY;
    }, { passive: true });
    obTrack.addEventListener("touchend", (e) => {
      if (!e.changedTouches || !e.changedTouches.length) return;
      const dx = e.changedTouches[0].clientX - obTouchStartX;
      const dy = e.changedTouches[0].clientY - obTouchStartY;
      if (Math.abs(dx) > 42 && Math.abs(dx) > Math.abs(dy) * 1.2) {
        const maxIndex = Math.max(0, document.querySelectorAll("#onboarding-track .onboarding-slide").length - 1);
        if (dx < 0 && onboardingIndex < maxIndex) goToOnboardingSlide(onboardingIndex + 1);
        else if (dx > 0 && onboardingIndex > 0) goToOnboardingSlide(onboardingIndex - 1);
      }
    }, { passive: true });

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
    const toggleTranslateEn = document.getElementById("toggle-translate-en");
    const themeSelect = document.getElementById("theme-select");
    const languageSelect = document.getElementById("language-select");
    const toggleForYou = document.getElementById("toggle-for-you");
    const briefLengthDec = document.getElementById("brief-length-dec");
    const briefLengthInc = document.getElementById("brief-length-inc");
    const briefLengthVal = document.getElementById("brief-length-val");
    const prefTopicsWrap = document.getElementById("preferred-topics-chips");
    const followedInput = document.getElementById("followed-keyword-input");
    const followedAddBtn = document.getElementById("followed-keyword-add");
    const followedList = document.getElementById("followed-keywords-list");
    const mutedInput = document.getElementById("muted-keyword-input");
    const mutedAddBtn = document.getElementById("muted-keyword-add");
    const mutedList = document.getElementById("muted-keywords-list");

    const TOPIC_OPTIONS = [
      { key: "world", en: "World", fr: "Monde" },
      { key: "business", en: "Business", fr: "Éco" },
      { key: "tech", en: "Tech", fr: "Tech" },
      { key: "france", en: "France", fr: "France" }
    ];

    function renderCustomizationSettings() {
      const prefs = Array.isArray(state.settings.preferredCategories) ? state.settings.preferredCategories : [];
      const followed = Array.isArray(state.settings.followedKeywords) ? state.settings.followedKeywords : [];
      const muted = Array.isArray(state.settings.mutedKeywords) ? state.settings.mutedKeywords : [];
      const len = clampBriefLength(state.settings.morningBriefLength);
      state.settings.morningBriefLength = len;

      if (toggleForYou) toggleForYou.checked = Boolean(state.settings.forYouOnly);
      if (briefLengthVal) briefLengthVal.textContent = String(len);
      if (briefLengthDec) briefLengthDec.disabled = len <= 5;
      if (briefLengthInc) briefLengthInc.disabled = len >= 10;

      if (prefTopicsWrap) {
        prefTopicsWrap.innerHTML = TOPIC_OPTIONS.map((t) => {
          const active = prefs.includes(t.key);
          return `<button class="pref-chip ${active ? "active" : ""}" type="button" data-pref-topic="${t.key}">${escapeHTML(tr(t.en, t.fr))}</button>`;
        }).join("");
      }
      if (followedList) {
        followedList.innerHTML = followed.map((kw) => `
          <span class="keyword-pill">
            <span>${escapeHTML(kw)}</span>
            <button class="keyword-pill-remove" type="button" data-remove-followed="${escapeHTML(kw)}" aria-label="Remove ${escapeHTML(kw)}">×</button>
          </span>
        `).join("");
      }
      if (mutedList) {
        mutedList.innerHTML = muted.map((kw) => `
          <span class="keyword-pill muted">
            <span>${escapeHTML(kw)}</span>
            <button class="keyword-pill-remove" type="button" data-remove-muted="${escapeHTML(kw)}" aria-label="Remove ${escapeHTML(kw)}">×</button>
          </span>
        `).join("");
      }
    }

    function addKeyword(listKey, inputEl) {
      if (!inputEl) return;
      const val = inputEl.value.trim().toLowerCase();
      if (!val) return;
      const list = Array.isArray(state.settings[listKey]) ? state.settings[listKey] : [];
      if (!list.includes(val)) {
        state.settings[listKey] = [...list, val];
        saveJSON(STORAGE_KEYS.settings, state.settings);
        renderCustomizationSettings();
        renderAll();
      }
      inputEl.value = "";
    }

    toggleBias.checked = state.settings.showBiasInFeed;
    toggleFrench.checked = state.settings.includeFrenchNews;
    if (toggleTranslateEn) {
      toggleTranslateEn.checked = state.settings.translateEnglishToFrench !== false;
    }
    themeSelect.value = state.settings.theme || "auto";
    renderCustomizationSettings();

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
    if (toggleTranslateEn) {
      toggleTranslateEn.addEventListener("change", () => {
        state.settings.translateEnglishToFrench = toggleTranslateEn.checked;
        state.storyOriginalOverrides = {};
        saveJSON(STORAGE_KEYS.settings, state.settings);
        renderAll();
        if (state.activeStoryId) openStory(state.activeStoryId, false);
      });
    }
    themeSelect.addEventListener("change", () => {
      state.settings.theme = themeSelect.value;
      saveJSON(STORAGE_KEYS.settings, state.settings);
      applyTheme();
    });
    if (languageSelect) {
      languageSelect.value = state.settings.language || "en";
      languageSelect.addEventListener("change", () => {
        state.settings.language = languageSelect.value === "fr" ? "fr" : "en";
        saveJSON(STORAGE_KEYS.settings, state.settings);
        applyLanguage();
        renderCustomizationSettings();
        renderAll();
        if (state.activeStoryId) openStory(state.activeStoryId, false);
        if (state.activeProposal) renderProposalDetail(state.activeProposal.partyId, state.activeProposal.proposalId);
      });
    }
    applyLanguage();

    if (toggleForYou) {
      toggleForYou.addEventListener("change", () => {
        state.settings.forYouOnly = toggleForYou.checked;
        saveJSON(STORAGE_KEYS.settings, state.settings);
        renderAll();
      });
    }
    if (briefLengthDec) {
      briefLengthDec.addEventListener("click", () => {
        state.settings.morningBriefLength = clampBriefLength((state.settings.morningBriefLength || 5) - 1);
        saveJSON(STORAGE_KEYS.settings, state.settings);
        renderCustomizationSettings();
        renderAll();
      });
    }
    if (briefLengthInc) {
      briefLengthInc.addEventListener("click", () => {
        state.settings.morningBriefLength = clampBriefLength((state.settings.morningBriefLength || 5) + 1);
        saveJSON(STORAGE_KEYS.settings, state.settings);
        renderCustomizationSettings();
        renderAll();
      });
    }
    if (prefTopicsWrap) {
      prefTopicsWrap.addEventListener("click", (e) => {
        const btn = e.target.closest("[data-pref-topic]");
        if (!btn) return;
        const topic = btn.dataset.prefTopic;
        const prefs = Array.isArray(state.settings.preferredCategories) ? [...state.settings.preferredCategories] : [];
        const idx = prefs.indexOf(topic);
        if (idx >= 0) prefs.splice(idx, 1);
        else prefs.push(topic);
        state.settings.preferredCategories = prefs;
        saveJSON(STORAGE_KEYS.settings, state.settings);
        renderCustomizationSettings();
        renderAll();
      });
    }
    if (followedAddBtn) {
      followedAddBtn.addEventListener("click", () => addKeyword("followedKeywords", followedInput));
    }
    if (followedInput) {
      followedInput.addEventListener("keydown", (e) => {
        if (e.key === "Enter") {
          e.preventDefault();
          addKeyword("followedKeywords", followedInput);
        }
      });
    }
    if (mutedAddBtn) {
      mutedAddBtn.addEventListener("click", () => addKeyword("mutedKeywords", mutedInput));
    }
    if (mutedInput) {
      mutedInput.addEventListener("keydown", (e) => {
        if (e.key === "Enter") {
          e.preventDefault();
          addKeyword("mutedKeywords", mutedInput);
        }
      });
    }
    if (followedList) {
      followedList.addEventListener("click", (e) => {
        const btn = e.target.closest("[data-remove-followed]");
        if (!btn) return;
        const kw = btn.dataset.removeFollowed;
        state.settings.followedKeywords = (state.settings.followedKeywords || []).filter((k) => k !== kw);
        saveJSON(STORAGE_KEYS.settings, state.settings);
        renderCustomizationSettings();
        renderAll();
      });
    }
    if (mutedList) {
      mutedList.addEventListener("click", (e) => {
        const btn = e.target.closest("[data-remove-muted]");
        if (!btn) return;
        const kw = btn.dataset.removeMuted;
        state.settings.mutedKeywords = (state.settings.mutedKeywords || []).filter((k) => k !== kw);
        saveJSON(STORAGE_KEYS.settings, state.settings);
        renderCustomizationSettings();
        renderAll();
      });
    }

    document.querySelectorAll(".sheet-backdrop").forEach((backdrop) => {
      backdrop.addEventListener("click", (e) => {
        if (e.target === backdrop) closeModal(backdrop.id);
      });
    });

    const outletCloseBtn = document.getElementById("outlet-close");
    if (outletCloseBtn) outletCloseBtn.addEventListener("click", () => closeModal("outlet-modal"));

    document.body.addEventListener("keydown", (e) => {
      if (e.key === "Escape") {
        const openModalIds = ["outlet-modal", "feedback-modal", "settings-modal", "guide-modal", "whats-new-modal", "onboarding-modal"];
        for (const mid of openModalIds) {
          const el = document.getElementById(mid);
          if (el && !el.classList.contains("hidden")) {
            if (mid === "whats-new-modal") closeUpdateHistory();
            else closeModal(mid);
            return;
          }
        }
        const briefOverlay = document.getElementById("brief-overlay");
        if (briefOverlay && !briefOverlay.classList.contains("hidden")) {
          closeBrief();
          return;
        }
        if (state.activeProposal) { closeProposal(false); return; }
        if (state.activeStoryId) { closeStory(false); return; }
      }
      if (e.key === "Enter" && e.target && e.target.id === "research-query-input") {
        e.preventDefault();
        state.customResearchQuery = e.target.value;
        state.editingResearchQuery = false;
        if (state.activeStoryId) runResearchConfrontation(state.activeStoryId, state.customResearchQuery);
      }
    });

    ["story-detail", "proposal-detail", "brief-overlay"].forEach((oid) => {
      const overlay = document.getElementById(oid);
      if (overlay) {
        overlay.addEventListener("click", (e) => {
          if (e.target !== overlay) return;
          if (oid === "story-detail") closeStory(false);
          else if (oid === "proposal-detail") closeProposal(false);
          else if (oid === "brief-overlay") closeBrief();
        });
      }
    });

    const detailScrollEl = document.getElementById("detail-scroll");
    if (detailScrollEl) {
      detailScrollEl.addEventListener("scroll", () => {
        const bar = document.getElementById("detail-progress-bar");
        if (!bar) return;
        const maxScroll = detailScrollEl.scrollHeight - detailScrollEl.clientHeight;
        const pct = maxScroll > 0 ? Math.min(100, Math.max(0, (detailScrollEl.scrollTop / maxScroll) * 100)) : 0;
        bar.style.width = `${pct.toFixed(1)}%`;
      }, { passive: true });
    }

    document.body.addEventListener("click", async (e) => {
      if (e.target.closest("[data-colophon-guide]")) {
        openBiasGuide(null);
        return;
      }
      if (e.target.closest("[data-colophon-feedback]")) {
        openFeedbackModal(null);
        return;
      }
      const startTour = e.target.closest("#welcome-header-start, #welcome-start-tour");
      if (startTour) {
        state.welcomeHeaderDismissedSession = true;
        renderWelcomeTourHeader();
        openOnboarding(0);
        return;
      }
      const dismissWelcome = e.target.closest("#welcome-header-close, #welcome-dismiss-btn");
      if (dismissWelcome) {
        state.welcomeHeaderDismissedSession = true;
        renderWelcomeTourHeader();
        return;
      }
      const toggleLangBtn = e.target.closest("[data-toggle-story-lang]");
      if (toggleLangBtn) {
        const sid = toggleLangBtn.dataset.toggleStoryLang;
        const story = findStory(sid);
        if (story) {
          const currentlyTranslated = shouldTranslateStory(story);
          state.storyOriginalOverrides[sid] = currentlyTranslated;
          const scrollEl = document.getElementById("detail-scroll");
          const prevScroll = scrollEl ? scrollEl.scrollTop : 0;
          openStory(sid, false);
          if (scrollEl) scrollEl.scrollTop = prevScroll;
        }
        return;
      }
      const briefFb = e.target.closest("#brief-feedback-cta");
      if (briefFb) {
        openFeedbackModal("feature", `[Brief] ${getBriefEditionTitle()}`);
        return;
      }
      const jumpBtn = e.target.closest("[data-jump-target]");
      if (jumpBtn) {
        const target = document.getElementById(jumpBtn.dataset.jumpTarget);
        if (target) target.scrollIntoView({ behavior: "smooth", block: "start" });
        return;
      }
      const glossBtn = e.target.closest("[data-glossary-key]");
      if (glossBtn) {
        const entry = GLOSSARY_TERMS.find((g) => g.key === glossBtn.dataset.glossaryKey);
        if (entry) showToast(state.settings.language === "fr" ? entry.fr : entry.en);
        return;
      }
      const citBtn = e.target.closest("[data-copy-citation]");
      if (citBtn && state.activeProposal) {
        const { proposal } = findPartyAndProposal(state.activeProposal.partyId, state.activeProposal.proposalId);
        const idx = Number(citBtn.dataset.studyIdx);
        const s = proposal && Array.isArray(proposal.sources) ? proposal.sources[idx] : null;
        if (s && navigator.clipboard) {
          const text = citBtn.dataset.copyCitation === "bibtex" ? formatBibTeXCitation(s) : formatAPACitation(s);
          await navigator.clipboard.writeText(text);
          showToast(citBtn.dataset.copyCitation === "bibtex" ? "BibTeX copié !" : "Citation APA copiée !");
        }
        return;
      }
      const outletTrigger = e.target.closest("[data-outlet-info]");
      if (outletTrigger) {
        e.preventDefault();
        e.stopPropagation();
        openOutletModal(outletTrigger.dataset.outletInfo);
        return;
      }
      const openPropBtn = e.target.closest("[data-open-proposal-party]");
      if (openPropBtn) {
        const pId = openPropBtn.dataset.openProposalParty;
        const prId = openPropBtn.dataset.openProposalId;
        if (state.activeStoryId) closeStory(true);
        switchTab("politics");
        openProposal(pId, prId, true);
        return;
      }
      const openRelStoryBtn = e.target.closest("[data-open-related-story]");
      if (openRelStoryBtn) {
        const sid = openRelStoryBtn.dataset.openRelatedStory;
        closeModal("outlet-modal");
        if (state.activeProposal) closeProposal(true);
        openStory(sid, true);
        return;
      }
      const dietOpen = e.target.closest("#diet-nudge-open");
      if (dietOpen) {
        state.filter = "Blindspots";
        renderToday();
        return;
      }
      const dietDismiss = e.target.closest("#diet-nudge-dismiss");
      if (dietDismiss) {
        state.dietNudgeDismissed = true;
        renderToday();
        return;
      }
      const archBtn = e.target.closest("[data-archive-id]");
      if (archBtn) {
        openStory(archBtn.dataset.archiveId, true);
        return;
      }
      const archScopeBtn = e.target.closest("[data-archive-scope]");
      if (archScopeBtn) {
        state.archiveScope = archScopeBtn.dataset.archiveScope;
        state.archiveVisibleCount = 25;
        renderSearch();
        return;
      }
      const archDaysBtn = e.target.closest("[data-archive-days]");
      if (archDaysBtn) {
        state.archiveDays = Number(archDaysBtn.dataset.archiveDays) || 14;
        state.archiveVisibleCount = 25;
        renderSearch();
        return;
      }
      if (e.target.closest("#archive-load-more")) {
        state.archiveVisibleCount += 25;
        renderSearch();
        return;
      }
      const archRefreshBtn = e.target.closest("#archive-refresh-live-btn");
      if (archRefreshBtn) {
        const title = archRefreshBtn.dataset.archiveRefreshTitle || "";
        if (title) {
          closeStory();
          switchTab("search");
          state.searchQuery = title;
          const inp = document.getElementById("search-input");
          if (inp) inp.value = title;
          generateLiveTopicDossier(title);
        }
        return;
      }
      const quizVoteBtn = e.target.closest("[data-quiz-vote]");
      if (quizVoteBtn) {
        quizState.answers[quizState.index] = Number(quizVoteBtn.dataset.quizVote) || 0;
        quizState.index += 1;
        renderPolitics();
        return;
      }
      if (e.target.closest("#quiz-restart-btn")) {
        initBlindQuiz(state.politicsData?.parties || []);
        renderPolitics();
        return;
      }
      if (e.target.closest("#quiz-share-btn") && quizState.lastTopMatch) {
        const top = quizState.lastTopMatch;
        const podium = (quizState.lastTopThree || [])
          .map((x, i) => `#${i + 1} ${x.party.shortName} (${x.pct}%)`)
          .join("  ·  ");
        shareVisualCard({
          kind: "proposal",
          eyebrow: "BLIND-TEST POLITIQUE 2027 · 10 MESURES À L’AVEUGLE",
          title: `Mon affinité n°1 : ${top.party.leader || top.party.name} (${top.pct}%)`,
          subtitle: podium,
          url: `${location.origin}${location.pathname}#quiz`,
          filename: "sift-blind-test-2027.png"
        });
        return;
      }
    });

    window.addEventListener("popstate", () => {
      if (state.activeStoryId && !location.hash.startsWith("#story-")) {
        closeStory(true);
      }
      if (state.activeProposal && !location.hash.startsWith("#proposal-")) {
        closeProposal(true);
      }
    });

    const politicsModeToggle = document.getElementById("politics-mode-toggle");
    if (politicsModeToggle) {
      politicsModeToggle.addEventListener("click", (e) => {
        const btn = e.target.closest("[data-mode]");
        if (!btn) return;
        const mode = btn.dataset.mode;
        if (mode && state.politicsMode !== mode) {
          state.politicsMode = mode;
          renderPolitics();
        }
      });
    }

    const politicsThemeChips = document.getElementById("politics-theme-chips");
    if (politicsThemeChips) {
      politicsThemeChips.addEventListener("click", (e) => {
        const btn = e.target.closest("[data-politics-theme]");
        if (!btn) return;
        const theme = btn.dataset.politicsTheme;
        if (theme && state.politicsTheme !== theme) {
          state.politicsTheme = theme;
          renderPolitics();
        }
      });
    }

    const politicsSearchInput = document.getElementById("politics-search-input");
    if (politicsSearchInput) {
      politicsSearchInput.addEventListener("input", () => {
        state.politicsSearch = politicsSearchInput.value || "";
        renderPolitics();
      });
    }

    const politicsSavedPill = document.getElementById("politics-saved-pill");
    if (politicsSavedPill) {
      politicsSavedPill.addEventListener("click", () => {
        state.politicsSavedOnly = !state.politicsSavedOnly;
        renderPolitics();
      });
    }

    const politicsList = document.getElementById("politics-list");
    if (politicsList) {
      politicsList.addEventListener("change", (e) => {
        if (e.target.id === "politics-compare-a") {
          state.politicsCompareA = e.target.value;
          renderPolitics();
        } else if (e.target.id === "politics-compare-b") {
          state.politicsCompareB = e.target.value;
          renderPolitics();
        }
      });
      politicsList.addEventListener("click", (e) => {
        const saveBtn = e.target.closest("[data-toggle-proposal-save]");
        if (saveBtn) {
          e.stopPropagation();
          toggleProposalSaved(saveBtn.dataset.toggleProposalSave);
          return;
        }
        if (e.target.closest("#politics-compare-swap")) {
          const tmp = state.politicsCompareA;
          state.politicsCompareA = state.politicsCompareB;
          state.politicsCompareB = tmp;
          renderPolitics();
          return;
        }
        const hemiMethod = e.target.closest("[data-hemicycle-methodology]");
        if (hemiMethod) {
          openHemicycleMethodology();
          return;
        }
        const hemiSector = e.target.closest("[data-hemicycle-id]");
        if (hemiSector) {
          const id = hemiSector.dataset.hemicycleId;
          state.politicsHemicyclePartyId = state.politicsHemicyclePartyId === id ? null : id;
          renderPolitics();
          return;
        }
        const hemiCompare = e.target.closest("[data-hemicycle-compare]");
        if (hemiCompare) {
          const id = hemiCompare.dataset.hemicycleCompare;
          state.politicsCompareA = id;
          if (state.politicsCompareB === id) {
            const alt = (state.politicsData?.parties || []).find((p) => p.id !== id);
            if (alt) state.politicsCompareB = alt.id;
          }
          state.politicsMode = "compare";
          renderPolitics();
          return;
        }
        const hemiOpen = e.target.closest(".hemicycle-open-btn");
        if (hemiOpen) {
          openParty(hemiOpen.dataset.partyId);
          return;
        }
        const thinkerCard = e.target.closest(".editorial-thinker-row, .politics-thinker-card, [data-thinker-id]");
        if (thinkerCard) {
          openThinker(thinkerCard.dataset.thinkerId);
          return;
        }
        const partyCard = e.target.closest(".editorial-party-row, .politics-party-compact-card");
        if (partyCard) {
          openParty(partyCard.dataset.partyId);
          return;
        }
        const row = e.target.closest(".editorial-proposal-btn, .editorial-compare-btn, .politics-proposal-row");
        if (!row) return;
        openProposal(row.dataset.partyId, row.dataset.proposalId);
      });
    }

    const proposalBack = document.getElementById("proposal-back");
    if (proposalBack) {
      proposalBack.addEventListener("click", () => closeProposal(false));
    }

    const proposalScroll = document.getElementById("proposal-detail-scroll");
    if (proposalScroll) {
      proposalScroll.addEventListener("click", (e) => {
        const partyThemeBtn = e.target.closest("[data-party-detail-theme]");
        if (partyThemeBtn) {
          openParty(partyThemeBtn.dataset.partyDetailId, partyThemeBtn.dataset.partyDetailTheme);
          return;
        }
        const saveBtn = e.target.closest("[data-toggle-proposal-save]");
        if (saveBtn) {
          e.stopPropagation();
          toggleProposalSaved(saveBtn.dataset.toggleProposalSave);
          return;
        }
        const btn = e.target.closest("#check-live-studies-btn");
        if (btn) {
          checkLiveStudiesForProposal(btn.dataset.partyId, btn.dataset.proposalId);
          return;
        }
        const row = e.target.closest(".editorial-proposal-btn, .editorial-compare-btn, .politics-proposal-row");
        if (row) {
          openProposal(row.dataset.partyId, row.dataset.proposalId);
          return;
        }
      });
    }
  }

  let onboardingIndex = 0;

  function goToOnboardingSlide(idx) {
    const maxIndex = Math.max(0, document.querySelectorAll("#onboarding-track .onboarding-slide").length - 1);
    onboardingIndex = Math.max(0, Math.min(maxIndex, Number(idx) || 0));
    const track = document.getElementById("onboarding-track");
    if (track) {
      track.style.transform = `translate3d(-${onboardingIndex * 100}%, 0, 0)`;
    }
    document.querySelectorAll("#onboarding-track .onboarding-slide").forEach((el, i) => {
      el.classList.toggle("is-active", i === onboardingIndex);
    });
    document.querySelectorAll("#onboarding-dots .onboarding-dot").forEach((dot, i) => {
      dot.classList.toggle("active", i === onboardingIndex);
    });
    const prevBtn = document.getElementById("onboarding-prev");
    const nextBtn = document.getElementById("onboarding-next");
    if (prevBtn) {
      prevBtn.style.visibility = onboardingIndex > 0 ? "visible" : "hidden";
      prevBtn.textContent = tr("Back", "Retour");
    }
    if (nextBtn) {
      nextBtn.textContent = onboardingIndex >= maxIndex
        ? tr("Start Reading", "Commencer la lecture")
        : tr("Next", "Suivant");
    }
  }

  function openOnboarding(startIndex = 0) {
    const overlay = document.getElementById("onboarding-overlay");
    if (!overlay) return;
    const maxIndex = Math.max(0, document.querySelectorAll("#onboarding-track .onboarding-slide").length - 1);
    onboardingIndex = Math.max(0, Math.min(maxIndex, Number(startIndex) || 0));
    const track = document.getElementById("onboarding-track");
    if (track) {
      track.style.transform = `translate3d(-${onboardingIndex * 100}%, 0, 0)`;
    }
    document.querySelectorAll("#onboarding-track .onboarding-slide").forEach((el) => el.classList.remove("is-active"));
    showAnimatedLayer(overlay);
    if (prefersReducedMotion()) {
      goToOnboardingSlide(onboardingIndex);
    } else {
      requestAnimationFrame(() => {
        requestAnimationFrame(() => {
          goToOnboardingSlide(onboardingIndex);
        });
      });
    }
  }

  function completeOnboarding() {
    const overlay = document.getElementById("onboarding-overlay");
    if (overlay) {
      hideAnimatedLayer(overlay, 280);
    }
    try {
      localStorage.setItem(STORAGE_KEYS.onboardingDone, "1");
      localStorage.setItem(STORAGE_KEYS.whatsNewV15, "1");
    } catch {}
    renderWelcomeTourHeader();
  }

  let historyIndex = 0;
  const UPDATE_RELEASES = [
    {
      version: "V1.6",
      kickerEn: "V1.6 · LATEST UPDATE",
      kickerFr: "V1.6 · DERNIÈRE MISE À JOUR",
      titleEn: "News ↔ 2027 Politics Bridge & Blind-Test",
      titleFr: "Pont Actualités ↔ Politique 2027 & Blind-Test",
      subtitleEn: "Live news stories now connect directly to 2027 candidate proposals, alongside a blind policy quiz, media ownership cards, and full French UI.",
      subtitleFr: "Chaque sujet d’actualité est désormais relié aux propositions 2027 des candidats, avec un Blind-Test à l’aveugle, des fiches actionnariat média et une interface 100 % en français.",
      items: [
        {
          badge: "01",
          titleEn: "Live News ↔ 2027 Proposals",
          titleFr: "Lien direct Actualités ↔ Programmes 2027",
          descEn: "Policy news stories automatically surface contrasting 2027 measures across parties—and proposals link back to live news.",
          descFr: "Les articles politiques et économiques affichent les mesures 2027 des candidats sur le même thème — et inversement."
        },
        {
          badge: "02",
          titleEn: "Blind-Test Quiz & Media Transparency",
          titleFr: "Blind-Test 2027 & Actionnariat Média",
          descEn: "Vote blind on 10 concrete 2027 measures without party labels, and tap any outlet to inspect its shareholders and coverage.",
          descFr: "Votez à l’aveugle sur 10 mesures 2027 sans étiquette partisane, et touchez un média pour voir son actionnaire et ses sujets."
        },
        {
          badge: "03",
          titleEn: "Blindspots, Archive Search & Harmonized FR UI",
          titleFr: "Angles morts, Archives 14j & Interface FR complète",
          descEn: "Dedicated Blindspots filter, reading-balance nudge, 14-day archive search, and complete French/English UI parity.",
          descFr: "Filtre Angles morts, bilan de diète média, recherche dans les archives 14 jours et interface entièrement traduite."
        }
      ]
    },
    {
      version: "V1.5",
      kickerEn: "V1.5 · UPDATE",
      kickerFr: "V1.5 · MISE À JOUR",
      titleEn: "Votons 2027 & Academic Analysis",
      titleFr: "Votons 2027 & Analyse Académique",
      subtitleEn: "15 parties, 509 full measures across 8 exact categories, with pre-computed academic & normative analysis.",
      subtitleFr: "15 partis, 509 mesures complètes classées en 8 catégories avec analyse académique, empirique et normative.",
      items: [
        {
          badge: "01",
          titleEn: "509 Measures · 15 Parties",
          titleFr: "509 mesures · 15 partis",
          descEn: "Including Lisnard, Villepin & Dupont-Aignan, grouped by Votons 2027 categories.",
          descFr: "Avec Lisnard, Villepin et Dupont-Aignan, classées selon les 8 catégories de Votons 2027."
        },
        {
          badge: "02",
          titleEn: "Academic & Normative Review",
          titleFr: "Analyse Académique & Normative",
          descEn: "Economists, sociologists, empirical studies, and normative effects/morality assessment.",
          descFr: "Auteurs/penseurs (éco, socio, philo), études empiriques et évaluation des effets et de la moralité."
        },
        {
          badge: "03",
          titleEn: "Hemicycle & 1v1 Comparator",
          titleFr: "Hémicycle & Comparateur 1v1",
          descEn: "Interactive National Assembly seating, 1v1 comparison, bookmarks, and scorecards.",
          descFr: "Hémicycle interactif, comparateur 1v1, favoris et jauges Budget / Légal / Horizon."
        }
      ]
    },
    {
      version: "V1.4",
      kickerEn: "V1.4 · UPDATE",
      kickerFr: "V1.4 · MISE À JOUR",
      titleEn: "Morning Brief Swipe & Media Grid",
      titleFr: "Morning Brief & Grille Médias",
      subtitleEn: "Story-style Morning Brief navigation and transparent case-by-case media placement.",
      subtitleFr: "Navigation fluide style Stories dans le Morning Brief et transparence du positionnement média.",
      items: [
        {
          badge: "01",
          titleEn: "Swipe & Edge Tap",
          titleFr: "Swipe fluide & Tap sur les bords",
          descEn: "Move effortlessly between Morning Brief stories with horizontal swipe or 22% edge tap.",
          descFr: "Passez d’une actualité à l’autre d’un geste fluide ou d’un tap sur le bord."
        },
        {
          badge: "02",
          titleEn: "Case-by-Case (i) Guide",
          titleFr: "Popup (i) au cas par cas",
          descEn: "Tap (i) on any story or brief card to see why it is placed where it is, ownership, and method.",
          descFr: "Touchez (i) sur chaque article pour voir la raison du classement, l’actionnariat et la méthode."
        },
        {
          badge: "03",
          titleEn: "Recalibrated Media Grid",
          titleFr: "Grille médias recalibrée",
          descEn: "Updated French outlet placements across the 5-point editorial spectrum.",
          descFr: "Positionnements médias FR affinés sur la grille éditoriale en 5 crans."
        }
      ]
    },
    {
      version: "V1.3",
      kickerEn: "V1.3 · UPDATE",
      kickerFr: "V1.3 · MISE À JOUR",
      titleEn: "3-Block Fact-Checking & Thinkers",
      titleFr: "Fact-Checking & Penseurs Économiques",
      subtitleEn: "Economic & policy research dossiers alongside empirical counter-evidence.",
      subtitleFr: "Dossiers de recherche économique et séparation claire des preuves empiriques.",
      items: [
        {
          badge: "01",
          titleEn: "6 Economic Thinkers Carousel",
          titleFr: "Carrousel de 6 Penseurs",
          descEn: "Hickel, Piketty, Zucman, Tirole, Duflo, and Aghion with core ideas and studies.",
          descFr: "Hickel, Piketty, Zucman, Tirole, Duflo et Aghion avec leurs idées phares et études."
        },
        {
          badge: "02",
          titleEn: "3-Block Evidence Breakdown",
          titleFr: "Preuves en 3 blocs",
          descEn: "Separate Empirical Data, Supporting Studies, and Counter-Evidence (OFCE, CEPII, ADEME).",
          descFr: "Données empiriques, arguments pour et limites séparés clairement."
        },
        {
          badge: "03",
          titleEn: "Instant EN / FR Switch",
          titleFr: "Bascule EN / FR instantanée",
          descEn: "Switch language anytime in Settings across feed and research.",
          descFr: "Changez de langue à tout moment dans les Réglages."
        }
      ]
    },
    {
      version: "V1.2",
      kickerEn: "V1.2 · UPDATE",
      kickerFr: "V1.2 · MISE À JOUR",
      titleEn: "Personalization & Clean Reader",
      titleFr: "Personnalisation & Lecture Épurée",
      subtitleEn: "Tailor your feed, customize your Morning Brief length, and read distraction-free.",
      subtitleFr: "Personnalisez votre flux, la durée du Morning Brief et profitez d’une lecture sans bruit.",
      items: [
        {
          badge: "01",
          titleEn: "For You & Keywords",
          titleFr: "Flux « Pour vous » & Mots-clés",
          descEn: "Follow or mute keywords, pick favorite topics, and set Morning Brief to 5–10 stories.",
          descFr: "Suivez ou masquez des mots-clés et réglez votre Morning Brief de 5 à 10 actualités."
        },
        {
          badge: "02",
          titleEn: "Full-Text Clean Reader",
          titleFr: "Lecteur complet épuré",
          descEn: "Expandable verbatim summaries with subtle READ tracking across the app.",
          descFr: "Résumés complets extensibles avec suivi des articles déjà lus."
        },
        {
          badge: "03",
          titleEn: "Sharper Clustering",
          titleFr: "Regroupement multi-sources",
          descEn: "Tighter story grouping across 80+ international and French outlets.",
          descFr: "Regroupement plus précis des sujets entre plus de 80 médias."
        }
      ]
    },
    {
      version: "V1.1",
      kickerEn: "V1.1 · LAUNCH",
      kickerFr: "V1.1 · LANCEMENT",
      titleEn: "Sift Editorial & Academic Lens",
      titleFr: "Spectre Éditorial & Recherche",
      subtitleEn: "The foundation of Sift: neutral multi-source news, political spectrum, and live academic papers.",
      subtitleFr: "Les fondations de Sift : actualités multi-sources, spectre politique et études scientifiques.",
      items: [
        {
          badge: "01",
          titleEn: "Left · Center · Right Spectrum",
          titleFr: "Spectre Gauche · Centre · Droite",
          descEn: "Compare how different outlets frame the same story with ownership & factuality context.",
          descFr: "Comparez le cadrage des médias avec actionnariat et fiabilité."
        },
        {
          badge: "02",
          titleEn: "OpenAlex & Crossref Papers",
          titleFr: "Études OpenAlex & Crossref",
          descEn: "Peer-reviewed academic research matched directly to news stories.",
          descFr: "Articles de recherche évalués par les pairs associés aux actualités."
        },
        {
          badge: "03",
          titleEn: "Reading Balance & Bookmarks",
          titleFr: "Équilibre de lecture & Favoris",
          descEn: "Track your personal media balance quietly in Saved.",
          descFr: "Suivez votre équilibre de lecture dans Enregistrés."
        }
      ]
    }
  ];

  function goToHistorySlide(idx) {
    historyIndex = Math.max(0, Math.min(UPDATE_RELEASES.length - 1, Number(idx) || 0));
    const track = document.getElementById("whats-new-track");
    if (track) {
      track.style.transform = `translate3d(-${historyIndex * 100}%, 0, 0)`;
    }
    document.querySelectorAll("#whats-new-track .onboarding-slide").forEach((el, i) => {
      el.classList.toggle("is-active", i === historyIndex);
    });
    document.querySelectorAll("#whats-new-dots .onboarding-dot").forEach((dot, i) => {
      dot.classList.toggle("active", i === historyIndex);
    });
    const prevBtn = document.getElementById("whats-new-prev");
    const nextBtn = document.getElementById("whats-new-continue");
    if (prevBtn) prevBtn.style.visibility = historyIndex > 0 ? "visible" : "hidden";
    if (nextBtn) {
      nextBtn.textContent = historyIndex >= UPDATE_RELEASES.length - 1
        ? tr("Done", "Terminer")
        : tr("Next", "Suivant");
    }
  }

  function openUpdateHistory(startIndex = 0) {
    const overlay = document.getElementById("whats-new-modal");
    const track = document.getElementById("whats-new-track");
    const dotsEl = document.getElementById("whats-new-dots");
    if (!overlay || !track) return;

    track.innerHTML = UPDATE_RELEASES.map((rel, idx) => `
      <article class="onboarding-slide" data-history-slide="${idx}">
        <div class="onboarding-badge" aria-hidden="true">
          <span style="font-family:var(--serif);font-size:15px;font-weight:700;">${escapeHTML(rel.version)}</span>
        </div>
        <div class="whats-new-kicker" style="margin-bottom:6px;">${escapeHTML(tr(rel.kickerEn, rel.kickerFr))}</div>
        <h2 class="onboarding-title">${escapeHTML(tr(rel.titleEn, rel.titleFr))}</h2>
        <p class="onboarding-desc">${escapeHTML(tr(rel.subtitleEn, rel.subtitleFr))}</p>
        <div class="onboarding-preview" style="text-align:left;">
          <div class="whats-new-list" style="margin:0;gap:12px;">
            ${rel.items.map((item) => `
              <div class="whats-new-item" style="padding:0;background:transparent;border:none;">
                <span class="whats-new-badge">${escapeHTML(item.badge)}</span>
                <div class="whats-new-copy">
                  <h4>${escapeHTML(tr(item.titleEn, item.titleFr))}</h4>
                  <p>${escapeHTML(tr(item.descEn, item.descFr))}</p>
                </div>
              </div>
            `).join("")}
          </div>
        </div>
      </article>
    `).join("");

    if (dotsEl) {
      dotsEl.innerHTML = UPDATE_RELEASES.map((rel, idx) =>
        `<button type="button" class="onboarding-dot" data-history-dot="${idx}" aria-label="${escapeHTML(rel.version)}"></button>`
      ).join("");
    }

    showAnimatedLayer(overlay);
    if (prefersReducedMotion()) {
      goToHistorySlide(startIndex);
    } else {
      requestAnimationFrame(() => {
        requestAnimationFrame(() => {
          goToHistorySlide(startIndex);
        });
      });
    }
  }

  function closeUpdateHistory() {
    const overlay = document.getElementById("whats-new-modal");
    if (overlay) hideAnimatedLayer(overlay, 280);
    try {
      localStorage.setItem(STORAGE_KEYS.whatsNewV15, "1");
    } catch {}
  }

  function openHemicycleMethodology() {
    const contextEl = document.getElementById("guide-story-context");
    const methodEl = document.getElementById("guide-methodology");
    const guideTitleEl = document.querySelector("#guide-modal .sheet-header h2");
    if (guideTitleEl) guideTitleEl.textContent = tr("Hemicycle Methodology", "Méthodologie · Hémicycle");
    const parties = state.politicsData?.parties || [];

    if (contextEl) {
      contextEl.innerHTML = `
        <div class="guide-context-block">
          <div class="micro-head">1. NOMENCLATURE EXACTE · VOTONS 2027</div>
          <p class="guide-context-text" style="margin-top:4px;">
            Chaque candidat reprend la classification exacte publiée sur votons-2027.fr/candidats : Extrême gauche (LO, LFI), Gauche radicale (PCF), Écologiste (EELV), Centre gauche (Place publique, La Convention), Centre (La France humaniste, Renaissance), Centre droit (Horizons), Droite (Nous France, LR, Nouvelle Énergie), Droite souverainiste (DLF) et Extrême droite (RN, Reconquête).
          </p>
        </div>
        <div class="guide-context-block" style="margin-top:10px;padding-top:10px;border-top:0.5px solid var(--hairline);">
          <div class="micro-head">2. ORDRE DANS L’HÉMICYCLE</div>
          <p class="guide-context-text" style="margin-top:4px;">
            Les 15 groupes sont disposés de gauche à droite sur l’hémicycle de l’Assemblée nationale selon cette nomenclature.
          </p>
        </div>
      `;
      contextEl.classList.remove("hidden");
    }

    if (methodEl) {
      methodEl.innerHTML = `
        <div class="lens-bar center"></div>
        <div style="width:100%;">
          <h4>Grille complète des ${parties.length} partis</h4>
          <div style="display:flex;flex-direction:column;gap:6px;margin-top:8px;">
            ${parties.map((p) => `
              <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;font-size:12.5px;padding:4px 0;border-bottom:0.5px solid var(--hairline);">
                <span style="display:inline-flex;align-items:center;gap:7px;">
                  <span class="bias-dot" style="background:${hemicyclePartyColor(p)};width:7px;height:7px;"></span>
                  <strong>${escapeHTML(p.shortName)}</strong>
                  <span style="color:var(--secondary);">${escapeHTML(p.leader || "")}</span>
                </span>
                <span style="font-weight:600;font-size:11.5px;color:var(--ink);white-space:nowrap;">${escapeHTML(p.spectrumLabel || "")}</span>
              </div>
            `).join("")}
          </div>
        </div>
      `;
    }

    openModal("guide-modal");
  }

  function openBiasGuide(story = null) {
    const contextEl = document.getElementById("guide-story-context");
    const methodEl = document.getElementById("guide-methodology");
    const guideTitleEl = document.querySelector("#guide-modal .sheet-header h2");
    if (guideTitleEl) guideTitleEl.textContent = tr("Editorial Lenses", "Grilles de lecture");
    const fr = state.language === "fr";
    const biasLabelsFr = {
      left: "Gauche",
      lean_left: "Centre gauche",
      center: "Centre",
      lean_right: "Centre droit",
      right: "Droite"
    };
    const labelFor = (b) => (fr ? (biasLabelsFr[b] || "Centre") : (BIAS_LABELS[b] || "Center"));

    if (contextEl) {
      if (story) {
        const vc = story.visionComparison || {};
        const placedBias = vc.placedBias || story.leadSource?.bias || "center";
        const sourceName = story.leadSource?.name || "";
        const dirEntry = state.outletDirectory?.[sourceName.toLowerCase()] || null;
        const baselineBias = dirEntry?.bias || story.leadSource?.bias || "center";
        const factuality = dirEntry?.factuality || story.leadSource?.factuality || "mostly_factual";
        const ownership = dirEntry?.ownership || story.leadSource?.ownership || "";

        const reason = vc.placementReason || vc.keyDifference || (
          placedBias !== baselineBias
            ? tr(
                `Placed in ${labelFor(placedBias)} for this specific article based on its framing, compared to ${sourceName}’s usual ${labelFor(baselineBias)} line.`,
                `Classé en ${labelFor(placedBias)} pour cet article précis selon son angle et ses formulations, par rapport à la ligne habituelle de ${sourceName} (${labelFor(baselineBias)}).`
              )
            : tr(
                `Placed in ${labelFor(placedBias)}: this article’s framing aligns with ${sourceName}’s usual ${labelFor(baselineBias)} editorial line.`,
                `Classé en ${labelFor(placedBias)} : l’angle de cet article suit la ligne éditoriale habituelle de ${sourceName} (${labelFor(baselineBias)}).`
              )
        );

        contextEl.innerHTML = `
          <div class="guide-context-block">
            <div class="micro-head">${tr("THIS ARTICLE · CASE-BY-CASE", "CET ARTICLE · AU CAS PAR CAS")}</div>
            <div class="guide-context-row">
              <span class="subtle-pill"><span class="bias-dot" style="background:${biasColorVar(placedBias)}"></span>${escapeHTML(labelFor(placedBias))}</span>
              ${placedBias !== baselineBias ? `<span class="guide-shift-note">${tr("Shifted from outlet baseline", "Décalé vs ligne habituelle")}</span>` : ""}
            </div>
            <p class="guide-context-text">${escapeHTML(reason)}</p>
          </div>
          <div class="guide-context-block" style="margin-top:10px;padding-top:10px;border-top:0.5px solid var(--hairline);">
            <div class="micro-head">${tr("OUTLET EDITORIAL LINE", "LIGNE HABITUELLE DU MÉDIA")}</div>
            <div class="guide-context-row">
              <strong>${escapeHTML(sourceName)}</strong>
              <span style="color:var(--tertiary);">·</span>
              <span class="subtle-pill"><span class="bias-dot" style="background:${biasColorVar(baselineBias)}"></span>${escapeHTML(labelFor(baselineBias))}</span>
              <span style="color:var(--tertiary);">·</span>
              <span class="subtle-pill">${escapeHTML(FACTUALITY_LABELS[factuality] || "Mostly Factual")}</span>
            </div>
            ${ownership ? `<p class="guide-context-meta">${tr("Ownership", "Actionnariat")} : ${escapeHTML(ownership)}</p>` : ""}
          </div>
        `;
        contextEl.classList.remove("hidden");
      } else {
        contextEl.innerHTML = "";
        contextEl.classList.add("hidden");
      }
    }

    if (methodEl) {
      methodEl.innerHTML = `
        <div class="lens-bar center"></div>
        <div>
          <h4>${tr("How Sift Places Outlets & Articles", "Comment Sift classe médias et articles")}</h4>
          <div class="micro-head">${tr("1. 5-POINT EDITORIAL GRID", "1. GRILLE EN 5 CRANS")}</div>
          <p>${tr(
            "Outlets are mapped on a 5-point scale (Left, Lean Left, Center, Lean Right, Right) based on recurring editorial choices, framing, ownership, and factuality.",
            "Les médias sont positionnés sur 5 crans (Gauche, Centre gauche, Centre, Centre droit, Droite) selon leur ligne éditoriale récurrente, leur actionnariat et leur fiabilité factuelle."
          )}</p>
          <div class="micro-head">${tr("2. ARTICLE-BY-ARTICLE PLACEMENT", "2. POSITIONNEMENT AU CAS PAR CAS")}</div>
          <p>${tr(
            "Each news item starts from its outlet’s baseline and is adjusted per article when its specific wording, sources, or angle leans more factual or more opinionated.",
            "Chaque article part de la ligne du journal puis est ajusté au cas par cas selon son angle précis, les faits mis en avant et le vocabulaire employé."
          )}</p>
        </div>
      `;
    }

    openModal("guide-modal");
  }

  function openModal(id) {
    const el = document.getElementById(id);
    showAnimatedLayer(el);
  }

  function closeModal(id) {
    const el = document.getElementById(id);
    hideAnimatedLayer(el, 280);
    if (id === "whats-new-modal") {
      try {
        localStorage.setItem(STORAGE_KEYS.whatsNewV15, "1");
      } catch {}
    }
  }

  function registerSW() {
    if ("serviceWorker" in navigator) {
      let swReloading = false;
      navigator.serviceWorker.addEventListener("controllerchange", () => {
        if (!swReloading) {
          swReloading = true;
          window.location.reload();
        }
      });
      navigator.serviceWorker.register("./sw.js").then((reg) => {
        reg.update().catch(() => {});
      }).catch(() => {});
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

  let feedbackState = { category: "feature", context: null };

  function getAnonInstallId() {
    try {
      let id = localStorage.getItem(STORAGE_KEYS.anonId);
      if (!id) {
        id = (crypto && crypto.randomUUID)
          ? crypto.randomUUID()
          : `pwa-${Math.random().toString(36).slice(2)}-${Date.now()}`;
        localStorage.setItem(STORAGE_KEYS.anonId, id);
      }
      return id;
    } catch {
      return `pwa-ephemeral-${Date.now()}`;
    }
  }

  function recordDailyActivePing() {
    const base = String(SIFT_TELEMETRY_URL || "").trim().replace(/\/+$/, "");
    if (!base) return;
    const todayUTC = new Date().toISOString().slice(0, 10);
    try {
      if (localStorage.getItem(STORAGE_KEYS.lastPingDate) === todayUTC) return;
    } catch {}
    const pingUrl = base.includes("script.google.com") ? base : `${base}/ping`;
    fetch(pingUrl, {
      method: "POST",
      headers: { "Content-Type": "text/plain;charset=utf-8" },
      body: JSON.stringify({ anonId: getAnonInstallId(), platform: "pwa", appVersion: "1.5" })
    }).then((res) => {
      if (res.ok) {
        try { localStorage.setItem(STORAGE_KEYS.lastPingDate, todayUTC); } catch {}
      }
    }).catch(() => {});
  }

  function openFeedbackModal(context = null) {
    feedbackState.context = context || null;
    const ctxBox = document.getElementById("feedback-context-box");
    const statusBox = document.getElementById("feedback-status");
    if (statusBox) {
      statusBox.classList.add("hidden");
      statusBox.innerHTML = "";
    }
    if (ctxBox) {
      if (context && context.title) {
        ctxBox.classList.remove("hidden");
        ctxBox.textContent = `${String(context.type || "item").toUpperCase()} · ${context.title}`;
      } else {
        ctxBox.classList.add("hidden");
        ctxBox.textContent = "";
      }
    }
    openModal("feedback-modal");
  }

  async function submitFeedbackTicket() {
    const titleEl = document.getElementById("feedback-title");
    const msgEl = document.getElementById("feedback-message");
    const contactEl = document.getElementById("feedback-contact");
    const statusBox = document.getElementById("feedback-status");
    const submitBtn = document.getElementById("feedback-submit-btn");
    const message = (msgEl?.value || "").trim();
    const title = (titleEl?.value || "").trim();
    const contact = (contactEl?.value || "").trim();
    if (message.length < 5) {
      if (statusBox) {
        statusBox.classList.remove("hidden");
        statusBox.textContent = tr(
          "Please write at least 5 characters.",
          "Merci d’écrire au moins 5 caractères."
        );
      }
      return;
    }
    if (submitBtn) submitBtn.disabled = true;
    const base = String(SIFT_TELEMETRY_URL || "").trim().replace(/\/+$/, "");
    let delivered = false;
    if (base) {
      try {
        const ticketUrl = base.includes("script.google.com") ? base : `${base}/ticket`;
        const res = await fetch(ticketUrl, {
          method: "POST",
          redirect: "follow",
          headers: { "Content-Type": "text/plain;charset=utf-8" },
          body: JSON.stringify({
            category: feedbackState.category,
            title,
            message,
            contact,
            platform: "pwa",
            appVersion: "1.5",
            language: state.settings?.language || "en",
            contextType: feedbackState.context?.type || "",
            contextTitle: feedbackState.context?.title || "",
            contextId: feedbackState.context?.id || ""
          })
        });
        const data = await res.json();
        if (res.ok && data.ok) {
          delivered = true;
          if (titleEl) titleEl.value = "";
          if (msgEl) msgEl.value = "";
          if (statusBox) {
            statusBox.classList.remove("hidden");
            statusBox.innerHTML = data.issueNumber
              ? tr(
                  `Ticket #${escapeHTML(String(data.issueNumber))} created. Thank you!`,
                  `Ticket #${escapeHTML(String(data.issueNumber))} créé. Merci !`
                )
              : tr(
                  "Ticket sent! Thank you for your feedback.",
                  "Ticket envoyé ! Merci pour votre retour."
                );
          }
        }
      } catch {}
    }
    if (!delivered) {
      const prefix = `[${feedbackState.category.toUpperCase()}]`;
      const issueTitle = title ? `${prefix} ${title}` : `${prefix} ${message.slice(0, 64)}`;
      const bodyLines = [message, "", "---", "Platform: PWA 1.6"];
      if (feedbackState.context) {
        bodyLines.push(`Context: ${feedbackState.context.type} — ${feedbackState.context.title} (${feedbackState.context.id})`);
      }
      if (contact) bodyLines.push(`Contact: ${contact}`);
      const url = `${SIFT_GITHUB_ISSUES_URL}?title=${encodeURIComponent(issueTitle)}&body=${encodeURIComponent(bodyLines.join("\n"))}&labels=${encodeURIComponent(`feedback,pwa,${feedbackState.category}`)}`;
      if (!base) {
        try {
          window.open(url, "_blank", "noopener");
        } catch {}
      }
      if (statusBox) {
        statusBox.classList.remove("hidden");
        statusBox.innerHTML = `<div style="display:flex;flex-direction:column;gap:8px;"><span>${escapeHTML(tr(
          "Your ticket is ready to submit on GitHub:",
          "Votre ticket est prêt à être envoyé sur GitHub :"
        ))}</span><a href="${escapeHTML(url)}" target="_blank" rel="noopener" class="pill-cta" style="justify-content:center;text-decoration:none;">${escapeHTML(tr(
          "Open pre-filled GitHub ticket ↗",
          "Ouvrir le ticket pré-rempli sur GitHub ↗"
        ))}</a></div>`;
      }
    }
    if (submitBtn) submitBtn.disabled = false;
  }

  try {
    const prevOpens = parseInt(localStorage.getItem(STORAGE_KEYS.openCount) || "0", 10) || 0;
    state.openCount = prevOpens + 1;
    localStorage.setItem(STORAGE_KEYS.openCount, String(state.openCount));
  } catch {
    state.openCount = 1;
  }
  applyTheme();
  setupInstallBanner();
  wireEvents();
  recordDailyActivePing();
  registerSW();
  renderAll();
  handleInitialHash();
  try {
    if (localStorage.getItem(STORAGE_KEYS.onboardingDone) !== "1") {
      localStorage.setItem(STORAGE_KEYS.whatsNewV15, "1");
    } else if (localStorage.getItem(STORAGE_KEYS.whatsNewV15) !== "1") {
      localStorage.setItem(STORAGE_KEYS.whatsNewV15, "1");
      openUpdateHistory(0);
    }
  } catch {}
  renderWelcomeTourHeader();
  loadOutletDirectory();
  loadFeed(false);
  if (location.hash.startsWith("#politics") || location.hash.startsWith("#proposal-") || location.hash === "#quiz") {
    loadPolitics();
  } else {
    setTimeout(() => {
      if (!state.politicsData) loadPolitics();
    }, 3500);
  }

  setInterval(() => loadFeed(false), 15 * 60 * 1000);
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "visible") {
      loadFeed(false);
    }
  });
})();
