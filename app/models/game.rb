class Game < ApplicationRecord
  include BoardProgress

  belongs_to :match

  delegate :starting_board, to: :match

  # The most recent Ahoy visit associated with this game's session, used by the
  # admin dashboard to surface where a player connected from. Returns nil if the
  # session was never tracked (e.g. very old games).
  def visit
    return nil if session_uuid.blank?

    visit_id = Ahoy::Event.for_session(session_uuid).order(time: :desc).limit(1).pick(:visit_id)
    Ahoy::Visit.find_by(id: visit_id)
  end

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
