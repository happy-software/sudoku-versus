require "rails_helper"

RSpec.describe GeneratePuzzleTemplatesJob do
  it "adds on-target templates for every level" do
    srand(2026)
    made = described_class.perform_now(per_level: 1, time_limit: 300)

    expect(made).to eq(easy: 1, medium: 1, hard: 1, very_hard: 1)
    PuzzleTemplate.find_each do |template|
      generator = SudokuGenerator.new(template.solution)
      expect(generator.on_target?(template.starting_board, template.difficulty_level.to_sym)).to be(true)
    end
  end

  it "stops at the time limit" do
    expect(described_class.perform_now(per_level: 1, time_limit: 0)).to eq(easy: 0, medium: 0, hard: 0, very_hard: 0)
    expect(PuzzleTemplate.count).to eq(0)
  end
end
