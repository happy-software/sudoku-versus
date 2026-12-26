require "rails_helper"

RSpec.describe "Event tracking", type: :request do
  let(:browser) { { "User-Agent" => BROWSER_USER_AGENT } }

  describe "POST /et" do
    it "accepts the daily share event" do
      expect { post "/et", params: { name: "daily_share_copied" }, headers: browser }.to change(Ahoy::Event, :count).by(1)
      expect(response).to have_http_status(:no_content)
      expect(Ahoy::Event.last.name).to eq("daily_share_copied")
    end

    it "records the difficulty of a shared daily result, ignoring unknown ones" do
      post "/et", params: { name: "daily_share_copied", level: "very_hard" }, headers: browser
      expect(Ahoy::Event.last.properties).to include("level" => "very_hard")

      post "/et", params: { name: "daily_share_copied", level: "<script>" }, headers: browser
      expect(Ahoy::Event.last.properties).not_to have_key("level")
    end

    it "records the player's session and match with a challenge-link event" do
      get new_path, headers: browser
      post "/et", params: { name: "challenge_link_copied", match_key: "abc-123" }, headers: browser

      expect(Ahoy::Event.last).to have_attributes(name: "challenge_link_copied")
      expect(Ahoy::Event.last.properties).to include("session_uuid" => session[:session_uuid], "match_key" => "abc-123")
    end

    it "refuses event names that are not on the list" do
      expect { post "/et", params: { name: "anything_i_like" }, headers: browser }.not_to change(Ahoy::Event, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    # The abandonment beacon is sent while the page unloads and cannot carry a
    # CSRF token, so the endpoint must work with forgery protection switched on.
    it "accepts events without a CSRF token" do
      ActionController::Base.allow_forgery_protection = true

      expect { post "/et", params: { name: "waiting_abandoned", match_key: "abc-123" }, headers: browser }.to change(Ahoy::Event, :count).by(1)
      expect(response).to have_http_status(:no_content)
    ensure
      ActionController::Base.allow_forgery_protection = false
    end
  end

  describe "page views" do
    it "records which button a player used to reach the daily puzzles" do
      stub_puzzle_generator
      get daily_path(from: "home_button"), headers: browser
      expect(Ahoy::Event.last.properties).to include("from" => "home_button", "controller" => "daily")

      get daily_path(from: "Robert\x27); DROP TABLE"), headers: browser
      expect(Ahoy::Event.last.properties).not_to have_key("from")
    end

    it "records each page with the player's session, which stays the same across visits" do
      get new_path, headers: browser
      first_session = session[:session_uuid]
      get root_path, headers: browser

      expect(first_session).to be_present
      expect(session[:session_uuid]).to eq(first_session)
      expect(Ahoy::Event.order(:id).map(&:name)).to eq(%w[new index])
      expect(Ahoy::Event.pluck(:properties)).to all(include("session_uuid" => first_session))
      expect(Ahoy::Visit.sole.user_agent).to eq(BROWSER_USER_AGENT)
    end

    it "records the game a page belongs to, so the dashboard can link it to the match" do
      post create_challenge_path, params: { user_name_input: "ann", difficulty_level: "easy" }, headers: browser
      follow_redirect!(headers: browser)

      game = Game.sole
      expect(Ahoy::Event.last).to have_attributes(name: "show")
      expect(Ahoy::Event.last.properties).to include("id" => game.uuid, "controller" => "games")
      expect(Ahoy::Event.for_session(game.session_uuid).count).to eq(2)
    end

    it "uses the visitor's real address from Cloudflare when the tunnel hides it" do
      self.remote_addr = "::1"
      get new_path, headers: browser.merge("CF-Connecting-IP" => "203.0.113.10")

      expect(Ahoy::Visit.sole.ip).to eq("203.0.113.10")
    end

    it "does not track bots" do
      expect { get new_path }.not_to change(Ahoy::Event, :count)
      expect(response).to have_http_status(:ok)
    end
  end
end
