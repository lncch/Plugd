# Group A: in-app reports, "Did it work?", support and X links

Status: draft for the owner's approval. Date: 2026-12-03.

## Why

People don't report problems. Today "Report a Problem…" saves a text file on the Desktop, opens a blank
public GitHub issue and asks the user to attach the file. Most car owners have no GitHub account, and
the log should not be public anyway (it holds FORScan's log). The owner also wants a way for people to
support Plugd with money and to find the owner on X. A short "Did it work?" answer after a good session
gives the owner a list of cars Plugd works on, which helps new users trust it.

## Goals

1. A report takes one sentence and one click. No account, no email app.
2. Reports land somewhere private that the owner reads: a private GitHub repo, with an email to the owner.
3. After the first session where FORScan connected to a car, Plugd asks once: "Did it work?"
   A Yes adds the car to a public "Tested cars" list; a No opens the report form.
4. After a Yes, Plugd thanks the user once and offers "Star on GitHub" and "Support Plugd".
5. Help menus get "Support Plugd…" and "Follow @1lnch on X".

## Non-goals

- Crash reporting, analytics, usage counts.
- Replying to the user from inside the app (the owner replies by email when one is given).
- Attachments other than Plugd's own report text.

## Anti-goals (a failure even if it works)

- Anything sent without a click on Send / Yes.
- A VIN, license key, hardware id or Mac user name leaving the Mac.
- A log in any public place.
- Nagging: "Did it work?" and the thank-you each show at most once per install.

## Constraints

- macOS 12+, SwiftUI, no new Swift packages. Networking with URLSession.
- Every new user-facing string goes into `tools/strings.py` with Arabic (formal, common words).
- The domain's DNS and mail already run on Cloudflare (`almoayyad.dev`; Email Routing is on, MX at
  route*.mx.cloudflare.net). Free plans only.
- The Worker address ships in open-source code: anyone can post to it.
- The privacy pages (EN `docs/privacy.html`, AR `docs/ar/privacy.html`) promise "Plugd collects nothing".

## Approaches considered

| | Approach | Trade-off |
|---|---|---|
| A (picked) | In-app form posts to a Cloudflare Worker the owner controls | No account for the user, private; a small server to keep |
| B | Prefilled public GitHub issue | Needs a GitHub account; logs public |
| C | Prefilled email draft | Needs a set-up mail app; the friction the owner wants gone |

Where reports land: a private GitHub repo (picked; list to label and close) over plain email (no tracking).

## Decided by the owner

- Approach A, reports in a private GitHub repo `lncch/plugd-reports`.
- All 7 ideas are in scope, built in groups; this document is group A only.
- New privacy promise: "Plugd sends nothing on its own. A report or a 'Did it work?' answer goes to me
  only when you click Send."
- X handle `@1lnch`. Donation link: not yet made (GitHub Sponsors first, Ko-fi with PayPal if the owner's
  country is not supported).

## Design

### Server: Cloudflare Worker at `https://reports.almoayyad.dev`

- `POST /report`, JSON body:
  ```json
  { "kind": "problem" | "worked",
    "text": "what went wrong (problem only, 1..5000 chars)",
    "email": "optional reply address",
    "app": { "version": "0.3.9", "build": "14", "macos": "15.2", "arch": "arm64" },
    "car": { "model": "Ford Focus", "year": "2018" },            // worked only, optional
    "adapter": { "chip": "FTDI", "version": "ELM327 v1.5", "link": "usb" | "bluetooth" | "wifi" },
    "log": "redacted report text (problem only, optional)" }
  ```
- Rejects: body over 2 MB, unknown kind, empty problem text, text over 5000 chars, email over 200 chars.
  Returns `{ "ok": true }` or `{ "ok": false, "error": "…" }` with 4xx.
