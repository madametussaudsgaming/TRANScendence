import os
from contextlib import contextmanager
from threading import RLock

from fastapi import FastAPI
from pydantic import BaseModel
from board import loadBoard
from engine import GameServer as EngineGameServer, Player, ErrorCode
from bot import BotMixin
from typing import Literal, Optional


class GameServer(EngineGameServer, BotMixin):
	def __init__(self):
		super().__init__()
		self.gameLocks = {}
		self.processingAuctionGames = set()

	def getGameLock(self, gameId):
		if gameId not in self.gameLocks:
			self.gameLocks[gameId] = RLock()
		return self.gameLocks[gameId]

	@contextmanager
	def lockedGame(self, gameId):
		with self.getGameLock(gameId):
			yield self.getGame(gameId)

	def act(self, gameId, playerId, action, **params):
		with self.lockedGame(gameId):
			if gameId in self.processingAuctionGames:
				return super().act(gameId, playerId, action, **params)

			result = super().act(gameId, playerId, action, **params)

			if action == "proposeTrade" and result.get("success"):
				targetId = params.get("toPlayerId")
				game = self.getGame(gameId)
				target = game.getPlayer(targetId) if game is not None and targetId is not None else None
				if target is not None and target.isBot:
					result["botTradeResponse"] = self.handleBotTradeOffers(gameId, targetId)
			if action in ("decline", "bid", "passAuction") and result.get("success"):
				auctionResult = self.processBotAuctionTurns(gameId)
				if auctionResult:
					result["botAuction"] = auctionResult

			return result

	def processBotAuctionTurns(self, gameId):
		game = self.getGame(gameId)
		if game is None:
			return self.fail(ErrorCode.GAME_NOT_FOUND, "Game not found")

		results = []
		self.processingAuctionGames.add(gameId)
		try:
			while game.auctionState is not None:
				activeBidders = game.auctionState["activeBidders"]
				if not activeBidders:
					break

				botId = activeBidders[0]
				bot = game.getPlayer(botId)
				if bot is None or not bot.isBot:
					break

				state = game.getState(botId)
				if state is None:
					results.append(self.fail(ErrorCode.PLAYER_NOT_FOUND, "Bot not found"))
					break

				result = self.resolveBotAuction(gameId, botId, state)
				results.append(result)
				if not result["success"]:
					break
		finally:
			self.processingAuctionGames.discard(gameId)

		return {
			"success": all(result["success"] for result in results),
			"results": results,
		}

	def runBotChain(self, gameId):
		results = []
		with self.lockedGame(gameId) as game:
			if game is None:
				return self.fail(ErrorCode.GAME_NOT_FOUND, "Game not found")

			while not game.gameOver:
				player = game.players[game.currentTurnIndex]
				if not player.isBot:
					break
				result = self.runBotTurn(gameId, player.playerId)
				results.append(result)
				if not result["success"]:
					break

			return {
				"success": all(result["success"] for result in results),
				"results": results,
			}

	def runOneBotTurn(self, gameId, botId):
		with self.lockedGame(gameId) as game:
			if game is None:
				return self.fail(ErrorCode.GAME_NOT_FOUND, "Game not found")
			player = game.getPlayer(botId)
			if player is None or not player.isBot:
				return self.fail(ErrorCode.PLAYER_NOT_FOUND, "Bot not found")
			if game.players[game.currentTurnIndex].playerId != botId:
				return self.fail(ErrorCode.NOT_YOUR_TURN, "Not the bot's turn.")
			return self.runBotTurn(gameId, botId)


app = FastAPI()
server = GameServer()

# board.json sits next to this file, whatever directory the server is started from
BOARD_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "board.json")

class PlayerData(BaseModel):
	playerId: int
	name: str

#This is to distinguish between actual players and bots
class BotData(BaseModel):
	name: str
	difficulty: Literal["normal", "hard"] = "normal"

class CreateGameRequest(BaseModel):
	gameId: str
	players: list[PlayerData]
	bots: list[BotData] = []

# class RollRequest(BaseModel):
# 	playerId: int

