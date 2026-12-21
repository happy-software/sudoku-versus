# One shared puzzle per difficulty per day. The day turns over at midnight in
# New York (Eastern Time, following daylight saving). The zone is named here
# rather than taken from config.time_zone so the reset cannot move by accident.
class DailyPuzzle < ApplicationRecord
  DIFFICULTIES = SudokuGenerator::DIFFICULTIES
  ZONE         = ActiveSupport::TimeZone["America/New_York"]

  # Finishes faster than this are probably a pasted solver result. They are
  # still shown to the player but kept off the leaderboard.
  MIN_SECONDS = { "easy" => 45, "medium" => 60, "hard" => 90, "very_hard" => 120 }.freeze

  has_many :daily_attempts, dependent: :destroy

  validates :difficulty_level, inclusion: { in: DIFFICULTIES.map(&:to_s) }

  def self.today
    ZONE.today
  end

  def self.next_reset_at
    ZONE.today.tomorrow.in_time_zone(ZONE).beginning_of_day
  end

  # Finds the puzzle for the date and difficulty, generating it if needed.
  def self.for!(date, difficulty)
    difficulty = difficulty.to_s
    find_by(puzzle_date: date, difficulty_level: difficulty) || generate!(date, difficulty)
  end

  def self.generate!(date, difficulty)
    solution       = SudokuBuilder.create.to_a.flatten
    starting_board = ApplicationHelper.poke(solution, difficulty.to_sym).to_a.flatten
    create!(puzzle_date: date, difficulty_level: difficulty, starting_board: starting_board, solution: solution)
  rescue ActiveRecord::RecordNotUnique
    find_by!(puzzle_date: date, difficulty_level: difficulty)
  end

  # Today's finished attempts for a session, keyed by difficulty.
  # @return [Hash{String => DailyAttempt}]
  def self.finished_attempts_for(session_uuid, date: today)
    DailyAttempt.joins(:daily_puzzle)
                .where(session_uuid: session_uuid, daily_puzzles: { puzzle_date: date })
                .where.not(finished_at: nil)
                .includes(:daily_puzzle)
                .index_by { |attempt| attempt.daily_puzzle.difficulty_level }
  end

  def min_seconds
    MIN_SECONDS.fetch(difficulty_level)
  end

  def ranked_attempts
    daily_attempts.where.not(finished_at: nil).where(elapsed_seconds: min_seconds..)
  end

  def leaderboard(limit: 20)
    ranked_attempts.order(:elapsed_seconds, :finished_at).limit(limit)
  end

  def finisher_count
    ranked_attempts.count
  end

  def best_seconds
    ranked_attempts.minimum(:elapsed_seconds)
  end

  # 1-based rank, or nil when the attempt is unfinished or under the floor.
  def rank_for(attempt)
    return nil unless attempt.finished? && attempt.elapsed_seconds >= min_seconds

    ranked_attempts.where(elapsed_seconds: ...attempt.elapsed_seconds).count + 1
  end

  def today?
    puzzle_date == self.class.today
  end
end
