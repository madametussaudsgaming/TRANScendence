#!/usr/bin/env bash
# Dev bot tool smoke test. Needs the compose stack up (api on :3000).
set -u
API=${API:-http://localhost:3000}
JAR=$(mktemp); trap 'rm -f "$JAR"' EXIT
U="bt$RANDOM"
pass=0; fail=0
check() { if echo "$2" | grep -q "$3"; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1: $2"; fail=$((fail+1)); fi; }
post() { curl -s -b "$JAR" -c "$JAR" -X POST -H 'Content-Type: application/json' "$API$1" ${2:+-d "$2"}; }

curl -s -c "$JAR" -X POST -H 'Content-Type: application/json' "$API/users" \
  -d "{\"email\":\"$U@x.io\",\"username\":\"$U\",\"password\":\"pw123456\",\"password_confirmation\":\"pw123456\"}" >/dev/null
post /login "{\"email\":\"$U@x.io\",\"password\":\"pw123456\"}" >/dev/null

r=$(curl -s -X POST -H 'Content-Type: application/json' "$API/users" -d '{"email":"z@z.io","username":"bot_99","password":"pw123456","password_confirmation":"pw123456"}')
check "humans can't take bot_ names" "$r" "can't start with bot_"

GID=$(post /game_sessions | sed -E 's/.*"gameId":([0-9]+).*/\1/')
check "add bot 1" "$(post /dev/game_sessions/$GID/bots)" '"playerId":2'
check "add bot 2" "$(post /dev/game_sessions/$GID/bots)" '"playerId":3'
check "add bot 3" "$(post /dev/game_sessions/$GID/bots)" '"playerId":4'
check "lobby full" "$(post /dev/game_sessions/$GID/bots)" 'Game is full'
check "remove bot" "$(curl -s -b "$JAR" -X DELETE "$API/dev/game_sessions/$GID/bots/4")" '"success":true'
check "can't remove a human" "$(curl -s -b "$JAR" -X DELETE "$API/dev/game_sessions/$GID/bots/1")" 'No bot in that seat'
post /game_sessions/$GID/ready >/dev/null
check "start with bots" "$(post /game_sessions/$GID/start)" '"success":true'

# human's turn first: roll, settle anything pending, end turn, then let bots go
for i in $(seq 1 15); do
  post /game_sessions/$GID/play '{"game_action":{"action":"roll"}}' >/dev/null
  post /game_sessions/$GID/play '{"game_action":{"action":"decline"}}' >/dev/null
  post /game_sessions/$GID/play '{"game_action":{"action":"passAuction"}}' >/dev/null
  post /game_sessions/$GID/play '{"game_action":{"action":"endTurn"}}' >/dev/null
  t=$(post /dev/game_sessions/$GID/bots/tick)
  echo "$t" | grep -q '"success":true' || { echo "tick $i: $t"; break; }
done
check "tick runs bots" "$t" '"success":true'
check "bots idle until a human acts" "$(post /dev/game_sessions/$GID/bots/tick)" '"steps":\[\]\|"status":"finished"'
check "manual bot play reaches engine" "$(post /dev/game_sessions/$GID/bots/2/play '{"game_action":{"action":"roll"}}')" '"code":"\|"success":true'
check "bots can't log in" "$(post /login '{"email":"bot_1@bots.invalid","password":"x"}')" 'Invalid'

echo "$pass passed, $fail failed"
