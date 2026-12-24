module ApplicationHelper
  # Durations shown as a clock. 75 -> "1:15", 3725 -> "1:02:05"
  def clock_time(seconds)
    return "–" if seconds.nil?

    hours, rest = seconds.to_i.divmod(3600)
    minutes, secs = rest.divmod(60)
    hours.positive? ? format("%d:%02d:%02d", hours, minutes, secs) : format("%d:%02d", minutes, secs)
  end
end
