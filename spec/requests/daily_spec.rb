require "rails_helper"

RSpec.describe "Daily puzzles", type: :request do
  let!(:puzzle) { create(:daily_puzzle, difficulty_level: "medium", blank_cells: [0, 1]) } # answers: 5, 3

  before { stub_puzzle_generator }

  # Makes a request so the app assigns this test's session a uuid, and returns it.
  def session_uuid
    @session_uuid ||= begin
      get daily_path
      session[:session_uuid]
    end
  end

  def my_attempt(**attrs)
    create(:daily_attempt, daily_puzzle: puzzle, session_uuid: session_uuid, **attrs)
  end

  def check(attempt, cell, value)
    post daily_check_input_path, params: { game_id: attempt.uuid, selected_cell: cell, selected_value: value }
  end

  describe "GET /daily" do
    it "shows all four levels, creating missing puzzles" do
      get daily_path

      expect(response).to have_http_status(:ok)
      %w[Easy Medium Hard Very\ Hard].each { |level| expect(response.body).to include(level) }
      expect(DailyPuzzle.where(puzzle_date: DailyPuzzle.today).count).to eq(4)
    end

    it "shows this session's finished times" do
      my_attempt(started_at: 2.minutes.ago - 5, finished_at: Time.current, elapsed_seconds: 125)
      get daily_path

      expect(response.body).to include("Done ✓ 2:05")
    end
  end

  describe "GET /daily/:difficulty" do
    it "shows the intro with a Start button when not started" do
      get daily_puzzle_path("medium")

      expect(response.body).to include("Today's Medium puzzle")
      expect(response.body).to include(start_daily_puzzle_path("medium"))
      expect(puzzle.daily_attempts).to be_empty
    end

    it "shows the board with saved correct moves when in progress" do
      attempt = my_attempt
      attempt.record_selection!(5, 0, true)

      get daily_puzzle_path("medium")

      expect(response.body).to include(attempt.uuid)
      expect(response.body).to include(%(data-board-check-url-value="#{daily_check_input_path}"))
      cells = Nokogiri::HTML(response.body)
      expect(cells.at_css(%(td[id="0"]))[:class]).to include("correctSelection").and(include("hasValue"))
      expect(cells.at_css(%(td[id="0"]))[:class]).not_to include("prefilledCell")
      expect(cells.at_css(%(td[id="1"]))[:class]).not_to include("hasValue")
      expect(cells.at_css(%(td[id="2"]))[:class]).to include("prefilledCell")
    end

    it "shows the result, rank and leaderboard when finished" do
      create(:daily_attempt, :finished, daily_puzzle: puzzle, seconds: 100, player_name: "Speedy")
      my_attempt(started_at: 200.seconds.ago, finished_at: Time.current, elapsed_seconds: 200, player_name: "Me")

      get daily_puzzle_path("medium")

      expect(response.body).to include("Medium puzzle solved")
      expect(response.body).to include("Rank #2 of 2")
      expect(response.body).to include("Speedy", "Me", "1:40", "3:20")
      expect(response.body).to include(new_path) # Challenge a friend
    end

    it "explains when a time was too fast for the leaderboard" do
      my_attempt(started_at: 10.seconds.ago, finished_at: Time.current, elapsed_seconds: 10)
      get daily_puzzle_path("medium")

      expect(response.body).to include("too fast to count")
    end

    it "passes the share card data to the page" do
      my_attempt(started_at: 90.seconds.ago, finished_at: Time.current, elapsed_seconds: 90,
                 submissions: [{ "selected_cell" => 0, "selected_value" => 1, "is_correct" => false }])
      get daily_puzzle_path("medium")

      expect(response.body).to include(%(data-daily-result-box-mistakes-value="[1,0,0,0,0,0,0,0,0]"))
      expect(response.body).to include(%(data-daily-result-date-value="#{puzzle.puzzle_date.iso8601}"))
      expect(response.body).to include(%(data-daily-result-time-value="1:30"))
    end

    it "offers the levels not yet played today" do
      my_attempt(started_at: 90.seconds.ago, finished_at: Time.current, elapsed_seconds: 90)
      get daily_puzzle_path("medium")

      expect(response.body).to include("Play Easy", "Play Hard", "Play Very Hard")
      expect(response.body).not_to include("Play Medium")
    end

    it "shows an earlier day's attempt with ?date=" do
      yesterday = create(:daily_puzzle, difficulty_level: "medium", puzzle_date: puzzle.puzzle_date - 1)
      create(:daily_attempt, daily_puzzle: yesterday, session_uuid: session_uuid)

      get daily_puzzle_path("medium", date: yesterday.puzzle_date.iso8601)

      expect(response.body).to include(yesterday.puzzle_date.strftime("%-d %b"))
      expect(response.body).to include("sudoku-board")
    end

    it "uses today for a future date" do
      get daily_puzzle_path("medium", date: (puzzle.puzzle_date + 3).iso8601)
      expect(response.body).to include("Today's Medium puzzle")
    end

    it "redirects to /daily for a malformed date" do
      get daily_puzzle_path("medium", date: "not-a-date")
      expect(response).to redirect_to(daily_path)
    end

    # Turbo follows form redirects asking for "turbo-stream, html". The page must
    # come back as HTML, or Turbo pastes the whole document into the old one.
    it "answers Turbo form redirects with HTML" do
      get daily_puzzle_path("medium"), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml" }
      expect(response.media_type).to eq("text/html")
    end

    it "is not routable for an unknown level" do
      get "/daily/impossible"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST /daily/:difficulty/start" do
    it "creates one attempt for this session and redirects to the board" do
      freeze_time do
        post start_daily_puzzle_path("medium")

        attempt = puzzle.daily_attempts.sole
        expect(attempt.session_uuid).to eq(session[:session_uuid])
        expect(attempt.started_at).to eq(Time.current)
        expect(response).to redirect_to(daily_puzzle_path("medium"))
      end
    end

    it "does not restart the clock when pressed again" do
      post start_daily_puzzle_path("medium")
      started_at = puzzle.daily_attempts.sole.started_at

      travel 1.minute do
        post start_daily_puzzle_path("medium")
      end

      expect(puzzle.daily_attempts.sole.started_at).to eq(started_at)
    end

    it "does not start an earlier day's puzzle" do
      yesterday = create(:daily_puzzle, difficulty_level: "medium", puzzle_date: puzzle.puzzle_date - 1)
      post start_daily_puzzle_path("medium", date: yesterday.puzzle_date.iso8601)

      expect(yesterday.daily_attempts).to be_empty
    end
  end

  describe "POST /daily/check_input" do
    it "reports a correct move with the remaining numbers" do
      attempt = my_attempt
      check(attempt, 0, 5)

      expect(response.parsed_body).to eq("is_correct" => true, "remaining_numbers" => [3])
      expect(attempt.reload.submissions.sole).to include("selected_cell" => 0, "selected_value" => 5, "is_correct" => true)
      expect(attempt.submissions.sole["elapsed_ms"]).to be_a(Integer)
    end

    it "reports a wrong move" do
      attempt = my_attempt
      check(attempt, 0, 9)

      expect(response.parsed_body).to eq("is_correct" => false, "remaining_numbers" => [3, 5])
    end

    it "finishes the attempt and returns the result URL on the last cell" do
      attempt = my_attempt(started_at: 3.minutes.ago)
      check(attempt, 0, 5)
      check(attempt, 1, 3)

      expect(response.parsed_body).to eq("game_over" => true, "redirect_url" => daily_puzzle_path("medium"))
      expect(attempt.reload).to be_finished
      expect(attempt.elapsed_seconds).to be_within(2).of(180)
    end

    it "returns a dated result URL for an earlier day's attempt" do
      yesterday = create(:daily_puzzle, difficulty_level: "medium", puzzle_date: puzzle.puzzle_date - 1, blank_cells: [0])
      attempt   = create(:daily_attempt, daily_puzzle: yesterday, session_uuid: session_uuid)
      check(attempt, 0, 5)

      expect(response.parsed_body["redirect_url"]).to eq(daily_puzzle_path("medium", date: yesterday.puzzle_date.iso8601))
    end

    it "refuses moves after the attempt is finished" do
      attempt = my_attempt(started_at: 1.minute.ago, finished_at: Time.current, elapsed_seconds: 60)
      check(attempt, 0, 5)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(attempt.reload.submissions).to be_empty
    end

    it "refuses another session's attempt" do
      someone_else = create(:daily_attempt, daily_puzzle: puzzle)
      session_uuid
      check(someone_else, 0, 5)

      expect(response).to have_http_status(:not_found)
      expect(someone_else.reload.submissions).to be_empty
    end

    it "refuses cells and values out of range" do
      attempt = my_attempt
      check(attempt, 81, 5)
      expect(response).to have_http_status(:unprocessable_entity)
      check(attempt, 0, 0)
      expect(response).to have_http_status(:unprocessable_entity)
      expect(attempt.reload.submissions).to be_empty
    end
  end

  describe "PATCH /daily/attempts/:uuid/name" do
    it "saves a trimmed, shortened name and remembers it for versus games" do
      attempt = my_attempt(started_at: 90.seconds.ago, finished_at: Time.current, elapsed_seconds: 90)
      patch daily_attempt_name_path(attempt.uuid), params: { player_name: "  Speedy   Gonzales the Great  " }

      expect(attempt.reload.player_name).to eq("Speedy Gonzales the ")
      expect(session[:user_name]).to eq("Speedy Gonzales the ")
      expect(response).to redirect_to(daily_puzzle_path("medium"))
    end

    it "clears the name when left blank" do
      attempt = my_attempt(player_name: "Old")
      patch daily_attempt_name_path(attempt.uuid), params: { player_name: " " }

      expect(attempt.reload.player_name).to be_nil
    end

    it "refuses another session's attempt" do
      someone_else = create(:daily_attempt, daily_puzzle: puzzle, player_name: "Theirs")
      session_uuid
      patch daily_attempt_name_path(someone_else.uuid), params: { player_name: "Mine" }

      expect(response).to have_http_status(:not_found)
      expect(someone_else.reload.player_name).to eq("Theirs")
    end
  end
end
