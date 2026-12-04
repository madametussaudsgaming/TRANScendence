class User < ApplicationRecord
	has_secure_password
	has_many :game_session_players, dependent: :destroy
	has_many :game_sessions, through: :game_session_players

	normalizes :email, with: ->(e) { e.strip.downcase }
	validates :email, presence: true, uniqueness: true

	normalizes :username, with: ->(u) { u.strip }
	validates :username, presence: true,
		uniqueness: { case_sensitive: false },
		format: { with: /\A[a-zA-Z0-9_]{3,16}\z/, message: "must be 3-16 letters, numbers or underscores :D" }
end