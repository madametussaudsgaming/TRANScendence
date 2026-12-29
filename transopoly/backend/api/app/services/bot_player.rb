# Picks ONE next move for a bot seat from that seat's engine state.
# Returns a game_action hash (same shape the frontend sends to /play),
# or nil when the bot has nothing to do right now.
#
# Deliberately dumb: it exists so a dev can fill seats and keep a game moving,
# not to play well. It never trades, builds or mortgages.
class BotPlayer
	CASH_RESERVE = 200 # never spend below this on buying/bidding
	BID_STEP     = 10

	def initialize(state, seat)
		@state = state
		@seat  = seat
		@me    = state["player"]
	end

	def next_action
		return nil if @state["gameOver"] || @me["bankrupt"]

		pending = @state["pendingAction"]
		return pending_move(pending) if pending

		return nil unless @state["currentTurn"] == @seat
		return { "action" => "jailCard" } if @me["inJail"] && !@state["hasRolled"] && @me["getOutOfJailCards"].to_i > 0
		return { "action" => "roll" } unless @state["hasRolled"]

		{ "action" => "endTurn" }
	end

	private

	# A purchase/debt only belongs to its playerId; an auction to whoever is first in activeBidders.
	def pending_move(pending)
		case pending["type"]
		when "purchase"
			return nil unless pending["playerId"] == @seat
			price = tile_price(pending["position"])
			affordable?(price) ? { "action" => "buy", "position" => pending["position"] } : { "action" => "decline" }
		when "auction"
			auction = @state["auction"]
			return nil unless auction && auction["activeBidders"]&.first == @seat
			bid = auction["currentBid"].to_i + BID_STEP
			# only bid up to half the list price, and never if we're already winning
			if auction["highestBidder"] != @seat && bid <= tile_price(auction["position"]) / 2 && affordable?(bid)
				{ "action" => "bid", "amount" => bid }
			else
				{ "action" => "passAuction" }
			end
		when "debt"
			# the engine already auto-pays debts we can afford, so a debt still pending means we're broke
			pending["playerId"] == @seat ? { "action" => "bankrupt" } : nil
		end
	end

	def affordable?(amount)
		@me["money"].to_i - amount >= CASH_RESERVE
	end

	def tile_price(position)
		tile = @state["board"].compact.find { |t| t["position"] == position }
		tile&.dig("price").to_i
	end
end
