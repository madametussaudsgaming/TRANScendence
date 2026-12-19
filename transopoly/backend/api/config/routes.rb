Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check
  resources :game_sessions, only: [:index, :show, :create, :destroy] do
    member do
      post  :join
      post  :leave
      post  :start
      post  :play
      post  :transfer
      post  :ready
      get   :state
    end
    collection do
      get :mine
    end
  end
  resources :users, only: [:create]
  post    "/login", to: "sessions#create"
  delete  "/logout", to: "sessions#destroy"

  # Dev tool: bots. Only exists in development/test, never in production.
  if Rails.env.local?
    namespace :dev do
      resources :game_sessions, only: [] do
        resources :bots, only: [:create, :destroy], param: :seat do
          post :tick, on: :collection
          post :play, on: :member
        end
      end
    end
  end
end

# Defines the root path route ("/")
# root "posts#index"

# member routes include the game's id (/game_sessions/5/join).
# The other kind, collection routes, have no id (/game_sessions/something).
# Each of these actions works on one specific game, so member is the right choice
