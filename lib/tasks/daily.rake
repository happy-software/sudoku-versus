# TODO: Move this schedule to Sidekiq once the app uses it.
#   This task runs hourly through Dokku cron, set up in app.json under "cron"
#   (app.json is JSON, so the note lives here). To move it:
#   1. Put the body of this task in a job, e.g. GenerateDailyPuzzlesJob.
#   2. Schedule that job hourly with sidekiq-cron or Sidekiq Enterprise's
#      periodic jobs, with a Sidekiq concurrency low enough for the shared Pi.
#   3. Remove the "cron" entry from app.json so the puzzles aren't generated twice.
#      Keep this rake task as a manual fallback that runs the job inline.
namespace :daily do
  desc "Generate today's and tomorrow's daily puzzles for every difficulty (skips existing ones)"
  task generate: :environment do
    today = DailyPuzzle.today
    [today, today.tomorrow].each do |date|
      DailyPuzzle::DIFFICULTIES.each do |difficulty|
        next if DailyPuzzle.exists?(puzzle_date: date, difficulty_level: difficulty.to_s)

        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        DailyPuzzle.generate!(date, difficulty)
        took = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
        puts "Generated #{difficulty} puzzle for #{date} in #{took.round(2)}s"
      end
    end
  end
end
