module Dash
  # The date range an analytics page covers, read from the range picker's
  # params. Dates are calendar days in New York time, the same days the daily
  # puzzles use, so "today" means the same thing on every page.
  class DateRange
    ZONE    = DailyPuzzle::ZONE
    PRESETS = { "today" => "Today", "7d" => "Last 7 days", "30d" => "Last 30 days", "90d" => "Last 90 days" }.freeze
    DEFAULT = "today"
    MAX_DAYS = 366

    attr_reader :from, :to, :preset

    def self.from_params(params, today: ZONE.today)
      from = parse(params[:from])
      to   = parse(params[:to])

      if from && to
        from, to = to, from if from > to
        to   = [to, today].min
        from = [from, to - (MAX_DAYS - 1)].max
        new(from: from, to: to, preset: "custom")
      else
        preset = PRESETS.key?(params[:range]) ? params[:range] : DEFAULT
        days   = preset == "today" ? 1 : preset.to_i
        new(from: today - (days - 1), to: today, preset: preset)
      end
    end

    def self.parse(value)
      Date.iso8601(value.to_s) if value.present?
    rescue Date::Error
      nil
    end

    def initialize(from:, to:, preset:)
      @from, @to, @preset = from, to, preset
    end

    def dates
      from..to
    end

    # The same days as times, for filtering timestamps.
    def times
      from.in_time_zone(ZONE).beginning_of_day..to.in_time_zone(ZONE).end_of_day
    end

    def label
      PRESETS.fetch(preset) { from == to ? from.to_fs(:long) : "#{from.to_fs(:long)} – #{to.to_fs(:long)}" }
    end

    def to_params
      preset == "custom" ? { from: from.iso8601, to: to.iso8601 } : { range: preset }
    end
  end
end
