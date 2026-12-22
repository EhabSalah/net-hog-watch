#!/bin/bash
# Notifies when one process is using a large share of the internet connection.
# Read-only: it never stops or kills anything.
set -u

WINDOW="${WINDOW:-10}"              # seconds to sample
FLOOR_DOWN="${FLOOR_DOWN:-307200}"  # 300 KB/s
FLOOR_UP="${FLOOR_UP:-204800}"      # 200 KB/s

# Reads raw nettop output on stdin. Prints "NAME<TAB>IN<TAB>OUT" in bytes per
# second for the heaviest process above a floor, or nothing.
# nettop sample 1 is cumulative since boot, so it is dropped.
decide() {
  awk -F, -v w="$WINDOW" -v fd="$FLOOR_DOWN" -v fu="$FLOOR_UP" '
    /^time/ { n++; next }
    n >= 2 && NF >= 4 {
      name = $2
      sub(/\.[0-9]+$/, "", name)
      if (name == "CloudflareWARP" || name ~ /^utun/ || name == "nesessionmanager" || name == "neagent") next
      din[name]  += $3
      dout[name] += $4
    }
    END {
      best = ""; besttotal = 0
      for (k in din) {
        i = int(din[k] / w); o = int(dout[k] / w)
        if (i < fd && o < fu) continue
        if (i + o > besttotal) { best = k; besttotal = i + o; bi = i; bo = o }
      }
      if (best != "") printf "%s\t%d\t%d\n", best, bi, bo
    }
  '
}

STATE_DIR="$HOME/Library/Application Support/net-hog-watch"
COOLDOWN=600 # seconds before the same process can alert again

fmt() {
  if [ "$1" -lt 1048576 ]; then echo "$(( $1 / 1024 )) KB/s"
  else awk -v x="$1" 'BEGIN { printf "%.1f MB/s", x / 1048576 }'
  fi
}

hint() {
  case "$1" in
    nsurlsessiond|softwareupdated|mobileassetd)
      echo " Apple download. Stop it: System Settings > General > Software Update." ;;
  esac
}

case "${1:-}" in
  --decide) decide; exit 0 ;;
esac

RAW=$(nettop -P -d -J bytes_in,bytes_out -t external -L $((WINDOW + 1)) -s 1 2>/dev/null)
LINE=$(printf '%s\n' "$RAW" | decide)
[ -z "$LINE" ] && exit 0

IFS=$'\t' read -r NAME BIN BOUT <<< "$LINE"
STAMP="$STATE_DIR/$(printf '%s' "$NAME" | tr -c 'A-Za-z0-9._-' '_')"
if [ -f "$STAMP" ] && [ $(( $(date +%s) - $(stat -f %m "$STAMP") )) -lt "$COOLDOWN" ]; then
  exit 0
fi
mkdir -p "$STATE_DIR"
touch "$STAMP"

BODY="$NAME: $(fmt "$BIN") down, $(fmt "$BOUT") up.$(hint "$NAME")"
osascript -e 'on run argv' -e 'display notification (item 1 of argv) with title "Network hog" sound name "Sosumi"' -e 'end run' -- "$BODY" >/dev/null 2>&1
echo "$(date '+%F %T') $BODY"
