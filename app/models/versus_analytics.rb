# Figures for the Versus page of the admin dashboard, for a Dash::DateRange.
# Matches are bucketed by the New York day they were created on, like the
# daily puzzles. Everything is computed live; volumes are small.
class VersusAnalytics
  ZONE = DailyPuzzle::ZONE

  # A rematch points back to the match before it (matches.previous_match_id).
  # Rematches made before that link existed are recognised by timing instead:
  # an accepted rematch creates its match and starts it in the same request,
  # while an invited opponent takes longer than this to open the link and accept.
  REMATCH_START_SECONDS = 5
  QUICK_START_SQL = "matches.started_at - matches.created_at <= make_interval(secs => #{REMATCH_START_SECONDS})"
  REMATCH_SQL     = "matches.previous_match_id IS NOT NULL OR COALESCE(#{QUICK_START_SQL}, false)"

  COPY_EVENTS = %w[copy_button_clicked challenge_link_copied].freeze

  FunnelStep  = Struct.new(:label, :count, keyword_init: true)
  DayRow      = Struct.new(:date, :created, :started, :completed, :rematches, :median_seconds, keyword_init: true) do
    def completion_rate = created.zero? ? nil : (completed.to_f / created * 100).round(1)
  end
  OutcomeRow  = Struct.new(:difficulty, :completed, :median_seconds, :average_mistakes, :average_margin, :winner_accuracy, keyword_init: true)
  PairRow     = Struct.new(:names, :matches, :completed, :last_played, keyword_init: true)

  attr_reader :range

  def initialize(range)
    @range = range
  end

  def matches
    Match.where(created_at: range.times)
  end

  # Matches whose opponent was invited by link (not created by a rematch).
  def invited_matches
    matches.where.not(REMATCH_SQL)
  end

  def rematch_matches
    matches.where(REMATCH_SQL)
  end

  # --- Headline figures -------------------------------------------------------

  def created   = matches.count
  def started   = matches.where.not(started_at: nil).count
  def completed = matches.where.not(ended_at: nil).count

  def completion_rate
    created.zero? ? nil : (completed.to_f / created * 100).round(1)
  end

  def median_duration
    median(durations(matches))
  end

  # --- Funnel -----------------------------------------------------------------

  # Follows matches created by invitation in the range. The first step counts
  # sessions that opened the New Game page, since a match doesn't exist yet.
  def funnel
    invited  = invited_matches.includes(:games).to_a
    keys     = invited.map(&:match_key).compact.map(&:to_s)
    host_of  = invited.to_h { |match| [match.match_key.to_s, match.games.find(&:player_1?)&.session_uuid.to_s] }

    copied   = event_match_keys(COPY_EVENTS, keys)
    opened   = Ahoy::Event.where(name: "join_match", time: range.times.begin..)
                          .where("properties->>'match_key' IN (?)", keys.presence || [""])
                          .pluck(Arel.sql("properties->>'match_key'"), Arel.sql("properties->>'session_uuid'"))
                          .reject { |key, session| host_of[key] == session }
                          .map(&:first).uniq
    rematch_requested = RematchRequest.where(match_id: invited.map(&:id)).distinct.count(:match_id)

    [
      FunnelStep.new(label: "Opened the New Game page", count: Ahoy::Event.where(name: "new", time: range.times).distinct.count(Arel.sql("properties->>'session_uuid'"))),
      FunnelStep.new(label: "Created a challenge",       count: invited.size),
      FunnelStep.new(label: "Copied the invite link",    count: copied.size),
      FunnelStep.new(label: "Opponent opened the link",  count: opened.size),
      FunnelStep.new(label: "Opponent accepted",         count: invited.count(&:started_at)),
      FunnelStep.new(label: "Finished",                  count: invited.count(&:ended_at)),
      FunnelStep.new(label: "Asked for a rematch",       count: rematch_requested),
    ]
  end

  # Where invited matches that didn't finish stopped.
  def drop_offs
    invited = invited_matches.includes(:games).to_a
    keys    = invited.map(&:match_key).compact.map(&:to_s)
    copied  = event_match_keys(COPY_EVENTS, keys).to_set
    left    = event_match_keys(%w[waiting_abandoned], keys).to_set
    waiting = invited.reject(&:started_at)

    {
      "Never copied the invite link"          => waiting.count { !copied.include?(_1.match_key.to_s) },
      "Copied the link, no one accepted"      => waiting.count { copied.include?(_1.match_key.to_s) },
      "…of which the host left the wait page" => waiting.count { left.include?(_1.match_key.to_s) },
      "Started but never finished"            => invited.count { _1.started_at && !_1.ended_at },
    }
  end

  # --- Trends -----------------------------------------------------------------

  def day_rows
    rows    = matches.pluck(:created_at, :started_at, :ended_at, Arel.sql(REMATCH_SQL))
    by_date = rows.group_by { |created_at, _, _| created_at.in_time_zone(ZONE).to_date }

    range.dates.map do |date|
      day   = by_date.fetch(date, [])
      times = day.select { _1[1] && _1[2] }.map { (_1[2] - _1[1]).round }.sort

      DayRow.new(date: date, created: day.size, started: day.count { _1[1] }, completed: day.count { _1[2] },
                 rematches: day.count { _1[3] },
                 median_seconds: median(times))
    end
  end

  # --- Outcomes ---------------------------------------------------------------

  # Completed matches by difficulty. Margin is how many squares the loser had
  # left when the winner filled the board.
  def outcome_rows
    matches.where.not(ended_at: nil).includes(:games).group_by(&:difficulty_level).map do |level, done|
      games   = done.flat_map(&:games)
      results = done.filter_map do |match|
        winner = match.games.find(&:game_over?)
        loser  = match.games.find { _1 != winner }
        [winner, loser] if winner && loser
      end

      OutcomeRow.new(difficulty: level, completed: done.size,
                     median_seconds: median(durations(done)),
                     average_mistakes: average(games.map { |game| (game.submissions || []).count { !_1["is_correct"] } }),
                     average_margin: average(results.map { |_, loser| loser.current_board.count(nil) }),
                     winner_accuracy: average(results.map { |winner, _| winner.accuracy }))
    end.sort_by { -_1.completed }
  end

  # --- Rematches --------------------------------------------------------------

  # Requests sent in the range, and how each was answered. A request is
  # accepted once its accepted_at is set. Older requests never had that set, so
  # for them we look for an accept or decline event from the asked player's
  # game (the event records that game's uuid as game_id). Tying each answer to
  # its request means a second click on "Accept" isn't counted twice.
  #
  # The earliest events (before mid-2024) were stored without any properties,
  # so they can't be tied to a request; those are still counted by the day
  # they happened, as the dashboard always did.
  def rematch_counts
    answer_events = Ahoy::Event.where(name: %w[accept_rematch reject_rematch])
    requests      = RematchRequest.where(created_at: range.times).includes(:challengee_game).to_a
    answers       = answer_events.where("properties->>'game_id' IN (?)", requests.map { _1.challengee_game.uuid }.presence || [""])
                                 .pluck(Arel.sql("properties->>'game_id'"), :name)
    accepted_by = answers.filter_map { |uuid, name| uuid if name == "accept_rematch" }.to_set
    rejected_by = answers.filter_map { |uuid, name| uuid if name == "reject_rematch" }.to_set

    accepted, rest = requests.partition { _1.accepted? || accepted_by.include?(_1.challengee_game.uuid) }
    rejected       = rest.count { rejected_by.include?(_1.challengee_game.uuid) }

    untied = answer_events.where(time: range.times).where("properties->>'game_id' IS NULL").group(:name).count
    accepted_count = accepted.size + untied.fetch("accept_rematch", 0)
    rejected_count = rejected + untied.fetch("reject_rematch", 0)

    { sent: requests.size, accepted: accepted_count, rejected: rejected_count,
      unanswered: [requests.size - accepted_count - rejected_count, 0].max }
  end

  # Pairs of players (by browser session) who played each other the most.
  def top_pairs(limit: 10)
    matches.where.not(started_at: nil).includes(:games).to_a
           .group_by { |match| match.games.map(&:session_uuid).compact.sort }
           .reject { |sessions, _| sessions.size < 2 }
           .map do |_sessions, played|
             latest = played.max_by(&:created_at)
             PairRow.new(names: [latest.player_1_name, latest.player_2_name].map { _1.presence || "—" }.join(" vs "),
                         matches: played.size, completed: played.count(&:ended_at), last_played: latest.created_at)
           end
           .select { _1.matches > 1 }
           .sort_by { [-_1.matches, -_1.last_played.to_i] }
           .first(limit)
  end

  private

  def event_match_keys(names, keys)
    return [] if keys.empty?

    Ahoy::Event.where(name: names, time: range.times.begin..)
               .where("properties->>'match_key' IN (?)", keys)
               .distinct.pluck(Arel.sql("properties->>'match_key'"))
  end

  def durations(scope)
    scope.select { _1.started_at && _1.ended_at }.map { (_1.ended_at - _1.started_at).round }.sort
  end

  def median(sorted)
    return nil if sorted.empty?

    mid = sorted.size / 2
    (sorted.size.odd? ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2.0).round
  end

  def average(values)
    values.empty? ? nil : (values.sum.to_f / values.size).round(1)
  end
end
