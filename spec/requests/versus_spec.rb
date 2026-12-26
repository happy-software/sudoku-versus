require "rails_helper"

# The head-to-head flow, end to end over HTTP: Ann (this spec's own session)
# challenges Bob (a second session with its own cookies). Puzzles come from the
# real generator, so every move below is played against a real board.
RSpec.describe "Versus matches", type: :request do
  # Note: rspec-rails' redirect_to matcher always checks this spec's own session,
  # so redirects in other sessions are checked through response.location.
  let(:bob)   { open_session }
  let(:match) { Match.sole }

  describe "creating a challenge" do
    it "makes a match with a real puzzle and sends the challenger to the waiting page" do
      get new_path
      expect(response.body).to include("Enter your name", "Select difficulty level")

      post create_challenge_path, params: { user_name_input: "ann lee", difficulty_level: "medium" }

      game = match.player_1_game
      expect(response).to redirect_to(game_path(game.uuid))
      expect(match).to have_attributes(player_1_name: "Ann Lee", player_2_name: nil, difficulty_level: "medium", started_at: nil)
      expect(game).to have_attributes(player_name: "Ann Lee", session_uuid: session[:session_uuid])

      expect(match.solution.size).to eq(81)
      expect(match.starting_board.count(nil)).to be > 32
      match.starting_board.each_with_index { |given, i| expect(given).to eq(match.solution[i]).or be_nil }

      follow_redirect!
      expect(response.body).to include("Hello, Ann Lee", "waiting for your challenger", join_match_url(match_key: match.match_key))
    end

    it "remembers the player's name for the next challenge" do
      post create_challenge_path, params: { user_name_input: "ann", difficulty_level: "easy" }
      get new_path
      expect(response.body).to include("Ready for another game, Ann?")
      expect(response.body).not_to include("Enter your name")

      post create_challenge_path, params: { difficulty_level: "hard" }
      expect(Match.order(:created_at).last).to have_attributes(player_1_name: "Ann", difficulty_level: "hard")
    end
  end

  describe "joining a challenge" do
    before { post create_challenge_path, params: { user_name_input: "ann", difficulty_level: "easy" } }

    it "shows the opponent who sent the link, and the level" do
      bob.get join_match_path(match.match_key)

      expect(bob.response).to have_http_status(:ok)
      expect(bob.response.body).to include("Ann has challenged to a easy head-to-head match!")
      expect(bob.response.body).to include(%(value="#{match.match_key}"))
    end

    it "sends the challenger back to their own game if they open their link" do
      get join_match_path(match.match_key)
      expect(response).to redirect_to(game_path(match.player_1_game.uuid))
    end

    it "starts the match when the opponent accepts, and swaps the board into the challenger's waiting page" do
      bob.get join_match_path(match.match_key)

      freeze_time do
        expect {
          bob.post accept_challenge_path, params: { user_name_input: "bob", match_key: match.match_key }
        }.to have_broadcasted_to(match.match_key)
          .from_channel(Turbo::StreamsChannel)
          .with(a_string_including(%(target="waiting_for_challenger_container"), "sudoku-board", match.player_1_game.uuid))

        expect(match.reload).to have_attributes(player_2_name: "Bob", started_at: Time.current)
      end

      bob_game = match.player_2_game
      expect(bob_game).to have_attributes(player_name: "Bob", session_uuid: bob.session[:session_uuid])
      expect(bob.response.location).to eq(game_url(bob_game.uuid))

      bob.follow_redirect!
      expect(bob.response.body).to include("sudoku-board", bob_game.uuid, match.match_key)

      # Ann reloading her page now gets the board, not the waiting page.
      get game_path(match.player_1_game.uuid)
      expect(response.body).to include("sudoku-board")
      expect(response.body).not_to include("waiting for your challenger")
    end

    it "sends a third person to make their own challenge once the match has started" do
      bob.post accept_challenge_path, params: { user_name_input: "bob", match_key: match.match_key }
      carl = open_session

      carl.get join_match_path(match.match_key)
      expect(carl.response.location).to eq(new_url)
    end

    it "sends the opponent back to their game if they open the link again" do
      bob.post accept_challenge_path, params: { user_name_input: "bob", match_key: match.match_key }

      bob.get join_match_path(match.match_key)
      expect(bob.response.location).to eq(game_url(match.reload.player_2_game.uuid))
    end
  end

  it "names multi-word levels in plain words on the invitation" do
    post create_challenge_path, params: { user_name_input: "ann", difficulty_level: "very_hard" }
    bob.get join_match_path(match.match_key)

    expect(bob.response.body).to include("Ann has challenged to a very hard head-to-head match!")
  end

  describe "checking whether the match has started" do
    before { post create_challenge_path, params: { user_name_input: "ann", difficulty_level: "easy" } }

    it "says not yet while the challenger waits, and yes once the opponent accepts" do
      get game_status_path(match.player_1_game.uuid)
      expect(response.parsed_body).to include("started" => false)

      bob.post accept_challenge_path, params: { user_name_input: "bob", match_key: match.match_key }

      get game_status_path(match.player_1_game.uuid)
      expect(response.parsed_body).to include("started" => true)
    end

    it "is not recorded as a page view" do
      expect { get game_status_path(match.player_1_game.uuid) }.not_to change(Ahoy::Event, :count)
    end
  end

  it "is not found for an unknown match" do
    get join_match_path(SecureRandom.uuid)
    expect(response).to have_http_status(:not_found)
  end

  describe "playing" do
    let(:blanks)   { match.starting_board.each_index.select { |i| match.starting_board[i].nil? } }
    let(:ann_game) { match.player_1_game }
    let(:bob_game) { match.reload.player_2_game }

    before do
      travel_to Time.utc(2026, 12, 20, 12, 0, 0)
      post create_challenge_path, params: { user_name_input: "ann", difficulty_level: "easy" }
      bob.post accept_challenge_path, params: { user_name_input: "bob", match_key: match.match_key }
    end

    after { travel_back }

    it "scores a correct move and lists the numbers still to place" do
      cell = blanks.first
      post check_input_path, params: { match_id: match.match_key, game_id: ann_game.uuid, selected_cell: cell, selected_value: match.solution[cell] }

      expect(response.parsed_body["is_correct"]).to be(true)
      expect(response.parsed_body["remaining_numbers"]).to eq(ann_game.reload.remaining_numbers)
      expect(ann_game.submissions.sole).to include("selected_cell" => cell.to_s, "is_correct" => true)
      expect(ann_game.current_board[cell]).to eq(match.solution[cell])
    end

    it "scores a wrong move without filling the cell" do
      cell  = blanks.first
      wrong = ((1..9).to_a - [match.solution[cell]]).first
      post check_input_path, params: { match_id: match.match_key, game_id: ann_game.uuid, selected_cell: cell, selected_value: wrong }

      expect(response.parsed_body).to include("is_correct" => false)
      expect(ann_game.reload.current_board[cell]).to be_nil
      expect(ann_game.accuracy).to eq(0)
    end

    it "keeps the player's right answers on the board when they reload, but not their opponent's" do
      right, wrong, opponents = blanks.first(3)
      post check_input_path, params: { match_id: match.match_key, game_id: ann_game.uuid, selected_cell: right, selected_value: match.solution[right] }
      post check_input_path, params: { match_id: match.match_key, game_id: ann_game.uuid, selected_cell: wrong, selected_value: match.solution[wrong] % 9 + 1 }
      bob.post check_input_path, params: { match_id: match.match_key, game_id: bob_game.uuid, selected_cell: opponents, selected_value: match.solution[opponents] }

      get game_path(ann_game.uuid)

      page = Nokogiri::HTML(response.body)
      expect(page.at_css(%(td[id="#{right}"]))["class"]).to include("correctSelection")
      expect(page.at_css(%(td[id="#{right}"])).text.strip).to eq(match.solution[right].to_s)
      expect(page.at_css(%(td[id="#{wrong}"])).text.strip).to be_empty
      expect(page.at_css(%(td[id="#{opponents}"])).text.strip).to be_empty
      expect(page.css("td.prefilledCell").size).to eq(81 - blanks.size)
    end

    describe "finishing the board" do
      before do
        travel 3.minutes + 25.seconds
        post check_input_path, params: { match_id: match.match_key, game_id: ann_game.uuid, selected_cell: blanks.first, selected_value: match.solution[blanks.first] % 9 + 1 }
        blanks[0...-1].each do |cell|
          bob.post check_input_path, params: { match_id: match.match_key, game_id: bob_game.uuid, selected_cell: cell, selected_value: match.solution[cell] }
        end
      end

      let(:last_move) do
        -> { bob.post check_input_path, params: { match_id: match.match_key, game_id: bob_game.uuid, selected_cell: blanks.last, selected_value: match.solution[blanks.last] } }
      end

      it "ends the match and shows both players the result" do
        expect(&last_move)
          .to have_broadcasted_to(ann_game.session_uuid).from_channel(Turbo::StreamsChannel)
          .with(a_string_including(%(target="gameContainer"), "Game Over!", "Player 2 (Bob)", "3 minutes 25 seconds",
                                   game_create_rematch_path(ann_game.uuid)))
          .and have_broadcasted_to(bob_game.session_uuid).from_channel(Turbo::StreamsChannel)
          .with(a_string_including("Game Over!", game_create_rematch_path(bob_game.uuid)))

        expect(bob.response.parsed_body).to eq("game_over" => true)
        expect(match.reload.ended_at).to eq(Time.current)
        expect(match.game_over_stats).to include(winner: "player_2", player_1_accuracy: 0.0, player_2_accuracy: 100.0,
                                                 player_1_squares_left: blanks.size, player_2_squares_left: 0)
      end

      it "shows the result to anyone opening a game page afterwards" do
        last_move.call
        get game_path(ann_game.uuid)

        page = Nokogiri::HTML(response.body)
        expect(page.at_css("#game_over_stats").text).to include("Player 1 (Ann)", "Player 2 (Bob)", "Winner!",
                                                                "Squares Left: #{blanks.size}")
        expect(page.css(".card").find { |card| card.text.include?("Winner!") }.text).to include("Bob")
      end

      it "lists the match among recent games on the home page" do
        last_move.call
        get root_path

        row = Nokogiri::HTML(response.body).css("tbody tr").sole
        expect(row.css("td").map { |td| td.text.strip }).to eq(["Ann", "Bob 🎉", "Easy", "3:25"])
      end

      it "refuses moves once the match is over" do
        last_move.call

        expect {
          post check_input_path, params: { match_id: match.match_key, game_id: ann_game.uuid, selected_cell: blanks.last, selected_value: match.solution[blanks.last] }
        }.to raise_error(StandardError, /after match has ended/)
        expect(ann_game.reload.submissions.size).to eq(1)
      end

      describe "rematch" do
        before { last_move.call }

        it "lets either player ask, and offers the other player a rematch" do
          expect {
            post game_create_rematch_path(ann_game.uuid), headers: { "Accept" => "text/vnd.turbo-stream.html" }
          }.to have_broadcasted_to(match.match_key).from_channel(Turbo::StreamsChannel)
            .with(a_string_including("rematch_request_container_#{bob_game.uuid}", game_accept_rematch_path(bob_game.uuid)))

          expect(response.media_type).to eq("text/vnd.turbo-stream.html")
          expect(response.body).to include("send_rematch_request_#{ann_game.uuid}", "Challenge sent!")
          expect(RematchRequest.sole).to have_attributes(match: match, challenger_game: ann_game, challengee_game: bob_game)
        end

        it "starts a new match at the same level when accepted, and sends both players to it" do
          post game_create_rematch_path(ann_game.uuid), headers: { "Accept" => "text/vnd.turbo-stream.html" }

          expect {
            bob.post game_accept_rematch_path(bob_game.uuid)
          }.to change(Match, :count).by(1)
            .and have_broadcasted_to(ann_game.session_uuid).from_channel(Turbo::StreamsChannel).with(a_string_including(%(target="play_again"), "redirect"))
            .and have_broadcasted_to(bob_game.session_uuid).from_channel(Turbo::StreamsChannel).with(a_string_including(%(target="play_again"), "redirect"))

          rematch = Match.order(:created_at).last
          expect(rematch).to have_attributes(player_1_name: "Ann", player_2_name: "Bob", difficulty_level: "easy", started_at: Time.current)
          expect(SudokuGenerator::BLANK_RANGES[:easy]).to cover(rematch.starting_board.count(nil))
          expect(rematch.player_1_game.session_uuid).to eq(ann_game.session_uuid)
          expect(rematch.player_2_game.session_uuid).to eq(bob_game.session_uuid)

          # Each player is sent to their own game in the new match.
          ann_redirect = ActionCable.server.pubsub.broadcasts(ann_game.session_uuid).last
          expect(ann_redirect).to include(game_url(rematch.player_1_game.uuid))

          get game_path(rematch.player_1_game.uuid)
          expect(response.body).to include("sudoku-board", rematch.match_key)
        end

        it "starts only one rematch if both players ask and both accept" do
          post game_create_rematch_path(ann_game.uuid), headers: { "Accept" => "text/vnd.turbo-stream.html" }
          bob.post game_create_rematch_path(bob_game.uuid), headers: { "Accept" => "text/vnd.turbo-stream.html" }
          bob.post game_accept_rematch_path(bob_game.uuid)

          expect { post game_accept_rematch_path(ann_game.uuid) }.not_to change(Match, :count)
          expect(response).to redirect_to(game_path(match.rematch.player_1_game.uuid))
        end

        # A phone that was in the background when these broadcasts went out
        # reloads the results page; it must show the rematch as it stands.
        describe "when the results page is reloaded" do
          it "shows the request to the player who was asked" do
            post game_create_rematch_path(ann_game.uuid), headers: { "Accept" => "text/vnd.turbo-stream.html" }

            bob.get game_path(bob_game.uuid)
            expect(bob.response.body).to include("Rematch Request", game_accept_rematch_path(bob_game.uuid))
          end

          it "tells the player who asked that their challenge was sent" do
            post game_create_rematch_path(ann_game.uuid), headers: { "Accept" => "text/vnd.turbo-stream.html" }

            get game_path(ann_game.uuid)
            expect(response.body).to include("Challenge sent!")
            expect(response.body).not_to include(%(value="Rematch"))
          end

          it "links to the rematch once it has started" do
            post game_create_rematch_path(ann_game.uuid), headers: { "Accept" => "text/vnd.turbo-stream.html" }
            bob.post game_accept_rematch_path(bob_game.uuid)

            get game_path(ann_game.uuid)
            page = Nokogiri::HTML(response.body)
            expect(page.css("a").find { |a| a.text == "Play your rematch" }["href"]).to eq(game_path(match.rematch.player_1_game.uuid))
            expect(response.body).not_to include("Rematch Request", %(value="Rematch"))
          end
        end
      end
    end

    describe "checking where the match stands" do
      let(:status) { ->(game) { get(game_status_path(game.uuid)) && response.parsed_body } }

      it "reports both players' squares left during the game" do
        bob.post check_input_path, params: { match_id: match.match_key, game_id: bob_game.uuid, selected_cell: blanks.first, selected_value: match.solution[blanks.first] }

        expect(status.(ann_game)).to include(
          "started" => true, "ended" => false, "rematch_requested" => false, "rematch_path" => nil,
          "squares_left" => { ann_game.uuid => blanks.size, bob_game.uuid => blanks.size - 1 },
        )
      end

      it "reports the end of the match, a rematch request, and the rematch once it starts" do
        blanks.each { |cell| bob_game.record_selection!(match.solution[cell], cell, true) }
        match.set_end_time!
        expect(status.(ann_game)).to include("ended" => true)

        bob.post game_create_rematch_path(bob_game.uuid), headers: { "Accept" => "text/vnd.turbo-stream.html" }
        expect(status.(ann_game)).to include("rematch_requested" => true, "rematch_path" => nil)
        expect(status.(bob_game)).to include("rematch_requested" => false)

        post game_accept_rematch_path(ann_game.uuid)
        expect(status.(ann_game)).to include("rematch_requested" => false, "rematch_path" => game_path(match.rematch.player_2_game.uuid))
        expect(status.(bob_game)).to include("rematch_path" => game_path(match.rematch.player_1_game.uuid))
      end
    end
  end
end
