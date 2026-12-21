module DailySpecHelpers
  # Stubs the puzzle generator so DailyPuzzle.generate! is instant and known.
  def stub_puzzle_generator(blank_cells: [0, 1, 40, 80])
    allow(SudokuBuilder).to receive(:create).and_return(SudokuBoards::SOLUTION.each_slice(9).to_a)
    allow(ApplicationHelper).to receive(:poke).and_return(SudokuBoards.starting_board(blank_cells))
  end
end

RSpec.configure { |config| config.include DailySpecHelpers }
