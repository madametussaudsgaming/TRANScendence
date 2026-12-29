#!/usr/bin/env bash
# Quick check that the game engine container works.
# Usage: ./smoke_test.sh            (defaults to http://127.0.0.1:8000)
#        ./smoke_test.sh http://host:port
set -euo pipefail
URL="${1:-http://127.0.0.1:8000}"
GAME="smoke-$(date +%s)"

echo "1) Create game $GAME"
curl -sf -X POST "$URL/games" -H "Content-Type: application/json" \
  -d "{\"gameId\":\"$GAME\",\"players\":[{\"playerId\":1,\"name\":\"Alice\"},{\"playerId\":2,\"name\":\"Bob\"}]}"
echo

echo "2) Player 1 rolls"
curl -sf -X POST "$URL/games/$GAME/action" -H "Content-Type: application/json" \
  -d '{"playerId":1,"action":"roll"}' | python3 -c "import sys,json; r=json.load(sys.stdin); print('success:', r['success'], '| result:', r.get('result', r.get('error')))"

echo "3) Player 2 tries to roll (should be refused with success:false)"
curl -sf -X POST "$URL/games/$GAME/action" -H "Content-Type: application/json" \
  -d '{"playerId":2,"action":"roll"}'
echo

echo "4) State for player 1"
curl -sf "$URL/games/$GAME/state/1" | python3 -c "import sys,json; s=json.load(sys.stdin)['state']; print('turn:', s['currentTurn'], '| position:', s['player']['position'], '| money:', s['player']['money'])"

echo "5) Test bot metadata and off-turn trade response"
BOT_GAME="smoke-bot-$(date +%s)"
curl -sf -X POST "$URL/games" -H "Content-Type: application/json" \
  -d "{\"gameId\":\"$BOT_GAME\",\"players\":[{\"playerId\":1,\"name\":\"Alice\"}],\"bots\":[{\"name\":\"CPU 1\",\"difficulty\":\"normal\"}]}" \
  | python3 -c "import sys,json; r=json.load(sys.stdin); assert r['success'], r; print('created:', r['gameId'])"

curl -sf "$URL/games/$BOT_GAME/state/1" \
  | python3 -c "
import sys,json
r=json.load(sys.stdin)
assert r['success'], r
players=r['state']['players']
assert len(players)==2, players
bot=next(p for p in players if p['id']==2)
assert bot['isBot'] is True, bot
assert bot['difficulty']=='normal', bot
print('bot:', bot['name'], '| difficulty:', bot['difficulty'])
"

BOT_TRADE_RESPONSE_FILE="$(mktemp)"
BOT_TRADE_STATUS="$(
  curl -sS -o "$BOT_TRADE_RESPONSE_FILE" -w '%{http_code}' \
    -X POST "$URL/games/$BOT_GAME/bots/2/respond-trades"
)"
if [ "$BOT_TRADE_STATUS" != "200" ]; then
  echo "off-turn trade endpoint returned HTTP $BOT_TRADE_STATUS"
  cat "$BOT_TRADE_RESPONSE_FILE"
  rm -f "$BOT_TRADE_RESPONSE_FILE"
  echo "If this route is missing, rebuild/recreate the game container:"
  echo "  docker compose up -d --build game"
  exit 1
fi
python3 - "$BOT_TRADE_RESPONSE_FILE" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as response_file:
    response_text = response_file.read()
try:
    result = json.loads(response_text)
except json.JSONDecodeError as error:
    raise SystemExit(
        f"off-turn trade endpoint returned an empty/non-JSON body: {response_text!r} ({error})"
    )
assert result["success"] is True, result
assert result["responded"] is False, result
print("off-turn trade handler:", result)
PY
rm -f "$BOT_TRADE_RESPONSE_FILE"

echo "5b) Test bot-turn orchestration"
BOT_TURN_GAME="smoke-turn-$(date +%s)"
BOT_TURN_URL="$URL" BOT_TURN_GAME="$BOT_TURN_GAME" python3 - <<'PY'
import json
import os
import urllib.request

base = os.environ["BOT_TURN_URL"].rstrip("/")
game_id = os.environ["BOT_TURN_GAME"]


