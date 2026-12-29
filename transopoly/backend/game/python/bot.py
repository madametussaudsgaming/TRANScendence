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
import random

from engine import ErrorCode


#This function handles whatever action was decided on in the entrypoint function
def resolveBotPending(self, gameId, botId, state):
	pending = state["pendingAction"]

	if pending["type"] == "purchase":
		position = pending["position"]
		if self.shouldBotBuy(state, pending):
			return self.act(gameId, botId, "buy", position=position)
		return self.act(gameId, botId, "decline")

	if pending["type"] == "debt":
		return self.resolveBotDebt(gameId, botId, state)

	if pending["type"] == "auction":
		return self.resolveBotAuction(gameId, botId, state)

	return self.fail(ErrorCode.NOT_ALLOWED, "Unknown bot pending action")


def resolveBotAuction(self, gameId, botId, state):
	auction = state["auction"]
	if auction is None:
		return self.fail(ErrorCode.NOT_ALLOWED, "No active auction")

	activeBidders = auction["activeBidders"]
	if not activeBidders or activeBidders[0] != botId:
		return self.fail(ErrorCode.NOT_YOUR_TURN, "Not the bot's auction turn")

	position = auction["position"]
	tile = state["board"][position]
	player = state["player"]
	difficulty = player["difficulty"]
	price = tile["price"] or 0
	currentBid = auction["currentBid"]

	group = tile["group"]
	groupTiles = [
		boardTile for boardTile in state["board"]
		if boardTile is not None
		and boardTile["group"] == group
	]
	ownedInGroup = sum(
		1 for boardTile in groupTiles
		if boardTile["owner"] == botId
	)
	opponentOwnedInGroup = sum(
		1 for boardTile in groupTiles
		if boardTile["owner"] is not None
		and boardTile["owner"] != botId
	)

	isSetCompletion = (
		len(groupTiles) > 0
		and ownedInGroup + 1 == len(groupTiles)
	)
	isBlockingOpponent = (
		difficulty == "hard"
		and opponentOwnedInGroup + 1 == len(groupTiles)
	)

	if difficulty == "hard":
		reserve = 250 if isSetCompletion or isBlockingOpponent else 500
		if isSetCompletion:
			maxFraction = 1.15
		elif isBlockingOpponent:
			maxFraction = 1.10
		elif tile["price"] is not None and tile["price"] >= 200:
			maxFraction = 1.05
		else:
			maxFraction = 1.0
	else:
		reserve = 250
		if isSetCompletion:
			maxFraction = 0.75
		elif tile["price"] is not None and tile["price"] < 200:
			maxFraction = 0.70
		else:
			maxFraction = 0.60

	maxAffordable = player["money"] - reserve
	# Add a small, bounded random variance so bots do not bid identically
	# every auction. The variance affects only the bid ceiling.
	randomVariance = random.uniform(0.90, 1.10) if difficulty == "normal" else random.uniform(0.95, 1.05)
	maxBid = min(int(price * maxFraction * randomVariance), maxAffordable)
	if maxBid <= currentBid:
		return self.act(gameId, botId, "passAuction")

	# Keep the bid increment at the engine's practical 10-unit size, but
	# occasionally stop just below the calculated ceiling.
	bidIncrement = 10
	if random.random() < 0.15:
		bidIncrement = max(1, int(bidIncrement * random.uniform(0.5, 0.9)))
	amount = min(maxBid, currentBid + bidIncrement)
	if amount <= currentBid:
		return self.act(gameId, botId, "passAuction")
	return self.act(gameId, botId, "bid", amount=amount)

def botTradeResponse(self, gameId, botId, state, trade):
	# Estimate the value of a trade using property prices plus requested/offered
	# money. This is intentionally simple; it does not model rent or set value.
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

	# Normal bots seek a strictly favorable deal. Hard bots can accept a small
	# loss (up to 50) if the trade helps secure valuable strategic property.
	difficulty = state["player"]["difficulty"]
	acceptTrade = isPropertyGift or netValue > 0
	if difficulty == "hard":
		acceptTrade = acceptTrade or netValue >= -50

	action = "acceptTrade" if acceptTrade else "rejectTrade"
	return self.act(gameId, botId, action, tradeId=trade["tradeId"])


