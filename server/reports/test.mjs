// node --test server/reports/test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import worker, { check, issueFor, senderKey } from "./worker.js";

const app = { version: "0.3.9", build: "14", macos: "15.2.0", arch: "arm64" };
const body = (o) => JSON.stringify(o);
const ok = (o) => { const c = check(body(o), body(o).length); assert.ok(c.ok, c.error); return c.report; };
const bad = (o, error) => { const c = check(body(o), body(o).length); assert.equal(c.ok, false); assert.equal(c.error, error); };

test("check accepts a worked answer and keeps only known fields", () => {
  const r = ok({ kind: "worked", app, car: { model: "Ford Focus", year: "2018" }, adapter: { link: "usb", chip: "FTDI" }, extra: "x" });
  assert.deepEqual(Object.keys(r).sort(), ["adapter", "app", "car", "kind"]);
});

test("check rejects bad input", () => {
  assert.equal(check("{}", 3 * 1024 * 1024).status, 413);
  bad({ kind: "problem", app, text: "   " }, "text");
  bad({ kind: "problem", app, text: "x".repeat(5001) }, "text");
  bad({ kind: "spam", app }, "kind");
  bad({ kind: "worked" }, "app");
  bad({ kind: "worked", app, car: { model: "<script>", year: "2018" } }, "car model");
  bad({ kind: "worked", app, car: { model: "Ford Focus", year: "1990" } }, "car year");
  bad({ kind: "worked", app, adapter: { link: "serial" } }, "adapter link");
  bad({ kind: "problem", app, text: "x", email: "a".repeat(201) }, "email");
  assert.equal(check("not json", 8).error, "not JSON");
});

test("check counts code points and allows + and / in models", () => {
  ok({ kind: "problem", app, text: "\u0645\u064E".repeat(2500) });   // Arabic letter + vowel mark, 5000 code points
  ok({ kind: "worked", app, car: { model: "Ford Ka+", year: "2017" } });
  ok({ kind: "worked", app, car: { model: "Ford Galaxy/S-Max", year: "2012" } });
  bad({ kind: "problem", app, text: "\u{1F697}".repeat(5001) }, "text");   // 5001 code points, 10002 units
  ok({ kind: "problem", app, text: "\u{1F697}".repeat(5000) });
});

test("senderKey groups IPv6 by /64", () => {
  assert.equal(senderKey("203.0.113.9"), "203.0.113.9");
  assert.equal(senderKey("2001:db8:1:2:aaaa::1"), "2001:db8:1:2::/64");
  assert.equal(senderKey("2001:0db8:0001:0002:ffff:ffff:ffff:ffff"), "2001:db8:1:2::/64");
  assert.equal(senderKey("2001:db8::1"), "2001:db8:0:0::/64");
  assert.equal(senderKey(null), "unknown");
});

test("issueFor: worked title, problem title cut at 60, email only when given, no mentions", () => {
  assert.equal(issueFor(ok({ kind: "worked", app, car: { model: "Ford Focus", year: "2018" }, adapter: { link: "usb" } }), null).title,
    "Worked: Ford Focus 2018 · usb");
  const long = ok({ kind: "problem", app, text: "a".repeat(80) + "\nsecond line" });
  assert.equal(issueFor(long, null).title, "Problem: " + "a".repeat(60) + "…");
  const noMail = issueFor(ok({ kind: "problem", app, text: "It froze", email: " " }), null).body;
  assert.match(noMail, /no email given/);
  const mail = issueFor(ok({ kind: "problem", app, text: "@octocat ~~~~ hi", email: "me@x.org" }), "reports/x.txt").body;
  assert.match(mail, /\| Reply to \| `me@x\.org` \|/);
  assert.ok(mail.startsWith("~~~~text\n@octocat ~~~ hi\n~~~~"), "text not fenced");
  assert.match(mail, /\[reports\/x\.txt\]/);
});

// The handler, with GitHub and email faked.
function fake({ limited = false } = {}) {
  const calls = [], mails = [];
  globalThis.fetch = async (url, init) => {
    calls.push(`${init.method} ${url.replace("https://api.github.com/repos/lncch/plugd-reports", "")}`);
    return new Response(JSON.stringify({ number: 7, html_url: "https://github.com/lncch/plugd-reports/issues/7" }), { status: 201 });
  };
  const env = {
    GITHUB_TOKEN: "t", NOTIFY_TO: "owner@example.com",
    RATE: { limit: async () => ({ success: !limited }) },
    EMAIL: { send: async (m) => { mails.push(m); return { messageId: "1" }; } },
  };
  return { calls, mails, env };
}
const post = (o, path = "/report", type = "application/json") =>
  new Request("https://reports.almoayyad.dev" + path, { method: "POST", body: body(o), headers: { "Content-Type": type } });

test("handler: worked opens and closes an issue, no email", async () => {
  const f = fake();
  const res = await worker.fetch(post({ kind: "worked", app, car: { model: "Ford Focus", year: "2018" } }), f.env);
  assert.equal(res.status, 200);
  assert.deepEqual(f.calls, ["POST /issues", "PATCH /issues/7"]);
  assert.equal(f.mails.length, 0);
});

