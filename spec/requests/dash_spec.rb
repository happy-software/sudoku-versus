require "rails_helper"

RSpec.describe "Admin dashboard", type: :request do
  around do |example|
    ENV["ADMIN_USERNAME"], ENV["ADMIN_PASSWORD"] = "admin", "secret"
    example.run
  ensure
    ENV.delete("ADMIN_USERNAME")
    ENV.delete("ADMIN_PASSWORD")
  end

  # Text of an HTML node with a space between each element's text.
  let(:words) { ->(node) { node.xpath(".//text()").map(&:text).join(" ").squish } }
  let(:admin) { { "HTTP_AUTHORIZATION" => ActionController::HttpAuthentication::Basic.encode_credentials("admin", "secret") } }

  describe "access" do
    it "asks for the admin password" do
      get dash_root_path

      expect(response).to have_http_status(:unauthorized)
      expect(response.headers["WWW-Authenticate"]).to include("SudokuVersus Admin")
    end

    it "refuses a wrong password on every page" do
      wrong = { "HTTP_AUTHORIZATION" => ActionController::HttpAuthentication::Basic.encode_credentials("admin", "guess") }

      [dash_root_path, dash_matches_path].each do |path|
        get path, headers: wrong
        expect(response).to have_http_status(:unauthorized)
      end
    end

    it "stays locked when no admin account is set up" do
      ENV.delete("ADMIN_USERNAME")
      ENV.delete("ADMIN_PASSWORD")

      get dash_root_path, headers: { "HTTP_AUTHORIZATION" => ActionController::HttpAuthentication::Basic.encode_credentials("", "") }
      expect(response).to have_http_status(:unauthorized)
    end

    it "does not count admin page views as app usage" do
      expect { get dash_root_path, headers: admin.merge("User-Agent" => BROWSER_USER_AGENT) }.not_to change(Ahoy::Event, :count)
      expect(response).to have_http_status(:ok)
    end
  end

  describe "overview" do
    it "counts matches, completions, levels and recent windows" do
      travel_to Time.utc(2026, 12, 20, 12, 0) do
        Match.create!(player_1_name: "Ann", player_2_name: "Bob", difficulty_level: "easy", started_at: 1.hour.ago, ended_at: 50.minutes.ago)
        Match.create!(player_1_name: "Cy", difficulty_level: "easy")
        Match.create!(player_1_name: "Di", difficulty_level: "hard", created_at: 3.days.ago)
        Match.create!(player_1_name: "Ed", player_2_name: "Flo", difficulty_level: "medium", created_at: 60.days.ago,
                      started_at: 60.days.ago, ended_at: 60.days.ago)

        get dash_root_path, headers: admin
      end

      page = Nokogiri::HTML(response.body)
      expect(page.css(".card-body").map(&words)).to include("4 Total matches", "2 Completed (50.0%)")

      windows = page.css("li").to_h { |li| [li.at_css("span")&.text, li.at_css("strong")&.text] }
      expect(windows).to include("Last 24 hours" => "1 / 2 / 50.0%", "Last 7 days" => "1 / 3 / 33.33%",
                                 "Last 30 days" => "1 / 3 / 33.33%", "Last 6 months" => "2 / 4 / 50.0%")
      levels = page.css(".card").find { |card| card.text.include?("Difficulty breakdown") }
      expect(levels.css("li").map(&words)).to contain_exactly("Easy 2", "Hard 1", "Medium 1")
      expect(levels.css("li").first.text).to include("Easy") # most played first
      expect(response.body).to include("Ann vs Bob", "Cy vs —")
    end

    it "says so when there is nothing yet" do
      get dash_root_path, headers: admin

      expect(response.body).to include("No matches yet.", "No locations resolved yet.")
    end
  end

  describe "matches list" do
    it "pages through matches, newest first, 50 at a time" do
      51.times { |i| Match.create!(player_1_name: "Player #{i}", difficulty_level: "easy", created_at: i.minutes.ago) }

      get dash_matches_path, headers: admin
      page_1 = Nokogiri::HTML(response.body)
      expect(page_1.css("tbody tr").size).to eq(50)
      expect(page_1.css("tbody tr").first.text).to include("Player 0")
      expect(page_1.at_css("a.page-link")&.text).to eq("Next →")
      expect(response.body).to include("51 total")

      get dash_matches_path(page: 2), headers: admin
      page_2 = Nokogiri::HTML(response.body)
      expect(page_2.css("tbody tr").sole.text).to include("Player 50")
      expect(page_2.at_css("a.page-link")&.text).to eq("← Previous")
    end

    it "treats a missing or bad page number as page 1" do
      Match.create!(player_1_name: "Ann", difficulty_level: "easy")

      get dash_matches_path(page: "-3"), headers: admin
      expect(response.body).to include("Page 1", "Ann")
    end
  end

  describe "match detail" do
    let(:browser) { { "User-Agent" => BROWSER_USER_AGENT } }
    let(:bob)     { open_session }
    let(:match)   { Match.sole }

    before do
      Geocoder::Lookup::Test.add_stub("203.0.113.10", [{ "city" => "Toronto", "state" => "Ontario", "country" => "Canada", "latitude" => 43.7, "longitude" => -79.4 }])
      Geocoder::Lookup::Test.add_stub("198.51.100.20", [{ "city" => "Lyon", "state" => "Auvergne-Rhône-Alpes", "country" => "France", "latitude" => 45.8, "longitude" => 4.8 }])

      # Ann challenges from Toronto, Bob accepts from Lyon and makes one right
      # and one wrong move.
      self.remote_addr = "203.0.113.10"
      get root_path, headers: browser
      post create_challenge_path, params: { user_name_input: "ann", difficulty_level: "easy" }, headers: browser
      follow_redirect!(headers: browser)

      bob.remote_addr = "198.51.100.20"
      bob.get join_match_path(match.match_key), headers: browser
      bob.post accept_challenge_path, params: { user_name_input: "bob", match_key: match.match_key }, headers: browser
      bob.follow_redirect!(headers: browser)

      first, last = match.starting_board.index(nil), match.starting_board.rindex(nil)
      bob_game = match.reload.player_2_game
      bob.post check_input_path, params: { match_id: match.match_key, game_id: bob_game.uuid, selected_cell: first, selected_value: match.solution[first] }, headers: browser
      bob.post check_input_path, params: { match_id: match.match_key, game_id: bob_game.uuid, selected_cell: last, selected_value: match.solution[last] % 9 + 1 }, headers: browser
    end

    it "shows each player's progress, location, device and session timeline" do
      get dash_match_path(match), headers: admin

      page = Nokogiri::HTML(response.body)
      expect(page.text).to include(match.match_key, "In progress")

      ann_card, bob_card = page.css(".row.g-3 > .col-md-6")
      blanks = match.starting_board.count(nil)
      expect(words.(ann_card)).to include("Ann Player 1", "Squares left #{blanks}", "Moves played 0",
                                              "Toronto, Ontario, Canada", "203.0.113.10", "Chrome")
      expect(words.(bob_card)).to include("Bob Player 2", "Squares left #{blanks - 1}", "Moves played 2", "50.0% (F 😱)",
                                              "Lyon, Auvergne-Rhône-Alpes, France")

      ann_events = ann_card.css(".list-group-item.py-2").map(&words)
      expect(ann_events.first).to start_with("Index") # the home page, before this match existed
      expect(ann_events.first).not_to include("this match")
      expect(ann_events.find { |text| text.start_with?("Show") }).to include("this match")

      bob_events = bob_card.css(".list-group-item.py-2").map(&words)
      expect(bob_events.map { |text| text[/\A\D+?(?= this match|\s[A-Z][a-z]{2} \d)/] })
        .to eq(["Join Match", "Accept Challenge", "Show", "Check Input", "Check Input"])
    end

    it "saves the locations it looks up, so the overview can count countries" do
      get dash_match_path(match), headers: admin

      expect(Ahoy::Visit.pluck(:country)).to contain_exactly("Canada", "France")

      get dash_root_path, headers: admin
      countries = Nokogiri::HTML(response.body).css(".card").find { |card| card.text.include?("Top countries") }
      expect(words.(countries)).to include("Canada 1", "France 1")
    end

    it "copes with a location lookup that finds nothing" do
      Geocoder::Lookup::Test.delete_stub("198.51.100.20")
      get dash_match_path(match), headers: admin

      expect(response).to have_http_status(:ok)
      expect(words.(Nokogiri::HTML(response.body).css(".row.g-3 > .col-md-6").last)).to include("Location Unknown")
    end
  end

  it "is not found for an unknown match" do
    get dash_match_path(0), headers: admin
    expect(response).to have_http_status(:not_found)
  end
end
