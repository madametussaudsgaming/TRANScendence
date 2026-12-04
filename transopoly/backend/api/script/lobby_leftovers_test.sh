#!/usr/bin/env bash
# Lobby leftovers test: host hand-off, delete, transfer, seat reuse, index filtering.
# Usage: ./lobby_leftovers_test.sh [base_url]
B="${1:-http://localhost:3000}"
J='Content-Type: application/json'
PW=pw123456
S=$RANDOM                       # unique emails each run
DIR=$(mktemp -d); trap 'rm -rf "$DIR"' EXIT
PASS=0; FAIL=0

# json KEY  -> reads JSON from stdin, prints that key ("" if missing)
json() { python3 -c "import sys,json
try: print(json.load(sys.stdin).get('$1',''))
except Exception: print('')"; }

# call NAME METHOD PATH [BODY] -> prints body, sets $CODE and $BODY
call() {
  local who=$1 method=$2 path=$3 data=$4
  local args=(-s -w '\n%{http_code}' -b "$DIR/$who.jar" -X "$method" "$B$path")
  [ -n "$data" ] && args+=(-H "$J" -d "$data")
  local out; out=$(curl "${args[@]}")
  CODE=${out##*$'\n'}; BODY=${out%$'\n'*}
}

# check LABEL EXPECTED ACTUAL
check() {
  if [ "$2" == "$3" ]; then echo "  ok   $1"; PASS=$((PASS+1))
  else echo "  FAIL $1 (expected '$2', got '$3')  body: ${BODY:0:150}"; FAIL=$((FAIL+1)); fi
}

# make users a b c d; remember each user id
declare -A UID_OF
for u in a b c d; do
  UID_OF[$u]=$(curl -s -XPOST $B/users -H "$J" \
    -d "{\"email\":\"$u$S@x.com\",\"username\":\"$u$S\",\"password\":\"$PW\",\"password_confirmation\":\"$PW\"}" \
    | python3 -c 'import sys,json;print(json.load(sys.stdin)["user"]["id"])')
  curl -s -o /dev/null -c "$DIR/$u.jar" -XPOST $B/login -H "$J" \
    -d "{\"email\":\"$u$S@x.com\",\"password\":\"$PW\"}"
done
[ -n "${UID_OF[a]}" ] || { echo "sign-up failed, is the api running?"; exit 1; }

new_game() { call a POST /game_sessions; G=$(echo "$BODY" | json gameId); [ -n "$G" ] || { echo "create failed: $BODY"; exit 1; }; }

echo "== 1. host leaves -> next seat becomes host"
new_game
call b POST /game_sessions/$G/join
call a POST /game_sessions/$G/leave
check "host leave returns 200"            200 "$CODE"
check "hostId is now B"                   "${UID_OF[b]}" "$(echo "$BODY" | json hostId)"
call b POST /game_sessions/$G/start
check "B (new host) start -> 422 not 403" 422 "$CODE"

echo "== 2. last player leaves -> lobby closed"
call b POST /game_sessions/$G/leave
check "last leave returns 200"            200 "$CODE"
check "lobbyClosed is true"               True "$(echo "$BODY" | json lobbyClosed)"
call b GET /game_sessions/$G
check "closed lobby -> 404"               404 "$CODE"

echo "== 3. seat reuse"
new_game
call b POST /game_sessions/$G/join
call c POST /game_sessions/$G/join
call b POST /game_sessions/$G/leave
call d POST /game_sessions/$G/join
check "D fills seat 2"                    2 "$(echo "$BODY" | json playerId)"

echo "== 4. transfer"
call c POST /game_sessions/$G/transfer '{"playerId":2}'
check "non-host transfer -> 403"          403 "$CODE"
call a POST /game_sessions/$G/transfer '{"playerId":9}'
check "transfer to empty seat -> 422"     422 "$CODE"
call a POST /game_sessions/$G/transfer '{"playerId":2}'
check "transfer to seat 2 -> 200"         200 "$CODE"
check "hostId is now D"                   "${UID_OF[d]}" "$(echo "$BODY" | json hostId)"

echo "== 5. delete"
call a DELETE /game_sessions/$G
check "old host delete -> 403"            403 "$CODE"
call d DELETE /game_sessions/$G
check "host delete -> 200"                200 "$CODE"
call a GET /game_sessions/$G
check "deleted lobby -> 404"              404 "$CODE"

echo "== 6. index only lists waiting lobbies"
new_game; WAITING=$G
call b POST /game_sessions/$G/join
call a POST /game_sessions/$G/ready
call b POST /game_sessions/$G/ready
call a POST /game_sessions/$G/start
check "start -> 200"                      200 "$CODE"
STARTED=$G
new_game; WAITING=$G
call c GET /game_sessions
LISTED=$(echo "$BODY" | python3 -c 'import sys,json;print(" ".join(str(g["id"]) for g in json.load(sys.stdin)))' 2>/dev/null)
check "waiting lobby is listed"           yes "$([[ " $LISTED " == *" $WAITING "* ]] && echo yes || echo no)"
check "started game is hidden"            no  "$([[ " $LISTED " == *" $STARTED "* ]] && echo yes || echo no)"
check "pythonGameId not exposed"          no  "$([[ "$BODY" == *python_game_id* || "$BODY" == *pythonGameId* ]] && echo yes || echo no)"

echo "== 7. mine"
call a GET /game_sessions/mine
check "mine -> 200"                       200 "$CODE"

echo
echo "passed $PASS, failed $FAIL"
[ "$FAIL" -eq 0 ]
