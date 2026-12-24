require "rails_helper"

RSpec.describe SudokuGenerator do
  let(:solution)  { SudokuBoards::SOLUTION }
  let(:generator) { described_class.new(solution) }

  # Independent of the generator's own solver: plain backtracking that picks the
  # emptiest-choice cell first and stops counting at 2.
  let(:count_solutions) do
    peers = (0..80).map do |i|
      row, col = i.divmod(9)
      box      = (row / 3) * 3 + col / 3
      (0..80).select { |j| j != i && (j / 9 == row || j % 9 == col || (j / 27) * 3 + (j % 9) / 3 == box) }
    end

    counter = lambda do |board|
      open = board.each_index.select { |i| board[i].nil? }
      return 1 if open.empty?

      options = open.to_h { |i| [i, (1..9).to_a - peers[i].map { |j| board[j] }] }
      cell, digits = options.min_by { |_, d| d.size }
      digits.sum do |digit|
        board[cell] = digit
        found = counter.call(board)
        board[cell] = nil
        found
      end.clamp(0, 2)
    end
    ->(puzzle) { counter.call(puzzle.dup) }
  end

  # One puzzle per level, checked against every rule, because generating is
  # the slow part. Hard and very hard puzzles usually take several attempts. A
  # fixed seed makes the run repeatable; the generous attempt count keeps it
  # passing when the generator changes.
  described_class::DIFFICULTIES.each do |difficulty|
    it "makes a #{difficulty} puzzle with one solution that needs the level's techniques" do
      srand(2026)
      puzzle = generator.generate(difficulty, attempts: 60)

      aggregate_failures do
        expect(puzzle.size).to eq(81)
        puzzle.each_with_index { |value, i| expect(value).to eq(solution[i]).or be_nil }
        expect(count_solutions.call(puzzle)).to eq(1)
        expect(described_class::DIFFICULTY_RANGES.fetch(difficulty)).to cover(generator.rate(puzzle))
        expect(described_class::BLANK_RANGES.fetch(difficulty)).to cover(puzzle.count(nil))
        expect(generator.on_target?(puzzle, difficulty)).to be(true)
      end
    end
  end

  it "does not change the board it was given" do
    board = solution.dup
    described_class.new(board).generate(:medium)
    expect(board).to eq(solution)
  end

  it "accepts digits given as strings" do
    puzzle = described_class.new(solution.map(&:to_s)).generate(:easy)
    expect(puzzle.compact).to all(be_an(Integer))
  end

  describe "#rate" do
    it "rates a puzzle with one blank as a naked single" do
      expect(generator.rate(SudokuBoards.starting_board([40]))).to eq(1)
    end

    # Arto Inkala's 2012 puzzle needs chains far beyond the known techniques.
    it "gives no rating to a puzzle that would need guessing" do
      puzzle = "8..........36......7..9.2...5...7.......457.....1...3...1....68..85...1..9....4.."
               .chars.map { |c| c == "." ? nil : c.to_i }
      expect(generator.rate(puzzle)).to be_nil
    end
  end

  describe "invalid input" do
    it "needs 81 cells" do
      expect { described_class.new(solution.first(80)) }.to raise_error(ArgumentError, /81 elements/)
    end

    it "needs a solved board" do
      expect { described_class.new(SudokuBoards.starting_board([0])) }.to raise_error(ArgumentError, /fully solved/)
    end

    it "rejects unknown levels" do
      expect { generator.generate(:impossible) }.to raise_error(ArgumentError, /Unknown difficulty/)
      expect { generator.generate("easy") }.to raise_error(ArgumentError, /Unknown difficulty/)
    end
  end
end
