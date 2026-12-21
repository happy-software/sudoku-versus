module DailyHelper
  # 75 -> "1:15", 3725 -> "1:02:05"
  def daily_time(seconds)
    return "–" if seconds.nil?

    hours, rest = seconds.to_i.divmod(3600)
    minutes, secs = rest.divmod(60)
    hours.positive? ? format("%d:%02d:%02d", hours, minutes, secs) : format("%d:%02d", minutes, secs)
  end

  def daily_level_name(difficulty)
    difficulty.to_s.titleize
  end
end
