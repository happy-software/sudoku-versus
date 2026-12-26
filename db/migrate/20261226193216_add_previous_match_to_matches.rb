class AddPreviousMatchToMatches < ActiveRecord::Migration[8.1]
  # A rematch points back to the match it was played after, so a player who
  # missed the "rematch accepted" broadcast can still be sent to the new game.
  def change
    add_reference :matches, :previous_match, null: true, foreign_key: { to_table: :matches }
  end
end