def handleBotTradeOffers(self, gameId, botId):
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
			return self.botTradeResponse(gameId, botId, state, trade)

	return {"success": True, "responded": False}

#the bot will try to initiate trade to complete it's own color set
def botTradeLogic(self, gameId, botId):
	game = self.getGame(gameId)
	if game is None:
		return None
	state = game.getState(botId)
	if not state:
		return None

	for trade in state["tradeOffers"]:
		if trade["toPlayerId"] == botId:
			return self.botTradeResponse(gameId, botId, state, trade)

	# An outgoing offer blocks further proposals until it is answered or
	# cancelled. Track how many times the bot has seen each offer so stale
	# proposals can eventually be removed without using wall-clock time.
	outgoingTrades = [
		trade for trade in state["tradeOffers"]
		if trade["fromPlayerId"] == botId
	]
	if outgoingTrades:
		if not hasattr(self, "_botTradeSeen"):
			self._botTradeSeen = {}

		activeKeys = set()
		for trade in outgoingTrades:
			key = (gameId, botId, trade["tradeId"])
			activeKeys.add(key)
			self._botTradeSeen[key] = self._botTradeSeen.get(key, 0) + 1
			if self._botTradeSeen[key] >= 2:
				self._botTradeSeen.pop(key, None)
				return self.act(
					gameId,
					botId,
					"cancelTrade",
					tradeId=trade["tradeId"],
				)

		for key in list(self._botTradeSeen):
			if key[:2] == (gameId, botId) and key not in activeKeys:
				self._botTradeSeen.pop(key, None)
		return None

	# Only target properties that can help complete a color group for the bot.
	# A candidate needs at least one owned property in that target group.
	difficulty = state["player"]["difficulty"]
	botProperties = state["player"]["properties"]
	candidates = []

	for targetPosition, targetTile in enumerate(state["board"]):
		if targetTile is None or targetTile["owner"] in (None, botId):
			continue
		targetGroup = targetTile["group"]
		if targetGroup is None:
			continue

		groupTiles = [
			tile for tile in state["board"]
			if tile is not None
			and tile["group"] == targetGroup
		]
		ownedInGroup = sum(
			1 for tile in groupTiles
			if tile["owner"] == botId
		)
		if ownedInGroup == 0:
			continue

		offerPositions = [
			position for position in botProperties
			if state["board"][position]["group"] != targetGroup
		]
		if not offerPositions:
			continue

		candidates.append((
			ownedInGroup,
			len(groupTiles),
			targetPosition,
			targetTile,
			offerPositions,
		))

	if not candidates:
		return None

	# Hard bots prioritize the target group where they already own the largest
	# fraction of the set. Normal bots randomly choose to keep trade behavior
	# less predictable and less aggressively optimized.
	if difficulty == "hard":
		candidates.sort(
			key=lambda candidate: (
				candidate[0] / candidate[1],
				candidate[0],
			),
			reverse=True,
		)
	else:
		random.shuffle(candidates)

	# Prefer offering the bot's cheapest property outside the target group.
	# This minimizes the value given up while pursuing set completion.
	for _, _, targetPosition, targetTile, offerPositions in candidates:
		offerPosition = min(
			offerPositions,
			key=lambda position: state["board"][position]["price"] or 0,
		)
		offerTile = state["board"][offerPosition]
		targetPrice = targetTile["price"] or 0
		offerPrice = offerTile["price"] or 0
		priceDifference = max(0, targetPrice - offerPrice)

		# Hard bots may add up to 500 cash to make the deal attractive.
		# Normal bots use at most 100 and preserve a 300 cash reserve.
		if difficulty == "hard":
			offerMoney = min(500, priceDifference)
			maxOfferMoney = state["player"]["money"]
			offerMoney = min(offerMoney, maxOfferMoney)
		else:
			offerMoney = min(100, priceDifference)
			if state["player"]["money"] - offerMoney < 300:
				offerMoney = max(0, state["player"]["money"] - 300)

		return self.act(
			gameId,
			botId,
			"proposeTrade",
			toPlayerId=targetTile["owner"],
			offerProperties=[offerPosition],
			requestProperties=[targetPosition],
			offerMoney=offerMoney,
		)
	return None

