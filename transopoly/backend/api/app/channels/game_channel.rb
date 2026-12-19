# Only tells clients "something changed". /state is different for each player,
# so each client refetches it over HTTP instead of receiving state here.
class GameChannel < ApplicationCable::Channel
	def subscribed
		game = GameSession.find_by(id: params[:game_id])
		if game&.game_session_players&.exists?(user_id: current_user.id)
			stream_for game
		else
			reject
		end
	end

	def self.notify(game, type = "updated")
		broadcast_to(game, { type: type })
	end
end

#one stream per game, players only