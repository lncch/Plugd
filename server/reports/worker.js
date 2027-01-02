// Plugd's report server (Cloudflare Worker). The app posts here (Sources/Report.swift);
// reports land as issues in the private repo lncch/plugd-reports, and problems and ideas email the owner.
const REPO = "lncch/plugd-reports";
const MAX_BODY = 2 * 1024 * 1024;
const LINKS = ["usb", "bluetooth", "wifi"];

const fail = (status, error) => ({ ok: false, status, error });
// Lengths count Unicode code points, as the app does (Arabic with vowel marks is 2 UTF-16 units a letter).
// A code point is at most 2 units, so a longer string is refused before spreading it (slow for megabytes).
const str = (v, max) => typeof v === "string" && v.length <= 2 * max && [...v].length <= max;

/** Checks a request body. Returns { ok: true, report } with only the known fields, or { ok: false, status, error }. */
export function check(raw, size) {
  if (size > MAX_BODY) return fail(413, "too big");
  let r;
  try { r = JSON.parse(raw); } catch { return fail(400, "not JSON"); }
  if (!r || typeof r !== "object") return fail(400, "not an object");
  if (!["problem", "worked", "idea"].includes(r.kind)) return fail(400, "kind");
  if (r.kind !== "worked" && !(str(r.text, 5000) && r.text.trim())) return fail(400, "text");
  if (r.text != null && !str(r.text, 5000)) return fail(400, "text");
  // Not checked further: Plugd 0.4.4 and older send typos, and the report matters more. It shows as code, so it can't do anything.
  if (r.email != null && !str(r.email, 200)) return fail(400, "email");
  const a = r.app;
  if (!a || !["version", "build", "macos", "arch"].every((k) => str(a[k], 20))) return fail(400, "app");
  const report = { kind: r.kind, app: { version: a.version, build: a.build, macos: a.macos, arch: a.arch } };
  if (r.text != null) report.text = r.text;
  if (r.email != null) report.email = r.email;
  if (r.car != null) {
    const { model, year } = r.car;
    if (!(typeof model === "string" && /^[A-Za-z0-9 .+\/-]{2,40}$/.test(model))) return fail(400, "car model");
    if (year != null && !(typeof year === "string" && /^\d{4}$/.test(year) && +year >= 1996 && +year <= 2030)) return fail(400, "car year");
    report.car = { model, year: year ?? null };
  }
  if (r.adapter != null) {
    const { name, chip, version, link } = r.adapter;
    if (link != null && !LINKS.includes(link)) return fail(400, "adapter link");
    if ((name != null && !str(name, 60)) || (chip != null && !str(chip, 60)) || (version != null && !str(version, 60))) return fail(400, "adapter");
    report.adapter = { name: name ?? null, chip: chip ?? null, version: version ?? null, link: link ?? null };
  }
  if (r.log != null) {
    if (typeof r.log !== "string" || r.log.length > MAX_BODY) return fail(400, "log");
    report.log = r.log;
  }
  return { ok: true, report };
}

