require "rails_helper"

RSpec.describe Match do
  # Two blanks: cell 0 (answer 5) and cell 1 (answer 3).
  let(:match) do
    described_class.create!(starting_board: SudokuBoards.starting_board([0, 1]), solution: SudokuBoards::SOLUTION,
                            match_key: SecureRandom.uuid, difficulty_level: "easy",
                            player_1_name: "Ann", player_2_name: "Bob")
  end
  let!(:ann) { match.games.create!(player_number: :player_1, player_name: "Ann", uuid: SecureRandom.uuid, session_uuid: SecureRandom.uuid) }
  let!(:bob) { match.games.create!(player_number: :player_2, player_name: "Bob", uuid: SecureRandom.uuid, session_uuid: SecureRandom.uuid) }

  describe "start and end" do
    it "is neither started nor ended when created" do
      expect(match).not_to be_match_started
      expect(match).not_to be_match_ended
    end

    it "saves the start and end times" do
      match.set_start_time!(Time.utc(2026, 12, 20, 12, 0))
      match.set_end_time!(Time.utc(2026, 12, 20, 12, 5))

      expect(match.reload).to be_match_started.and be_match_ended
      expect(match.started_at).to eq(Time.utc(2026, 12, 20, 12, 0))
    end
  end

  describe "finding the players' games" do
    it "finds each player's game and session" do
      expect(match.player_1_game).to eq(ann)
      expect(match.player_2_game).to eq(bob)
      expect(match.player_1_session).to eq(ann.session_uuid)
      expect(match.player_2_session).to eq(bob.session_uuid)
      expect(match.game_for_session(bob.session_uuid)).to eq(bob)
    end
  end

  describe "#game_over_stats" do
    before { match.set_start_time!(Time.utc(2026, 12, 20, 12, 0, 0)) }

    it "names the player who filled the board as the winner, with both players' figures" do
      ann.record_selection!(9, 0, false)
      ann.record_selection!(5, 0, true)
      bob.record_selection!(5, 0, true)
      bob.record_selection!(3, 1, true)
      match.set_end_time!(Time.utc(2026, 12, 20, 12, 3, 25))

      expect(match.game_over_stats).to eq(
        winner:                "player_2",
        player_1_name:         "Ann",
        player_2_name:         "Bob",
        player_1_accuracy:     50.0,
        player_1_grade:        "F 😱",
        player_2_accuracy:     100.0,
        player_2_grade:        "A+ 🌟",
        player_1_squares_left: 1,
        player_2_squares_left: 0,
        total_seconds:         205,
        total_time:            "3 minutes 25 seconds",
      )
    end

    it "has no winner when nobody filled the board" do
      match.set_end_time!(Time.utc(2026, 12, 20, 13, 2, 5))

      expect(match.game_over_stats).to include(winner: "N/A", player_1_grade: "(X)", player_1_squares_left: 2,
                                               total_time: "1 hours 2 minutes 5 seconds")
    end
  end

  describe ".recently_ended" do
    it "lists ended matches with two players, newest first" do
      match.update!(started_at: 1.hour.ago, ended_at: 50.minutes.ago)
      newer = described_class.create!(player_1_name: "Cy", player_2_name: "Di", started_at: 20.minutes.ago, ended_at: 10.minutes.ago)
      described_class.create!(player_1_name: "Ed", player_2_name: "Flo", started_at: 5.minutes.ago) # still playing
      described_class.create!(player_1_name: "Gus", started_at: 5.minutes.ago, ended_at: 1.minute.ago) # no opponent

      expect(described_class.recently_ended).to eq([newer, match])
    end
  end
end
