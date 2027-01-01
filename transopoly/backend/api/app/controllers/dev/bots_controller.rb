# DEV ONLY. Lets a logged-in player fill lobby seats with bots and drive them.
# Routes only exist in development/test (see config/routes.rb); the
# before_action below is a second lock in case that ever changes.
#
#   POST   /dev/game_sessions/:game_session_id/bots              add a bot to the lobby
#   DELETE /dev/game_sessions/:game_session_id/bots/:seat        remove a bot from the lobby
#   POST   /dev/game_sessions/:game_session_id/bots/tick         let bots move until a human must act
#   POST   /dev/game_sessions/:game_session_id/bots/:seat/play   send one game_action as that bot
class Dev::BotsController < ApplicationController
	before_action :require_local_env
	before_action :require_login
	before_action :load_game

	MAX_TICK_STEPS = 200 # a full lap of 3 bots is ~10 actions, so this is plenty and stops runaway loops

	def create
		return unless require_host(@game)

		@game.with_lock do
			return lobby_error("Game has already started") unless @game.waiting?
			return lobby_error("Game is full") if @game.full?

			bot = User.bots.where.not(id: @game.game_session_players.select(:user_id)).first || User.create_bot!
			seat = ((1..4).to_a - @game.game_session_players.pluck(:player_id)).first
			@game.game_session_players.create!(user: bot, player_id: seat, ready: true)

			render json: { success: true, playerId: seat, username: bot.username }, status: :created
		end
	end

	def destroy
		return unless require_host(@game)

		@game.with_lock do
			return lobby_error("Bots can only be removed before the game starts") unless @game.waiting?

			bot_seat = find_bot_seat
			return unless bot_seat
			bot_seat.destroy!
			render json: { success: true }
		end
	end

	def tick
		return unless require_player(@game)
		return lobby_error("Game is not in progress") unless @game.playing?

		seats = bot_seats.pluck(:player_id)
		client = PythonGameClient.new
		steps = []

		MAX_TICK_STEPS.times do
			moved = false
			seats.each do |seat|
				state = client.state(@game.python_game_id, seat)
				unless state["success"]
					sync_finished(state)
					return render_tick(steps, state)
				end

				action = BotPlayer.new(state["state"], seat).next_action
				next unless action

				result = client.act(@game.python_game_id, seat, action)
				steps << { playerId: seat, action: action, success: result["success"], code: result["code"] }
				sync_finished(result)
				# stop on the first refusal so a bad bot decision is easy to see, instead of looping on it
				return render_tick(steps, result) unless result["success"]
				return render_tick(steps) if @game.finished?
				moved = true
			end
			break unless moved
		end

		render_tick(steps)
	end

	def play
		return unless require_player(@game)
		return lobby_error("Game is not in progress") unless @game.playing?

		bot_seat = find_bot_seat
		return unless bot_seat

		fields = params.require(:game_action).permit(:action, *GameSessionsController::ENGINE_FIELDS)
		result = PythonGameClient.new.act(@game.python_game_id, bot_seat.player_id, fields)
		sync_finished(result)
		GameChannel.notify(@game) if result["success"]
		render json: result, status: result["success"] ? :ok : :unprocessable_content
	end

	private

	def require_local_env
		head :not_found unless Rails.env.local?
	end

	def load_game
		@game = GameSession.find(params[:game_session_id])
	end

	def bot_seats
		@game.game_session_players.joins(:user).where(users: { bot: true })
	end

	def find_bot_seat
		bot_seat = bot_seats.find_by(player_id: params[:seat])
		lobby_error("No bot in that seat") unless bot_seat
		bot_seat
	end

	def lobby_error(message)
		render json: { success: false, error: message }, status: :unprocessable_content
		nil
	end

	# same rules as GameSessionsController#sync_finished
	def sync_finished(result)
		state = result["state"]
		if state.is_a?(Hash) && state["gameOver"]
			@game.finish!(state["winnerId"])
		elsif !result["success"] && GameSessionsController::ENGINE_GONE_CODES.include?(result["code"])
			@game.finish!
		end
	end

	def render_tick(steps, failure = nil)
		GameChannel.notify(@game) if steps.any?
		@game.reload
		body = { success: failure.nil?, steps: steps, status: @game.status }
		body[:error] = failure.slice("code", "error", "details") if failure
		render json: body, status: failure ? :unprocessable_content : :ok
	end
end
