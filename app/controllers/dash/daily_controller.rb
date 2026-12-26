module Dash
  # Daily puzzles analytics: funnel, entry points, trends, streaks.
  class DailyController < BaseController
    def index
      @range = DateRange.from_params(params)
      @stats = DailyAnalytics.new(@range)
    end
  end
end
