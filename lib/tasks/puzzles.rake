namespace :puzzles do
  desc "Add rated puzzle templates for every level now, without Sidekiq (PER_LEVEL=25, TIME_LIMIT=1800 seconds)"
  task generate: :environment do
    made = GeneratePuzzleTemplatesJob.perform_now(
      per_level:  Integer(ENV.fetch("PER_LEVEL", 25)),
      time_limit: Integer(ENV.fetch("TIME_LIMIT", 1800))
    )
    puts "Made #{made.map { |level, count| "#{count} #{level}" }.join(', ')}"
    puts "Templates now: #{PuzzleTemplate.group(:difficulty_level).count.inspect}"
  end
end