// User text goes inside a ~~~~ fence. Table cells lose | ` and line breaks and show as code, so they can't mention anyone,
// link, show a picture or break the layout.
const cell = (s) => String(s).replace(/[|`\r\n]+/g, " ").trim();
const code = (s) => (cell(s) ? "`" + cell(s) + "`" : "none");
const fence = (s) => "~~~~text\n" + s.replace(/~{4,}/g, "~~~") + "\n~~~~";

/** The issue for a checked report. `logPath` is the repo path of the saved log, or null. */
export function issueFor(r, logPath) {
  const app = `Plugd ${r.app.version} (${r.app.build}), macOS ${r.app.macos}, ${r.app.arch}`;
  const ad = r.adapter ? [r.adapter.link, r.adapter.chip, r.adapter.version].filter(Boolean).join(" ") : "none";
  const named = r.adapter?.name?.trim() ? `| Adapter name | ${code(r.adapter.name)} |\n` : "";
  if (r.kind === "worked") {
    const car = r.car ? [r.car.model, r.car.year].filter(Boolean).join(" ") : "unknown car";
    return {
      title: `Worked: ${car} · ${r.adapter?.link ?? "unknown"}`,
      body: `| | |\n|---|---|\n| App | ${code(app)} |\n| Adapter | ${code(ad)} |\n${named}`.trimEnd(),
      labels: ["worked"],
    };
  }
  const line = r.text.trim().split(/\r?\n/).map(cell).find(Boolean) || "(no title)";
  const first = [...line];   // code points, so an emoji is never cut in half
  const title = first.length > 60 ? first.slice(0, 60).join("") + "…" : first.join("");
  const reply = `| Reply to | ${r.email?.trim() ? code(r.email) : "no email given"} |`;
  if (r.kind === "idea") {
    return { title: `Idea: ${title}`, body: fence(r.text) + `\n\n| | |\n|---|---|\n| App | ${code(app)} |\n${reply}`, labels: ["idea"] };
  }
  return {
    title: `Problem: ${title}`,
    body: fence(r.text) + "\n\n| | |\n|---|---|\n"
      + `| App | ${code(app)} |\n| Adapter | ${code(ad)} |\n${named}`
      + `${reply}\n`
      + `| Log | ${logPath ? `[${logPath}](../blob/main/${logPath})` : "not included"} |`,
    labels: ["problem"],
  };
}

export function base64(text) {
  const bytes = new TextEncoder().encode(text);
  if (bytes.toBase64) return bytes.toBase64();   // native, far less CPU than the loop
  let bin = "";
  for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(bin);
}

async function gh(env, method, path, body) {
  const res = await fetch("https://api.github.com" + path, {
    method,
    headers: {
      Authorization: `Bearer ${env.GITHUB_TOKEN}`,
      Accept: "application/vnd.github+json",
      "X-GitHub-Api-Version": "2022-11-28",
      "User-Agent": "plugd-reports",
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`GitHub ${method} ${path}: ${res.status}`);
  return res.json();
}

/** The rate-limit key: an IPv4 address, or an IPv6 address's /64 network (one home or phone gets a whole /64). */
export function senderKey(ip) {
  if (!ip || !ip.includes(":")) return ip || "unknown";
  const [head, tail = ""] = ip.split("::");
  const h = head ? head.split(":") : [], t = tail ? tail.split(":") : [];
  const full = ip.includes("::") ? [...h, ...Array(Math.max(0, 8 - h.length - t.length)).fill("0"), ...t] : h;
  return full.slice(0, 4).map((g) => g.toLowerCase().replace(/^0+(?=.)/, "")).join(":") + "::/64";
}

const json = (obj, status = 200) => new Response(JSON.stringify(obj), { status, headers: { "Content-Type": "application/json" } });

// Content-Length can be left out or wrong, so count while reading and stop at the limit. null: too big.
async function readBody(req) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req.body ?? []) {
    // +3: a byte order mark is not part of the text, and check() measures the text.
    if ((size += chunk.byteLength) > MAX_BODY + 3) return null;
    chunks.push(chunk);
  }
  return new Response(new Blob(chunks)).text();   // decoded the same way as req.text()
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (req.method !== "POST" || url.pathname !== "/report") return json({ ok: false, error: "not found" }, 404);
    // JSON only: a web page can't post JSON across sites without a preflight (OPTIONS gets 404), so it can't
    // make its visitors send reports. Checked before the rate limits so junk doesn't use them up.
    const type = (req.headers.get("Content-Type") ?? "").split(";")[0].trim().toLowerCase();
    if (type !== "application/json") return json({ ok: false, error: "send JSON" }, 415);
    // Per sender, and a cap for everyone together, so a flood can't fill the repo or use up the GitHub token.
    for (const [limiter, key] of [[env.RATE, senderKey(req.headers.get("CF-Connecting-IP"))], [env.RATE_ALL, "all"]]) {
      if (limiter && !(await limiter.limit({ key })).success) return json({ ok: false, error: "too many reports, try again in a minute" }, 429);
    }
    if (Number(req.headers.get("Content-Length") ?? 0) > MAX_BODY) return json({ ok: false, error: "too big" }, 413);
    const raw = await readBody(req);
    if (raw === null) return json({ ok: false, error: "too big" }, 413);
    const c = check(raw, new TextEncoder().encode(raw).length);
    if (!c.ok) return json({ ok: false, error: c.error }, c.status);
    const r = c.report;
    try {
      const id = new Date().toISOString().replace(/\D/g, "").slice(0, 14) + "-" + crypto.randomUUID().slice(0, 6);
      let logPath = null;
      if (r.kind === "problem" && r.log) {
        logPath = `reports/${id.slice(0, 4)}-${id.slice(4, 6)}/${id}.txt`;
        await gh(env, "PUT", `/repos/${REPO}/contents/${logPath}`, { message: `Report ${id}`, content: base64(r.log) });
      }
      const issue = issueFor(r, logPath);
      const made = await gh(env, "POST", `/repos/${REPO}/issues`, issue);
      if (r.kind === "worked") {
        await gh(env, "PATCH", `/repos/${REPO}/issues/${made.number}`, { state: "closed" });
      } else if (env.EMAIL && env.NOTIFY_TO) {
        // Issues made with the owner's own token don't notify the owner, so email.
        try {
          await env.EMAIL.send({ to: env.NOTIFY_TO, from: "reports@almoayyad.dev", subject: issue.title, text: `${made.html_url}\n\n${r.text}` });
        } catch (e) {
          console.log("email failed:", e.message);
        }
      }
      return json({ ok: true });
    } catch (e) {
      console.log(e.message);
      return json({ ok: false, error: "could not save the report" }, 502);
    }
  },
};
