require "rails_helper"

RSpec.describe DailyStats do
  let(:today) { DailyPuzzle.today }
  subject(:stats) { described_class.new(today: today) }

  def puzzle(difficulty, date = today)
    DailyPuzzle.find_by(puzzle_date: date, difficulty_level: difficulty) ||
      create(:daily_puzzle, puzzle_date: date, difficulty_level: difficulty)
  end

  describe "#today_rows" do
    it "gives started, finished, completion and median time for each level" do
      create(:daily_attempt, :finished, daily_puzzle: puzzle("easy"), seconds: 100)
      create(:daily_attempt, :finished, daily_puzzle: puzzle("easy"), seconds: 300)
      create(:daily_attempt, daily_puzzle: puzzle("easy"))
      create(:daily_attempt, daily_puzzle: puzzle("easy"))
      create(:daily_attempt, :finished, daily_puzzle: puzzle("easy", today - 1), seconds: 50)

      rows = stats.today_rows.index_by(&:difficulty)

      expect(rows.keys).to eq(%w[easy medium hard very_hard])
      expect(rows["easy"]).to have_attributes(started: 4, finished: 2, median_seconds: 200, completion_rate: 50.0)
      expect(rows["hard"]).to have_attributes(started: 0, finished: 0, median_seconds: nil, completion_rate: nil)
    end
  end

  describe "#last_7_days_rows" do
    it "includes the last 7 puzzle dates only" do
      create(:daily_attempt, :finished, daily_puzzle: puzzle("medium", today - 6))
      create(:daily_attempt, :finished, daily_puzzle: puzzle("medium", today - 7))

      expect(stats.last_7_days_rows.find { |r| r.difficulty == "medium" }.started).to eq(1)
    end
  end

  describe "solo games finished" do
    it "counts finished attempts all time and in the last 7 days" do
      create(:daily_attempt, :finished, daily_puzzle: puzzle("easy"))
      create(:daily_attempt, :finished, daily_puzzle: puzzle("easy", today - 10))
      create(:daily_attempt, daily_puzzle: puzzle("hard"))

      expect(stats.finished_total).to eq(2)
      expect(stats.finished_last_7_days).to eq(1)
    end
  end

  describe "#returning_within_7_days" do
    it "counts sessions that played again within 7 days, out of all recent players" do
      back_next_day = SecureRandom.uuid
      back_too_late = SecureRandom.uuid
      same_day_only = SecureRandom.uuid

      create(:daily_attempt, session_uuid: back_next_day, daily_puzzle: puzzle("easy", today - 1))
      create(:daily_attempt, session_uuid: back_next_day, daily_puzzle: puzzle("easy"))

      create(:daily_attempt, session_uuid: back_too_late, daily_puzzle: puzzle("easy", today - 20))
      create(:daily_attempt, session_uuid: back_too_late, daily_puzzle: puzzle("easy", today - 12))

      create(:daily_attempt, session_uuid: same_day_only, daily_puzzle: puzzle("easy"))
      create(:daily_attempt, session_uuid: same_day_only, daily_puzzle: puzzle("hard"))

      expect(stats.returning_within_7_days).to eq([1, 3])
    end
  end
end
