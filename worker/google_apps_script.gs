/**
 * Sift Telemetry & Feedback Relay — Google Apps Script (100% Free, No Billing Card)
 *
 * Setup (2 min):
 * 1. Open your "Sift — Telemetry & Stats" Google Sheet -> Extensions -> Apps Script -> paste this file.
 * 2. Project Settings -> Script Properties -> add `GITHUB_TOKEN`
 *    (fine-grained PAT with Issues: Read & Write on xeroxprv/Sift ONLY).
 * 3. Deploy -> New deployment -> Web app -> Execute as: Me -> Who has access: Anyone.
 * 4. Copy the Web App URL (`https://script.google.com/macros/s/.../exec`) into:
 *    - `SIFT_TELEMETRY_URL` in docs/app.js
 *    - `TelemetryConfig.workerBaseURL` in ios/Sift/Services/FeedbackService.swift
 *    - GitHub Actions repository variable `SIFT_TELEMETRY_URL`
 */

const GITHUB_OWNER = "xeroxprv";
const GITHUB_REPO = "Sift";

function getOrCreateSheet(name, headers) {
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  let sheet = ss.getSheetByName(name);
  if (!sheet) {
    sheet = ss.insertSheet(name);
    if (headers && headers.length) sheet.appendRow(headers);
  }
  return sheet;
}

function jsonOut(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}

function doPost(e) {
  let body = {};
  try {
    body = JSON.parse((e && e.postData && e.postData.contents) || "{}");
  } catch (err) {
    return jsonOut({ ok: false, error: "Invalid JSON" });
  }

  if (body.message) {
    return handleTicket(body);
  }
  return handlePing(body);
}

function handlePing(body) {
  const anonId = String(body.anonId || "").trim();
  const platform = String(body.platform || "pwa").toLowerCase();
  if (anonId.length < 8 || (platform !== "ios" && platform !== "pwa")) {
    return jsonOut({ ok: false, error: "Invalid anonId or platform" });
  }

  const today = new Date().toISOString().slice(0, 10);
  const sheet = getOrCreateSheet("Pings", ["date", "platform", "anonId"]);
  const rows = sheet.getDataRange().getValues();
  const exists = rows.some((r, idx) => idx > 0 && String(r[0]).slice(0, 10) === today && r[1] === platform && r[2] === anonId);
  if (!exists) {
    sheet.appendRow([today, platform, anonId]);
  }
  return jsonOut({ ok: true, date: today, recorded: !exists });
}

function handleTicket(body) {
  const token = PropertiesService.getScriptProperties().getProperty("GITHUB_TOKEN");
  const category = String(body.category || "other").toLowerCase();
  const platform = String(body.platform || "pwa").toLowerCase();
  const message = String(body.message || "").trim().slice(0, 4000);
  if (message.length < 5) return jsonOut({ ok: false, error: "Message too short" });

  const titleInput = String(body.title || "").trim().slice(0, 120);
  const issueTitle = titleInput
    ? `[${category.toUpperCase()}] ${titleInput}`
    : `[${category.toUpperCase()}] ${message.split("\n")[0].slice(0, 72)}`;

  let issueNumber = "";
  let issueUrl = "";

  if (token) {
    const issueBody = [
      `### User Feedback (${platform.toUpperCase()})`,
      "",
      message,
      "",
      "---",
      `- **Category:** \`${category}\``,
      `- **Platform:** \`${platform}\``,
      `- **Version:** \`${body.appVersion || "1.5"}\``,
      body.contextTitle ? `- **Context:** ${body.contextType || "item"} — ${body.contextTitle}` : "",
      body.contact ? `- **Contact:** ${body.contact}` : "",
    ].filter(Boolean).join("\n");

    const res = UrlFetchApp.fetch(`https://api.github.com/repos/${GITHUB_OWNER}/${GITHUB_REPO}/issues`, {
      method: "post",
      contentType: "application/json",
      headers: {
        Authorization: `Bearer ${token}`,
        Accept: "application/vnd.github+json",
      },
      payload: JSON.stringify({
        title: issueTitle,
        body: issueBody,
        labels: ["feedback", platform, category],
      }),
      muteHttpExceptions: true,
    });
    const code = res.getResponseCode();
    if (code >= 200 && code < 300) {
      const data = JSON.parse(res.getContentText() || "{}");
      issueNumber = data.number || "";
      issueUrl = data.html_url || "";
    }
  }

  const ticketsSheet = getOrCreateSheet("Tickets", ["timestamp", "category", "platform", "title", "message", "contact", "issueNumber", "issueUrl", "context"]);
  ticketsSheet.appendRow([
    new Date().toISOString(),
    category,
    platform,
    issueTitle,
    message,
    body.contact || "",
    issueNumber,
    issueUrl,
    body.contextTitle || "",
  ]);

  return jsonOut({ ok: true, savedToSheet: true, issueNumber, issueUrl });
}

