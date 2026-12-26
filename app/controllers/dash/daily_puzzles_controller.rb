module Dash
  # Every daily puzzle by date, and the attempts on each.
  class DailyPuzzlesController < BaseController
    DATES_PER_PAGE = 14

    def index
      @page     = [params[:page].to_i, 1].max
      dates     = DailyPuzzle.distinct.order(puzzle_date: :desc).pluck(:puzzle_date)
      @dates    = dates.slice((@page - 1) * DATES_PER_PAGE, DATES_PER_PAGE) || []
      @has_next = @page * DATES_PER_PAGE < dates.size

      @puzzles = DailyPuzzle.where(puzzle_date: @dates).to_a.group_by(&:puzzle_date)
      attempts = DailyAttempt.where(daily_puzzle_id: @puzzles.values.flatten.map(&:id)).group(:daily_puzzle_id)
      @started  = attempts.count
      @finished = attempts.where.not(finished_at: nil).count
      @medians  = attempts.where.not(finished_at: nil)
                          .pluck(:daily_puzzle_id, Arel.sql("PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY elapsed_seconds)"))
                          .to_h
    end

    def show
      @puzzle   = DailyPuzzle.find(params[:id])
      @attempts = @puzzle.daily_attempts.order(Arel.sql("finished_at IS NULL"), :elapsed_seconds, :started_at)
    end
  end
end
