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

	# Bots (dev tool, see Dev::BotsController) are normal users with bot: true,
	# so seats, ready and winners work unchanged. The bot_ prefix is reserved
	# so a human can't register a name a bot will need.
	BOT_PREFIX = "bot_"
	scope :bots, -> { where(bot: true) }
	validate :bot_prefix_reserved, unless: :bot?

	def self.create_bot!
		username = "#{BOT_PREFIX}#{bots.count + 1}"
		create!(
			bot: true,
			username: username,
			email: "#{username}@bots.invalid",
			password: SecureRandom.hex(32) # nobody knows it; SessionsController also refuses bots
		)
	end

	private

	def bot_prefix_reserved
		errors.add(:username, "can't start with #{BOT_PREFIX}") if username.to_s.downcase.start_with?(BOT_PREFIX)
	end
end