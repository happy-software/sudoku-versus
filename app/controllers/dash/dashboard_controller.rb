module Dash
  # Landing page for the admin dashboard: site-wide figures, plus a headline
  # for Daily and Versus that links to their own pages.
  class DashboardController < BaseController
    def index
      @unique_visitors = Ahoy::Visit.distinct.count(:visitor_token)
      @total_visits    = Ahoy::Visit.count

      week    = DateRange.from_params({ range: "7d" })
      @daily  = DailyAnalytics.new(week)
      @versus = VersusAnalytics.new(week)

      # Locations resolved so far (visits we've already geocoded via the dashboard
      # or the backfill task). Visits without a country yet are left out.
      @top_countries = Ahoy::Visit.where.not(country: [nil, ""])
                                  .group(:country).count
                                  .sort_by { |_country, count| -count }
                                  .first(10)
      @devices = Ahoy::Visit.group(:device_type).count.sort_by { |_type, count| -count }
    end
  end
end
