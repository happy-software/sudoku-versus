require "rails_helper"
require "rake"

RSpec.describe "puzzles:generate" do
  before(:all) { Rails.application.load_tasks if Rake::Task.tasks.empty? }

  around do |example|
    ENV["PER_LEVEL"] = "1"
    example.run
  ensure
    ENV.delete("PER_LEVEL")
  end

  it "runs the template job now and reports what it made" do
    srand(2026)
    task = Rake::Task["puzzles:generate"]
    task.reenable

    expect { task.invoke }.to output(/Made 1 easy, 1 medium, 1 hard, 1 very_hard/).to_stdout
    expect(PuzzleTemplate.count).to eq(4)
  end
end