- Rate limit with Cloudflare's rate-limiting binding: 3 requests per 60 s per IP. Over the limit: 429.
- problem: if a log is present, writes it to `reports/YYYY-MM/<id>.txt` in the repo (contents API),
  then opens an issue titled `Problem: <first 60 chars of text>` with label `problem`. The body holds
  the app, adapter and email fields and a link to the log file. Then emails the owner through the
  `send_email` binding (destination: the owner's already verified forwarding address), because issues
  made with the owner's own token do not notify the owner.
- worked: opens an issue titled `Worked: <model> <year> · <adapter link>` with label `worked`, and closes it
  at once. No email.
- Secrets: a fine-grained GitHub token limited to `lncch/plugd-reports` with Contents and Issues write.
  Stored with `wrangler secret put`. Never in the repo.
- Code lives in `server/reports/` in this repo (`worker.js`, `wrangler.toml`, `test.mjs`).
  Request checking and issue text are pure functions with `node --test` tests.

### App

- `Engine.reportText()`: the text `saveReport` builds today, split out so it can be sent or saved.
  Same redaction as today.
- `Links.reports` = the Worker URL. `Links.donate: URL?` = nil until the owner has a link.
  `Links.x` = `https://x.com/1lnch`.
- Report sheet (opened by both "Report a Problem…" items): "What went wrong?" (multi-line, required),
  "Your email, if you want a reply" (optional), "Include logs" toggle (on; the label says what is removed),
  Cancel / Send. Send shows a spinner, then "Sent. Thank you." On any failure (offline, 4xx, 5xx, timeout
  30 s) it saves the report on the Desktop as today and opens a `mailto:plugd@almoayyad.dev` draft with
  a subject, and tells the user to attach the file. It never opens a public GitHub issue again.
- "Did it work?": when FORScan goes from running to closed, Plugd reads only the part of FORScan's log
  written since FORScan opened (log size remembered at open). If that part has a vehicle line and
  `askedWorked` is false and `askWorked` is on, a sheet asks "Did FORScan connect to your Ford Focus (2018)?" with
  "Yes, it worked", "No" and "Don't ask again". Any answer sets `askedWorked`.
  - Yes: sends kind `worked` (car model and year only, adapter, app). Then shows the thank-you view:
    "Thanks! Plugd is free and made by one person. If it helped you:" Star on GitHub, Support Plugd
    (hidden while `Links.donate` is nil), Close. Sending failures are silent here.
  - No: opens the report sheet with "FORScan did not connect to my Ford Focus (2018)." filled in.
- `Engine.carInfo(log:)` returns model (first 2 words, like `carLabel`) and model year from
  `( 2021 MY )`. Never the VIN.
- Settings gets "Ask if FORScan worked after a session" (`askWorked`, on by default). Off means the
  "Did it work?" sheet never shows. The owner asked for a switch over data; the builder chose this one
  over automatic opt-in sharing: every send stays a click, the privacy promise stays one sentence, and
  automatic sharing can come later once the server has run for a while.
- Help menus (app menu and toolbar Help button): add "Support Plugd…" (only when `Links.donate` is set)
  and "Follow @1lnch on X".
- Self-tests: `carInfo` parsing; the worked payload has no VIN and no log; the problem payload's log
  is redacted (reuse the redaction test's fake key, id, user and VIN).

### Site

- Privacy pages EN and AR: new promise; a short "When you send a report" part: what is sent, that it is
  kept in a private GitHub repo through Cloudflare, and how to ask for deletion (email).
- "Tested cars" table on both index pages between `<!-- cars:start -->` and `<!-- cars:end -->`,
  hidden while empty. `tools/cars.py` builds it from the `worked` issues with `gh` (model, year,
  adapter link, count). Run by hand before a site push.
- `.github/FUNDING.yml` and a footer "Support Plugd" link once the donation link exists.

### Owner's part (about 10 minutes, when the build reaches the server)

1. Create the private repo `lncch/plugd-reports` with labels `problem` and `worked`.
2. Make the fine-grained token for that repo only.
3. `npx wrangler login` once, and confirm the forwarding address to email.

## Verification

- `Plugd --self-test` -> `SELF-TEST OK` with the new tests.
- `node --test server/reports/test.mjs` passes.
- After deploy: one test problem report and one worked answer, sent from a debug flag in the app
  (`--headless-send-test`), show up as issues in `lncch/plugd-reports`, the email arrives; then the
  test issues are closed.
- Oversized and rapid requests get 413 and 429.

## Calls made after the builder check (owner to confirm)

- Masked VINs (`1FA*********23456`, as FORScan logs them) count as a VIN. `redact` gets a rule that
  replaces them too, so both the sent log and the Desktop report lose them. New self-test case.
- Tested cars list: the Worker accepts `car.model` only as 2..40 letters, digits, spaces, `-` or `.`, and
  `car.year` only 1996..2030, and `adapter.link` only usb / bluetooth / wifi. `tools/cars.py` keeps only
  models starting with Ford, Lincoln, Mercury or Mazda. The owner sees the table diff before each site push.
- Menu-bar-only use: if no Plugd window is open when FORScan closes, the question waits and shows the next
  time the window opens, but only within 24 hours. After that it is dropped (still asked after a later session).
- Owner's checklist gets a step: confirm `plugd@almoayyad.dev` has an Email Routing rule (send it a test mail).
- Builder to confirm the free Workers plan includes the rate-limiting and `send_email` bindings before coding.

## Left to the builder

Exact sheet layout and copy wording within the rules above, file split inside `Sources/`, issue body
format, the report id format.

## Added on 2026-12-03 (owner said "go")

- "Report This Problem" button under a failed Set Up step, and on "Could not…" error alerts (`Engine.showError`).
  It opens the report form filled with the error ("Set Up failed at Wine: …", in English like the logs);
  the user still clicks Send. Engine-code and Dashboard messages get no button (usually ignition or adapter, not bugs).
