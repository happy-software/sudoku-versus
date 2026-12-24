module DailySpecHelpers
  # Stubs puzzle generation so new puzzles are instant and known.
  def stub_puzzle_generator(blank_cells: [0, 1, 40, 80])
    allow(PuzzleTemplate).to receive(:puzzle_for)
      .and_return(starting_board: SudokuBoards.starting_board(blank_cells), solution: SudokuBoards::SOLUTION)
  end
end

RSpec.configure { |config| config.include DailySpecHelpers }
