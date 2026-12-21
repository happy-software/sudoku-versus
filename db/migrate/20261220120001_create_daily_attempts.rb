class CreateDailyAttempts < ActiveRecord::Migration[8.1]
  def change
    create_table :daily_attempts do |t|
      t.references :daily_puzzle, null: false, foreign_key: true, index: false
      t.uuid     :uuid,         null: false
      t.uuid     :session_uuid, null: false
      t.string   :player_name
      t.jsonb    :submissions,  null: false, default: []
      t.datetime :started_at,   null: false
      t.datetime :finished_at
      t.integer  :elapsed_seconds
      t.timestamps
    end
    add_index :daily_attempts, :uuid, unique: true
    add_index :daily_attempts, [:daily_puzzle_id, :session_uuid], unique: true
    add_index :daily_attempts, [:daily_puzzle_id, :elapsed_seconds]
  end
end
