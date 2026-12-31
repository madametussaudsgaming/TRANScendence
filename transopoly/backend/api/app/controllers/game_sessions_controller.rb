class GameSessionsController < ApplicationController
	before_action :require_login

	def show
		game = GameSession.find(params[:id])

		return unless require_player(game)
		render json: {
			id: game.id,
			status: game.status,
			hostId: game.host_id,
			winnerId: game.winner_id,
			canStart: game.can_start?,
			players: game.game_session_players.includes(:user).order(:player_id).map { |p|
				{ userId: p.user_id, playerId: p.player_id, username: p.user.username, ready: p.ready, token: p.token }
			}
		}
	end

	def create
		GameSession.transaction do
			game = GameSession.create!(
				host_id: current_user.id,
				status: "waiting"
			)
			game.game_session_players.create!(
				user_id: current_user.id,
				player_id: 1
			)
			render json: {
				success: true,
				gameId: game.id
			}
		end
	end


	def join
		game = GameSession.find(params[:id])
		unless game.waiting?
			return render json: {
				success: false,
				error: "Game has already started"
			}, status: :unprocessable_content
		end
		game.with_lock do

			if game.full?
				return render json: {
					success: false,
					error: "Game is full"
				}, status: :unprocessable_content
			end

			if game.players.exists?(current_user.id)
				return render json: {
					success: false,
					error: "Already in game"
				}, status: :unprocessable_content
			end

			taken = game.game_session_players.pluck(:player_id)
			next_player_id = ((1..4).to_a - taken).first
			player = game.game_session_players.create!(
				user_id: current_user.id,
				player_id: next_player_id
			)
			render json: {
				success: true,
				playerId: player.player_id
			}
		end
	end

	# player_id is our databases version of the players seat number
	def ready
		game = GameSession.find(params[:id])
		return unless require_player(game)

		game.with_lock do
			unless game.waiting?
				return render json: { success: false, error: "Game has already started" },
					status: :unprocessable_content
			end

			player = game.game_session_players.find_by!(user_id: current_user.id)
			player.update!(ready: !player.ready)
			render json: { success: true, ready: player.ready, canStart: game.can_start? }
		end
	end


	def leave
		game = GameSession.find(params[:id])

		return unless require_player(game)

		game.with_lock do
			unless game.waiting?
				return render json: {
					success: false,
					error: "Players cannot leave after the game starts"
				}, status: :unprocessable_content
			end

			game.game_session_players.find_by!(user_id: current_user.id).destroy!
			remaining = game.game_session_players.order(:player_id)

			if remaining.none?
				game.destroy!
				return render json: { success: true, lobbyClosed: true }
			end

			if game.host_id == current_user.id
				game.update!(host_id: remaining.first.user_id)
			end
			remaining.update_all(ready: false)

			render json: {
				success: true,
				hostId: game.host_id
			}
		end
	end

	def destroy
		game = GameSession.find(params[:id])
		return unless require_host(game)

		game.with_lock do
			unless game.waiting?
				return render json: {
					success: false,
					error: "Only a lobby that hasn't started can be deleted"
				}, status: :unprocessable_content
			end
			game.destroy!
		end
		render json: { success: true }
	end

	def transfer
		game = GameSession.find(params[:id])
		return unless require_host(game)

		game.with_lock do
			target = game.game_session_players.find_by(player_id: params.require(:playerId))
			unless target
				return render json: { success: false, error: "No player in that seat" },
					status: :unprocessable_content
			end
			game.update!(host_id: target.user_id)
			render json: { success: true, hostId: game.host_id }
		end
	end

	def index
		games = GameSession.where(status: "waiting")
			.includes(:host, :game_session_players)
			.order(created_at: :desc)

		render json: games.map { |game|
			seats = game.game_session_players
			{
				id: game.id,
				host: game.host.username,
				playerCount: seats.size,
				full: seats.size >= 4,
				joined: seats.any? { |p| p.user_id == current_user.id }
			}
		}
	end

	def start
		game = GameSession.find(params[:id])

		return unless require_host(game)
		game.with_lock do
			unless game.waiting?
				return render json: {
					success: false,
					error: "Game cannot be started"
				}, status: :unprocessable_content
			end

			unless game.can_start?
				return render json: {
					success: false,
					error: "Need 2–4 players and everyone ready (or 4 players)"
				}, status: :unprocessable_content
			end

			players = game.game_session_players.includes(:user).order(:player_id).map do |player|
				{ playerId: player.player_id, name: player.user.username }
			end
			# sent to the engine, keyed by seat (playerId)
			python_game_id = "game-#{game.id}-#{SecureRandom.hex(4)}"
			result = PythonGameClient.new.create_game(python_game_id, players)
			unless result["success"]
				return render json: {
					success: false,
					error: "Python server failed to create a game",
					details: result
				}, status: :bad_gateway
			end

			game.update!(
				status: "playing",
				python_game_id: python_game_id
			)
			# camelCase rule only applies to JSON keys
			render json: {
				success: true,
				gameId: game.id,
				pythonGameId: python_game_id
			}
		end
	end

	TOKENS = %w[matpat kirk zsg pat chazington soot jaiden cmc zohran greekTragedy].freeze

	def token
		game = GameSession.find(params[:id])
		return unless require_player(game)

		choice = params[:token]
		unless TOKENS.include?(choice)
			return render json: { success: false, error: "Unknown character" },
				status: :unprocessable_content
		end

		game.with_lock do
			unless game.waiting?
				return render json: { success: false, error: "Game has already started" },
					status: :unprocessable_content
			end

			if game.game_session_players.where.not(user_id: current_user.id).exists?(token: choice)
				return render json: { success: false, error: "That character is already taken" },
					status: :unprocessable_content
			end

			game.game_session_players.find_by!(user_id: current_user.id).update!(token: choice)
			render json: { success: true }
		end
	end

	ENGINE_FIELDS = [:position, :amount, :tradeId, :toPlayerId, :offerMoney, :requestMoney,
						:offerJailCards, :requestJailCards, { offerProperties: [], requestProperties: [] }]


	def play
		game, player = find_active_player
		# i use a returned array so that if find_active_player returns nil, both game and player become nil
		return unless player

		fields = params.require(:game_action).permit(:action, *ENGINE_FIELDS)
		#  If the wrapper is missing, the request is rejected with a 400.
		result = PythonGameClient.new.act(game.python_game_id, player.player_id, fields)
		sync_finished(game, result)
		render json: result, status: engine_status(result)
	end
	# fails with a 400 if the client forgot the wrapper.
	#permit lets through only action plus the fields
	#listed in ENGINE_FIELDS. Anything else like fakeing
	#playerId, is dropped.

	def state
		game, player = find_active_player(allow_finished: true)
		return unless player

		result = PythonGameClient.new.state(game.python_game_id, player.player_id)
		sync_finished(game, result)
		render json: result.merge("status" => game.status), status: engine_status(result)
	end
	# .merge("status" => game.status) lets React tell "game over
	# with a winner" apart from "engine lost the game." In both
	# cases Rails' status says finished.

	def mine
		games = current_user.game_sessions.where(status: %w[waiting playing])
		render json: games.map { |g| { id: g.id, status: g.status } }
	end
	# collection route

	private

	ENGINE_GONE_CODES = %w[game_over game_not_found].freeze
	# the engine itself failed (unreachable, or crashed on the action): 502, not the player's fault
	ENGINE_FAILURE_CODES = [PythonGameClient::ENGINE_UNAVAILABLE, "internal_error"].freeze

	def sync_finished(game, result)
		state = result["state"]
		if state.is_a?(Hash) && state["gameOver"]
			game.finish!(state["winnerId"])
		elsif !result["success"] && ENGINE_GONE_CODES.include?(result["code"])
			game.finish!
		end
	end


	def find_active_player(allow_finished: false)
		game = GameSession.find(params[:id])
		return unless require_player(game)

		unless game.playing? || (allow_finished && game.finished?)
			render json: {
				success: false,
				error: "Game is not in progress"
			}, status: :unprocessable_content
			return
		end

		return [game, game.game_session_players.find_by!(user_id: current_user.id)]
	end

	def engine_status(result)
		return :ok if result["success"]
		ENGINE_FAILURE_CODES.include?(result["code"]) ? :bad_gateway : :unprocessable_content
	end
end