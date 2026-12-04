class UsersController < ApplicationController
	def create
		user = User.new(
			email: params[:email],
			username: params[:username],
			password: params[:password],
			password_confirmation: params[:password_confirmation]
		)
		if user.save
			render json: {
				success: true,
				user: {
					id: user.id,
					email: user.email,
					username: user.username
				}
			}, status: :created
		else
			render json: {
				success: false,
				errors: user.errors.full_messages
			}, status: :unprocessable_content
		end
	end
end