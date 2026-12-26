# Figures for the Daily page of the admin dashboard, for a Dash::DateRange.
# Players are counted by browser session (session_uuid), since play is
# anonymous. Everything is computed live; volumes are small.
class DailyAnalytics
  DIFFICULTIES = DailyPuzzle::DIFFICULTIES.map(&:to_s).freeze

  # Labels for the ?from= tags on links into the daily puzzles.
  SOURCES = {
    "home_button" => "Home page “Daily Puzzle” button",
    "home_badge"  => "Home page difficulty badges",
    "nav"         => "Header “Daily” link",
    "daily_page"  => "Daily page “Play” buttons",
    "result"      => "Result page buttons",
  }.freeze

  FunnelStep = Struct.new(:label, :all, :by_difficulty, keyword_init: true)
  SourceRow  = Struct.new(:source, :label, :sessions, :started, :finished, keyword_init: true)
  DayRow     = Struct.new(:date, :players, :new_players, :started, :finished, :median_seconds, :started_by_difficulty, keyword_init: true) do
    def returning_players = players - new_players
    def completion_rate   = started.zero? ? nil : (finished.to_f / started * 100).round(1)
  end
  LevelRow   = Struct.new(:difficulty, :started, :finished, :median_seconds, :fastest_seconds, :average_mistakes, keyword_init: true) do
    def completion_rate = started.zero? ? nil : (finished.to_f / started * 100).round(1)
  end
  Streak     = Struct.new(:session_uuid, :name, :current, :longest, :last_played, :last_attempt, keyword_init: true)

  # Number of wrong moves in an attempt's submissions, in SQL.
  MISTAKES_SQL = "(SELECT COUNT(*) FROM jsonb_array_elements(daily_attempts.submissions) move WHERE move->>'is_correct' = 'false')".freeze

  attr_reader :range

  def initialize(range, today: DailyPuzzle.today)
    @range = range
    @today = today
  end

  # --- Headline figures -------------------------------------------------------

  def players
    attempts_in_range.distinct.count(:session_uuid)
  end

  def started
    attempts_in_range.count
  end

  def finished
    attempts_in_range.where.not(finished_at: nil).count
  end

  def completion_rate
    started.zero? ? nil : (finished.to_f / started * 100).round(1)
  end

  def new_players
    first_dates.count { |_session, date| range.dates.cover?(date) }
  end

  # Of the sessions that played in the range, how many played again on a
  # later puzzle date no more than 7 days after an earlier one.
  # @return [Array(Integer, Integer)] returning sessions, all sessions
  def returning_within_7_days
    dates_by_session = attempts_in_range.distinct
                                        .pluck(:session_uuid, "daily_puzzles.puzzle_date")
                                        .group_by(&:first)
                                        .transform_values { |pairs| pairs.map(&:last).sort }

    returning = dates_by_session.count do |_session, dates|
      dates.each_cons(2).any? { |earlier, later| (later - earlier).between?(1, 7) }
    end

    [returning, dates_by_session.size]
  end

  # --- Funnel -----------------------------------------------------------------

  # Each step counts unique sessions. Steps from "Opened a puzzle" on are also
  # split by difficulty, counting one per session per difficulty.
  def funnel
    attempts = attempts_in_range.pluck(:session_uuid, "daily_puzzles.difficulty_level", :finished_at, :player_name)
    started  = attempts.map { |session, level, _, _| [session, level] }
    finished = attempts.select { |_, _, finished_at, _| finished_at }.map { |session, level, _, _| [session, level] }
    named    = attempts.select { |_, _, finished_at, name| finished_at && name.present? }.map { |session, level, _, _| [session, level] }

    # Older share events have no level; they count towards "All" only.
    shares   = event_pairs(events("daily_share_copied"), "level")
    finished_sessions = finished.map(&:first).to_set
    shared   = shares.select { |session, _| finished_sessions.include?(session) }

    [
      FunnelStep.new(label: "Opened the Daily page", all: daily_events("index").distinct.count(Arel.sql("properties->>'session_uuid'")), by_difficulty: nil),
      step("Opened a puzzle",   event_pairs(daily_events("show"), "difficulty")),
      step("Started",           started),
      step("Finished",          finished),
      step("Submitted a name",  named),
      step("Shared the result", shared),
    ]
  end

  # Unique sessions per ?from= tag, and how many of them went on to start and
  # finish a puzzle in the range.
  def entry_sources
    pairs    = daily_events(%w[index show]).where("properties ? 'from'")
                                           .distinct
                                           .pluck(Arel.sql("properties->>'from'"), Arel.sql("properties->>'session_uuid'"))
    started  = attempts_in_range.distinct.pluck(:session_uuid).to_set
    finished = attempts_in_range.where.not(finished_at: nil).distinct.pluck(:session_uuid).to_set

    pairs.group_by(&:first).map do |source, rows|
      sessions = rows.map(&:last)
      SourceRow.new(source: source, label: SOURCES.fetch(source, source),
                    sessions: sessions.size, started: sessions.count { started.include?(_1) },
                    finished: sessions.count { finished.include?(_1) })
    end.sort_by { -_1.sessions }
  end

  # --- By difficulty ----------------------------------------------------------

  def level_rows
    by_level  = attempts_in_range.group("daily_puzzles.difficulty_level")
    done      = by_level.where.not(finished_at: nil)
    started   = by_level.count
    finished  = done.count
    stats     = done.pluck(Arel.sql("daily_puzzles.difficulty_level"),
                           Arel.sql("PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY daily_attempts.elapsed_seconds)"),
                           Arel.sql("MIN(daily_attempts.elapsed_seconds)"),
                           Arel.sql("AVG(#{MISTAKES_SQL})"))
                    .to_h { |level, *rest| [level, rest] }

    DIFFICULTIES.map do |level|
      median, fastest, mistakes = stats.fetch(level, [])
      LevelRow.new(difficulty: level, started: started.fetch(level, 0), finished: finished.fetch(level, 0),
                   median_seconds: median&.round, fastest_seconds: fastest, average_mistakes: mistakes&.to_f&.round(1))
    end
  end

  # --- Trends -----------------------------------------------------------------

  def day_rows
    rows     = attempts_in_range.pluck("daily_puzzles.puzzle_date", "daily_puzzles.difficulty_level", :session_uuid, :elapsed_seconds, :finished_at)
    by_date  = rows.group_by(&:first)
    firsts   = first_dates

    range.dates.map do |date|
      day      = by_date.fetch(date, [])
      sessions = day.map { _1[2] }.uniq
      times    = day.select { _1[4] }.map { _1[3] }.sort

      DayRow.new(date: date, players: sessions.size,
                 new_players: sessions.count { firsts[_1] == date },
                 started: day.size, finished: times.size, median_seconds: median(times),
                 started_by_difficulty: DIFFICULTIES.to_h { |level| [level, day.count { _1[1] == level }] })
    end
  end

  # --- Streaks ----------------------------------------------------------------

  # Players whose run of consecutive days is still alive (they played today
  # or yesterday), longest first. Counts any difficulty on a day.
  def current_streaks(limit: 15)
    dates_by_session = DailyAttempt.joins(:daily_puzzle).distinct
                                   .pluck(:session_uuid, "daily_puzzles.puzzle_date")
                                   .group_by(&:first)
                                   .transform_values { |pairs| pairs.map(&:last).sort }

    streaks = dates_by_session.filter_map do |session, dates|
      current = run_ending(dates, dates.last)
      next if dates.last < @today - 1 || current < 2

      Streak.new(session_uuid: session, current: current, longest: longest_run(dates), last_played: dates.last)
    end.sort_by { [-_1.current, -_1.longest] }.first(limit)

    # Ordered oldest first, so the latest attempt and name win in to_h/index_by.
    theirs = DailyAttempt.joins(:daily_puzzle).where(session_uuid: streaks.map(&:session_uuid))
                         .order("daily_puzzles.puzzle_date", :started_at)
    latest = theirs.index_by(&:session_uuid)
    names  = theirs.where.not(player_name: [nil, ""]).pluck(:session_uuid, :player_name).to_h
    streaks.each do |streak|
      streak.name         = names[streak.session_uuid]
      streak.last_attempt = latest[streak.session_uuid]
    end
  end

  private

  def attempts_in_range
    DailyAttempt.joins(:daily_puzzle).where(daily_puzzles: { puzzle_date: range.dates })
  end

  # First puzzle date each session ever played, for sessions in the range.
  def first_dates
    @first_dates ||= DailyAttempt.joins(:daily_puzzle)
                                 .where(session_uuid: attempts_in_range.select(:session_uuid))
                                 .group(:session_uuid)
                                 .minimum("daily_puzzles.puzzle_date")
  end

  def events(names)
    Ahoy::Event.where(name: names, time: range.times)
  end

  def daily_events(names)
    events(names).where("properties->>'controller' = 'daily'")
  end

  # Distinct [session, value-of-key] pairs for the events.
  def event_pairs(scope, key)
    scope.distinct.pluck(Arel.sql("properties->>'session_uuid'"), Arel.sql(ActiveRecord::Base.sanitize_sql(["properties->>?", key])))
  end

  def step(label, pairs)
    FunnelStep.new(label: label, all: pairs.map(&:first).uniq.size,
                   by_difficulty: DIFFICULTIES.to_h { |level| [level, pairs.uniq.count { _1.last == level }] })
  end

  def median(sorted)
    return nil if sorted.empty?

    mid = sorted.size / 2
    (sorted.size.odd? ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2.0).round
  end

  def run_ending(dates, last)
    set = dates.to_set
    count = 0
    count += 1 while set.include?(last - count)
    count
  end

  def longest_run(dates)
    dates.slice_when { |a, b| b != a + 1 }.map(&:size).max
  end
end
