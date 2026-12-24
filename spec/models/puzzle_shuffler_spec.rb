require "rails_helper"

RSpec.describe PuzzleShuffler do
  let(:solution)  { SudokuBoards::SOLUTION }
  let(:generator) { SudokuGenerator.new(solution) }

  it "makes a different-looking puzzle with the same difficulty and a matching solution" do
    srand(2026)
    puzzle   = generator.generate(:hard, attempts: 60)
    shuffled = described_class.shuffle(puzzle, solution, random: Random.new(1))
    new_puzzle, new_solution = shuffled.values_at(:starting_board, :solution)

    aggregate_failures do
      expect(SudokuGenerator::HOUSES.map { |house| new_solution.values_at(*house).sort }).to all(eq((1..9).to_a))
      new_puzzle.each_with_index { |value, i| expect(value).to eq(new_solution[i]).or be_nil }
      expect(new_puzzle.count(nil)).to eq(puzzle.count(nil))
      expect(SudokuGenerator.new(new_solution).rate(new_puzzle)).to eq(generator.rate(puzzle))
      expect(new_puzzle).not_to eq(puzzle)
      expect(new_solution).not_to eq(solution)
    end
  end
end
