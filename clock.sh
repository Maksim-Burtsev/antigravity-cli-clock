#!/bin/bash
# A clock for the status line of Antigravity CLI: the time on the left, and the
# mode, model and effort on the right, as in the built-in line.
#
#   clock.sh 24h                   22:45, the default
#   clock.sh 12h                   10:45 PM
#   clock.sh '%a %H:%M'            Mon 22:45, or any other strftime format
set -euo pipefail

# ─── Ticker ──────────────────────────────────────────────────────────────────
# Runs in the background, one per CLI, for as long as the CLI does. See the end.
if [ "${1:-}" = --clock-tick ]; then
  cli=$2 minute=0

  # Two runs that overlap can both start a ticker. Only the first one stays.
  sleep 1
  first=$(pgrep -o -f -- "--clock-tick $cli\$" || true)
  [ "${first:-$$}" -ge $$ ] || exit 0

  while kill -0 "$cli"; do
    now=$(date +%s)
    if [ $((now / 60)) != "$minute" ]; then
      minute=$((now / 60))
      kill -WINCH "$cli"
    fi
    # Short naps up to the next minute: timers stand still while a computer sleeps.
    left=$((60 - now % 60))
    if [ "$left" -gt 5 ]; then sleep 5; elif [ "$left" -gt 1 ]; then sleep $((left - 1)); else sleep 0.2; fi
  done
  exit 0
fi

# ─── Status line ─────────────────────────────────────────────────────────────
# The CLI sometimes holds stdin open and sends nothing (#698), so don't wait long.
state=""
[ -t 0 ] || IFS= read -r -d '' -t 1 state || true
case ${1:-24h} in
  24h) time=$(date +%H:%M) ;;
  12h) time=$(LC_ALL=C date '+%-I:%M %p') ;; # in many other locales %p is empty
  *) time=$(date "+$1") ;;
esac

jq -er --arg time "$time" '
  def sgr($code): "\u001b[\($code)m\(.)\u001b[0m";
  (.terminal_width // 0) as $width
  | (.cycle_mode // "") as $mode
  | (.model.effort // "") as $effort
  | (.model.display_name // "" | sub(" \\(\($effort)\\)$"; ""; "i")) as $model
  | [$mode, $model, $effort] | map(select(. != ""))
  | ($width - ($time | length) - (join(" · ") | length)) as $gap
  | if . == [] or $gap < 2 then $time | sgr(2)
    else
      ($time | sgr(2)) + " " * $gap
      + ([
          ($mode | select(. != "") | sgr({auto: 33, "accept-edits": 32, plan: 94}[.] // 2)),
          (($model, $effort) | select(. != "") | sgr(2))
        ] | join(" · " | sgr(2)))
    end
' <<<"${state:-null}" 2>/dev/null || printf '\033[2m%s\033[0m\n' "$time"

# ─── Keep ticking ────────────────────────────────────────────────────────────
# The CLI runs this script only when its state changes, so the clock of an idle session
# would stop. Until there is a refresh interval (#849), the ticker sends the CLI a SIGWINCH
# every minute. The CLI takes it for a resized window and runs this script again.
name() { basename -- "$(ps -ww -o comm= -p "$1" 2>/dev/null)"; }

cli=$PPID
case $(name "$cli") in
  sh | dash | bash | zsh) cli=$(($(ps -o ppid= -p "$cli" 2>/dev/null || echo 0))) ;; # the `sh -c` in between
esac
case $(name "$cli") in
  antigravity | agy)
    status=0
    pgrep -f -- "--clock-tick $cli\$" >/dev/null 2>&1 || status=$?
    if [ "$status" = 1 ]; then # none is running
      bash "$0" --clock-tick "$cli" </dev/null >/dev/null 2>&1 &
    fi
    ;;
esac
