#!/usr/bin/env bash
# Resign test: 2-player resign ends the game, 3-player resign mid-auction keeps the auction going.
# Needs the engine rebuilt first: docker compose up -d --build game (from transopoly/)
# Usage: ./resign_test.sh [base_url]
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

# get EXPR -> evaluates a python expression on the JSON body in $BODY (as d), "" on error
get() { echo "$BODY" | python3 -c "import sys,json
try:
  d=json.load(sys.stdin); print($1)
except Exception: print('')"; }

# call NAME METHOD PATH [BODY] -> sets $CODE and $BODY
call() {
  local who=$1 method=$2 path=$3 data=$4
  local args=(-s -w '\n%{http_code}' -b "$DIR/$who.jar" -X "$method" "$B$path")
  [ -n "$data" ] && args+=(-H "$J" -d "$data")
  local out; out=$(curl "${args[@]}")
  CODE=${out##*$'\n'}; BODY=${out%$'\n'*}
}

# play NAME ACTION [EXTRA_JSON_FIELDS] -> POST /play with the game_action wrapper
play() {
  local extra=${3:+,$3}
  call "$1" POST /game_sessions/$G/play "{\"game_action\":{\"action\":\"$2\"$extra}}"
}

# check LABEL EXPECTED ACTUAL
check() {
  if [ "$2" == "$3" ]; then echo "  ok   $1"; PASS=$((PASS+1))
  else echo "  FAIL $1 (expected '$2', got '$3')  body: ${BODY:0:200}"; FAIL=$((FAIL+1)); fi
}

# make users a b c; remember each user id
declare -A UID_OF
for u in a b c; do
  UID_OF[$u]=$(curl -s -XPOST $B/users -H "$J" \
    -d "{\"email\":\"$u$S@x.com\",\"username\":\"$u$S\",\"password\":\"$PW\",\"password_confirmation\":\"$PW\"}" \
    | python3 -c 'import sys,json;print(json.load(sys.stdin)["user"]["id"])')
  curl -s -o /dev/null -c "$DIR/$u.jar" -XPOST $B/login -H "$J" \
    -d "{\"email\":\"$u$S@x.com\",\"password\":\"$PW\"}"
done
[ -n "${UID_OF[a]}" ] || { echo "sign-up failed, is the api running?"; exit 1; }

# start_game USER... -> first user hosts, the rest join, all ready, host starts; fills SEAT_USER
declare -A SEAT_USER
start_game() {
  local host=$1; shift
  call $host POST /game_sessions; G=$(echo "$BODY" | json gameId)
  [ -n "$G" ] || { echo "create failed: $BODY"; exit 1; }
  for u in "$@"; do call $u POST /game_sessions/$G/join; done
  for u in $host "$@"; do call $u POST /game_sessions/$G/ready; done
  call $host POST /game_sessions/$G/start
  [ "$CODE" == 200 ] || { echo "start failed: $BODY"; exit 1; }
  # map seat number -> user name from the lobby's player list
  call $host GET /game_sessions/$G
  SEAT_USER=()
  for u in $host "$@"; do
    local seat; seat=$(get "[p['playerId'] for p in d['players'] if p['userId']==${UID_OF[$u]}][0]")
    SEAT_USER[$seat]=$u
  done
}

echo "== 1. 2 players: seat 2 resigns (not their turn) -> game over, seat 1 wins"
start_game a b
call a GET /game_sessions/$G/state
check "seat 1 has the first turn"          1 "$(get "d['state']['currentTurn']")"
play ${SEAT_USER[2]} resign
check "resign -> 200"                      200 "$CODE"
check "result type is resign"              resign "$(get "d['result']['type']")"
check "gameOver is true"                   True "$(get "d['state']['gameOver']")"
check "winnerId is seat 1"                 1 "$(get "d['state']['winnerId']")"
call a GET /game_sessions/$G
check "rails status finished"              finished "$(get "d['status']")"
check "rails winner is seat 1's user"      "${UID_OF[${SEAT_USER[1]}]}" "$(get "d['winnerId']")"
play ${SEAT_USER[1]} roll
check "play after game over -> 422"        422 "$CODE"
call a GET /game_sessions/$G/state
check "state still readable when finished" 200 "$CODE"

echo "== 2. 3 players: highest bidder resigns mid-auction -> auction continues"
start_game a b c
# play turns until someone lands on an unowned property, then decline it to start an auction
AUCTION=""
for i in $(seq 1 60); do
  call a GET /game_sessions/$G/state
  CUR=${SEAT_USER[$(get "d['state']['currentTurn']")]}
  if [ "$(get "d['state']['hasRolled']")" != True ]; then
    play $CUR roll
  fi
  PTYPE=$(get "(d['state']['pendingAction'] or {}).get('type')")
  if [ "$PTYPE" == purchase ]; then
    play $CUR decline
    check "decline starts an auction"      auction_started "$(get "d['result']['type']")"
    AUCTION=yes; break
  elif [ "$PTYPE" != None ]; then
    echo "  (stuck on a pending '$PTYPE' before any auction, rerun the script)"; break
  fi
  # doubles give another roll, so only end the turn once the roll is used up
  [ "$(get "d['state']['hasRolled']")" == True ] && play $CUR endTurn
done

if [ -z "$AUCTION" ]; then
  echo "  FAIL no auction reached"; FAIL=$((FAIL+1))
else
  POS=$(get "d['state']['auction']['position']")
  BIDDER=$(get "d['state']['auction']['activeBidders'][0]")
  RESIGNER=${SEAT_USER[$BIDDER]}
  play $RESIGNER bid '"amount":10'
  check "first bid -> 200"                 200 "$CODE"
  check "resigner is highest bidder"       "$BIDDER" "$(get "d['state']['auction']['highestBidder']")"

  play $RESIGNER resign
  check "resign mid-auction -> 200"        200 "$CODE"
  check "game is not over"                 False "$(get "d['state']['gameOver']")"
  check "auction still running"            auction "$(get "d['state']['pendingAction']['type']")"
  check "highestBidder reset"              None "$(get "d['state']['auction']['highestBidder']")"
  check "currentBid reset"                 0 "$(get "d['state']['auction']['currentBid']")"
  check "resigner left activeBidders"      False "$(get "$BIDDER in d['state']['auction']['activeBidders']")"
  check "resigner is bankrupt"             True "$(get "[p['bankrupt'] for p in d['state']['players'] if p['id']==$BIDDER][0]")"
  check "auction has 2 bidders left"       2 "$(get "len(d['state']['auction']['activeBidders'])")"

  play $RESIGNER roll
  check "resigned player can't act -> 422" 422 "$CODE"
  play $RESIGNER resign
  check "resign twice -> 422"              422 "$CODE"

  # the two players left finish the auction: one bids, the other passes
  # (re-read state: the 422 checks above left an error body in $BODY)
  call a GET /game_sessions/$G/state
  NEXT=$(get "d['state']['auction']['activeBidders'][0]")
  [ -n "$NEXT" ] || { echo "  FAIL could not read next bidder"; FAIL=$((FAIL+1)); }
  play ${SEAT_USER[$NEXT]} bid '"amount":20'
  check "remaining bidder bids -> 200"     200 "$CODE"
  OTHER=$(get "d['state']['auction']['activeBidders'][0]")
  play ${SEAT_USER[$OTHER]} passAuction
  check "pass ends the auction"            auction_ended "$(get "d['result']['type']")"
  check "winner is the 20 bidder"          "$NEXT" "$(get "d['result']['winnerId']")"
  check "auction cleared"                  None "$(get "d['state']['auction']")"
  check "tile owned by the winner"         True "$(get "$POS in [p for p in d['state']['players'] if p['id']==$NEXT][0]['properties']")"
fi

echo
echo "passed $PASS, failed $FAIL"
[ "$FAIL" -eq 0 ]