#this is the entry point for the bot when it is it's turn and determines the pending action
def runBotTurn(self, gameId, botId):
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
			result = self.resolveBotPending(gameId, botId, state)
			if not result["success"]:
				return result
			continue

		if state["player"]["inJail"] and not state["hasRolled"]:
			jailAction = self.chooseBotJailAction(state)
			if jailAction is not None:
				params = {}
				result = self.act(gameId, botId, jailAction, **params)
				if not result["success"]:
					return result
				continue

		if not state["hasRolled"]:
			result = self.act(gameId, botId, "roll")
			if not result["success"]:
				return result
			continue

		tradeResult = self.botTradeLogic(gameId, botId)
		if tradeResult is not None:
			if not tradeResult["success"]:
				return tradeResult
			continue

		unmortgagePosition = self.chooseBotUnmortgage(state)
		if unmortgagePosition is not None:
			result = self.act(gameId, botId, "unmortgage", position=unmortgagePosition)
			if not result["success"]:
				return result
			continue

		buildCount = 0
		while buildCount < 50:
			state = game.getState(botId)
			position = self.chooseBotBuild(state)
			if position is None:
				break
			result = self.act(gameId, botId, "build", position=position)
			if not result["success"]:
				return result
			buildCount += 1
		return self.act(gameId, botId, "endTurn")

	return self.fail(ErrorCode.INTERNAL_ERROR, "Bot turn exceeded its action limit")


def shouldBotBuy(self, state, pending):
	player = state["player"]
	price = state["board"][pending["position"]]["price"]

	if player["difficulty"] == "hard":
		return player["money"] >= price

	reserve = 300
	return player["money"] - price >= reserve


def chooseBotJailAction(self, state):
	player = state["player"]
	difficulty = player["difficulty"]

	totalOwnedProperties = sum(
		1 for tile in state["board"]
		if tile is not None and tile["owner"] is not None
	)
	totalHouses = sum(
		tile["houses"] for tile in state["board"]
		if tile is not None
	)
	isLateGame = totalOwnedProperties >= 16 or totalHouses >= 10

	if difficulty == "normal":
		if player["getOutOfJailCards"] > 0:
			return "jailCard"
		if random.random() < 0.75:
			return None
		if player["money"] >= 50:
			return "jailPay"
		return None

	if difficulty == "hard":
		if player["jailTurns"] >= 2 and player["getOutOfJailCards"] > 0:
			return "jailCard"
		if isLateGame:
			return None
		if player["getOutOfJailCards"] > 0:
			return "jailCard"
		if player["money"] >= 50:
			return "jailPay"
		return None

	if player["getOutOfJailCards"] > 0:
		return "jailCard"
	return None


def resolveBotDebt(self, gameId, botId, state):
	player = state["player"]

	if player["difficulty"] == "hard":
		ownedPositions = player["properties"]

		def propertyHasSet(position):
			tile = state["board"][position]
			if tile["type"] != "PropertyTile" or tile["group"] is None:
				return False
			groupTiles = [
				groupTile for groupTile in state["board"]
				if groupTile is not None
				and groupTile["type"] == "PropertyTile"
				and groupTile["group"] == tile["group"]
			]
			return bool(groupTiles) and all(groupTile["owner"] == botId for groupTile in groupTiles)

		def mortgagePositions():
			positions = [
				position for position in ownedPositions
				if not state["board"][position]["mortgaged"]
			]

			utilities = [
				position for position in positions
				if state["board"][position]["type"] == "UtilityTile"
			]
			railroads = [
				position for position in positions
				if state["board"][position]["type"] == "RailroadTile"
			]
			nonSetProperties = [
				position for position in positions
				if state["board"][position]["type"] == "PropertyTile"
				and not propertyHasSet(position)
			]
			nonHouseSets = [
				position for position in positions
				if state["board"][position]["type"] == "PropertyTile"
				and propertyHasSet(position)
				and state["board"][position]["houses"] == 0
			]
			propertySetsWithHouses = [
				position for position in positions
				if state["board"][position]["type"] == "PropertyTile"
				and propertyHasSet(position)
				and state["board"][position]["houses"] > 0
			]
			return utilities + railroads + nonSetProperties + nonHouseSets + propertySetsWithHouses

		for position in mortgagePositions():
			tile = state["board"][position]
			if tile["houses"] > 0:
				continue
			result = self.act(gameId, botId, "mortgage", position=position)
			if result["success"]:
				return result

		for position in [
			position for position in ownedPositions
			if state["board"][position]["houses"] > 0
		]:
			result = self.act(gameId, botId, "sellHouse", position=position)
			if result["success"]:
				return result
	else:
		ownedPositions = player["properties"]
		for position in ownedPositions:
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


