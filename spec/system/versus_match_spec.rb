require "rails_helper"

# Two real browsers (Ann and Bob) play each other. Updates between them travel
# over Action Cable, as in production.
RSpec.describe "Playing a versus match", type: :system, js: true do
  # Two blanks: cell 0 (answer 5) and cell 1 (answer 3), so a game is quick.
  before { stub_puzzle_generator(blank_cells: [0, 1]) }

  it "keeps answers and notes on the board when the page is reloaded" do
    match = Match.create!(starting_board: SudokuBoards.starting_board([0, 1, 2]), solution: SudokuBoards::SOLUTION,
                          match_key: SecureRandom.uuid, player_1_name: "Ann", player_2_name: "Bob", difficulty_level: "easy")
    match.set_start_time!
    ann = match.games.create!(player_number: :player_1, player_name: "Ann", uuid: SecureRandom.uuid, session_uuid: SecureRandom.uuid)
    match.games.create!(player_number: :player_2, player_name: "Bob", uuid: SecureRandom.uuid, session_uuid: SecureRandom.uuid)

    visit game_path(ann.uuid)
    find(%(td[id="0"])).click
    click_button "5", exact: true # right
    expect(page).to have_css(%(td[id="0"].correctSelection), text: "5")
    find(%(td[id="1"])).click
    click_button "4", exact: true # wrong: 3 belongs here
    expect(page).to have_css(%(td[id="1"].incorrectSelection), text: "4")
    find(%(td[id="2"])).click
    click_button "Notes: Off"
    click_button "3", exact: true
    click_button "4", exact: true
    within(%(td[id="2"])) { expect(page).to have_css(".candidate", text: "4") }

    visit current_path

    expect(page).to have_css(%(td[id="0"].correctSelection), text: "5")
    expect(page).to have_css(%(td[id="1"].incorrectSelection), text: "4")
    within(%(td[id="2"])) do
      expect(page).to have_css(".candidate", text: "3")
      expect(page).to have_css(".candidate", text: "4")
    end

    # The restored wrong answer can still be cleared, and that sticks too.
    find(%(td[id="1"])).click
    click_button "X"
    expect(page).to have_no_css(%(td[id="1"].incorrectSelection))
    visit current_path
    expect(page).to have_css(%(td[id="2"] .candidate), text: "4")
    expect(page).to have_no_css(%(td[id="1"].hasValue))
  end

  # On a phone, the browser drops the WebSocket while the player is in another
  # app sharing the link, so the "match started" broadcast never arrives. The
  # waiting page must still find out and show the board.
  it "shows the challenger the board even if they missed the start broadcast" do
    visit new_path
    fill_in "Enter your name (fake names are fine)", with: "ann"
    select "Easy", from: "Select difficulty level"
    click_button "Submit"
    expect(page).to have_text("We're waiting for your challenger to join.")

    # Bob joins, but no broadcast reaches Ann: as if her socket was down.
    match = Match.sole
    match.update!(player_2_name: "Bob")
    match.games.create!(player_number: :player_2, player_name: "Bob", uuid: SecureRandom.uuid, session_uuid: SecureRandom.uuid)
    match.set_start_time!

    expect(page).to have_css("#sudoku-board", wait: 10)
    expect(page).to have_no_text("waiting for your challenger")
  end

  # The same gap during and after a game: each screen must catch up on its own.
  # Changes are made straight in the database, so no broadcast is sent.
  describe "catching up on updates missed while the phone was in the background" do
    let(:match) do
      Match.create!(starting_board: SudokuBoards.starting_board([0, 1]), solution: SudokuBoards::SOLUTION,
                    match_key: SecureRandom.uuid, player_1_name: "Ann", player_2_name: "Bob", difficulty_level: "easy")
                    .tap(&:set_start_time!)
    end
    let!(:ann) { match.games.create!(player_number: :player_1, player_name: "Ann", uuid: SecureRandom.uuid, session_uuid: SecureRandom.uuid) }
    let!(:bob) { match.games.create!(player_number: :player_2, player_name: "Bob", uuid: SecureRandom.uuid, session_uuid: SecureRandom.uuid) }

    it "shows the opponent's progress, then the result" do
      visit game_path(ann.uuid)
      expect(page).to have_css(".race-player", text: /Bob\s+2 left/)

      bob.record_selection!(5, 0, true)
      expect(page).to have_css(".race-player", text: /Bob\s+1 left/, wait: 10)
      expect(page).to have_css("#sudoku-board") # a progress update doesn't reload the board

      bob.record_selection!(3, 1, true)
      match.set_end_time!
      expect(page).to have_text("Game Over!", wait: 10)
      within(".card", text: "Player 2 (Bob)") { expect(page).to have_text("Winner!") }
    end

    it "shows the result to the player who finished, if their own broadcast is lost" do
      allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to)
      ann.record_selection!(5, 0, true)
      visit game_path(ann.uuid)

      find(%(td[id="1"])).click
      click_button "3", exact: true

      expect(page).to have_text("Game Over!", wait: 5)
    end

    describe "on the results screen" do
      before do
        bob.record_selection!(5, 0, true)
        bob.record_selection!(3, 1, true)
        match.set_end_time!
      end

      it "shows a rematch request" do
        visit game_path(ann.uuid)
        expect(page).to have_text("Game Over!")

        RematchRequest.create!(match: match, challenger_game: bob, challengee_game: ann)

        within(".modal", wait: 10) { expect(page).to have_text("Rematch Request") }
      end

      it "goes to the rematch once the opponent accepts" do
        visit game_path(ann.uuid)
        click_button "Rematch"
        expect(page).to have_text("Challenge sent!")

        rematch = Match.create!(previous_match: match, starting_board: match.starting_board, solution: match.solution,
                                match_key: SecureRandom.uuid, player_1_name: "Ann", player_2_name: "Bob", difficulty_level: "easy")
        rematch.set_start_time!
        new_game = rematch.games.create!(player_number: :player_1, player_name: "Ann", uuid: SecureRandom.uuid, session_uuid: ann.session_uuid)
        rematch.games.create!(player_number: :player_2, player_name: "Bob", uuid: SecureRandom.uuid, session_uuid: bob.session_uuid)

        expect(page).to have_current_path(game_path(new_game.uuid), wait: 10)
        expect(page).to have_css("#sudoku-board")
      end
    end
  end

  it "challenges a friend, plays live, and starts a rematch" do
    visit root_path
    click_link "Challenge a friend"
    fill_in "Enter your name (fake names are fine)", with: "ann"
    select "Hard", from: "Select difficulty level"
    click_button "Submit"

    expect(page).to have_text("Hello, Ann")
    expect(page).to have_text("We're waiting for your challenger to join.")
    challenge_url = find_field("Challenge URL:").value
    expect(challenge_url).to end_with(join_match_path(Match.sole.match_key))

    click_button "Copy to Clipboard"
    expect(page).to have_text("Copied!")

    using_session("Bob") do
      visit challenge_url
      expect(page).to have_text("Ann has challenged to a hard head-to-head match!")
      fill_in "Enter your name (fake names are fine)", with: "bob"
      click_button "Submit"

      expect(page).to have_css("#sudoku-board")
    end

    # Ann's waiting page turns into the board as soon as Bob joins.
    expect(page).to have_css("#sudoku-board")
    expect(page).to have_no_text("waiting for your challenger")

    # The race line names the opponent, counts squares left and runs a clock.
    within(".race-status") do
      expect(page).to have_css(".race-player", text: /You\s+2 left/)
      expect(page).to have_css(".race-player", text: /Bob\s+2 left/)
      expect(page).to have_css("[data-controller='elapsed-timer']", text: /⏱ 0:\d\d/)
    end
    using_session("Bob") do
      expect(page).to have_css(".race-player", text: /Ann\s+2 left/)
    end

    find(%(td[id="0"])).click
    click_button "3", exact: true # wrong: 3 belongs in cell 1
    expect(page).to have_css(%(td[id="0"].incorrectSelection), text: "3")

    using_session("Bob") do
      find(%(td[id="0"])).click
      click_button "5", exact: true
      expect(page).to have_css(%(td[id="0"].correctSelection), text: "5")
      expect(page).to have_css("#select_5.disabled") # every 5 is now on the board
      expect(page).to have_css(".race-player", text: /You\s+1 left/)
    end

    # Ann sees Bob's progress live; her wrong move left her count alone.
    expect(page).to have_css(".race-player", text: /Bob\s+1 left/)
    expect(page).to have_css(".race-player", text: /You\s+2 left/)

    using_session("Bob") do
      find(%(td[id="1"])).click
      click_button "3", exact: true

      expect(page).to have_text("Game Over!")
      within(".card", text: "Player 2 (Bob)") do
        expect(page).to have_text("Winner!")
        expect(page).to have_text("Accuracy: 100.0% A+ 🌟")
      end
    end

    # Ann sees the result straight away, without reloading.
    expect(page).to have_text("Game Over!")
    within(".card", text: "Player 1 (Ann)") do
      expect(page).to have_no_text("Winner!")
      expect(page).to have_text("Accuracy: 0.0% F 😱")
      expect(page).to have_text("Squares Left: 2 🤏🏽 So close!")
    end

    click_button "Rematch"
    expect(page).to have_text("Challenge sent!")

    using_session("Bob") do
      within(".modal") do
        expect(page).to have_text("Rematch Request")
        click_button "✓ Accept"
      end
    end

    expect(page).to have_css("#sudoku-board") # the result screen has no board, so Ann has moved on
    rematch = Match.order(:created_at).last
    expect(page).to have_current_path(game_path(rematch.player_1_game.uuid))
    expect(rematch).to have_attributes(player_1_name: "Ann", player_2_name: "Bob", difficulty_level: "hard")

    # Bob is the one who saw the rematch dialog. Showing it must not drop his
    # page's live updates, or he never gets sent to the new game.
    using_session("Bob") do
      expect(page).to have_current_path(game_path(rematch.player_2_game.uuid))
      expect(page).to have_css("#sudoku-board")
    end

    # Copying the link was recorded, and leaving after Bob joined is not
    # counted as abandoning the challenge.
    expect(Ahoy::Event.where(name: %w[copy_button_clicked challenge_link_copied]).pluck(:name))
      .to contain_exactly("copy_button_clicked", "challenge_link_copied")
    expect(Ahoy::Event.where(name: "waiting_abandoned")).to be_empty
  end

  it "records a challenge abandoned before anyone joins" do
    visit new_path
    fill_in "Enter your name (fake names are fine)", with: "ann"
    click_button "Submit"
    expect(page).to have_text("We're waiting for your challenger to join.")

    visit daily_path # leaves the page for real, which sends the beacon

    Timeout.timeout(Capybara.default_max_wait_time) { sleep 0.05 until Ahoy::Event.exists?(name: "waiting_abandoned") }
    expect(Ahoy::Event.find_by(name: "waiting_abandoned").properties).to include("match_key" => Match.sole.match_key)
  end
end