function doGet() {
  const sheet = getOrCreateSheet("Pings", ["date", "platform", "anonId"]);
  const rows = sheet.getDataRange().getValues().slice(1);
  const ticketsSheet = getOrCreateSheet("Tickets", ["timestamp", "category", "platform", "title", "issueNumber", "issueUrl", "context"]);
  const ticketsTotal = Math.max(0, ticketsSheet.getLastRow() - 1);
  const now = Date.now();
  const dayMs = 86400000;

  function windowStats(days) {
    const cutoff = new Date(now - days * dayMs).toISOString().slice(0, 10);
    const ios = new Set();
    const pwa = new Set();
    rows.forEach(([d, plat, id]) => {
      const ds = String(d).slice(0, 10);
      if (days === 0 || ds >= cutoff) {
        if (plat === "ios") ios.add(id);
        else pwa.add(id);
      }
    });
    const total = new Set([...ios, ...pwa]);
    return { total: total.size, ios: ios.size, pwa: pwa.size };
  }

  // Build 30-day daily series for SVG / Sheets / Web charts
  const byDay = {};
  for (let i = 29; i >= 0; i--) {
    const d = new Date(now - i * dayMs).toISOString().slice(0, 10);
    byDay[d] = { ios: new Set(), pwa: new Set() };
  }
  rows.forEach(([d, plat, id]) => {
    const ds = String(d).slice(0, 10);
    if (byDay[ds]) {
      if (plat === "ios") byDay[ds].ios.add(id);
      else byDay[ds].pwa.add(id);
    }
  });
  const dailySeries = Object.keys(byDay).sort().map((date) => {
    const iosSet = byDay[date].ios;
    const pwaSet = byDay[date].pwa;
    const totalSet = new Set([...iosSet, ...pwaSet]);
    return { date, total: totalSet.size, ios: iosSet.size, pwa: pwaSet.size };
  });

  return jsonOut({
    generatedAt: new Date().toISOString(),
    timelines: {
      last24h: windowStats(1),
      last7d: windowStats(7),
      last30d: windowStats(30),
      last90d: windowStats(90),
      allTime: windowStats(0),
    },
    ticketsTotal,
    dailySeries,
  });
}


// ==================== 24/7 RELIABLE GITHUB FEED TRIGGERS ($0 GOOGLE CLOUD) ====================
// Optional setup (works 24/7 even when your Mac is off):
// 1. In Apps Script -> Project Settings -> Script Properties, add:
//      GITHUB_PAT = <fine-grained GitHub PAT with Actions: Read & Write on xeroxprv/Sift>
// 2. Run installFeedTriggers() once from the Apps Script editor.

function triggerSiftFeed() {
  const token = PropertiesService.getScriptProperties().getProperty("GITHUB_PAT");
  if (!token) {
    Logger.log("GITHUB_PAT not set in Script Properties; skipping dispatch.");
    return;
  }
  const url = "https://api.github.com/repos/xeroxprv/Sift/actions/workflows/update_feed.yml/dispatches";
  const res = UrlFetchApp.fetch(url, {
    method: "post",
    contentType: "application/json",
    headers: {
      Authorization: "Bearer " + token,
      Accept: "application/vnd.github+json",
      "X-GitHub-Api-Version": "2022-11-28",
    },
    payload: JSON.stringify({ ref: "main", inputs: { force: "false" } }),
    muteHttpExceptions: true,
  });
  Logger.log("GitHub dispatch status: " + res.getResponseCode());
}

function installFeedTriggers() {
  // Remove previous triggerSiftFeed triggers to avoid duplicates
  ScriptApp.getProjectTriggers().forEach((t) => {
    if (t.getHandlerFunction() === "triggerSiftFeed") {
      ScriptApp.deleteTrigger(t);
    }
  });
  // 6 daily triggers in script timezone (Europe/Paris: 07h, 10h, 12h, 15h, 18h, 20h)
  const hours = [7, 10, 12, 15, 18, 20];
  hours.forEach((h) => {
    ScriptApp.newTrigger("triggerSiftFeed")
      .timeBased()
      .everyDays(1)
      .atHour(h)
      .nearMinute(23)
      .create();
  });
  Logger.log("Installed 6 daily Sift feed triggers at hours: " + hours.join(", "));
}
