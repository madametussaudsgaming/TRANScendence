class AddWinnerToGameSessions < ActiveRecord::Migration[8.1]
  def change
    add_reference :game_sessions, :winner, foreign_key: { to_table: :users }, null: true
  end
end