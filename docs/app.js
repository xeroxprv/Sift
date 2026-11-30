(() => {
  "use strict";

  const STORAGE_KEYS = {
    feedCache: "sift.pwa.feedCache.v2",
    saved: "sift.pwa.savedStories.v1",
    balance: "sift.pwa.readingBalance.v1",
    settings: "sift.pwa.settings.v1",
    installDismissed: "sift.pwa.installDismissed.v1",
    briefDate: "sift.pwa.briefDate.v1",
    briefReadIds: "sift.pwa.briefReadIds.v1"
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
    generatedAt: "",
    activeTab: "today",
    filter: "All",
    searchQuery: "",
    searchAngle: "All",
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

    const q = state.searchQuery.trim().toLowerCase();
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

    const list = document.getElementById("search-list");
    if (!results.length) {
      list.innerHTML = `
        <div class="empty-state">
          <h3>No matching stories</h3>
          <p>Try another keyword or perspective filter.</p>
        </div>
      `;
    } else {
      renderStoryList(list, results, false);
    }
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
    return state.stories.find((s) => s.id === id) || state.savedStories.find((s) => s.id === id);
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

  function openStory(id, pushHistory = true) {
    const story = findStory(id);
    if (!story) return;
    state.activeStoryId = id;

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

    const allSourcesHTML = (story.articles || []).length > 1
      ? `
        <div class="section-block">
          <div class="section-header">
            <span class="section-title">ALL SOURCES (${story.articles.length})</span>
          </div>
          <div>
            ${story.articles.map((art) => `
              <a class="source-row" href="${escapeHTML(art.url)}" target="_blank" rel="noopener" data-read-bias="${escapeHTML(art.source?.bias || "center")}">
                <div style="min-width:0;flex:1;">
                  <div class="source-row-top">
                    <span class="bias-dot" style="background:${biasColorVar(art.source?.bias)}"></span>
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
            `).join("")}
          </div>
        </div>
      `
      : "";

    container.innerHTML = `
      <div class="story-meta">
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
    searchInput.addEventListener("input", () => {
      state.searchQuery = searchInput.value;
      searchClear.classList.toggle("hidden", !searchInput.value);
      renderSearch();
    });
    searchClear.addEventListener("click", () => {
      searchInput.value = "";
      state.searchQuery = "";
      searchClear.classList.add("hidden");
      renderSearch();
    });

    document.body.addEventListener("click", (e) => {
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

  applyTheme();
  setupInstallBanner();
  wireEvents();
  registerSW();
  renderAll();
  loadFeed(false);

  setInterval(() => loadFeed(false), 15 * 60 * 1000);
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "visible") {
      loadFeed(false);
    }
  });
})();