def chooseBotUnmortgage(self, state):
	player = state["player"]
	difficulty = player["difficulty"]
	reserve = 0 if difficulty == "hard" else 400

	mortgaged = [
		position for position in player["properties"]
		if state["board"][position]["mortgaged"]
	]
	if not mortgaged:
		return None

	setPositions = []
	setPropertyPositions = set()
	for group in {state["board"][position]["group"] for position in mortgaged}:
		if group is None:
			continue
		groupTiles = [
			tile for tile in state["board"]
			if tile is not None
			and tile["type"] == "PropertyTile"
			and tile["group"] == group
		]
		if groupTiles and all(tile["owner"] == player["id"] for tile in groupTiles):
			for tile in groupTiles:
				if tile["mortgaged"]:
					setPositions.append(tile["position"])
					setPropertyPositions.add(tile["position"])

	random.shuffle(setPositions)
	random.shuffle(mortgaged)
	orderedCandidates = setPositions + [position for position in mortgaged if position not in setPropertyPositions]
	for position in orderedCandidates:
		tile = state["board"][position]
		mortgageValue = tile["mortgageValue"]
		if mortgageValue is None:
			continue
		cost = mortgageValue + int(mortgageValue * 0.10)
		if player["money"] - cost >= reserve:
			return position
	return None


def chooseBotBuild(self, state):
	player = state["player"]
	difficulty = player["difficulty"]

	if difficulty == "normal":
		buildChance = 0.40
		hotelChance = 0.20
		reserve = 500
	elif difficulty == "hard":
		buildChance = 0.75
		hotelChance = 0.70
		reserve = 300
	else:
		buildChance = 0
		hotelChance = 0
		reserve = 500

	candidates = []
	for position in player["properties"]:
		tile = state["board"][position]
		if tile["type"] != "PropertyTile":
			continue
		if tile["mortgaged"] or tile["houses"] >= 5:
			continue

		houseCost = tile["houseCost"]
		if houseCost is None or player["money"] - houseCost < reserve:
			continue

		groupTiles = [
			groupTile for groupTile in state["board"]
			if groupTile is not None
			and groupTile["type"] == "PropertyTile"
			and groupTile["group"] == tile["group"]
		]
		if not groupTiles or any(groupTile["owner"] != player["id"] for groupTile in groupTiles):
			continue
		if any(groupTile["mortgaged"] for groupTile in groupTiles):
			continue
		if tile["houses"] > min(groupTile["houses"] for groupTile in groupTiles):
			continue

		candidates.append((position, tile))

	if not candidates:
		return None

	random.shuffle(candidates)
	for position, tile in candidates:
		houseCost = tile["houseCost"]
		if tile["houses"] == 4:
			if player["money"] - houseCost < 1000:
				continue
			if random.random() >= hotelChance:
				continue
		elif random.random() >= buildChance:
			continue
		return position

	return None


class BotMixin:
	resolveBotPending = resolveBotPending
	resolveBotAuction = resolveBotAuction
	botTradeResponse = botTradeResponse
	handleBotTradeOffers = handleBotTradeOffers
	botTradeLogic = botTradeLogic
	runBotTurn = runBotTurn
	shouldBotBuy = shouldBotBuy
	chooseBotJailAction = chooseBotJailAction
	resolveBotDebt = resolveBotDebt
	chooseBotBuild = chooseBotBuild
	chooseBotUnmortgage = chooseBotUnmortgage
