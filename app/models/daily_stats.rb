# Figures for the Daily puzzles card on the admin dashboard.
class DailyStats
  Row = Struct.new(:difficulty, :started, :finished, :median_seconds, keyword_init: true) do
    def completion_rate
      started.zero? ? nil : (finished.to_f / started * 100).round(1)
    end
  end

  def initialize(today: DailyPuzzle.today)
    @today = today
  end

  # One row per difficulty for puzzles dated within the range.
  def rows(dates)
    attempts = DailyAttempt.joins(:daily_puzzle).where(daily_puzzles: { puzzle_date: dates })
    started  = attempts.group("daily_puzzles.difficulty_level").count
    finished = attempts.where.not(finished_at: nil).group("daily_puzzles.difficulty_level").count
    medians  = attempts.where.not(finished_at: nil)
                       .group("daily_puzzles.difficulty_level")
                       .pluck(Arel.sql("daily_puzzles.difficulty_level"),
                              Arel.sql("PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY daily_attempts.elapsed_seconds)"))
                       .to_h

    DailyPuzzle::DIFFICULTIES.map(&:to_s).map do |difficulty|
      Row.new(difficulty:     difficulty,
              started:        started.fetch(difficulty, 0),
              finished:       finished.fetch(difficulty, 0),
              median_seconds: medians[difficulty]&.round)
    end
  end

  def today_rows
    rows(@today)
  end

  def last_7_days_rows
    rows((@today - 6)..@today)
  end

  def finished_total
    DailyAttempt.where.not(finished_at: nil).count
  end

  def finished_last_7_days
    DailyAttempt.joins(:daily_puzzle)
                .where(daily_puzzles: { puzzle_date: (@today - 6)..@today })
                .where.not(finished_at: nil).count
  end

  # Of the sessions that played a daily puzzle in the last 30 days, how many
  # played again on a later puzzle date no more than 7 days after an earlier one.
  # @return [Array(Integer, Integer)] returning sessions, all sessions
  def returning_within_7_days
    dates_by_session = DailyAttempt.joins(:daily_puzzle)
                                   .where(daily_puzzles: { puzzle_date: (@today - 29)..@today })
                                   .distinct
                                   .pluck(:session_uuid, "daily_puzzles.puzzle_date")
                                   .group_by(&:first)
                                   .transform_values { |pairs| pairs.map(&:last).sort }

    returning = dates_by_session.count do |_session, dates|
      dates.each_cons(2).any? { |earlier, later| (later - earlier).between?(1, 7) }
    end

    [returning, dates_by_session.size]
  end
end
