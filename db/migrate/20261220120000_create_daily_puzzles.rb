class CreateDailyPuzzles < ActiveRecord::Migration[8.1]
  def change
    create_table :daily_puzzles do |t|
      t.date   :puzzle_date,      null: false
      t.string :difficulty_level, null: false
      t.jsonb  :starting_board,   null: false
      t.jsonb  :solution,         null: false
      t.timestamps
    end
    add_index :daily_puzzles, [:puzzle_date, :difficulty_level], unique: true
  end
end
