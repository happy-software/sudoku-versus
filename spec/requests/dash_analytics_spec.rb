require "rails_helper"

RSpec.describe "Admin analytics pages", type: :request do
  around do |example|
    ENV["ADMIN_USERNAME"], ENV["ADMIN_PASSWORD"] = "admin", "secret"
    example.run
  ensure
    ENV.delete("ADMIN_USERNAME")
    ENV.delete("ADMIN_PASSWORD")
  end

  let(:admin)   { { "HTTP_AUTHORIZATION" => ActionController::HttpAuthentication::Basic.encode_credentials("admin", "secret") } }
  let(:browser) { { "User-Agent" => BROWSER_USER_AGENT } }
  let(:words)   { ->(node) { node.xpath(".//text()").map(&:text).join(" ").squish } }

  def page = Nokogiri::HTML(response.body)
  def rows(table_id) = page.css("##{table_id} tbody tr").map(&words)

  describe "Daily" do
    let!(:puzzle) { create(:daily_puzzle, difficulty_level: "medium", blank_cells: [0, 1]) } # answers: 5, 3
    let(:ann) { open_session }
    let(:bob) { open_session }
    let(:cy)  { open_session }

    before do
      stub_puzzle_generator
      Geocoder::Lookup::Test.add_stub("203.0.113.10", [{ "city" => "Toronto", "state" => "Ontario", "country" => "Canada", "latitude" => 43.7, "longitude" => -79.4 }])

      # Ann comes in from the home button, plays medium to the end, names
      # herself and shares. Bob only looks. Cy starts easy from a home badge.
      ann.remote_addr = "203.0.113.10"
      ann.get daily_path(from: "home_button"), headers: browser
      ann.get daily_puzzle_path("medium", from: "daily_page"), headers: browser
      ann.post start_daily_puzzle_path("medium"), headers: browser
      attempt = puzzle.daily_attempts.sole
      ann.post daily_check_input_path, params: { game_id: attempt.uuid, selected_cell: 0, selected_value: 9 }, headers: browser
      ann.post daily_check_input_path, params: { game_id: attempt.uuid, selected_cell: 0, selected_value: 5 }, headers: browser
      ann.post daily_check_input_path, params: { game_id: attempt.uuid, selected_cell: 1, selected_value: 3 }, headers: browser
      ann.patch daily_attempt_name_path(attempt.uuid), params: { player_name: "Ann" }, headers: browser
      ann.post "/et", params: { name: "daily_share_copied", level: "medium" }, headers: browser

      bob.get daily_path(from: "nav"), headers: browser

      cy.get daily_puzzle_path("easy", from: "home_badge"), headers: browser
      cy.post start_daily_puzzle_path("easy"), headers: browser
    end

    it "shows the funnel, entry buttons, levels, trends and streaks" do
      get dash_daily_path(range: "7d"), headers: admin
      expect(response).to have_http_status(:ok)

      expect(page.css(".card-body").map(&words)).to include("2 Players", "2 New players", "2 Puzzles started", "1 Finished (50.0%)")
      # Columns: step, all, easy, medium, hard, very hard
      expect(rows("daily-funnel")).to eq([
        "Opened the Daily page 2 – – – –",
        "Opened a puzzle 2 100.0% 1 1 0 0",
        "Started 2 100.0% 1 100.0% 1 100.0% 0 – 0 –",
        "Finished 1 50.0% 0 0.0% 1 100.0% 0 – 0 –",
        "Submitted a name 1 100.0% 0 – 1 100.0% 0 – 0 –",
        "Shared the result 1 100.0% 0 – 1 100.0% 0 – 0 –",
      ])
      expect(rows("daily-sources")).to contain_exactly(
        "Home page “Daily Puzzle” button 1 1 (100.0%) 1 (100.0%)",
        "Daily page “Play” buttons 1 1 (100.0%) 1 (100.0%)",
        "Header “Daily” link 1 0 (0.0%) 0 (0.0%)",
        "Home page difficulty badges 1 1 (100.0%) 0 (0.0%)",
      )
      expect(rows("daily-levels")).to include(a_string_starting_with("Medium 1 1 (100.0%)").and(ending_with("1.0")))
      expect(rows("daily-days").first).to start_with("#{DailyPuzzle.today.strftime("%a %b %-d")} 2 2 0")
      expect(response.body).to include("No one has a streak of 2 days or more right now.")
      expect(response.body).to include("Chartkick")
    end

    it "lists puzzles in one card per day, and their attempts" do
      create(:daily_puzzle, difficulty_level: "hard", puzzle_date: DailyPuzzle.today - 1)

      get dash_daily_puzzles_path, headers: admin
      days = page.css(".daily-day")
      expect(days.map { words.(_1.at_css(".card-header")) })
        .to eq(["#{DailyPuzzle.today.strftime("%a %b %-d, %Y")} 2 attempts", "#{(DailyPuzzle.today - 1).strftime("%a %b %-d, %Y")} 0 attempts"])
      expect(days.first.css("tbody tr").map(&words)).to eq(["Easy 1 0 (0.0%) –", "Medium 1 1 (100.0%) 0:00", "Hard 0 0 –", "Very Hard 0 0 –"])
      expect(days.last.css("tbody tr").map(&words)).to eq(["Hard 0 0 –"])

      get dash_daily_puzzle_path(puzzle), headers: admin
      expect(page.css("#puzzle-attempts .list-group-item").map(&words))
        .to eq(["Ann Too fast Started #{ApplicationController.helpers.dash_time(puzzle.daily_attempts.sole.started_at)} Time 0:00 3 moves 1 mistake"])
    end

    it "shows an attempt with the player's location, device and timeline" do
      get dash_daily_attempt_path(puzzle.daily_attempts.sole), headers: admin
      expect(response).to have_http_status(:ok)

      text = words.(page)
      expect(text).to include("Ann", "Moves played 3", "Mistakes 1", "Toronto, Ontario, Canada", "203.0.113.10", "Chrome")
      events = page.css(".list-group-item.py-2").map(&words)
      expect(events.first).to start_with("Index").and include("from: home_button")
      expect(events.find { _1.start_with?("Show") }).to include("this attempt", "from: daily_page")
      expect(events.find { _1.start_with?("Daily Share Copied") }).to include("this attempt")
      expect(Ahoy::Visit.find_by(ip: "203.0.113.10").country).to eq("Canada")
    end
  end

  describe "Versus" do
    let(:bob)   { open_session }
    let(:match) { Match.sole }

    before do
      get new_path, headers: browser
      post create_challenge_path, params: { user_name_input: "ann", difficulty_level: "easy" }, headers: browser
      post "/et", params: { name: "challenge_link_copied", match_key: match.match_key }, headers: browser

      # A real opponent takes a while to get the link; an instant start is
      # how the dashboard recognises a rematch.
      travel 1.minute
      bob.get join_match_path(match.match_key), headers: browser
      bob.post accept_challenge_path, params: { user_name_input: "bob", match_key: match.match_key }, headers: browser
      match.reload.update!(ended_at: match.started_at + 125)
    end

    it "shows the funnel, drop-offs, trends, outcomes and rematches" do
      get dash_versus_path, headers: admin
      expect(response).to have_http_status(:ok)

      expect(page.css(".card-body").map(&words)).to include("1 Matches created", "1 (100.0%) Completed", "2 minutes 5 seconds Median match length")
      expect(rows("versus-funnel")).to eq([
        "Opened the New Game page 1", "Created a challenge 1 100.0%", "Copied the invite link 1 100.0%",
        "Opponent opened the link 1 100.0%", "Opponent accepted 1 100.0%", "Finished 1 100.0%", "Asked for a rematch 0 0.0%",
      ])
      expect(page.css("#versus-dropoffs li").map(&words)).to all(end_with(" 0"))
      expect(rows("versus-days").first).to end_with("1 1 1 (100.0%) 0 2:05")
      expect(rows("versus-outcomes")).to eq(["Easy 1 2:05 0.0 – –"])
      expect(page.css("#versus-rematches li").map(&words)).to include("Requests sent 0")
      expect(response.body).to include("Ann vs Bob")
    end

    it "follows the date range" do
      get dash_versus_path(from: 30.days.ago.to_date.iso8601, to: 20.days.ago.to_date.iso8601), headers: admin

      expect(page.css(".card-body").map(&words)).to include("0 Matches created")
      expect(response.body).to include("No completed matches in this range.")
    end
  end
end
