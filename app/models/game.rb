class Game < ApplicationRecord
  include BoardProgress
  include TrackedSession

  belongs_to :match

  delegate :starting_board, to: :match

  def player_1?
    self.player_number.to_sym == :player_1
  end

  def player_2?
    self.player_number.to_sym == :player_2
  end

  def move_started_at
    match.started_at
  end

  def stats
    self.submissions ||= []
    return empty_stats if self.submissions.empty?

    {
      played_move_count: self.submissions.count,
      accuracy:          accuracy,
      accuracy_grade:    accuracy_grade,
      player_number:     self.player_number,
      player_name:       self.player_name,
      completed_board:   self.game_over?,
      squares_left:      self.current_board.count(nil),
    }
  end

  private
  def empty_stats
    {
      played_move_count: 0,
      accuracy:          0,
      accuracy_grade:    "(X)",
      player_name:       self.player_name,
      player_number:     self.player_number,
      completed_board:   false,
      squares_left:      self.current_board.count(nil),
    }
  end
end
