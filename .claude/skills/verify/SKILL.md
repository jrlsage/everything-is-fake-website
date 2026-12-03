---
name: verify
description: Boot the Everything Is Fake film site (wrangler dev) locally, health-check it, load the changed page, screenshot it, check the mailto pipes, shut down, and report what was SEEN. Use before claiming any change works, in product-team build/QA/ship stages, or for "verify", "does it work", "check the page".
---

# verify (everything-is-fake-website)

One command. It starts its own Worker, kills the whole process tree on exit, and never reuses a busy port.

```bash
.claude/skills/verify/verify.sh [path] [width]    # defaults: / 1440 ; run 375 too for any CSS change
```

| Step | What it does |
|---|---|
| Boot | `CI=1 npx --yes wrangler dev --ip 127.0.0.1 --port <p>` (wrangler.toml: `src/index.js`, assets `public/`). Port 8787 or next free |
| Health | `curl` loop on `/`, 0.5 s poll, fails after 60 s with the last 20 log lines |
| Exercise | `GET <path>`: must be HTTP 200; prints bytes, `<title>`, first `<h1>`. The Worker returns one page for every path |
| Screenshot | headless Chrome `--screenshot`, fresh profile, DPR 1 → `$TMPDIR/verify-film/<path>-<width>.png` |
| Delivery | counts `mailto:adam@directedbyadam.com` links in the served page; `dig MX directedbyadam.com`. Read-only |
| Shut down | kills npx → node → workerd; removes `.wrangler/` if the run created it |

## Delivery symptom check (runs on every ship)
- No forms, no analytics, no `fetch`. The pipes are the Request Screener / Press Kit `mailto:` links.
- Automated (read-only): mailto count > 0 on the page, and an MX record exists (mail can arrive). A count of 0 or no
  MX is a broken pipe (S2+).
- **Manual (Adam):** the inbox shows the "Everything Is Fake - …" requests this week. Until he reports it, write
  `not checked: delivery`. Never send a test email from here.

## After the run
**Read the screenshot** (Read tool) before saying anything about layout.

## Report format
Quote the script's `Seen:` lines verbatim, then add only what you saw in the screenshot:
```
Seen: GET / -> HTTP 200, 17646 bytes, title "Everything Is Fake | Official Film Site", h1 "Everything Is Fake"
Seen: screenshot … (1440 1200 px); hero h1 "Everything" overruns its card's right edge at 1440
Seen: 4 mailto:adam@directedbyadam.com link(s) on /; MX for directedbyadam.com: 10 mx2.privateemail.com.
Not checked: delivery (manual inbox count)
```
Never write "should work". A claim with no `Seen:` line behind it is **unverified**.

Verified 2026-12-02: 3 consecutive runs clean (2.5–3.2 s each, cold first boot ~13 s). Fixed on the way: a `wait` in
the EXIT trap aborted cleanup under `set -e` (leaked Chrome profiles and `.wrangler/`). No process left behind.
