#!/usr/bin/env bash
# verify.sh [path] [width]  boot wrangler dev -> health -> page -> screenshot -> delivery check -> shut down. Prints "Seen:" lines.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"; cd "$ROOT"
P="${1:-/}"; W="${2:-1440}"
OUT="${TMPDIR:-/tmp}"; OUT="${OUT%/}/verify-film"; mkdir -p "$OUT"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
PORT=8787; while lsof -nP -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1; do PORT=$((PORT+1)); done
[ -d .wrangler ] && KEEPW=1 || KEEPW=0   # wrangler writes .wrangler/ (untracked); remove it only if we made it
export CI=1 WRANGLER_SEND_METRICS=false   # non-interactive, no telemetry prompt
npx --yes wrangler dev --ip 127.0.0.1 --port "$PORT" --inspector-port 0 >"$OUT/server.log" 2>&1 & SRV=$!
PROF=$(mktemp -d)
kill_tree() { local c; for c in $(pgrep -P "$1" 2>/dev/null); do kill_tree "$c"; done; kill "$1" 2>/dev/null || true; }
trap 'kill_tree $SRV; wait $SRV 2>/dev/null || true; for _ in $(seq 1 25); do pgrep -f "wrangler dev --ip 127.0.0.1 --port $PORT" >/dev/null || break; sleep 0.2; done; sleep 0.5; rm -rf "$PROF"; [ $KEEPW = 1 ] || rm -rf "$ROOT/.wrangler"' EXIT     # npx -> node -> workerd: kill the whole tree
BASE="http://127.0.0.1:$PORT"
for i in $(seq 1 120); do curl -sf -o /dev/null -m 2 "$BASE/" && break; [ "$i" = 120 ] && { echo "FAIL: no health in 60s"; tail -20 "$OUT/server.log"; exit 1; }; sleep 0.5; done
echo "Seen: wrangler dev up on $BASE (pid $SRV) after ${i} poll(s)"
code=$(curl -s -o "$OUT/page.html" -w '%{http_code}' "$BASE$P")
title=$(grep -o '<title>[^<]*' "$OUT/page.html" | head -1 | sed 's/<title>//')
h1=$(tr '\n' ' ' <"$OUT/page.html" | grep -o '<h1[^>]*>[^<]*' | head -1 | sed 's/<h1[^>]*>//' | sed 's/^ *//')
echo "Seen: GET $P -> HTTP $code, $(wc -c <"$OUT/page.html" | tr -d ' ') bytes, title \"$title\", h1 \"$h1\""
[ "$code" = 200 ] || { echo "FAIL: $P is not 200"; exit 1; }
SHOT="$OUT/$(echo "$P" | tr '/' '_')-$W.png"; rm -f "$SHOT"
"$CHROME" --headless=new --disable-gpu --hide-scrollbars --no-first-run --user-data-dir="$PROF" --force-device-scale-factor=1 \
  --virtual-time-budget=4000 --window-size="$W",1200 --screenshot="$SHOT" "$BASE$P" >/dev/null 2>&1 & C=$!
for _ in $(seq 1 60); do kill -0 $C 2>/dev/null || break; sleep 0.5; done; kill $C 2>/dev/null || true; wait $C 2>/dev/null || true
[ -s "$SHOT" ] || { echo "FAIL: no screenshot"; exit 1; }
echo "Seen: screenshot $SHOT ($(sips -g pixelWidth -g pixelHeight "$SHOT" | awk '/pixel/{printf "%s ",$2}')px) -- Read it before claiming anything about layout"
# Delivery: no forms. The pipes are mailto: links to adam@directedbyadam.com. Read-only: count them, check the domain can receive.
n=$(grep -o 'mailto:adam@directedbyadam.com' "$OUT/page.html" | wc -l | tr -d ' ')
mx=$(dig +short MX directedbyadam.com | head -1)
echo "Seen: $n mailto:adam@directedbyadam.com link(s) on $P; MX for directedbyadam.com: ${mx:-NONE (mail cannot arrive)}"
echo "Manual (Adam): inbox has the screener/press-kit requests this week, subjects 'Everything Is Fake - ...'"
