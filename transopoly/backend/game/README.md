# Game engine (w gamer rules)

FastAPI service holding Monopoly games in memory. One uvicorn worker, port 8000.
(not unicorn keith)

## Root files

- Dockerfile: python:3.12-slim, installs requirements, copies python/, runs as non-root, healthcheck on /openapi.json, single worker (games live in process memory).
- requirements.txt: fastapi, uvicorn.
- .dockerignore: excludes caches, venvs, .env, .git, Dockerfile, smoke_test.sh.
- smoke_test.sh: curl check against a running engine: create game, roll, wrong-turn roll, fetch state

## python/gameserver.py (HTTP layer)

- PlayerData, CreateGameRequest, ActionRequest: request models. ActionRequest.action is a Literal of all allowed actions; other fields optional.
- ACTION_PARAMS: optional fields passed to server.act (which drops unset ones).
- POST /games -> createGame: builds Players, loads board.json, creates game; GAME_EXISTS if id taken.
- POST /games/{gameId}/action -> doAction: passes the optional fields to server.act.
- GET /games/{gameId}/state/{playerId} -> getGameState: server.getState.

## python/engine.py (game rules)

Module level
- ACTIONS: action name -> Game method name.
- Constants: JAIL_POSITION 10, JAIL_FINE 50, MAX_JAIL_TURNS 3, MAX_DOUBLES 3, PASS_GO_YEEHAW 200.
- ErrorCode: stable error code strings for Rails/React.
- GameError: exception carrying an ErrorCode.
- Player: id, name, position, money (1500), properties, jail state, jail cards, bankrupt flag.

Game: purchase / mortgage
- buyProperty: buy the tile in the player's pending purchase
- declinePurchase: decline pending purchase, starts an auction.
- mortgage: mortgage an owned tile (no houses in its group); auto-pays own pending debt.
- unmortgage: pay mortgage value + 10% to lift mortgage.

Game: auction
- auction: start auction on an unowned buyable tile; initiator bids first.
- placeBid: current bidder raises bid; rotates bidders, finishes if they are the last.
- passAuction: current bidder drops out.
- checkAuctionEnd: finishes if no bidders, or only the highest bidder remains; else None.
- finishAuction: give tile to winner (if valid), clear auction, promote queued debts.

Game: movement / `turns
- movePlayer: move by steps, pay 200 on passing GO.
- calculateRent: property (doubled on full set w/o houses), railroad (25 * 2^(n-1)), utility (dice * 4 or 10).
- resolveTile: apply landing effect: purchase prompt, rent, tax, go to jail, cards, etc.
- rollNMove: roll 2 dice; handles jail rolls, 3rd failed jail roll fine, triple doubles to jail, move and resolve.
- endTurn: pass turn once rolled and nothing pending.
- advanceTurn: next non-bankrupt player; resets roll state.

Game: jail
- sendToJail: move to jail, end rolling.
- getJailedCurrentPlayer: shared check (their turn, in jail, not rolled).
- releaseFromJail: clear jail flags.
- payJailFine: pay 50 to leave before rolling.
- useJailCard: spend a jail card to leave; card returns to its discard pile.
- giveJailCard: add card to player.
- returnJailCard: put card back on its deck's discard pile.
- moveJailCards: transfer jail cards between players (trades).

Game: building
- hasColorSet: player owns every tile of a colour group.
- buildHouse: build on full set, even-build rule, max 5.
- sellHouse: sell a house for half cost, even-sell rule; auto-pays own pending debt.

Game: money
- gainMoney / painMoney: add / remove money.
- transferMoney: move money between players.
- getPlayer: find player by id.

Game: debt / elimination
- createDebt: make a debt; queue it if something is pending, else try to pay now.
- promoteQueuedDebt: move queued debts into pendingAction when free.
- resolveDebt: pay pending debt if affordable (bank or creditor); handles jail-fine exit move.
- declareBankruptcy: allowed only after all houses sold and all mortgaged; eliminates player.
- eliminatePlayer: assets to creditor or bank, houses cleared, jail cards returned, trades dropped, checks game over, advances turn.
- resign: leave anytime; clears own pending action, redirects debts owed to them to bank, eliminates, fixes running auction.
- checkGameOver: one player left -> gameOver, winnerId.

Game: trading
- validateTradeProperties: positions are unique, owned by player, buildable-free groups.
- proposeTrade: validate and store an offer (properties, money, jail cards both offered and requested).
- acceptTrade: recheck, apply 10% interest on mortgaged tiles received, swap assets; may resolve a pending debt.
- rejectTrade: recipient declines offer.
- cancelTrade: proposer withdraws offer.

Game: state
- getState: full snapshot for a player (turn, pending action, auction, debts, trades, players, board). Decks hidden.

GameServer
- fail: standard error dict {success, code, error}.
- getState: state wrapper with game/player not found errors.
- createGame: register a new Game; False if id exists.
- getGame: lookup by id.
- act: dispatch action -> Game method; filters params to the method signature, MISSING_FIELDS on bad args, NOT_ALLOWED on False, GameError -> its code.

## python/board.py

- TILE_CLASSES: json type -> Tile class.
- loadBoard: read board.json, validate types/positions/duplicates/gaps, return list of tiles.

## python/board.json

- 40 tiles: position, type, name, plus price/group/rentLevels/houseCost/mortgageValue or tax amount.

## python/tile.py

- Tile: base (name, position).
- PropertyTile: price, group, rentLevels, houseCost, mortgageValue, owner, houses, mortgaged.
- RailroadTile, UtilityTile: price, mortgageValue, owner, mortgaged.
- TaxTile: amount.
- ChanceTile, CommunityChestTile, GoTile, JailTile, FreeParkingTile, GoToJailTile: markers only.

## python/card.py

- CHANCE_CARDS, COMMUNITY_CHEST_CARDS: card templates (id, text, action, args).
- newDeck: shuffled copy tagged with deck name.
- drawCard: draw, reshuffle discard when empty; jail cards are kept by the player, not discarded. None if deck and discard are both empty.
- doCollect / doPay / doCollectFromEach: money effects (pay and collect-from-each go through debts).
- doMoveTo / doMoveBy: move and resolve the new tile.
- doGoToJail / doJailCard: jail effects.
- CARD_ACTIONS: action -> handler.
- applyCardEffects: dispatch a card to its handler; every handler returns a result dict. deck_empty result if no card was drawn.

## Error codes

Failed responses look like {success: false, code, error}. Clients branch on code; error is display text ONLYt

Engine (ErrorCode in engine.py)
- game_not_found: no game with that id (act, getState). Rails marks the game finished.
- game_exists: createGame with an id already in use.
- game_over: game has ended (act, rollNMove, endTurn). Rails marks the game finished.
- player_not_found: playerId not in the game (act, getState).
- invalid_players: createGame with fewer than 2 players or duplicate playerIds.
- unknown_action: action not in ACTIONS.
- missing_fields: a required field for the action was not sent (e.g. position on buy).
- not_allowed: generic refusal, the action method returned False.
- not_your_turn: roll or endTurn by someone other than the current player.
- player_bankrupt: bankrupt player tried to roll.
- already_rolled: roll after the turn's roll is used up.
- pending_action: roll or endTurn while a purchase, auction or debt is unresolved.
- internal_error: unexpected engine exception; logged, message is "Internal error". Game may be left half-changed. Rails answers 502.

Rails (PythonGameClient)
- engine_unavailable: engine unreachable, timed out or sent invalid JSON. Rails answers 502.
- engine_rejected: engine answered with a non-2xx HTTP status. Rails answers 422.

How do i bolden text guys

All other failures are answered by Rails with 422.
