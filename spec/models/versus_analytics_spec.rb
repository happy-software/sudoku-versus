require "rails_helper"

RSpec.describe VersusAnalytics do
  let(:today) { DailyPuzzle.today }
  let(:range) { Dash::DateRange.new(from: today - 6, to: today, preset: "7d") }
  let(:visit) { Ahoy::Visit.create!(visit_token: SecureRandom.uuid, visitor_token: SecureRandom.uuid, started_at: Time.current) }
  let(:sids) { Hash.new { |h, k| h[k] = SecureRandom.uuid } }
  def sid(name) = sids[name.to_sym]
  subject(:stats) { described_class.new(range) }

  def event(name, session, **props)
    Ahoy::Event.create!(visit: visit, name: name, time: Time.current, properties: { session_uuid: session, **props })
  end

  # A match hosted by host_session; an opponent joins when started.
  def match(host: SecureRandom.uuid, guest: nil, created: 1.hour.ago, started: nil, ended: nil, level: "easy", **attrs)
    Match.create!(match_key: SecureRandom.uuid, difficulty_level: level, starting_board: SudokuBoards.starting_board([0, 1]),
                  solution: SudokuBoards::SOLUTION, player_1_name: "Ann", created_at: created, started_at: started, ended_at: ended, **attrs).tap do |m|
      m.games.create!(player_number: :player_1, player_name: "Ann", uuid: SecureRandom.uuid, session_uuid: host)
      m.games.create!(player_number: :player_2, player_name: "Bob", uuid: SecureRandom.uuid, session_uuid: guest) if guest
    end
  end

  it "gives headline counts and the median match length" do
    match(started: 50.minutes.ago, ended: 40.minutes.ago, guest: sid(:b))
    match(started: 50.minutes.ago, ended: 30.minutes.ago, guest: sid(:b))
    match
    match(created: 10.days.ago)

    expect(stats).to have_attributes(created: 3, started: 2, completed: 2, completion_rate: 66.7, median_duration: 900)
  end

  it "follows invited matches through the funnel and shows where they stop" do
    event("new", sid(:ann))
    event("new", sid(:cy))
    finished = match(host: sid(:ann), guest: sid(:bob), started: 50.minutes.ago, ended: 40.minutes.ago)
    waiting  = match(host: sid(:cy))
    ignored  = match(host: sid(:di))
    begun    = match(host: sid(:ed), guest: sid(:flo), started: 30.minutes.ago)
    match(host: sid(:ann), guest: sid(:bob), created: 5.minutes.ago, started: 5.minutes.ago) # a rematch: left out

    [finished, waiting, begun].each { event("challenge_link_copied", sid(:x), match_key: _1.match_key) }
    event("waiting_abandoned", sid(:cy), match_key: waiting.match_key)
    event("join_match", sid(:bob), match_key: finished.match_key)
    event("join_match", sid(:cy), match_key: waiting.match_key) # the host opening their own link
    event("join_match", sid(:flo), match_key: begun.match_key)
    RematchRequest.create!(match: finished, challenger_game: finished.games.first, challengee_game: finished.games.last)

    expect(stats.funnel.to_h { [_1.label, _1.count] }).to eq(
      "Opened the New Game page" => 2, "Created a challenge" => 4, "Copied the invite link" => 3,
      "Opponent opened the link" => 2, "Opponent accepted" => 2, "Finished" => 1, "Asked for a rematch" => 1,
    )
    expect(stats.drop_offs).to eq("Never copied the invite link" => 1, "Copied the link, no one accepted" => 1,
                                  "…of which the host left the wait page" => 1, "Started but never finished" => 1)
    expect(ignored).to be_persisted
  end

  it "gives one row per day" do
    match(started: 50.minutes.ago, ended: 40.minutes.ago, guest: sid(:b))
    match(created: 2.minutes.ago, started: 2.minutes.ago, guest: sid(:b))

    match(created: 3.days.ago)

    rows = stats.day_rows
    expect(rows.map(&:date)).to eq(range.dates.to_a)
    expect(rows.sum(&:created)).to eq(3)
    expect(rows.sum(&:completed)).to eq(1)
    expect(rows.sum(&:rematches)).to eq(1)
    expect(rows.find { _1.date == 3.days.ago.in_time_zone(DailyPuzzle::ZONE).to_date }.created).to eq(1)
  end

  it "summarises outcomes by difficulty" do
    done = match(guest: sid(:b), started: 50.minutes.ago, ended: 40.minutes.ago)
    ann, bob = done.games.order(:player_number)
    ann.update!(submissions: [{ "selected_cell" => 0, "selected_value" => 9, "is_correct" => false },
                              { "selected_cell" => 0, "selected_value" => 5, "is_correct" => true },
                              { "selected_cell" => 1, "selected_value" => 3, "is_correct" => true }])
    bob.update!(submissions: [{ "selected_cell" => 0, "selected_value" => 5, "is_correct" => true }])

    row = stats.outcome_rows.sole
    expect(row).to have_attributes(difficulty: "easy", completed: 1, median_seconds: 600, average_mistakes: 0.5,
                                   average_margin: 1.0, winner_accuracy: 66.7)
  end

  it "counts rematches and pairs who played each other more than once" do
    first = match(host: sid(:ann), guest: sid(:bob), started: 50.minutes.ago, ended: 40.minutes.ago)
    match(host: sid(:bob), guest: sid(:ann), created: 30.minutes.ago, started: 30.minutes.ago)
    match(host: sid(:cy), guest: sid(:di), started: 20.minutes.ago)
    RematchRequest.create!(match: first, challenger_game: first.games.first, challengee_game: first.games.last, accepted_at: 39.minutes.ago)

    expect(stats.rematch_counts).to eq(sent: 1, accepted: 1, rejected: 0, unanswered: 0)
    expect(stats.top_pairs.map { [_1.matches, _1.completed] }).to eq([[2, 1]])
  end

  it "recognises a rematch by its link to the match before it, however slowly it started" do
    first = match(host: sid(:ann), guest: sid(:bob), started: 50.minutes.ago, ended: 40.minutes.ago)
    match(host: sid(:ann), guest: sid(:bob), created: 30.minutes.ago, started: 29.minutes.ago, previous_match: first)

    expect(stats.day_rows.sum(&:rematches)).to eq(1)
    expect(stats.funnel.find { _1.label == "Created a challenge" }.count).to eq(1)
  end

  # Requests made before accepted_at was recorded are matched to the accept or
  # decline event from the asked player's game.
  it "ties each older answer to its request, so a repeated click counts once" do
    first, second, third = 3.times.map { match(host: SecureRandom.uuid, guest: SecureRandom.uuid, started: 50.minutes.ago, ended: 40.minutes.ago) }
    asked = ->(m) { m.games.find_by(player_number: :player_2) }
    [first, second, third].each { RematchRequest.create!(match: _1, challenger_game: _1.games.find_by(player_number: :player_1), challengee_game: asked.(_1)) }

    2.times { event("accept_rematch", asked.(first).session_uuid, game_id: asked.(first).uuid) }
    event("reject_rematch", asked.(second).session_uuid, game_id: asked.(second).uuid)

    expect(stats.rematch_counts).to eq(sent: 3, accepted: 1, rejected: 1, unanswered: 1)
  end

  # The very first events were stored with no properties at all.
  it "still counts the earliest answers, which name no game, by when they happened" do
    Ahoy::Event.create!(visit: visit, name: "accept_rematch", time: 1.hour.ago, properties: {})
    Ahoy::Event.create!(visit: visit, name: "accept_rematch", time: 10.days.ago, properties: {})

    expect(stats.rematch_counts).to eq(sent: 0, accepted: 1, rejected: 0, unanswered: 0)
  end
end
