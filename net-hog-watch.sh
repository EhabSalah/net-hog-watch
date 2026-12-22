#!/bin/bash
# Notifies when one process is using a large share of the internet connection.
# Read-only: it never stops or kills anything.
set -u

WINDOW="${WINDOW:-10}"              # seconds to sample
FLOOR_DOWN="${FLOOR_DOWN:-1048576}" # 1 MB/s
FLOOR_UP="${FLOOR_UP:-512000}"      # 500 KB/s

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

case "${1:-}" in
  --decide) decide; exit 0 ;;
esac
