/**
 * Sift Telemetry & Feedback Ticket Relay (Cloudflare Worker)
 *
 * Endpoints:
 *   POST /ticket -> Creates a GitHub Issue labeled `feedback` + platform + category
 *   POST /ping   -> Logs an anonymous daily active user (anonId + platform) in KV
 *   GET  /stats  -> Returns 24h / 7d / 30d / 90d / all-time unique user counts & 30d series
 */

const ALLOWED_CATEGORIES = new Set(["bug", "feature", "content", "ux", "other"]);
const ALLOWED_PLATFORMS = new Set(["ios", "pwa"]);

function corsHeaders(origin = "*") {
  return {
    "Access-Control-Allow-Origin": origin || "*",
    "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type",
    "Access-Control-Max-Age": "86400",
  };
}

function jsonResponse(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      ...corsHeaders(),
    },
  });
}

function isoDateUTC(offsetDays = 0) {
  const d = new Date(Date.now() + offsetDays * 86400_000);
  return d.toISOString().slice(0, 10);
}

async function sha256Short(input) {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(input));
  return Array.from(new Uint8Array(buf).slice(0, 8))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

async function handlePing(request, env) {
  if (!env.SIFT_STATS) {
    return jsonResponse({ ok: false, error: "KV namespace SIFT_STATS not bound" }, 500);
  }
  let body;
  try {
    body = await request.json();
  } catch {
    return jsonResponse({ ok: false, error: "Invalid JSON" }, 400);
  }

  const rawAnonId = String(body?.anonId || "").trim();
  const platform = String(body?.platform || "").toLowerCase();
  if (rawAnonId.length < 8 || rawAnonId.length > 96 || !ALLOWED_PLATFORMS.has(platform)) {
    return jsonResponse({ ok: false, error: "Invalid anonId or platform" }, 400);
  }

  const hashedId = await sha256Short(`${platform}:${rawAnonId}`);
  const today = isoDateUTC(0);
  const dayKey = `day:${today}`;

  const existingRaw = await env.SIFT_STATS.get(dayKey);
  const dayData = existingRaw ? JSON.parse(existingRaw) : { ios: [], pwa: [] };
  if (!Array.isArray(dayData[platform])) dayData[platform] = [];

  let isNewToday = false;
  if (!dayData[platform].includes(hashedId)) {
    dayData[platform].push(hashedId);
    isNewToday = true;
    await env.SIFT_STATS.put(dayKey, JSON.stringify(dayData), {
      expirationTtl: 120 * 86400,
    });
  }

  // Track all-time unique users compactly
  const allTimeRaw = await env.SIFT_STATS.get("alltime:users");
  const allTime = allTimeRaw ? JSON.parse(allTimeRaw) : { ios: [], pwa: [] };
  if (!Array.isArray(allTime[platform])) allTime[platform] = [];
  if (!allTime[platform].includes(hashedId)) {
    allTime[platform].push(hashedId);
    await env.SIFT_STATS.put("alltime:users", JSON.stringify(allTime));
  }

  return jsonResponse({ ok: true, date: today, recorded: isNewToday });
}

async function handleStats(env) {
  if (!env.SIFT_STATS) {
    return jsonResponse({ ok: false, error: "KV namespace SIFT_STATS not bound" }, 500);
  }

  const dates90 = [];
  for (let i = 89; i >= 0; i--) {
    dates90.push(isoDateUTC(-i));
  }

  const dayEntries = await Promise.all(
    dates90.map(async (date) => {
      const raw = await env.SIFT_STATS.get(`day:${date}`);
      const parsed = raw ? JSON.parse(raw) : { ios: [], pwa: [] };
      return {
        date,
        ios: Array.isArray(parsed.ios) ? parsed.ios : [],
        pwa: Array.isArray(parsed.pwa) ? parsed.pwa : [],
      };
    })
  );

  function aggregateWindow(days) {
    const slice = dayEntries.slice(-days);
    const iosSet = new Set();
    const pwaSet = new Set();
    for (const entry of slice) {
      entry.ios.forEach((id) => iosSet.add(id));
      entry.pwa.forEach((id) => pwaSet.add(id));
    }
    const allSet = new Set([...iosSet, ...pwaSet]);
    return {
      total: allSet.size,
      ios: iosSet.size,
      pwa: pwaSet.size,
    };
  }

  const allTimeRaw = await env.SIFT_STATS.get("alltime:users");
  const allTime = allTimeRaw ? JSON.parse(allTimeRaw) : { ios: [], pwa: [] };
  const allTimeIos = new Set(Array.isArray(allTime.ios) ? allTime.ios : []);
  const allTimePwa = new Set(Array.isArray(allTime.pwa) ? allTime.pwa : []);
  const allTimeTotal = new Set([...allTimeIos, ...allTimePwa]);

  const ticketsTotal = Number((await env.SIFT_STATS.get("tickets:count")) || "0");

  const dailySeries = dayEntries.slice(-30).map((entry) => {
    const uniq = new Set([...entry.ios, ...entry.pwa]);
    return {
      date: entry.date,
      total: uniq.size,
      ios: entry.ios.length,
      pwa: entry.pwa.length,
    };
  });

  return jsonResponse({
    generatedAt: new Date().toISOString(),
    timelines: {
      last24h: aggregateWindow(1),
      last7d: aggregateWindow(7),
      last30d: aggregateWindow(30),
      last90d: aggregateWindow(90),
      allTime: {
        total: allTimeTotal.size,
        ios: allTimeIos.size,
        pwa: allTimePwa.size,
      },
    },
    ticketsTotal,
    dailySeries,
  });
}

