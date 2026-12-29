class GameSessionPlayer < ApplicationRecord
	belongs_to :game_session
	belongs_to :user
	validates :player_id, presence: true

	# join (create), ready (update), leave (destroy) change the lobby
	after_commit :notify_game

	private

	def notify_game
		GameChannel.notify(game_session) if GameSession.exists?(game_session_id)
	end
end