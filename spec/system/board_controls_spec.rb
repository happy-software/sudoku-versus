require "rails_helper"

# The board is the same in versus games and daily puzzles; a daily puzzle is
# the quickest way to get one in front of a single player.
RSpec.describe "Board controls", type: :system, js: true do
  # Three blanks: cell 0 (answer 5), cell 1 (answer 3) and cell 40 (answer 5).
  # Cells 0 and 1 share a row and a box.
  let!(:puzzle) { create(:daily_puzzle, difficulty_level: "medium", blank_cells: [0, 1, 40]) }

  it "takes notes without scoring them, and plays numbers from the keyboard" do
    visit daily_puzzle_path("medium")
    click_button "Start"
    expect(page).to have_css("#sudoku-board")

    # Notes: pencil marks toggle on and off and never reach the server.
    find(%(td[id="1"])).click
    click_button "Notes: Off"
    expect(page).to have_button("Notes: On")
    click_button "5", exact: true
    click_button "3", exact: true
    expect(page).to have_css("#select_9.disabled") # every 9 is already on the board
    within(%(td[id="1"])) do
      expect(page).to have_css(".candidate", text: "5")
      expect(page).to have_css(".candidate", text: "3")
    end
    click_button "3", exact: true
    within(%(td[id="1"])) { expect(page).to have_no_css(".candidate", text: "3") }
    click_button "3", exact: true
    click_button "Notes: On"
    expect(page).to have_button("Notes: Off")

    # A right answer from the keyboard clears that number from notes in the same row and box.
    find(%(td[id="0"])).click
    find("body").send_keys("5")
    expect(page).to have_css(%(td[id="0"].correctSelection), text: "5")
    within(%(td[id="1"])) do
      expect(page).to have_no_css(".candidate", text: "5")
      expect(page).to have_css(".candidate", text: "3")
    end

    # Every other 5 on the board is highlighted (9 fives, less the blank cell 40 and cell 0 itself).
    expect(page).to have_css("td.highlighted", count: 7)

    # A wrong answer can be wiped with Backspace; the notes under it come back.
    find(%(td[id="1"])).click
    find("body").send_keys("5")
    expect(page).to have_css(%(td[id="1"].incorrectSelection), text: "5")
    find("body").send_keys(:backspace)
    expect(page).to have_no_css(%(td[id="1"].incorrectSelection))
    within(%(td[id="1"])) { expect(page).to have_css(".candidate", text: "3") }

    # Right answers and given clues cannot be changed.
    find(%(td[id="0"])).click
    find("body").send_keys(:backspace)
    expect(page).to have_css(%(td[id="0"].correctSelection), text: "5")
    find(%(td[id="2"])).click
    find("body").send_keys("9")
    expect(page).to have_css(%(td[id="2"].prefilledCell), text: "4")

    find(%(td[id="1"])).click
    find("body").send_keys("3")
    expect(page).to have_css(%(td[id="1"].correctSelection), text: "3")
    find(%(td[id="40"])).click
    find("body").send_keys("5")

    expect(page).to have_text(/Medium puzzle solved/i)
    moves = DailyAttempt.sole.submissions.map { |move| [move["selected_cell"], move["selected_value"], move["is_correct"]] }
    expect(moves).to eq([[0, 5, true], [1, 5, false], [1, 3, true], [40, 5, true]])
  end
end
