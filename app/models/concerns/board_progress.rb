# Board state shared by versus games (Game) and daily puzzle attempts
# (DailyAttempt). Including classes must provide #starting_board and a
# #submissions jsonb column, and may override #move_started_at so each move
# records how long after the start it was played (used for ghost replays).
module BoardProgress
  extend ActiveSupport::Concern

  # Records a selection the player has made.
  # @param [Integer] selected_value
  # @param [Integer] selected_cell
  # @param [Boolean] is_correct
  def record_selection!(selected_value, selected_cell, is_correct)
    now = Time.now
    self.submissions ||= []
    self.submissions << {
      selected_value: selected_value,
      selected_cell:  selected_cell,
      is_correct:     is_correct,
      timestamp:      now,
      elapsed_ms:     move_started_at && ((now - move_started_at) * 1000).round,
    }

    self.save!
  end

  # When the clock started for this player. nil means elapsed_ms is not stored.
  def move_started_at
    nil
  end

  # The current board with all the correct moves the player has played so far.
  # @return [Array]
  def current_board
    board = starting_board.dup
    correct_submissions.each do |submission|
      board[submission.fetch('selected_cell').to_i] = submission.fetch('selected_value').to_i
    end

    board
  end

  # Numbers that have not yet been placed in all nine of their cells.
  def remaining_numbers
    board = current_board
    (1..9).to_a.select { |number| board.count(number) < 9 }
  end

  def game_over?
    current_board.none?(nil)
  end

  # Percentage of moves that were correct (0 when no moves were made).
  def accuracy
    moves = submissions || []
    return 0 if moves.empty?

    (moves.count { |s| s['is_correct'] }.to_f / moves.count) * 100
  end

  def accuracy_grade
    return "(X)" if (submissions || []).empty?

    case accuracy
    when 95..100 then "A+ 🌟"
    when 90...95 then "A-"
    when 80...90 then "B"
    when 70...80 then "C"
    when 60...70 then "D"
    else              "F 😱"
    end
  end

  private

  def correct_submissions
    (submissions || []).select { |s| s.fetch('is_correct') }
  end
end
