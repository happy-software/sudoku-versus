require "rails_helper"

RSpec.describe PuzzleTemplate do
  before { srand(2026) }

  describe ".generate" do
    it "saves a puzzle that is on target for its level" do
      template  = described_class.generate(:medium, attempts: 60)
      generator = SudokuGenerator.new(template.solution)

      expect(template).to be_persisted
      expect(template).to have_attributes(difficulty_level: "medium", score: generator.rate(template.starting_board))
      expect(generator.on_target?(template.starting_board, :medium)).to be(true)
    end
  end

  describe ".puzzle_for" do
    it "serves a shuffled copy of a template for the level" do
      template = described_class.generate(:hard, attempts: 60)
      described_class.generate(:easy, attempts: 60)

      puzzle    = described_class.puzzle_for("hard")
      generator = SudokuGenerator.new(puzzle[:solution])

      expect(puzzle[:starting_board]).not_to eq(template.starting_board)
      expect(puzzle[:starting_board].count(nil)).to eq(template.starting_board.count(nil))
      expect(generator.rate(puzzle[:starting_board])).to eq(template.score)
      expect(described_class.count).to eq(2)
    end

    it "generates and keeps a template when the level has none yet" do
      puzzle = described_class.puzzle_for(:easy)

      expect(SudokuGenerator.new(puzzle[:solution]).on_target?(puzzle[:starting_board], :easy)).to be(true)
      expect(described_class.for_level(:easy).count).to eq(1)
    end
  end

  it "only accepts known levels" do
    expect(described_class.new(difficulty_level: "impossible")).not_to be_valid
  end
end
