# **************************************************************************** #
#                                                                              #
#                                                         :::      ::::::::    #
#    bot.py                                             :+:      :+:    :+:    #
#                                                     +:+ +:+         +:+      #
#    By: keteo <keteo@student.42kl.edu.my>          +#+  +:+       +#+         #
#                                                 +#+#+#+#+#+   +#+            #
#    Created: 2026/12/18 10:17:13 by keteo             #+#    #+#              #
#    Updated: 2026/12/18 10:17:13 by keteo            ###   ########.fr        #
#                                                                              #
# **************************************************************************** #
from engine import ErrorCode


#This function handles whatever action was decided on in the entrypoint function
def resolve_bot_pending(self, gameId, botId, state):
	pending = state["pendingAction"]

	if pending["type"] == "purchase":
		position = pending["position"]
		if self.should_bot_buy(state, pending):
			return self.act(gameId, botId, "buy", position=position)
		return self.act(gameId, botId, "decline")

	if pending["type"] == "debt":
		return self.resolve_bot_debt(gameId, botId, state)

	if pending["type"] == "auction":
		return self.fail(ErrorCode.NOT_ALLOWED, "Bot auction handling is not implemented")

	return self.fail(ErrorCode.NOT_ALLOWED, "Unknown bot pending action")

#
def bot_trade_response(self, gameId, botId, state, trade):
	receivedProperties = [
		state["board"][position]
		for position in trade["offerProperties"]
	]
	givenProperties = [
		state["board"][position]
		for position in trade["requestProperties"]
	]
	#The bot will try to always to get a positive trade in terms of value of property and money
	netValue = (
		sum(tile["price"] or 0 for tile in receivedProperties)
		- sum(tile["price"] or 0 for tile in givenProperties)
		+ trade["offerMoney"]
		- trade["requestMoney"]
	)
	isPropertyGift = (
		bool(trade["offerProperties"])
		and not trade["requestProperties"]
		and trade["requestMoney"] == 0
		and trade["requestJailCards"] == 0
	)

	action = "acceptTrade" if isPropertyGift or netValue > 0 else "rejectTrade"
	return self.act(gameId, botId, action, tradeId=trade["tradeId"])


def handle_bot_trade_offers(self, gameId, botId):
	game = self.getGame(gameId)
	if game is None:
		return self.fail(ErrorCode.GAME_NOT_FOUND, "Game not found")
	bot = game.getPlayer(botId)
	if bot is None or not bot.isBot:
		return self.fail(ErrorCode.PLAYER_NOT_FOUND, "Bot not found")

	state = game.getState(botId)
	if not state:
		return self.fail(ErrorCode.PLAYER_NOT_FOUND, "Bot not found")

	for trade in state["tradeOffers"]:
		if trade["toPlayerId"] == botId:
			return self.bot_trade_response(gameId, botId, state, trade)

	return {"success": True, "responded": False}

#the bot will try to initiate trade to complete it's own color set
def bot_trade_logic(self, gameId, botId):
	game = self.getGame(gameId)
	if game is None:
		return None
	state = game.getState(botId)
	if not state:
		return None

	for trade in state["tradeOffers"]:
		if trade["toPlayerId"] == botId:
			return self.bot_trade_response(gameId, botId, state, trade)

	if any(trade["fromPlayerId"] == botId for trade in state["tradeOffers"]):
		return None

	botProperties = state["player"]["properties"]
	for targetPosition, targetTile in enumerate(state["board"]):
		if targetTile is None or targetTile["owner"] in (None, botId):
			continue
		targetGroup = targetTile["group"]
		if targetGroup is None:
			continue

		if not any(
			tile is not None
			and tile["group"] == targetGroup
			and tile["owner"] == botId
			for tile in state["board"]
		):
			continue

		offerPosition = next(
			(
				position for position in botProperties
				if state["board"][position]["group"] != targetGroup
			),
			None,
		)
		if offerPosition is not None:
			return self.act(
				gameId,
				botId,
				"proposeTrade",
				toPlayerId=targetTile["owner"],
				offerProperties=[offerPosition],
				requestProperties=[targetPosition],
			)
	return None

#this is the entry point for the bot when it is it's turn and determines the pending action
def run_bot_turn(self, gameId, botId):
	game = self.getGame(gameId)
	if game is None:
		return self.fail(ErrorCode.GAME_NOT_FOUND, "Game not found")
	if game.gameOver:
		return self.fail(ErrorCode.GAME_OVER, "The game is over.")
	player = game.getPlayer(botId)
	if player is None or not player.isBot:
		return self.fail(ErrorCode.PLAYER_NOT_FOUND, "Bot not found")
	if game.players[game.currentTurnIndex].playerId != botId:
		return self.fail(ErrorCode.NOT_YOUR_TURN, "Not the bot's turn.")

	for _ in range(50):
		state = game.getState(botId)
		pending = state["pendingAction"]
		if pending is not None:
			result = self.resolve_bot_pending(gameId, botId, state)
			if not result["success"]:
				return result
			continue

		if not state["hasRolled"]:
			result = self.act(gameId, botId, "roll")
			if not result["success"]:
				return result
			continue

		tradeResult = self.bot_trade_logic(gameId, botId)
		if tradeResult is not None:
			if not tradeResult["success"]:
				return tradeResult
			continue

		position = self.choose_bot_build(state)
		if position is not None:
			self.act(gameId, botId, "build", position=position)
		return self.act(gameId, botId, "endTurn")

	return self.fail(ErrorCode.INTERNAL_ERROR, "Bot turn exceeded its action limit")


def should_bot_buy(self, state, pending):
	player = state["player"]
	price = state["board"][pending["position"]]["price"]
	reserve = {"easy": 0, "normal": 250, "hard": 500}[player["difficulty"]]
	return player["money"] - price >= reserve


def resolve_bot_debt(self, gameId, botId, state):
	player = state["player"]
	for position in player["properties"]:
		tile = state["board"][position]
		if tile["houses"] > 0:
			result = self.act(gameId, botId, "sellHouse", position=position)
			if result["success"]:
				return result
	for position in player["properties"]:
		tile = state["board"][position]
		if not tile["mortgaged"]:
			result = self.act(gameId, botId, "mortgage", position=position)
			if result["success"]:
				return result
	return self.act(gameId, botId, "bankrupt")


def choose_bot_build(self, state):
	return None


class BotMixin:
	resolve_bot_pending = resolve_bot_pending
	bot_trade_response = bot_trade_response
	handle_bot_trade_offers = handle_bot_trade_offers
	bot_trade_logic = bot_trade_logic
	run_bot_turn = run_bot_turn
	should_bot_buy = should_bot_buy
	resolve_bot_debt = resolve_bot_debt
	choose_bot_build = choose_bot_build