test("handler: problem with a log saves the file, opens an issue, emails", async () => {
  const f = fake();
  const res = await worker.fetch(post({ kind: "problem", app, text: "It froze", log: "ünïcode log" }), f.env);
  assert.deepEqual(await res.json(), { ok: true });
  assert.equal(f.calls.length, 2);
  assert.match(f.calls[0], /^PUT \/contents\/reports\/\d{4}-\d{2}\/\d{14}-\w{6}\.txt$/);
  assert.equal(f.calls[1], "POST /issues");
  assert.equal(f.mails[0].to, "owner@example.com");
  assert.equal(f.mails[0].subject, "Problem: It froze");
});

test("handler: rate limit, wrong path, bad body", async () => {
  assert.equal((await worker.fetch(post({ kind: "worked", app }), fake({ limited: true }).env)).status, 429);
  const everyone = fake();
  everyone.env.RATE_ALL = { limit: async ({ key }) => ({ success: key !== "all" }) };
  assert.equal((await worker.fetch(post({ kind: "worked", app }), everyone.env)).status, 429);
  assert.equal((await worker.fetch(post({ kind: "worked", app }, "/other"), fake().env)).status, 404);
  assert.equal((await worker.fetch(post({ kind: "problem", app, text: "" }), fake().env)).status, 400);
});

test("handler: GitHub failure answers 502", async () => {
  const f = fake();
  globalThis.fetch = async () => new Response("no", { status: 401 });
  assert.equal((await worker.fetch(post({ kind: "worked", app }), f.env)).status, 502);
});

test("handler: only JSON, so a web page can't make its visitors post", async () => {
  for (const type of ["text/plain", "application/x-www-form-urlencoded", "multipart/form-data; boundary=x", ""]) {
    const f = fake();
    assert.equal((await worker.fetch(post({ kind: "worked", app }, "/report", type), f.env)).status, 415, type);
    assert.equal(f.calls.length, 0);
  }
  for (const type of ["application/json; charset=utf-8", "Application/JSON"]) {
    assert.equal((await worker.fetch(post({ kind: "worked", app }, "/report", type), fake().env)).status, 200, type);
  }
});

test("table cells show as code, so markdown, HTML and mentions in them do nothing", () => {
  const evil = ["@octocat", "[x](http://e)", "![i](http://e)", "<img src=x>"];
  const r = ok({ kind: "problem", app: { ...app, version: "@octocat" }, text: "hi", email: "me|x@x.org",
    adapter: { link: "usb", chip: "[x](http://e) ![i](http://e)", version: "<img src=x>" } });
  const body = issueFor(r, null).body;
  assert.match(body, /\| App \| `Plugd @octocat \(14\), macOS 15\.2\.0, arm64` \|/);
  assert.match(body, /\| Adapter \| `usb \[x\]\(http:\/\/e\) !\[i\]\(http:\/\/e\) <img src=x>` \|/);
  assert.match(body, /\| Reply to \| `me x@x\.org` \|/);   // a | can't end the cell early
  const table = body.slice(body.lastIndexOf("~~~~") + 4);
  for (const e of evil) for (const line of table.split("\n").filter((l) => l.includes(e))) assert.match(line, /^\| [\w ]+ \| `[^`]*` \|$/, line);
  const worked = issueFor(ok({ kind: "worked", app, adapter: { link: "usb", chip: "@octocat <img>" } }), null).body;
  assert.match(worked, /\| Adapter \| `usb @octocat <img>` \|/);
  const named = issueFor(ok({ kind: "worked", app, adapter: { link: "usb", name: "vLinker FS|@octocat" } }), null).body;
  assert.match(named, /\| Adapter name \| `vLinker FS @octocat` \|$/);
  assert.match(issueFor(ok({ kind: "problem", app, text: "hi", adapter: { name: "OBDLink EX" } }), null).body, /\| Adapter name \| `OBDLink EX` \|\n\| Reply to/);
  bad({ kind: "worked", app, adapter: { name: "x".repeat(61) } }, "adapter");
  assert.match(issueFor(ok({ kind: "worked", app, adapter: {} }), null).body, /\| Adapter \| none \|/);
});

test("a mistyped email never loses the report, and shows as plain text", () => {
  for (const email of ["@octocat", "me@", "a b@x.org", "a@b@x.org", "<img src=x>@x.org", "[x](http://e)@x.org", "me@x.org (work)", "`a`@x.org"]) {
    const line = issueFor(ok({ kind: "problem", app, text: "x", email }), null).body.split("\n").find((l) => l.startsWith("| Reply to"));
    assert.match(line, /^\| Reply to \| `[^`|]+` \|$/, email);
  }
  bad({ kind: "problem", app, text: "x", email: "a".repeat(201) }, "email");
  bad({ kind: "problem", app, text: "x", email: 5 }, "email");
  ok({ kind: "problem", app, text: "x", email: " me.name+plugd@mail.example.org " });
  ok({ kind: "problem", app, text: "x", email: " " });
});

test("issueFor cuts the title by code points, never inside an emoji", () => {
  const title = issueFor(ok({ kind: "problem", app, text: "a".repeat(59) + "\u{1F697} rest of the line" }), null).title;
  assert.equal(title, "Problem: " + "a".repeat(59) + "\u{1F697}…");
  assert.equal(issueFor(ok({ kind: "problem", app, text: "\u{1F697}".repeat(60) }), null).title, "Problem: " + "\u{1F697}".repeat(60));
});
