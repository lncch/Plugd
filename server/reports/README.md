# Plugd report server

A Cloudflare Worker at `https://reports.almoayyad.dev/report`. Plugd posts problem reports and
"Did it work?" answers here (`Sources/Report.swift`). Each one becomes an issue in the private repo
`lncch/plugd-reports`; a problem report's log is saved as a file there, and the owner gets an email.

## Test

    node --test server/reports/test.mjs

## Deploy (once, then after each change)

    cd server/reports
    npx wrangler login                    # once
    npx wrangler secret put GITHUB_TOKEN  # fine-grained token: only lncch/plugd-reports, Contents + Issues read and write
    npx wrangler secret put NOTIFY_TO     # an address verified in Cloudflare Email Routing
    npx wrangler deploy

The token and the email address live only in Cloudflare's secrets, never in this folder.

## Limits

Body 2 MB, text 5000 characters, 3 reports a minute per IP address. Car model and year are checked,
because "worked" answers feed the public Tested cars list (`tools/cars.sh`).
