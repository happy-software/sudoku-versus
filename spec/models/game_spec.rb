require "rails_helper"

# Game now shares its board logic with DailyAttempt (BoardProgress) and
# records elapsed_ms for each move. These specs cover that change only.
RSpec.describe Game do
  let(:match) do
    Match.create!(starting_board: SudokuBoards.starting_board([0, 1]), solution: SudokuBoards::SOLUTION,
                  match_key: SecureRandom.uuid, player_1_name: "Ann", difficulty_level: "easy")
  end
  let(:game) { match.games.create!(player_number: :player_1, player_name: "Ann", uuid: SecureRandom.uuid) }

  it "records elapsed_ms from the match start" do
    match.set_start_time!(Time.utc(2026, 12, 20, 12, 0, 0))
    travel_to(Time.utc(2026, 12, 20, 12, 0, 2.25), with_usec: true) { game.record_selection!(5, 0, true) }

    expect(game.reload.submissions.first["elapsed_ms"]).to eq(2250)
  end

  it "stores nil elapsed_ms before the match has started" do
    game.record_selection!(5, 0, true)
    expect(game.reload.submissions.first["elapsed_ms"]).to be_nil
  end

  it "keeps the same stats shape" do
    game.record_selection!(9, 0, false)
    game.record_selection!(5, 0, true)

    expect(game.stats).to eq(
      played_move_count: 2,
      accuracy:          50.0,
      accuracy_grade:    "F 😱",
      player_number:     "player_1",
      player_name:       "Ann",
      completed_board:   false,
      squares_left:      1,
    )
  end

  it "keeps the empty stats shape" do
    expect(game.stats).to include(played_move_count: 0, accuracy_grade: "(X)", squares_left: 2, completed_board: false)
  end
end
