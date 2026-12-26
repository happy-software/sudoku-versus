require "rails_helper"

RSpec.describe DailyAnalytics do
  let(:today) { DailyPuzzle.today }
  let(:range) { Dash::DateRange.new(from: today - 6, to: today, preset: "7d") }
  let(:visit) { Ahoy::Visit.create!(visit_token: SecureRandom.uuid, visitor_token: SecureRandom.uuid, started_at: Time.current) }
  let(:sids) { Hash.new { |h, k| h[k] = SecureRandom.uuid } }
  def sid(name) = sids[name.to_sym]
  subject(:stats) { described_class.new(range, today: today) }

  def puzzle(difficulty, date = today)
    DailyPuzzle.find_by(puzzle_date: date, difficulty_level: difficulty) ||
      create(:daily_puzzle, puzzle_date: date, difficulty_level: difficulty)
  end

  def event(name, session, time: Time.current, **props)
    Ahoy::Event.create!(visit: visit, name: name, time: time, properties: { session_uuid: session, **props })
  end

  describe "headline figures" do
    it "counts players, new players, starts and finishes in the range" do
      create(:daily_attempt, :finished, daily_puzzle: puzzle("easy"), session_uuid: sid(:s1))
      create(:daily_attempt, daily_puzzle: puzzle("hard"), session_uuid: sid(:s1))
      create(:daily_attempt, daily_puzzle: puzzle("easy"), session_uuid: sid(:s2))
      create(:daily_attempt, daily_puzzle: puzzle("easy", today - 20), session_uuid: sid(:s2)) # played before the range
      create(:daily_attempt, daily_puzzle: puzzle("easy", today - 7), session_uuid: sid(:s3))  # outside the range

      expect(stats).to have_attributes(players: 2, new_players: 1, started: 3, finished: 1, completion_rate: 33.3)
    end

    it "counts players who came back within 7 days" do
      create(:daily_attempt, daily_puzzle: puzzle("easy", today - 5), session_uuid: sid(:back))
      create(:daily_attempt, daily_puzzle: puzzle("easy", today), session_uuid: sid(:back))
      create(:daily_attempt, daily_puzzle: puzzle("easy", today), session_uuid: sid(:once))

      expect(stats.returning_within_7_days).to eq([1, 2])
    end
  end

  describe "#funnel" do
    it "follows unique players from the Daily page to sharing, by difficulty" do
      %w[s1 s2 s3].each { event("index", sid(_1), controller: "daily") }
      event("index", sid(:s4), controller: "home") # the home page isn't the Daily page
      event("show", sid(:s1), controller: "daily", difficulty: "easy")
      event("show", sid(:s1), controller: "daily", difficulty: "easy") # a reload counts once
      event("show", sid(:s2), controller: "daily", difficulty: "easy")
      event("show", sid(:s2), controller: "daily", difficulty: "hard")
      event("show", sid(:s9), controller: "daily", difficulty: "hard", time: 10.days.ago) # outside the range
      create(:daily_attempt, :finished, daily_puzzle: puzzle("easy"), session_uuid: sid(:s1), player_name: "Ann")
      create(:daily_attempt, :finished, daily_puzzle: puzzle("easy"), session_uuid: sid(:s2))
      create(:daily_attempt, daily_puzzle: puzzle("hard"), session_uuid: sid(:s2))
      event("daily_share_copied", sid(:s1), level: "easy")
      event("daily_share_copied", sid(:s3)) # never finished, so not counted

      steps = stats.funnel.to_h { [_1.label, [_1.all, _1.by_difficulty&.values_at("easy", "hard")]] }
      expect(steps).to eq("Opened the Daily page" => [3, nil],
                          "Opened a puzzle"       => [2, [2, 1]],
                          "Started"               => [2, [2, 1]],
                          "Finished"              => [2, [2, 0]],
                          "Submitted a name"      => [1, [1, 0]],
                          "Shared the result"     => [1, [1, 0]])
    end
  end

  describe "#entry_sources" do
    it "counts players per entry button and how far they got" do
      event("index", sid(:s1), controller: "daily", from: "home_button")
      event("index", sid(:s2), controller: "daily", from: "home_button")
      event("show",  sid(:s3), controller: "daily", difficulty: "easy", from: "home_badge")
      event("index", sid(:s4), controller: "daily") # untagged
      create(:daily_attempt, :finished, daily_puzzle: puzzle("easy"), session_uuid: sid(:s1))
      create(:daily_attempt, daily_puzzle: puzzle("easy"), session_uuid: sid(:s3))

      rows = stats.entry_sources.to_h { [_1.source, [_1.label, _1.sessions, _1.started, _1.finished]] }
      expect(rows).to eq("home_button" => ["Home page “Daily Puzzle” button", 2, 1, 1],
                         "home_badge"  => ["Home page difficulty badges", 1, 1, 0])
    end
  end

  describe "#level_rows" do
    it "gives times and mistakes per difficulty" do
      wrong = { "selected_cell" => 0, "selected_value" => 1, "is_correct" => false }
      right = wrong.merge("is_correct" => true)
      create(:daily_attempt, :finished, daily_puzzle: puzzle("easy"), seconds: 100, submissions: [wrong, wrong, right])
      create(:daily_attempt, :finished, daily_puzzle: puzzle("easy"), seconds: 300, submissions: [right])
      create(:daily_attempt, daily_puzzle: puzzle("easy"), submissions: [wrong, wrong, wrong])

      rows = stats.level_rows.index_by(&:difficulty)
      expect(rows.keys).to eq(%w[easy medium hard very_hard])
      expect(rows["easy"]).to have_attributes(started: 3, finished: 2, median_seconds: 200, fastest_seconds: 100,
                                              average_mistakes: 1.0, completion_rate: 66.7)
      expect(rows["hard"]).to have_attributes(started: 0, median_seconds: nil, average_mistakes: nil)
    end
  end

  describe "#day_rows" do
    it "gives one row per day with new and returning players" do
      create(:daily_attempt, daily_puzzle: puzzle("easy", today - 1), session_uuid: sid(:s1))
      create(:daily_attempt, :finished, seconds: 90, daily_puzzle: puzzle("easy"), session_uuid: sid(:s1))
      create(:daily_attempt, daily_puzzle: puzzle("hard"), session_uuid: sid(:s2))

      rows = stats.day_rows.index_by(&:date)
      expect(rows.size).to eq(7)
      expect(rows[today]).to have_attributes(players: 2, new_players: 1, returning_players: 1, started: 2,
                                             finished: 1, median_seconds: 90)
      expect(rows[today].started_by_difficulty).to include("easy" => 1, "hard" => 1, "medium" => 0)
      expect(rows[today - 1]).to have_attributes(players: 1, new_players: 1)
      expect(rows[today - 3]).to have_attributes(players: 0, completion_rate: nil)
    end
  end

  describe "#current_streaks" do
    it "lists streaks still going today or yesterday, longest first" do
      [0, 1, 2].each { create(:daily_attempt, daily_puzzle: puzzle("easy", today - _1), session_uuid: sid(:three), player_name: "Tri") }
      [1, 2].each    { create(:daily_attempt, daily_puzzle: puzzle("easy", today - _1), session_uuid: sid(:two)) }
      [2, 3, 4, 5].each { create(:daily_attempt, daily_puzzle: puzzle("easy", today - _1), session_uuid: sid(:broken)) }
      create(:daily_attempt, daily_puzzle: puzzle("easy"), session_uuid: sid(:one))
      [10, 11, 12, 13].each { create(:daily_attempt, daily_puzzle: puzzle("hard", today - _1), session_uuid: sid(:two)) }

      streaks = stats.current_streaks
      expect(streaks.map { [_1.session_uuid, _1.name, _1.current, _1.longest] })
        .to eq([[sid(:three), "Tri", 3, 3], [sid(:two), nil, 2, 4]])
      expect(streaks.first.last_attempt.daily_puzzle.puzzle_date).to eq(today)
    end
  end
end
