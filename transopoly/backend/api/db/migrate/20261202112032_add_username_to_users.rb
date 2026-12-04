class AddUsernameToUsers < ActiveRecord::Migration[8.1]
	def up
		add_column :users, :username, :string
		# existing rows need a value before NOT NULL can be set
		execute "UPDATE users SET username = 'user' || id"
		change_column_null :users, :username, false
		add_index :users, "lower(username)", unique: true, name: "index_users_on_lower_username"
	end

	def down
		remove_index :users, name: "index_users_on_lower_username"
		remove_column :users, :username
	end
end

# Why up/down instead of change: Rails can't
# reverse a raw execute, so we write the rollback ourselfs

# backfill: without it, change_column_null fails on every user row that already exists.

# lower(username): it makes "Ryan" and "ryan" collide
# at the database level. That still holds when two
# signups race each other, which the model validation
# alone can't catch.