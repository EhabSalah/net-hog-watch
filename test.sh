#!/bin/bash
# Feeds canned nettop output to the decide step and checks what it prints.
cd "$(dirname "$0")" || exit 1
FAILED=0
H='time,,bytes_in,bytes_out,'
T=$'\t'

check() {
  local name="$1" want="$2" input="$3"
  local got
  got=$(printf '%s\n' "$input" | WINDOW=2 ./net-hog-watch.sh --decide 2>/dev/null)
  if [ "$got" = "$want" ]; then
    echo "ok   $name"
  else
    echo "FAIL $name"
    echo "     want: '$want'"
    echo "     got:  '$got'"
    FAILED=1
  fi
}

check "empty input" "" ""

check "below floor" "" "$H
00:00:00.000000,x.1,100,100,
$H
00:00:00.000000,x.1,100,100,"

check "cumulative dropped" "" "$H
00:00:00.000000,hog.1,999999999,0,
$H
00:00:00.000000,hog.1,100,100,"

check "fires on download" "hog${T}2097152${T}0" "$H
00:00:00.000000,hog.1,2097152,0,
$H
00:00:00.000000,hog.1,2097152,0,
$H
00:00:00.000000,hog.1,2097152,0,"

check "fires on upload" "up${T}0${T}1048576" "$H
00:00:00.000000,up.1,0,1048576,
$H
00:00:00.000000,up.1,0,1048576,
$H
00:00:00.000000,up.1,0,1048576,"

check "picks highest" "b${T}4194304${T}0" "$H
00:00:00.000000,a.1,2097152,0,
00:00:00.000000,b.1,4194304,0,
$H
00:00:00.000000,a.1,2097152,0,
00:00:00.000000,b.1,4194304,0,
$H
00:00:00.000000,a.1,2097152,0,
00:00:00.000000,b.1,4194304,0,"

check "space in name" "Google Chrome H${T}4194304${T}0" "$H
00:00:00.000000,Google Chrome H.1716,4194304,0,
$H
00:00:00.000000,Google Chrome H.1716,4194304,0,
$H
00:00:00.000000,Google Chrome H.1716,4194304,0,"

check "tunnel excluded" "" "$H
00:00:00.000000,CloudflareWARP.830,4194304,0,
$H
00:00:00.000000,CloudflareWARP.830,4194304,0,"

exit $FAILED
