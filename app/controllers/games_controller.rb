class GamesController < ApplicationController
  # The waiting, game and results screens poll #status; those polls are not
  # page views and would swamp the analytics, so they are not tracked.
  skip_before_action :track_event, only: :status

  def show
    @game  = Game.find_by_uuid!(params[:id])
    @match = @game.match


    if @match.match_ended?
      # Show the rematch as it stands, so a reload doesn't offer a fresh
      # "Rematch" button over a request that has already been made.
      requests = @match.rematch_requests.where(accepted_at: nil)
      render 'games/stats', locals: {
        final_stats:       @match.game_over_stats,
        game_uuid:         @game.uuid,
        rematch_game_uuid: @match.rematch&.game_for_session(@game.session_uuid)&.uuid,
        rematch_requested: requests.exists?(challengee_game: @game),
        rematch_sent:      requests.exists?(challenger_game: @game),
      }
    end

    unless @match.match_started?
      if @game.player_1? && @game.session_uuid == session[:session_uuid]
        @user_name        = @game.player_name
        @difficulty_level = @match.difficulty_level
        @challenge_url    = join_match_url(match_key: @match.match_key)
        render 'home/waiting_for_challenger'
      end
    end

    # Restore the moves already played, so a reload keeps the player's progress.
    @board     = @game.current_board
    @match_key = @match.match_key
    @game_uuid = @game.uuid
  end

  # Reports where the match stands, for pages that may have missed a live
  # update. Phones drop the WebSocket while the browser is in the background,
  # and a Turbo Stream broadcast sent during that gap is lost. So the waiting,
  # game and results screens check here when they come back into view (see
  # match_sync_controller.js) and catch up.
  def status
    game    = Game.find_by_uuid!(params[:game_id])
    match   = game.match
    rematch_game = match.rematch&.game_for_session(game.session_uuid)

    render json: {
      started:           match.match_started?,
      ended:             match.match_ended?,
      squares_left:      match.games.to_h { |g| [g.uuid, g.current_board.count(nil)] },
      rematch_requested: match.rematch.nil? && match.rematch_requests.where(challengee_game: game, accepted_at: nil).exists?,
      rematch_path:      rematch_game && game_path(rematch_game.uuid),
    }
  end

  def check_input
    raise NotImplementedError.new("TODO: Move check_input to GamesController#check_input from GameController#check_input")
  end

  def create_rematch
    game                            = Game.find_by_uuid!(params[:game_id])
    original_match                  = game.match
    rematch_request                 = RematchRequest.new
    rematch_request.challenger_game = game
    rematch_request.match           = original_match
    rematch_request.challengee_game = game.player_1? ? original_match.player_2_game : original_match.player_1_game
    rematch_request.save!

    @challenger_game_uuid = rematch_request.challenger_game.uuid
    @challengee_game_uuid = rematch_request.challengee_game.uuid

    Turbo::StreamsChannel.broadcast_replace_to(
      original_match.match_key,
      target: "rematch_request_container_#{@challengee_game_uuid}",
      partial: "game/rematch_request",
      locals: { challengee_game_uuid: @challengee_game_uuid}
    )

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.update("send_rematch_request_#{@challenger_game_uuid}",
                              partial: "game/rematch_challenge_sent"),
        ]
      end
    end
  end

  def accept_rematch
    game              = Game.find_by_uuid!(params[:game_id])
    original_match    = game.match
    accepting_player  = game.player_name
    requesting_player = game.player_1? ? original_match.player_2_game.player_name : original_match.player_1_game.player_name

    accepting_player_session  = game.session_uuid
    requesting_player_session = game.player_1? ? original_match.player_2_game.session_uuid : original_match.player_1_game.session_uuid

    # If both players ask and both accept, the second accept must not start a
    # second rematch: send that player to the one already made.
    if (existing_game = original_match.rematch&.game_for_session(game.session_uuid))
      redirect_to(game_path(existing_game.uuid)) && return
    end

    original_match.rematch_requests.where(challengee_game: game, accepted_at: nil).find_each(&:accept!)

    puzzle    = PuzzleTemplate.puzzle_for(original_match.difficulty_level)
    match_key = SecureRandom.uuid

    match = Match.create!(previous_match:   original_match,
                  starting_board:   puzzle[:starting_board],
                  solution:         puzzle[:solution],
                  match_key:        match_key,
                  player_1_name:    requesting_player,
                  player_2_name:    accepting_player,
                  difficulty_level: original_match.difficulty_level,
                  )
    match.set_start_time!

    player_1_game = match.games.create!(player_number: :player_1,
                                        player_name:   requesting_player,
                                        uuid:          SecureRandom.uuid,
                                        session_uuid:  requesting_player_session)

    player_2_game = match.games.create!(player_number: :player_2,
                                        player_name:   accepting_player,
                                        uuid:          SecureRandom.uuid,
                                        session_uuid:  accepting_player_session)
    requesting_player_redirect_message = render_to_string("games/_rematch_accepted",
                                                          layout: false,
                                                          local_assigns: {redirect_url: game_url(player_1_game.uuid)},
                                                          locals: {redirect_url: game_url(player_1_game.uuid)},
                                                          )
    accepting_player_redirect_message = render_to_string("games/_rematch_accepted",
                                                          layout: false,
                                                          local_assigns: {redirect_url: game_url(player_2_game.uuid)},
                                                         locals: {redirect_url: game_url(player_2_game.uuid)},
                                                         )
    Turbo::StreamsChannel.broadcast_replace_to(requesting_player_session,
                                               target: 'play_again',
                                               html: requesting_player_redirect_message)
    Turbo::StreamsChannel.broadcast_replace_to(accepting_player_session,
                                               target: 'play_again',
                                               html: accepting_player_redirect_message)
  end

  def reject_rematch
    # TODO: Send a message back to the challenger that the request was declined.
  end

  private

end
