require "rails_helper"

RSpec.describe "Dashboard daily puzzles card", type: :request do
  around do |example|
    ENV["ADMIN_USERNAME"], ENV["ADMIN_PASSWORD"] = "admin", "secret"
    example.run
  ensure
    ENV.delete("ADMIN_USERNAME")
    ENV.delete("ADMIN_PASSWORD")
  end

  it "shows the daily figures" do
    create(:daily_attempt, :finished, seconds: 125, daily_puzzle: create(:daily_puzzle, difficulty_level: "easy"))

    get dash_root_path, headers: { "HTTP_AUTHORIZATION" => ActionController::HttpAuthentication::Basic.encode_credentials("admin", "secret") }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Daily puzzles", "1 / 1 / 100.0% · 2:05", "Solo games finished", "came back within 7 days")
  end
end
