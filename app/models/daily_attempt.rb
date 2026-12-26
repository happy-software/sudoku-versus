# One browser session's play of a daily puzzle. Each move is stored with
# elapsed_ms (time since started_at) so it can be replayed as a ghost later.
class DailyAttempt < ApplicationRecord
  include BoardProgress
  include TrackedSession

  NAME_MAX_LENGTH = 20

  belongs_to :daily_puzzle

  delegate :starting_board, :solution, :difficulty_level, to: :daily_puzzle

  validates :player_name, length: { maximum: NAME_MAX_LENGTH }, allow_nil: true

  def move_started_at
    started_at
  end

  def finished?
    finished_at.present?
  end

  def finish!(time = Time.current)
    update!(finished_at: time, elapsed_seconds: (time - started_at).round)
  end

  def display_name
    player_name.presence || "Anonymous"
  end

  # Wrong moves in each 3x3 box, in reading order (9 numbers). Used for the
  # share card, which shows how clean each box was without giving digits away.
  def box_mistakes
    counts = Array.new(9, 0)
    (submissions || []).reject { |s| s['is_correct'] }.each do |submission|
      cell = submission.fetch('selected_cell').to_i
      box  = (cell / 27) * 3 + (cell % 9) / 3
      counts[box] += 1
    end
    counts
  end
end
