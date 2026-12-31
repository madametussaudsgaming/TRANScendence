class AddTokenToGameSessionPlayers < ActiveRecord::Migration[8.1]
  def change
    add_column :game_session_players, :token, :string
  end
end
