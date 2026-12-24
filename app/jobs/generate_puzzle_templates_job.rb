# Adds rated puzzle templates for every level. Runs weekly (config/schedule.yml).
# Hard and very hard puzzles take many attempts, so the job works through the
# levels in turn, one attempt each, and stops when every level has its quota
# or the time limit passes.
class GeneratePuzzleTemplatesJob < ApplicationJob
  queue_as :default

  def perform(per_level: 25, time_limit: 30.minutes.to_i)
    deadline = monotonic_now + time_limit
    made     = PuzzleTemplate::DIFFICULTIES.index_with(0)

    while monotonic_now < deadline
      pending = made.select { |_, count| count < per_level }.keys
      break if pending.empty?

      pending.each do |difficulty|
        made[difficulty] += 1 if PuzzleTemplate.generate(difficulty).persisted?
      end
    end

    Rails.logger.info("[GeneratePuzzleTemplatesJob] made #{made.inspect}")
    made
  end

  private

  def monotonic_now
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end
