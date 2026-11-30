class GameSession < ApplicationRecord
	belongs_to :host,
				class_name: "User"
	has_many :game_session_players,
			dependent: :destroy
	has_many :players, through: :game_session_players, source: :user
	# Why source: :user? players tells Rails to look for an
	# association called player on GameSessionPlayer, but
	# that association is called user. source: tells it which
	# one to use.

	validates :status, inclusion: {
		in: %w[waiting starting playing finished]
	}

	def waiting?
		status == "waiting"
	end

	def playing?
		status == "playing"
	end

	def full?
		players.count >= 4
	end

	def can_start?
		count = game_session_players.count
		return false unless count.between?(2, 4)
		count == 4 || game_session_players.where(ready: false).none?
	end

	belongs_to :winner, class_name: "User", optional: true

	def finished?
		status == "finished"
	end

	# winner_seat is the engine's winnerId (seat number), or nil if nobody won
	def finish!(winner_seat = nil)
		with_lock do
			return if finished?
			winner = game_session_players.find_by(player_id: winner_seat)&.user
			update!(status: "finished", winner: winner)
		end
	end
end