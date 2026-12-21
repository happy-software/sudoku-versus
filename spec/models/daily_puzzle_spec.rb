require "rails_helper"

RSpec.describe DailyPuzzle do
  describe ".today" do
    it "is still the previous day just before midnight in New York (winter, UTC-5)" do
      travel_to Time.utc(2026, 12, 20, 4, 59) do
        expect(described_class.today).to eq(Date.new(2026, 12, 19))
      end
    end

    it "turns over at 05:00 UTC in winter" do
      travel_to Time.utc(2026, 12, 20, 5, 0) do
        expect(described_class.today).to eq(Date.new(2026, 12, 20))
      end
    end

    it "turns over at 04:00 UTC in summer (daylight saving)" do
      travel_to Time.utc(2026, 7, 1, 3, 59) do
        expect(described_class.today).to eq(Date.new(2026, 6, 30))
      end
      travel_to Time.utc(2026, 7, 1, 4, 0) do
        expect(described_class.today).to eq(Date.new(2026, 7, 1))
      end
    end

    it "ignores the app's configured time zone" do
      travel_to Time.utc(2026, 12, 20, 6, 0) do
        Time.use_zone("Tokyo") do
          expect(described_class.today).to eq(Date.new(2026, 12, 20))
        end
      end
    end
  end

  describe ".next_reset_at" do
    it "is the next midnight in New York" do
      travel_to Time.utc(2026, 12, 20, 15, 0) do
        expect(described_class.next_reset_at).to eq(Time.utc(2026, 12, 21, 5, 0))
      end
    end
  end

  describe ".for!" do
    let(:date) { Date.new(2026, 12, 20) }

    it "returns the existing puzzle without generating" do
      existing = create(:daily_puzzle, puzzle_date: date, difficulty_level: "hard")
      expect(SudokuBuilder).not_to receive(:create)

      expect(described_class.for!(date, :hard)).to eq(existing)
    end

    it "generates and saves a new puzzle when none exists" do
      stub_puzzle_generator

      puzzle = described_class.for!(date, :easy)

      expect(puzzle).to be_persisted
      expect(puzzle).to have_attributes(puzzle_date: date, difficulty_level: "easy", solution: SudokuBoards::SOLUTION)
      expect(puzzle.starting_board.count(nil)).to eq(4)
      expect(ApplicationHelper).to have_received(:poke).with(SudokuBoards::SOLUTION, :easy)
    end

    it "returns the other request's puzzle when two requests generate at once" do
      stub_puzzle_generator
      winner = create(:daily_puzzle, puzzle_date: date, difficulty_level: "easy")
      allow(described_class).to receive(:create!).and_raise(ActiveRecord::RecordNotUnique)

      expect(described_class.generate!(date, "easy")).to eq(winner)
    end
  end

  it "allows only one puzzle per date and difficulty" do
    create(:daily_puzzle, puzzle_date: Date.new(2026, 12, 20), difficulty_level: "easy")
    duplicate = build(:daily_puzzle, puzzle_date: Date.new(2026, 12, 20), difficulty_level: "easy")

    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "rejects unknown difficulties" do
    expect(build(:daily_puzzle, difficulty_level: "impossible")).not_to be_valid
  end

  describe "leaderboard and ranks" do
    let(:puzzle) { create(:daily_puzzle, difficulty_level: "medium") } # floor: 60s

    let!(:slow)       { create(:daily_attempt, :finished, daily_puzzle: puzzle, seconds: 400) }
    let!(:fast)       { create(:daily_attempt, :finished, daily_puzzle: puzzle, seconds: 120) }
    let!(:middle)     { create(:daily_attempt, :finished, daily_puzzle: puzzle, seconds: 200) }
    let!(:too_fast)   { create(:daily_attempt, :finished, daily_puzzle: puzzle, seconds: 59) }
    let!(:unfinished) { create(:daily_attempt, daily_puzzle: puzzle) }
    let!(:other_day)  { create(:daily_attempt, :finished, seconds: 100, daily_puzzle: create(:daily_puzzle, puzzle_date: puzzle.puzzle_date - 1)) }

    it "lists finished attempts at or above the floor, fastest first" do
      expect(puzzle.leaderboard).to eq([fast, middle, slow])
    end

    it "keeps a time exactly on the floor" do
      on_floor = create(:daily_attempt, :finished, daily_puzzle: puzzle, seconds: 60)
      expect(puzzle.leaderboard.first).to eq(on_floor)
    end

    it "honours the limit" do
      expect(puzzle.leaderboard(limit: 2)).to eq([fast, middle])
    end

    it "counts finishers and the best time the same way" do
      expect(puzzle.finisher_count).to eq(3)
      expect(puzzle.best_seconds).to eq(120)
    end

    it "ranks an attempt by how many eligible attempts were faster" do
      expect(puzzle.rank_for(fast)).to eq(1)
      expect(puzzle.rank_for(middle)).to eq(2)
      expect(puzzle.rank_for(slow)).to eq(3)
    end

    it "gives equal times the same rank" do
      tie = create(:daily_attempt, :finished, daily_puzzle: puzzle, seconds: 200)
      expect(puzzle.rank_for(tie)).to eq(2)
    end

    it "does not rank unfinished or too-fast attempts" do
      expect(puzzle.rank_for(unfinished)).to be_nil
      expect(puzzle.rank_for(too_fast)).to be_nil
    end
  end

  describe ".finished_attempts_for" do
    it "returns today's finished attempts for the session, keyed by difficulty" do
      session_uuid = SecureRandom.uuid
      easy   = create(:daily_attempt, :finished, session_uuid: session_uuid, daily_puzzle: create(:daily_puzzle, difficulty_level: "easy"))
      create(:daily_attempt, session_uuid: session_uuid, daily_puzzle: create(:daily_puzzle, difficulty_level: "hard"))
      create(:daily_attempt, :finished, daily_puzzle: create(:daily_puzzle, difficulty_level: "very_hard"))
      create(:daily_attempt, :finished, session_uuid: session_uuid,
             daily_puzzle: create(:daily_puzzle, difficulty_level: "medium", puzzle_date: DailyPuzzle.today - 1))

      expect(described_class.finished_attempts_for(session_uuid)).to eq("easy" => easy)
    end
  end

  describe "#today?" do
    it "is true only for today's puzzle" do
      expect(build(:daily_puzzle, puzzle_date: DailyPuzzle.today)).to be_today
      expect(build(:daily_puzzle, puzzle_date: DailyPuzzle.today - 1)).not_to be_today
    end
  end
end
