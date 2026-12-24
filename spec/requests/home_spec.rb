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

RSpec.describe "Home page recent games", type: :request do
  def finished_match(name, ended_minutes_ago)
    Match.create!(starting_board: SudokuBoards.starting_board([0, 1]), solution: SudokuBoards::SOLUTION,
                  match_key: SecureRandom.uuid, difficulty_level: "easy", player_1_name: name, player_2_name: "Bob",
                  started_at: (ended_minutes_ago + 12).minutes.ago, ended_at: ended_minutes_ago.minutes.ago).tap do |match|
      match.games.create!(player_number: :player_1, player_name: name, uuid: SecureRandom.uuid, session_uuid: SecureRandom.uuid)
      match.games.create!(player_number: :player_2, player_name: "Bob", uuid: SecureRandom.uuid, session_uuid: SecureRandom.uuid)
    end
  end

  it "lists the latest games first, with times as a clock" do
    %w[Ann Cy Di].each_with_index { |name, i| finished_match(name, i + 1) }

    get root_path

    rows = Nokogiri::HTML(response.body).css("tbody tr").map { |row| row.css("td").map { |td| td.text.strip } }
    expect(rows.map(&:first)).to eq(%w[Ann Cy Di])
    expect(rows.map(&:last)).to all(eq("12:00"))
  end
end
