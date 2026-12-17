# **************************************************************************** #
#                                                                              #
#                                                         :::      ::::::::    #
#    card.py                                            :+:      :+:    :+:    #
#                                                     +:+ +:+         +:+      #
#    By: rpadasia <ryanpadasian@gmail.com>          +#+  +:+       +#+         #
#                                                 +#+#+#+#+#+   +#+            #
#    Created: 2026/09/14 13:58:25 by alechin           #+#    #+#              #
<<<<<<< HEAD
#    Updated: 2026/11/08 15:08:50 by rpadasia         ###   ########.fr        #
=======
#    Updated: 2026/12/06 18:22:57 by rpadasia         ###   ########.fr        #
>>>>>>> dbe30a89fcb26e59c85c1c7b9931c236dba2b2a3
#                                                                              #
# **************************************************************************** #

import random
# from engine import moneyManipulate

# ------------------------
# CARDS
# ------------------------

<<<<<<< HEAD
# REMINDER - FILL [x] with ACTUAL PROPERTY

CHANCE_CARDS = [
	{ "id": "c_adv",    "text": "Advance to Mayfair", "action": "moveTo", "position": 39 },
=======

CHANCE_CARDS = [
	{ "id": "c_adv",    "text": "Advance to Boardwalk", "action": "moveTo", "position": 39 },
>>>>>>> dbe30a89fcb26e59c85c1c7b9931c236dba2b2a3
	{ "id": "c_go",    "text": "Advance to Go (Collect M200)", "action": "moveTo", "position": 0 },
	{ "id": "c_back3", "text": "Go back 3 spaces",             "action": "moveBy", "steps": -3 },
	{ "id": "c_tax",   "text": "Pay a poor tax of M15",        "action": "pay",    "amount": 15 },
	{ "id": "c_jail",  "text": "Go to jail.",                  "action": "goToJail" },
	{ "id": "c_free",  "text": "Get out of jail free",         "action": "jailCard" }
]
# chanceCardsDiscarded = []

COMMUNITY_CHEST_CARDS = [
	{ "id": "cc_bank", "text": "Bank error in your favor! Collect M200", "action": "collect", "amount": 200 },
	{ "id": "cc_bday", "text": "It's yo birthday! Collect M10 from each player", "action": "collectFromEach", "amount": 10 }
]
# communityChestCardsDiscarded = []

# deckName is stored on every card so a held jail card knows which discard pile to go back to
def newDeck(template, deckName):
	deck = [{**card, "deck": deckName} for card in template]
	random.shuffle(deck)
	return deck

# returns None when deck and discard are both empty (every card is a jail card someone is holding)
def drawCard(deck, discard):
	if len(deck) == 0:
		deck.extend(discard)
		discard.clear()
		random.shuffle(deck)
	if len(deck) == 0:
		return None
	card = deck.pop()
	# a jail card stays with the player who drew it, it only goes back once it's used
	if card["action"] != "jailCard":
		discard.append(card)
	return card

# def drawChanceCard():
# 	if chanceCards.len() == 0:
# 		chanceCards = chanceCardsDiscarded
# 		chanceCardsDiscarded = []
# 		random.shuffle(chanceCards)
# 	card = chanceCards.pop()
# 	chanceCardsDiscarded.append(card)
# 	return card

# def drawCommunityChestCard():
# 	if communityChestCards.len() == 0:
# 			communityChestCards = communityChestCardsDiscarded
# 			communityChestCardsDiscarded = []
# 			random.shuffle(communityChestCards)
# 	card = communityChestCards.pop()
# 	communityChestCardsDiscarded.append(card)
# 	return card

# every handler takes diceTotal (the roll that landed the player on the card) so moves can charge utility rent

def doCollect(game, player, card, diceTotal=None):
	game.gainMoney(player.playerId, card["amount"])
	return {"type": "collected", "amount": card["amount"]}

# goes through the debt system so money can't go negative
def doPay(game, player, card, diceTotal=None):
	return game.createDebt(player.playerId, card["amount"], "card")

# each player owes the drawer, players who can't pay get queued debts
def doCollectFromEach(game, player, card, diceTotal=None):
	return [
		game.createDebt(p.playerId, card["amount"], "card", creditorId=player.playerId)
		for p in game.players
		if p.playerId != player.playerId and not p.bankrupt
	]

def doMoveTo(game, player, card, diceTotal=None):
	steps = (card["position"] - player.position) % len(game.board)
	move = game.movePlayer(player, steps)
	return {**move, "effect": game.resolveTile(player.playerId, diceTotal)}

def doMoveBy(game, player, card, diceTotal=None):
	move = game.movePlayer(player, card["steps"])
	return {**move, "effect": game.resolveTile(player.playerId, diceTotal)}

def doGoToJail(game, player, card, diceTotal=None):
	game.sendToJail(player.playerId)
	return {"type": "sendToJail", "position": player.position}

def doJailCard(game, player, card, diceTotal=None):
	game.giveJailCard(player, card)
	return {"type": "jail_card", "held": player.getOutOfJailCards}

CARD_ACTIONS = {
	"collect": doCollect,
	"pay": doPay,
	"collectFromEach": doCollectFromEach,
	"moveTo": doMoveTo,
	"moveBy": doMoveBy,
	"goToJail": doGoToJail,
	"jailCard": doJailCard,
}

def applyCardEffects(card, player, game, diceTotal=None):
	if card is None:
		return {"type": "deck_empty", "message": "No cards left to draw"}
	cardAction = CARD_ACTIONS.get(card["action"])
	if cardAction is None:
		return {"type": "error", "message": f"Unknown card action {card['action']}"}
	return cardAction(game, player, card, diceTotal)

# old way is  too unstable and is hard to implement new shit

# def applyCardEffects(card, player, Game):
# 	if "It's your birthday" in card:
# 		giftSum = 0
# 		for p in Game.players:
# 			if p.playerId != player.playerId:
# 				Game.painMoney(p.playerId, 10)
# 				giftSum += 10
# 		Game.gainMoney(player.playerId, giftSum)
# 	elif "Collect" in card:
# 		amount = (card.split('M')[1] if 'M' in card else 0)
# 		if (len(amount) > 1):
# 			int(amount[:-1])
# 		player.money += amount
# 	elif "Pay" in card:
# 		amount = int(card.split('M')[1] if 'M' in card else 0)
# 		player.money -= amount
# 	elif "Go to jail" in card:
# 		Game.sendToJail(player, player.Id)
# 	elif "Get out of jail free" in card:
# 		player.getOutOfJailCards += 1
# 	elif "You inherit M100" in card:
# 		Game.gainMoney(player.playerId, 100)