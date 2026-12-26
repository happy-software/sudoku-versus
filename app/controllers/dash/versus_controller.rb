module Dash
  # Versus matches analytics: funnel, trends, outcomes, rematches.
  class VersusController < BaseController
    def index
      @range          = DateRange.from_params(params)
      @stats          = VersusAnalytics.new(@range)
      @recent_matches = Match.order(created_at: :desc).limit(10)
    end
  end
end
