require "rails_helper"

RSpec.describe DailyAttempt do
  let(:puzzle)  { create(:daily_puzzle, blank_cells: [0, 1, 40]) } # answers: 5, 3, 5
  let(:attempt) { create(:daily_attempt, daily_puzzle: puzzle, started_at: Time.utc(2026, 12, 20, 12, 0, 0)) }

  describe "#record_selection!" do
    it "stores each move with its time since the attempt started" do
      travel_to(Time.utc(2026, 12, 20, 12, 0, 1.5), with_usec: true) { attempt.record_selection!(9, 0, false) }
      travel_to(Time.utc(2026, 12, 20, 12, 0, 4))   { attempt.record_selection!(5, 0, true) }

      moves = attempt.reload.submissions
      expect(moves.map { |m| m["elapsed_ms"] }).to eq([1500, 4000])
      expect(moves.first).to include("selected_value" => 9, "selected_cell" => 0, "is_correct" => false)
      expect(moves.first["timestamp"]).to be_present
    end
  end

  describe "board progress" do
    it "starts from the puzzle's starting board" do
      expect(attempt.current_board).to eq(puzzle.starting_board)
      expect(attempt.game_over?).to be(false)
    end

    it "fills in correct moves only" do
      attempt.record_selection!(9, 1, false)
      attempt.record_selection!(5, 0, true)

      expect(attempt.current_board[0]).to eq(5)
      expect(attempt.current_board[1]).to be_nil
    end

    it "lists numbers not yet placed nine times" do
      expect(attempt.remaining_numbers).to eq([3, 5])
      attempt.record_selection!(3, 1, true)
      expect(attempt.remaining_numbers).to eq([5])
    end

    it "is over once every cell is filled" do
      attempt.record_selection!(5, 0, true)
      attempt.record_selection!(3, 1, true)
      attempt.record_selection!(5, 40, true)

      expect(attempt.game_over?).to be(true)
    end
  end

  describe "#accuracy and #accuracy_grade" do
    it "is 0 with no grade before any move" do
      expect(attempt.accuracy).to eq(0)
      expect(attempt.accuracy_grade).to eq("(X)")
    end

    it "is the share of correct moves" do
      attempt.record_selection!(9, 0, false)
      attempt.record_selection!(5, 0, true)
      attempt.record_selection!(3, 1, true)
      attempt.record_selection!(5, 40, true)

      expect(attempt.accuracy).to eq(75.0)
      expect(attempt.accuracy_grade).to eq("C")
    end
  end

  describe "#finish!" do
    it "sets the finish time and whole seconds elapsed" do
      finished_at = attempt.started_at + 125.6
      attempt.finish!(finished_at)

      expect(attempt).to be_finished
      expect(attempt.elapsed_seconds).to eq(126)
      expect(attempt.finished_at).to be_within(0.001).of(finished_at)
    end
  end

  describe "#box_mistakes" do
    it "counts wrong moves in each 3x3 box, in reading order" do
      attempt.record_selection!(1, 0, false)   # box 0
      attempt.record_selection!(2, 1, false)   # box 0
      attempt.record_selection!(5, 0, true)    # correct, not counted
      attempt.record_selection!(1, 40, false)  # box 4 (centre)
      attempt.record_selection!(1, 80, false)  # box 8 (bottom right)
      attempt.record_selection!(1, 33, false)  # row 3, col 6: box 5

      expect(attempt.box_mistakes).to eq([2, 0, 0, 0, 1, 1, 0, 0, 1])
    end
  end

  describe "#display_name" do
    it "falls back to Anonymous" do
      expect(build(:daily_attempt, player_name: nil).display_name).to eq("Anonymous")
      expect(build(:daily_attempt, player_name: "").display_name).to eq("Anonymous")
      expect(build(:daily_attempt, player_name: "Ana").display_name).to eq("Ana")
    end
  end

  it "limits names to 20 characters" do
    expect(build(:daily_attempt, player_name: "x" * 20)).to be_valid
    expect(build(:daily_attempt, player_name: "x" * 21)).not_to be_valid
  end

  it "allows one attempt per session per puzzle" do
    expect { create(:daily_attempt, daily_puzzle: puzzle, session_uuid: attempt.session_uuid) }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end
end
