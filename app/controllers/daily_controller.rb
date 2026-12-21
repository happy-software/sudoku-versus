class DailyController < ApplicationController
  before_action :load_puzzle, only: [:show, :start]

  def index
    @date      = DailyPuzzle.today
    @puzzles   = DailyPuzzle::DIFFICULTIES.map { |difficulty| DailyPuzzle.for!(@date, difficulty) }
    @finished  = DailyPuzzle.finished_attempts_for(session[:session_uuid], date: @date)
    @reset_at  = DailyPuzzle.next_reset_at
  end

  # Intro (not started), board (in progress) or result (finished). A ?date=
  # param shows an earlier day's attempt, so a game started before midnight
  # can still be finished and its result seen.
  def show
    @attempt = @puzzle.daily_attempts.find_by(session_uuid: session[:session_uuid])

    if @attempt.nil?
      render :intro
    elsif @attempt.finished?
      load_result
      render :result
    else
      @board = @attempt.current_board
      render :board
    end
  end

  def start
    redirect_to(daily_puzzle_path(@puzzle.difficulty_level)) && return unless @puzzle.today?

    @puzzle.daily_attempts.create_or_find_by!(session_uuid: session[:session_uuid]) do |attempt|
      attempt.uuid       = SecureRandom.uuid
      attempt.started_at = Time.current
    end
    redirect_to daily_puzzle_path(@puzzle.difficulty_level)
  end

  def check_input
    attempt = DailyAttempt.find_by!(uuid: params[:game_id], session_uuid: session[:session_uuid])
    return render(json: { error: "finished" }, status: :unprocessable_entity) if attempt.finished?

    selected_cell  = params[:selected_cell].to_i
    selected_value = params[:selected_value].to_i
    return head(:unprocessable_entity) unless (0..80).cover?(selected_cell) && (1..9).cover?(selected_value)

    is_correct = attempt.solution.fetch(selected_cell).to_i == selected_value
    attempt.record_selection!(selected_value, selected_cell, is_correct)

    if attempt.game_over?
      attempt.finish!
      render json: { game_over: true, redirect_url: attempt_path(attempt) }
    else
      render json: { is_correct: is_correct, remaining_numbers: attempt.remaining_numbers }
    end
  end

  def update_name
    attempt = DailyAttempt.find_by!(uuid: params[:uuid], session_uuid: session[:session_uuid])
    name    = params[:player_name].to_s.squish.first(DailyAttempt::NAME_MAX_LENGTH)

    attempt.update!(player_name: name.presence)
    session[:user_name] = name if name.present?
    redirect_to attempt_path(attempt)
  end

  private

  def load_puzzle
    date = params[:date].present? ? Date.parse(params[:date]) : DailyPuzzle.today
    date = DailyPuzzle.today if date > DailyPuzzle.today
    @puzzle = if date == DailyPuzzle.today
                DailyPuzzle.for!(date, params[:difficulty])
              else
                DailyPuzzle.find_by!(puzzle_date: date, difficulty_level: params[:difficulty])
              end
  rescue Date::Error
    redirect_to daily_path
  end

  def load_result
    @rank           = @puzzle.rank_for(@attempt)
    @finisher_count = @puzzle.finisher_count
    @leaderboard    = @puzzle.leaderboard
    @finished       = DailyPuzzle.finished_attempts_for(session[:session_uuid])
    @user_name      = @attempt.player_name.presence || session[:user_name]
  end

  def attempt_path(attempt)
    puzzle = attempt.daily_puzzle
    puzzle.today? ? daily_puzzle_path(puzzle.difficulty_level) : daily_puzzle_path(puzzle.difficulty_level, date: puzzle.puzzle_date.iso8601)
  end
end
