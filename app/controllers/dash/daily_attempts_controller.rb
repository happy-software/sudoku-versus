module Dash
  # One player's attempt at a daily puzzle: moves, location, device and the
  # browser session's event timeline.
  class DailyAttemptsController < BaseController
    def show
      @attempt = DailyAttempt.includes(:daily_puzzle).find(params[:id])
      @puzzle  = @attempt.daily_puzzle
      @visit   = @attempt.visit&.geocode_from_ip!
      @events  = @attempt.session_events
      @rank    = @puzzle.rank_for(@attempt)
    end
  end
end