class ActionRequest(BaseModel):
	playerId: int
	action: Literal[
		"roll",
		"buy",
		"decline",
		"endTurn",
		"mortgage",
		"build",
		"jailPay",
		"jailCard",
		"bid",
		"passAuction",
		"sellHouse",
		"bankrupt",
		"proposeTrade",
		"acceptTrade",
		"rejectTrade",
		"cancelTrade",
		"unmortgage",
		"resign"
	]
	position: Optional[int] = None
	amount: Optional[int] = None
	# trading
	tradeId: Optional[int] = None
	toPlayerId: Optional[int] = None
	offerProperties: Optional[list[int]] = None
	requestProperties: Optional[list[int]] = None
	offerMoney: Optional[int] = None
	requestMoney: Optional[int] = None
	offerJailCards: Optional[int] = None
	requestJailCards: Optional[int] = None

# every optional field that gets forwarded to the game method when it's set
ACTION_PARAMS = (
	"position",
	"amount",
	"tradeId",
	"toPlayerId",
	"offerProperties",
	"requestProperties",
	"offerMoney",
	"requestMoney",
	"offerJailCards",
	"requestJailCards",
)

@app.post("/games")
def createGame(request: CreateGameRequest):
	ids = [p.playerId for p in request.players]
	if len(ids) + len(request.bots) < 2:
		return server.fail(ErrorCode.INVALID_PLAYERS, "At least 2 players required")
	if len(ids) != len(set(ids)):
		return server.fail(ErrorCode.INVALID_PLAYERS, "Duplicate playerId")
	players = [
		Player(player.playerId, player.name)
		for player in request.players
	]
	used_ids = set(ids)
	next_player_id = 1
	for bot in request.bots:
		while next_player_id in used_ids:
			next_player_id += 1
		players.append(Player(
			next_player_id,
			bot.name,
			isBot=True,
			difficulty=bot.difficulty,
		))
		used_ids.add(next_player_id)
		next_player_id += 1
	board = loadBoard(BOARD_PATH)
	with server.getGameLock(request.gameId):
		success = server.createGame(request.gameId, players, board)
	if not success:
		return server.fail(ErrorCode.GAME_EXISTS, "Game already exists")
	return {
		"success": True,
		"gameId": request.gameId
	}

@app.post("/games/{gameId}/action")
async def doAction(gameId: str, req: ActionRequest):
	params = {}
	for field in ACTION_PARAMS:
		value = getattr(req, field)
		if value is not None:
			params[field] = value
	with server.lockedGame(gameId):
		result = server.act(gameId, req.playerId, req.action, **params)
		if req.action == "endTurn" and result.get("success"):
			result["botTurns"] = server.runBotChain(gameId)
		return result


@app.post("/games/{gameId}/bots/{botId}/run-turn")
def runBotTurnRoute(gameId: str, botId: int):
	return server.runOneBotTurn(gameId, botId)


@app.post("/games/{gameId}/bots/{botId}/respond-trades")
def respondBotTrades(gameId: str, botId: int):
	with server.lockedGame(gameId) as game:
		if game is None:
			return server.fail(ErrorCode.GAME_NOT_FOUND, "Game not found")
		return server.handleBotTradeOffers(gameId, botId)

# @app.post("/games/{gameId}/roll")
# def roll(gameId: str, request: RollRequest):
# 	result = server.roll(gameId, request.playerId)
# 	return result

# @app.post("/games/{gameId}/jail/pay")
# def payJailFine(gameId: str, request: RollRequest):
# 	return server.payJailFine(gameId, request.playerId)

# @app.post("/games/{gameId}/jail/card")
# def useJailCard(gameId: str, request: RollRequest):
# 	return server.useJailCard(gameId, request.playerId)

@app.get("/games/{gameId}/state/{playerId}")
def getGameState(gameId: str, playerId: int):
	with server.lockedGame(gameId):
		return server.getState(gameId, playerId)

@app.get("/games/{gameId}/players")
def getPlayers(gameId: str):
	with server.lockedGame(gameId) as game:
		if game is None:
			return server.fail(ErrorCode.GAME_NOT_FOUND, "Game not found")
		players = game.players
	return [
		{
			"playerId": p.playerId,
			"name": p.name,
			"isBot": p.isBot,
			"difficulty": p.difficulty,
		}
		for p in players
	]


