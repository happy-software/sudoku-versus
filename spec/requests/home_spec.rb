require "rails_helper"

RSpec.describe "Home page daily puzzles", type: :request do
  it "links to today's puzzles first and ticks the levels finished today" do
    get root_path
    create(:daily_attempt, :finished, session_uuid: session[:session_uuid],
           daily_puzzle: create(:daily_puzzle, difficulty_level: "hard"))

    get root_path

    expect(response.body.index(daily_path)).to be < response.body.index(new_path)
    expect(response.body).to include("Hard ✓")
    expect(response.body).not_to include("Easy ✓")
  end
end
