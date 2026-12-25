require "rails_helper"

RSpec.describe "Playing a daily puzzle", type: :system, js: true do
  # Two blanks: cell 0 (answer 5) and cell 1 (answer 3).
  let!(:puzzle) { create(:daily_puzzle, difficulty_level: "medium", blank_cells: [0, 1]) }

  before { stub_puzzle_generator }

  def cell(id)
    find(%(td[id="#{id}"]))
  end

  def play(id, value)
    # Clicking an already selected cell deselects it, as in the real game.
    cell(id).click unless cell(id)[:class].include?("selected")
    click_button value.to_s, exact: true
  end

  it "starts, keeps progress on reload, and shows the result with a streak and share card" do
    visit daily_path
    expect(page).to have_text(/New ones in \d+:\d{2}:\d{2}/) # countdown is running

    within(".card", text: "Medium") { click_link "Play" }
    expect(page).to have_text(/Today's Medium puzzle/i)
    click_button "Start"

    expect(page).to have_css("[data-controller='elapsed-timer']", text: /⏱ 0:0\d/)

    play(0, 3) # wrong: 3 belongs in cell 1
    expect(cell(0)[:class]).to include("incorrectSelection")
    click_button "X"
    play(0, 5)
    expect(page).to have_css(%(td[id="0"].correctSelection))
    expect(page).to have_css("#select_5.disabled") # every 5 is now placed

    visit current_path # come back later: progress is kept
    expect(page).to have_css(%(td[id="0"].correctSelection), text: "5")
    expect(page).to have_css("#select_5.disabled")

    DailyAttempt.last.update!(started_at: 3.minutes.ago) # slow enough for the leaderboard
    play(1, 3)

    expect(page).to have_text(/Medium puzzle solved/i)
    expect(page).to have_text("Rank #1 of 1")
    expect(page).to have_text("🔥 1-day medium streak")

    share = find("[data-daily-result-target='share']").text
    expect(share).to include("Sudoku Versus daily · Medium · #{puzzle.puzzle_date.strftime('%-d %b %Y')}")
    expect(share).to include("⏱ 3:0", "#1 of 1", "🔥 1")
    expect(share).to include("🟨🟩🟩\n🟩🟩🟩\n🟩🟩🟩") # one mistake, in the top-left box
    expect(share.lines[2, 3].map(&:strip)).to all(match(/\A[🟩🟨🟥]{3}\z/)) # grid has no digits
    expect(share).to end_with(daily_puzzle_url("medium", host: Capybara.current_session.server.host, port: Capybara.current_session.server.port))

    fill_in "player_name", with: "Speedy"
    click_button "Add my name"
    within("table") { expect(page).to have_text("Speedy") }

    visit root_path
    expect(page).to have_link("Medium ✓")
  end

  it "adds to the streak when yesterday's puzzle at that level was finished" do
    visit daily_path
    yesterday = (puzzle.puzzle_date - 1).iso8601
    page.execute_script(%(localStorage.setItem("sv_daily_streak", JSON.stringify({ medium: { lastDate: "#{yesterday}", count: 4 }, easy: { lastDate: "#{yesterday}", count: 9 } }))))

    visit daily_puzzle_path("medium")
    click_button "Start"
    play(0, 5)
    play(1, 3)

    expect(page).to have_text("🔥 5-day medium streak")
    expect(page).to have_text("too fast to count") # finished in seconds

    stored = JSON.parse(page.evaluate_script(%(localStorage.getItem("sv_daily_streak"))))
    expect(stored["medium"]).to eq("lastDate" => puzzle.puzzle_date.iso8601, "count" => 5)
    expect(stored["easy"]["count"]).to eq(9) # other levels keep their own streak
  end

  it "restarts the streak after a missed day" do
    visit daily_path
    page.execute_script(%(localStorage.setItem("sv_daily_streak", JSON.stringify({ medium: { lastDate: "#{(puzzle.puzzle_date - 2).iso8601}", count: 4 } }))))

    visit daily_puzzle_path("medium")
    click_button "Start"
    play(0, 5)
    play(1, 3)

    expect(page).to have_text("🔥 1-day medium streak")
  end
end
