class Match < ApplicationRecord
  has_many :games
  has_many :rematch_requests
  # A rematch points back to the match it followed.
  belongs_to :previous_match, class_name: "Match", optional: true
  has_one :rematch, class_name: "Match", foreign_key: :previous_match_id

  scope :recently_ended, -> { where.not(ended_at: nil).where.not(player_1_name: nil).where.not(player_2_name: nil).order(ended_at: :desc) }

  def match_started?
    self.started_at?
  end

  def match_ended?
    self.ended_at?
  end

  def game_for_session(session_uuid)
    games.find_by_session_uuid(session_uuid)
  end

  def set_start_time!(time=DateTime.now)
    self.started_at = time
    self.save!
  end

  def set_end_time!(time=DateTime.now)
    self.ended_at = time
    self.save!
  end

  def player_1_game
    games.where(player_number: :player_1, player_name: player_1_name).last
  end

  def player_1_session
    player_1_game.session_uuid
  end

  def player_2_game
    games.where(player_number: :player_2, player_name: player_2_name).last
  end

  def player_2_session
    player_2_game.session_uuid
  end

  def game_over_stats
    player_1_stats = player_1_game.stats
    player_2_stats = player_2_game.stats

    winner = [player_1_stats, player_2_stats].find { |stats| stats.fetch(:completed_board) }&.fetch(:player_number) || "N/A"

    {
      winner:                winner,
      player_1_name:         player_1_stats.fetch(:player_name),
      player_2_name:         player_2_stats.fetch(:player_name),
      player_1_accuracy:     player_1_stats.fetch(:accuracy).round(2),
      player_1_grade:        player_1_stats.fetch(:accuracy_grade),
      player_2_accuracy:     player_2_stats.fetch(:accuracy).round(2),
      player_2_grade:        player_2_stats.fetch(:accuracy_grade),
      player_1_squares_left: player_1_stats.fetch(:squares_left),
      player_2_squares_left: player_2_stats.fetch(:squares_left),
      total_seconds:         total_seconds,
      total_time:            humanize(total_seconds),
    }
  end

  private

  def total_seconds
    (ended_at - started_at).to_i
  end

  # Copied from StackOverflow post: https://stackoverflow.com/a/4136485
  def humanize(secs)
    [[60, :seconds], [60, :minutes], [24, :hours], [Float::INFINITY, :days]].map{ |count, name|
      if secs > 0
        secs, n = secs.divmod(count)

        "#{n.to_i} #{name}" unless n.to_i==0
      end
    }.compact.reverse.join(' ')
  end
end
