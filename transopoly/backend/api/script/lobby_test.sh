#!/usr/bin/env bash
# Lobby ready/start/leave test. Usage: ./lobby_test.sh [base_url]
B="${1:-http://localhost:3000}"
J='Content-Type: application/json'
S=$RANDOM                       # unique emails each run
DIR=$(mktemp -d); trap 'rm -rf "$DIR"' EXIT

r() { echo "--- $1"; shift; curl -s -w " [HTTP %{http_code}]\n" "$@"; echo; }

for u in a b c; do
  curl -s -o /dev/null -XPOST $B/users -H "$J" \
    -d "{\"email\":\"$u$S@x.com\",\"username\":\"$u$S\",\"password\":\"pw123456\",\"password_confirmation\":\"pw123456\"}"
  curl -s -o /dev/null -c $DIR/$u.jar -XPOST $B/login -H "$J" \
    -d "{\"email\":\"$u$S@x.com\",\"password\":\"pw123456\"}"
done

G=$(curl -s -b $DIR/a.jar -XPOST $B/game_sessions | python3 -c 'import sys,json;print(json.load(sys.stdin)["gameId"])')
echo "game $G"

r "1 A starts alone (expect 422)"          -b $DIR/a.jar -XPOST $B/game_sessions/$G/start
r "2 B joins"                              -b $DIR/b.jar -XPOST $B/game_sessions/$G/join
r "3 A starts, nobody ready (expect 422)"  -b $DIR/a.jar -XPOST $B/game_sessions/$G/start
r "4 C readies, not in game (expect 403)"  -b $DIR/c.jar -XPOST $B/game_sessions/$G/ready
r "5 A ready (ready:true, canStart:false)" -b $DIR/a.jar -XPOST $B/game_sessions/$G/ready
r "6 A un-ready (toggle -> false)"         -b $DIR/a.jar -XPOST $B/game_sessions/$G/ready
r "7 A ready again"                        -b $DIR/a.jar -XPOST $B/game_sessions/$G/ready
r "8 C joins"                              -b $DIR/c.jar -XPOST $B/game_sessions/$G/join
r "9 C leaves (resets everyone)"           -b $DIR/c.jar -XPOST $B/game_sessions/$G/leave
r "10 A ready (expect true again => it was reset)" -b $DIR/a.jar -XPOST $B/game_sessions/$G/ready
r "11 B ready (canStart:true)"             -b $DIR/b.jar -XPOST $B/game_sessions/$G/ready
r "12 B starts, not host (expect 403)"     -b $DIR/b.jar -XPOST $B/game_sessions/$G/start
r "13 A starts (expect 200)"               -b $DIR/a.jar -XPOST $B/game_sessions/$G/start
r "14 A ready after start (expect 422)"    -b $DIR/a.jar -XPOST $B/game_sessions/$G/ready
