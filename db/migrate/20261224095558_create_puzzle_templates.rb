class CreatePuzzleTemplates < ActiveRecord::Migration[8.1]
  def change
    create_table :puzzle_templates do |t|
      t.string  :difficulty_level, null: false
      t.jsonb   :starting_board,   null: false
      t.jsonb   :solution,         null: false
      t.integer :score,            null: false
      t.timestamps
    end

    add_index :puzzle_templates, :difficulty_level
  end
end
