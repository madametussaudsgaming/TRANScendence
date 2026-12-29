module ApplicationCable
	class Connection < ActionCable::Connection::Base
		identified_by :current_user

		def connect
			self.current_user = find_user
		end

		private

		# same login cookie as the HTTP API: CookieStore keeps the session encrypted in it
		def find_user
			user_id = cookies.encrypted["_transopoly_session"]&.dig("user_id")
			User.find_by(id: user_id) || reject_unauthorized_connection
		end
	end
end