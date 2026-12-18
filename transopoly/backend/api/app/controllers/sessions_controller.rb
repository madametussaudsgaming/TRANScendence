class SessionsController < ApplicationController
	def create
		user = User.find_by(email: params[:email])
		if user&.authenticate(params[:password])
			reset_session
			session[:user_id] = user.id
			render json: {
				success: true,
				user: {
					id: user.id,
					email: user.email,
					username: user.username
				}
			}
		else
			render json: {
				success: false,
				error: "Invalid email or password"
			}, status: :unauthorized
		end
	end

	def destroy
		reset_session
		render json: {
			success: true
		}
	end

	def show
		user = current_user
	
		unless user
			return render json: {
				success: false,
				error: "Not logged in"
			}, status: :unauthorized
		end
	
		render json: {
			success: true,
			user: {
				id: user.id,
				email: user.email,
				username: user.username
			}
		}
	end
end