async function handleTicket(request, env) {
  if (!env.GITHUB_TOKEN) {
    return jsonResponse({ ok: false, error: "GITHUB_TOKEN secret not configured" }, 500);
  }

  // Basic anti-spam rate limit: max 5 tickets per IP per hour
  if (env.SIFT_STATS) {
    const clientIP = request.headers.get("CF-Connecting-IP") || "unknown";
    const ipHash = await sha256Short(`rl:${clientIP}`);
    const rlKey = `rl:ticket:${ipHash}`;
    const current = Number((await env.SIFT_STATS.get(rlKey)) || "0");
    if (current >= 5) {
      return jsonResponse({ ok: false, error: "Rate limit exceeded. Try again later." }, 429);
    }
    await env.SIFT_STATS.put(rlKey, String(current + 1), { expirationTtl: 3600 });
  }

  let body;
  try {
    body = await request.json();
  } catch {
    return jsonResponse({ ok: false, error: "Invalid JSON" }, 400);
  }

  const categoryRaw = String(body?.category || "other").toLowerCase();
  const category = ALLOWED_CATEGORIES.has(categoryRaw) ? categoryRaw : "other";
  const platformRaw = String(body?.platform || "pwa").toLowerCase();
  const platform = ALLOWED_PLATFORMS.has(platformRaw) ? platformRaw : "pwa";

  const titleInput = String(body?.title || "").trim().slice(0, 120);
  const message = String(body?.message || "").trim().slice(0, 4000);
  if (message.length < 5) {
    return jsonResponse({ ok: false, error: "Message is too short" }, 400);
  }

  const appVersion = String(body?.appVersion || "unknown").trim().slice(0, 32);
  const language = String(body?.language || "unknown").trim().slice(0, 16);
  const contextType = String(body?.contextType || "").trim().slice(0, 40);
  const contextTitle = String(body?.contextTitle || "").trim().slice(0, 180);
  const contextId = String(body?.contextId || "").trim().slice(0, 120);
  const contact = String(body?.contact || "").trim().slice(0, 120);

  const categoryLabelMap = {
    bug: "Bug",
    feature: "Feature",
    content: "Content / Bias",
    ux: "UX / UI",
    other: "Feedback",
  };
  const issueTitle = titleInput
    ? `[${categoryLabelMap[category]}] ${titleInput}`
    : `[${categoryLabelMap[category]}] ${message.split("\n")[0].slice(0, 72)}`;

  const lines = [
    `### User Feedback (${platform.toUpperCase()})`,
    "",
    message,
    "",
    "---",
    "### Metadata",
    `- **Category:** \`${category}\``,
    `- **Platform:** \`${platform}\``,
    `- **App Version:** \`${appVersion}\``,
    `- **Language:** \`${language}\``,
  ];
  if (contextType || contextTitle || contextId) {
    lines.push(`- **Context:** ${contextType || "item"} — ${contextTitle || contextId} (\`${contextId || "-"}\`)`);
  }
  if (contact) {
    lines.push(`- **Contact:** ${contact}`);
  }

  const owner = env.GITHUB_OWNER || "xeroxprv";
  const repo = env.GITHUB_REPO || "Sift";

  const ghResp = await fetch(`https://api.github.com/repos/${owner}/${repo}/issues`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${env.GITHUB_TOKEN}`,
      Accept: "application/vnd.github+json",
      "User-Agent": "sift-telemetry-worker",
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      title: issueTitle,
      body: lines.join("\n"),
      labels: ["feedback", platform, category],
    }),
  });

  if (!ghResp.ok) {
    const errText = await ghResp.text();
    return jsonResponse(
      { ok: false, error: "GitHub API error", detail: errText.slice(0, 300) },
      502
    );
  }

  const issue = await ghResp.json();

  if (env.SIFT_STATS) {
    const count = Number((await env.SIFT_STATS.get("tickets:count")) || "0") + 1;
    await env.SIFT_STATS.put("tickets:count", String(count));
  }

  return jsonResponse({
    ok: true,
    issueNumber: issue.number,
    issueUrl: issue.html_url,
  });
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: corsHeaders() });
    }

    const url = new URL(request.url);
    if (url.pathname === "/ping" && request.method === "POST") {
      return handlePing(request, env);
    }
    if (url.pathname === "/ticket" && request.method === "POST") {
      return handleTicket(request, env);
    }
    if (url.pathname === "/stats" && request.method === "GET") {
      return handleStats(env);
    }

    return jsonResponse({
      ok: true,
      service: "sift-telemetry",
      endpoints: ["POST /ping", "POST /ticket", "GET /stats"],
    });
  },
};
