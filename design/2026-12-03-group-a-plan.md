# Group A Implementation Plan

> Executed natively in this session (owner said "go" / "do what is best"), then one fresh reviewer on the whole diff.

**Goal:** In-app problem reports and a once-only "Did it work?" question that post to a Cloudflare Worker, which files them in the private repo `lncch/plugd-reports`; plus Support and X links, new privacy text and a Tested cars table.

**Architecture:** The app builds a JSON payload (new `Sources/Report.swift`) and POSTs it with URLSession. Sheets are driven by one published `Engine.prompt` value, shown from `ContentView`. The Worker (`server/reports/`) checks the body, writes a log file and an issue through the GitHub REST API, and emails the owner with the `send_email` binding.

**Tech Stack:** Swift 5 / SwiftUI (macOS 12+), Cloudflare Workers (plain JS module), `node --test`, `gh`.

**Spec:** `design/2026-12-03-group-a-reports-and-links.md`

## Global Constraints

- macOS 12+; no new Swift packages; no npm dependencies in the Worker (wrangler via `npx` only).
- Every new UI string is in `tools/strings.py` with formal Arabic; run `python3 tools/strings.py`.
- Nothing is sent without a click on Send / "Yes, it worked". Never a VIN (full or masked), license key, hardware id or Mac user name.
- Never open a public GitHub issue for reports again.
- Worker limits: body ≤ 2 MB, text 1..5000, email ≤ 200, model `^[A-Za-z0-9 .-]{2,40}$`, year 1996..2030, link usb|bluetooth|wifi, 3 requests / 60 s per IP.
- Secrets (GitHub token, owner's email) only via `wrangler secret put`; never in the repo.

## Review Focus

- Report with logs on but no FORScan log yet (setup failed): sends Plugd's log only, no crash.
- FORScan log shrank or was rotated between open and close: no "Did it work?" and no crash.
- Offline Mac: Send falls back to the Desktop file + mail draft within 30 s.
- Two FORScan sessions in a row: the question shows at most once per install.
- Arabic UI: the new sheets lay out right to left and every string is translated.

---

### Task 1: Redaction and car parsing

**Files:** Modify `Sources/Features.swift` (redact, redactSelfTest, new carInfo), `Sources/App.swift` self-test list.

- [ ] Test: in `redactSelfTest`, input line `VIN: 1FA*********23456` → output lacks `23456`; `carInfo` test in a new `Engine.carInfoSelfTest()`:
  `carInfo(log: <fixture with Focus 2018 then Mondeo 2021 MY>) == CarInfo(model: "Ford Mondeo", year: "2021")`, `carInfo(log: "no car\n") == nil`, a line with no `( … MY )` gives year `nil`.
- [ ] Run `./build.sh` (NOTARIZE=0, signed) then `Plugd.app/Contents/MacOS/Plugd --self-test` → fails on the new checks.
- [ ] Implement: masked-VIN regex `[A-HJ-NPR-Z0-9]{3}\*{6,}[A-HJ-NPR-Z0-9]{3,8}` → `[VIN]`; `struct CarInfo: Equatable, Codable { let model: String; let year: String? }`; `nonisolated static func carInfo(log: String) -> CarInfo?` (same line rule as `carLabel`).
- [ ] Self-test → `SELF-TEST OK`. Commit.

### Task 2: Payload and sending

**Files:** Create `Sources/Report.swift`; modify `Sources/Features.swift` (split `reportText()` out of `saveReport`), `Sources/App.swift` (`Links`, self-test list, `--headless-send-test`).

**Produces:** `struct ReportPayload: Encodable` (fields as the spec's JSON); `Engine.reportText() -> String`; `Engine.payload(kind:text:email:includeLog:car:) -> ReportPayload`; `Engine.send(_ p: ReportPayload) async -> Bool` (POST `Links.reports`, 30 s timeout, true only on 2xx with `"ok":true`); `Engine.reportFallback(text: String)` (saves file, opens `mailto:plugd@almoayyad.dev?subject=Plugd%20problem`, sets `notice`). `Links.reports` honours env `PLUGD_REPORTS_URL`.

- [ ] Test `Engine.payloadSelfTest()`: worked payload JSON contains `"model":"Ford Focus"` and no `"log"` and no `1FA`; problem payload with the redaction fixture log contains no key, id, `jdoe` or VIN.
- [ ] Implement; `saveReport` keeps its current behaviour except it no longer opens GitHub (it becomes the fallback's file writer).
- [ ] Self-test OK. Commit.

### Task 3: Sheets, trigger, menus, setting

**Files:** `Sources/Report.swift` (views), `Sources/App.swift` (ContentView background sheet, both Help menus), `Sources/Engine.swift` (`openForscan` records log size), `Sources/Features.swift` (`pollChanged` trigger), `Sources/Settings.swift` (toggle).

**Produces:** `enum Prompt: Identifiable { case report(String), worked(CarInfo, Date), thanks }`, `@Published var prompt: Prompt?` on Engine; `var forscanLogStart: UInt64?`; `Links.donate: URL? = nil`, `Links.x`.

- [ ] On running→closed: read FORScan log from `forscanLogStart`; if `carInfo` finds a car, `Settings.on("askWorked")`, `!UserDefaults askedWorked`, set `prompt = .worked(car, Date())`. ContentView drops a `.worked` older than 24 h instead of showing it.
- [ ] Report sheet: text (required), email, Include logs toggle, Cancel/Send with spinner; success → "Sent. Thank you."; failure → `reportFallback`.
- [ ] Worked sheet: Yes (send worked, then `.thanks`), No (`.report("FORScan did not connect to my <model> (<year>).")`), Don't ask again. All set `askedWorked`.
- [ ] Help menus: Report a Problem… → `prompt = .report("")`; add Support Plugd… (if donate), Follow @1lnch on X.
- [ ] Settings: "Ask if FORScan worked after a session" bound to `askWorked` (default on).
- [ ] Build, self-test OK, then check by eye with `PLUGD_PROMPT=report|worked|thanks` env (test hook) in English and Arabic. Commit.

### Task 4: Arabic strings

- [ ] Add every new string to `tools/strings.py`; `python3 tools/strings.py`; grep the built `Localizable.strings` for each key. Build, self-test. Commit with Task 3 if done together.

### Task 5: Worker

**Files:** Create `server/reports/worker.js`, `server/reports/wrangler.toml`, `server/reports/test.mjs`, `server/reports/README.md` (deploy steps).

**Produces:** `export function check(body, size) -> {ok, error?, report?}`, `export function issueFor(report, logPath) -> {title, body, labels}`, default `fetch` handler.

- [ ] Tests (`node --test server/reports/test.mjs`): oversize → error; empty problem text → error; bad year 1990 → error; model `<script>` → error; worked title `Worked: Ford Focus 2018 · usb`; problem title cut at 60 chars; email appears in body only when given.
- [ ] Implement; rate limit binding `RATE` (namespace_id 4201, 3/60); `EMAIL` send_email binding with destination from secret `NOTIFY_TO`; secrets `GITHUB_TOKEN`, `NOTIFY_TO`; route `reports.almoayyad.dev` as a custom domain.
- [ ] Tests pass. Commit. Deploy only after the owner's setup steps.

### Task 6: Site

- [ ] `docs/privacy.html`, `docs/ar/privacy.html`: new promise + "When you send a report" part.
- [ ] `<!-- cars:start --><!-- cars:end -->` in both index pages (empty → nothing shown); `tools/cars.py` fills it from `gh issue list -R lncch/plugd-reports -l worked -s all --json title`, keeps Ford/Lincoln/Mercury/Mazda, groups and counts.
- [ ] Render both privacy pages in headless Chrome, check links. Commit.

### Task 7: End to end (after deploy)

- [ ] `PLUGD_REPORTS_URL=https://reports.almoayyad.dev/report Plugd.app/Contents/MacOS/Plugd --headless-send-test` → prints `SENT problem=ok worked=ok`.
- [ ] `gh issue list -R lncch/plugd-reports -s all` shows both; email arrived; 4 fast curls → a 429; a 3 MB curl → 413. Close test issues.
- [ ] Fresh reviewer on the whole group A diff.