def request(method, path, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(
        base + path,
        data=data,
        method=method,
        headers={"Content-Type": "application/json"} if data is not None else {},
    )
    with urllib.request.urlopen(req) as response:
        return json.load(response)


created = request("POST", "/games", {
    "gameId": game_id,
    "players": [{"playerId": 1, "name": "Alice"}],
    "bots": [{"name": "CPU 1", "difficulty": "normal"}],
})
assert created["success"], created

while True:
    rolled = request("POST", f"/games/{game_id}/action", {
        "playerId": 1,
        "action": "roll",
    })
    assert rolled["success"], rolled

    pending = rolled["state"]["pendingAction"]
    if pending and pending["type"] == "purchase":
        bought = request("POST", f"/games/{game_id}/action", {
            "playerId": 1,
            "action": "buy",
            "position": pending["position"],
        })
        assert bought["success"], bought

    state = request("GET", f"/games/{game_id}/state/1")
    assert state["success"], state
    if state["state"]["hasRolled"]:
        break

ended = request("POST", f"/games/{game_id}/action", {
    "playerId": 1,
    "action": "endTurn",
})

assert ended["success"], ended
assert "botTurns" in ended, ended
print("bot-turn orchestration:", ended["botTurns"])
assert ended["botTurns"]["success"], ended["botTurns"]

state = request("GET", f"/games/{game_id}/state/1")
assert state["success"], state
print("turn after bot chain:", state["state"]["currentTurn"])

assert state["state"]["currentTurn"] == 1, state["state"]
PY

echo "6) Test automatic bot response to a human property gift"
TRADE_URL="$URL" TRADE_GAME_BASE="smoke-trade-$(date +%s)" python3 - <<'PY'
import json
import os
import urllib.request

base = os.environ["TRADE_URL"].rstrip("/")
game_base = os.environ["TRADE_GAME_BASE"]


def request(method, path, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(
        base + path,
        data=data,
        method=method,
        headers={"Content-Type": "application/json"} if data is not None else {},
    )
    with urllib.request.urlopen(req) as response:
        return json.load(response)


for attempt in range(60):
    game_id = f"{game_base}-{attempt}"
    created = request("POST", "/games", {
        "gameId": game_id,
        "players": [{"playerId": 1, "name": "Alice"}],
        "bots": [{"name": "CPU 1", "difficulty": "normal"}],
    })
    assert created["success"], created

    rolled = request("POST", f"/games/{game_id}/action", {
        "playerId": 1,
        "action": "roll",
    })
    if not rolled["success"]:
        continue

    state = rolled["state"]
    pending = state["pendingAction"]
    if pending is None or pending["type"] != "purchase":
        continue

    position = pending["position"]
    bought = request("POST", f"/games/{game_id}/action", {
        "playerId": 1,
        "action": "buy",
        "position": position,
    })
    assert bought["success"], bought

    proposed = request("POST", f"/games/{game_id}/action", {
        "playerId": 1,
        "action": "proposeTrade",
        "toPlayerId": 2,
        "offerProperties": [position],
        "requestProperties": [],
    })
    assert proposed["success"], proposed
    bot_response = proposed.get("botTradeResponse")
    assert bot_response and bot_response["success"], proposed

    final_state = request("GET", f"/games/{game_id}/state/1")
    assert final_state["success"], final_state
    tile = final_state["state"]["board"][position]
    assert tile["owner"] == 2, (position, tile)
    print(
        "human-to-bot property gift:",
        "position", position,
        "| bot response:", bot_response["result"]["type"],
    )
    break
else:
    raise AssertionError("Could not land human player on a purchasable property in 60 attempts")
PY

echo "7) Test bot auction handling"
AUCTION_URL="$URL" AUCTION_GAME_BASE="smoke-auction-$(date +%s)" python3 - <<'PY'
import json
import os
import urllib.request

base = os.environ["AUCTION_URL"].rstrip("/")
game_base = os.environ["AUCTION_GAME_BASE"]


def request(method, path, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(
        base + path,
        data=data,
        method=method,
        headers={"Content-Type": "application/json"} if data is not None else {},
    )
    with urllib.request.urlopen(req) as response:
        return json.load(response)


for attempt in range(60):
    game_id = f"{game_base}-{attempt}"
    created = request("POST", "/games", {
        "gameId": game_id,
        "players": [{"playerId": 1, "name": "Alice"}],
        "bots": [{"name": "CPU 1", "difficulty": "normal"}],
    })
    assert created["success"], created

    rolled = request("POST", f"/games/{game_id}/action", {
        "playerId": 1,
        "action": "roll",
    })
    if not rolled["success"]:
        continue

    pending = rolled["state"]["pendingAction"]
    if pending is None or pending["type"] != "purchase":
        continue

    position = pending["position"]
    declined = request("POST", f"/games/{game_id}/action", {
        "playerId": 1,
        "action": "decline",
    })
    assert declined["success"], declined

    auction_state = declined["state"]["auction"]
    assert auction_state is not None, declined
    assert auction_state["position"] == position, auction_state
    assert auction_state["activeBidders"][0] == 1, auction_state

    bid = request("POST", f"/games/{game_id}/action", {
        "playerId": 1,
        "action": "bid",
        "amount": 1,
    })
    assert bid["success"], bid
    assert "botAuction" in bid, bid
    assert bid["botAuction"]["success"], bid["botAuction"]

    state = request("GET", f"/games/{game_id}/state/1")
    assert state["success"], state

    if state["state"]["auction"] is not None:
        passed = request("POST", f"/games/{game_id}/action", {
            "playerId": 1,
            "action": "passAuction",
        })
        assert passed["success"], passed
        state = request("GET", f"/games/{game_id}/state/1")
        assert state["success"], state

    assert state["state"]["auction"] is None, state["state"]
    assert state["state"]["pendingAction"] is None, state["state"]
    owner = state["state"]["board"][position]["owner"]
    assert owner in (1, 2), (position, owner)
    print("bot auction handling:", "position", position, "| owner:", owner)
    break
else:
    raise AssertionError("Could not land human player on a purchasable property in 60 attempts")
PY

echo "8) Test normal/hard bot policy integration"
BOT_POLICY_URL="$URL" BOT_POLICY_GAME="smoke-policy-$(date +%s)" python3 - <<'PY'
import json
import os
import urllib.request

base = os.environ["BOT_POLICY_URL"].rstrip("/")
game_id = os.environ["BOT_POLICY_GAME"]


def request(method, path, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(
        base + path,
        data=data,
        method=method,
        headers={"Content-Type": "application/json"} if data is not None else {},
    )
    with urllib.request.urlopen(req) as response:
        return json.load(response)


created = request("POST", "/games", {
    "gameId": game_id,
    "players": [{"playerId": 1, "name": "Alice"}],
    "bots": [
        {"name": "Normal CPU", "difficulty": "normal"},
        {"name": "Hard CPU", "difficulty": "hard"},
    ],
})
assert created["success"], created

while True:
    rolled = request("POST", f"/games/{game_id}/action", {
        "playerId": 1,
        "action": "roll",
    })
    assert rolled["success"], rolled

    pending = rolled["state"]["pendingAction"]
    if pending and pending["type"] == "purchase":
        bought = request("POST", f"/games/{game_id}/action", {
            "playerId": 1,
            "action": "buy",
            "position": pending["position"],
        })
        assert bought["success"], bought

    state = request("GET", f"/games/{game_id}/state/1")
    assert state["success"], state
    if state["state"]["hasRolled"]:
        break

ended = request("POST", f"/games/{game_id}/action", {
    "playerId": 1,
    "action": "endTurn",
})
assert ended["success"], ended
assert "botTurns" in ended, ended
assert ended["botTurns"]["success"], ended["botTurns"]

bot_results = ended["botTurns"]["results"]
assert len(bot_results) == 2, bot_results
assert all(result["success"] for result in bot_results), bot_results

state = request("GET", f"/games/{game_id}/state/1")
assert state["success"], state
assert state["state"]["currentTurn"] == 1, state["state"]
assert state["state"]["gameOver"] is False, state["state"]

bot_players = [
    player for player in state["state"]["players"]
    if player["isBot"]
]
assert {player["difficulty"] for player in bot_players} == {"normal", "hard"}, bot_players
print("normal/hard bot policy integration:", {
    "botTurns": len(bot_results),
    "currentTurn": state["state"]["currentTurn"],
    "bots": [
        {
            "id": player["id"],
            "difficulty": player["difficulty"],
            "position": player["position"],
            "money": player["money"],
            "properties": len(player["properties"]),
        }
        for player in bot_players
    ],
})
PY

echo "All requests answered."