#!/bin/bash
# Tests for clock.sh. They need jq, but no network and no Antigravity CLI.
# shellcheck disable=SC2016,SC2317,SC2329 # code for the stand-in in quotes, checks run by wait_for
set -euo pipefail
cd "$(dirname "$0")"

tmp=$(mktemp -d)
cli=""
trap 'kill "$cli" 2>/dev/null || true; rm -rf "$tmp"' EXIT

failed=0
check() { # name, got, want
  if [ "$2" = "$3" ]; then
    echo "ok    $1"
  else
    printf 'FAIL  %s\n  got:  %q\n  want: %q\n' "$1" "$2" "$3"
    failed=1
  fi
}

# ─── The line ────────────────────────────────────────────────────────────────
# A format with no directives in it prints as it is, so 12:34 stands in for the time.
line() { printf '%s' "$1" | ./clock.sh 12:34; }
plain() { sed $'s/\033\\[[0-9;]*m//g'; }
state() { printf '{"cycle_mode":%s,"model":%s,"terminal_width":%s}' "$1" "$2" "$3"; }

neon='{"display_name":"Gemini Neon (High)","effort":"high"}'
orchestrator='{"display_name":"Orchestrator (Carbon)"}'
check "auto" "$(line "$(state '"auto"' "$neon" 40)" | plain)" "12:34          auto · Gemini Neon · high"
check "accept-edits" "$(line "$(state '"accept-edits"' "$neon" 44)" | plain)" "12:34      accept-edits · Gemini Neon · high"
check "plan" "$(line "$(state '"plan"' "$neon" 40)" | plain)" "12:34          plan · Gemini Neon · high"
check "default mode" "$(line "$(state null "$neon" 40)" | plain)" "12:34                 Gemini Neon · high"
check "a mode added later" "$(line "$(state '"review"' "$neon" 40)" | plain)" "12:34        review · Gemini Neon · high"
check "model without an effort" "$(line "$(state '"auto"' "$orchestrator" 40)" | plain)" "12:34       auto · Orchestrator (Carbon)"
check "no model yet" "$(line "$(state '"auto"' null 20)" | plain)" "12:34           auto"
check "just wide enough" "$(line "$(state '"auto"' "$neon" 32)" | plain)" "12:34  auto · Gemini Neon · high"
check "one column too narrow" "$(line "$(state '"auto"' "$neon" 31)" | plain)" "12:34"

dim=$'\033[2m' off=$'\033[0m'
for mode in auto:33 accept-edits:32 plan:94 review:2; do
  check "colour of ${mode%:*}" "$(line "$(state "\"${mode%:*}\"" '{"display_name":"M"}' 24)" | sed 's/   *//')" \
    "${dim}12:34${off}"$'\033['"${mode#*:}m${mode%:*}${off}${dim} · ${off}${dim}M${off}"
done

for input in "" " " "{not json" "[1]"; do
  check "stdin is '$input'" "$(line "$input" | plain)" "12:34"
done
SECONDS=0
check "stdin stays silent" "$(./clock.sh 12:34 < <(sleep 5) | plain)" "12:34"
check "and doesn't hold the line up" "$((SECONDS <= 2))" 1

check "24-hour by default" "$(./clock.sh </dev/null | plain | tr '[:digit:]' 9)" "99:99"
check "TZ" "$(TZ=Asia/Tokyo ./clock.sh %Z </dev/null | plain)" "JST"

# ─── The formats ─────────────────────────────────────────────────────────────
# A date that stands still at $THEN, in UTC. GNU takes the moment with -d, BSD with -r.
mkdir "$tmp/then"
printf '#!/bin/bash\n"%s" -u -d "@$THEN" "$@" 2>/dev/null || "%s" -u -r "$THEN" "$@"\n' \
  "$(command -v date)" "$(command -v date)" >"$tmp/then/date"
chmod +x "$tmp/then/date"
at() { # hour, minute, format
  THEN=$((1798761600 + $1 * 3600 + $2 * 60)) PATH="$tmp/then:$PATH" ./clock.sh "$3" </dev/null | plain
}

check "24h" "$(at 9 5 24h)" "09:05"
check "12h after midnight" "$(at 0 11 12h)" "12:11 AM"
check "12h in the morning" "$(at 9 5 12h)" "9:05 AM"
check "12h at noon" "$(at 12 0 12h)" "12:00 PM"
check "12h in the evening" "$(at 21 44 12h)" "9:44 PM"
check "12h where the locale has no AM and PM" "$(LC_ALL=ru_RU.UTF-8 at 21 44 12h)" "9:44 PM"
check "any other format" "$(at 21 44 '%a %H:%M')" "Fri 21:44"

only() { # directory, tools: a PATH with nothing else on it
  mkdir "$1"
  for tool in "${@:2}"; do ln -s "$(command -v "$tool")" "$1/$tool"; done
}
only "$tmp/no-jq" bash date ps pgrep basename
check "no jq" "$(PATH="$tmp/no-jq" ./clock.sh 12:34 </dev/null | plain)" "12:34"

# ─── The ticker ──────────────────────────────────────────────────────────────
# bash under the CLI's name stands in for the CLI. The file $tmp/now is its clock.
ln -s /bin/bash "$tmp/antigravity"
mkdir "$tmp/bin"
printf '#!/bin/bash\nif [ "$1" = +%%s ]; then cat "%s"; else exec "%s" "$@"; fi\n' "$tmp/now" "$(command -v date)" >"$tmp/bin/date"
chmod +x "$tmp/bin/date"

tickers() { { pgrep -f -- "--clock-tick $cli\$" || true; } | wc -l | tr -d ' '; }
ticking() { [ "$(tickers)" = "$1" ]; }
wait_for() { for _ in {1..100}; do "$@" && break; sleep 0.1; done; } # ten seconds at most

echo 59 >"$tmp/now"
PATH="$tmp/bin:$PATH" OUT="$tmp" "$tmp/antigravity" -c '
  trap "echo >>\"$OUT/winches\"" WINCH
  for _ in 1 2 3; do sh -c "./clock.sh; echo >>\"$OUT/runs\"" </dev/null >/dev/null & done
  while :; do sleep 0.1 & wait $! || true; done
' &
cli=$!
three_runs() { [ "$(grep -c "" "$tmp/runs" 2>/dev/null)" = 3 ]; }
wait_for three_runs
wait_for ticking 1
check "one ticker after three runs at once" "$(tickers)" 1

sleep 1 # the redraw a new ticker asks for right away
: >"$tmp/winches"
echo 119 >"$tmp/now" # the next minute, one second before its end
wait_for test -s "$tmp/winches"
sleep 0.5
check "one SIGWINCH when the minute turns" "$(wc -l <"$tmp/winches" | tr -d ' ')" 1

kill "$cli"
wait "$cli" 2>/dev/null || true
wait_for ticking 0
check "no ticker once the CLI is gone" "$(tickers)" 0

# Without pgrep nothing can tell whether a ticker is running, so none may start.
only "$tmp/no-pgrep" bash date ps basename jq sleep touch
OUT="$tmp" PATH="$tmp/no-pgrep" "$tmp/antigravity" -c './clock.sh </dev/null >/dev/null; touch "$OUT/ran"; sleep 1' &
cli=$!
wait_for test -e "$tmp/ran"
sleep 0.3
check "no pgrep, no ticker" "$(tickers)" 0
wait "$cli"

exit "$failed"
