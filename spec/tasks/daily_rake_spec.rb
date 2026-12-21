require "rails_helper"
require "rake"

RSpec.describe "daily:generate" do
  before(:all) { Rails.application.load_tasks if Rake::Task.tasks.empty? }
  before { stub_puzzle_generator }

  let(:task) { Rake::Task["daily:generate"] }

  def run_task
    task.reenable
    expect { task.invoke }.to output.to_stdout
  end

  it "creates today's and tomorrow's puzzles for every level, once" do
    travel_to Time.utc(2026, 12, 20, 15, 0) do
      run_task
      expect(DailyPuzzle.count).to eq(8)
      expect(DailyPuzzle.distinct.pluck(:puzzle_date)).to contain_exactly(Date.new(2026, 12, 20), Date.new(2026, 12, 21))

      task.reenable
      expect { task.invoke }.not_to change(DailyPuzzle, :count)
    end
  end
end
