class AddReadyToGameSessionPlayers < ActiveRecord::Migration[8.1]
  def change
        add_column :game_session_players, :ready, :boolean, null: false, default: false
  end
end
