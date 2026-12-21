FactoryBot.define do
  factory :daily_puzzle do
    transient do
      blank_cells { [0, 1, 40, 80] }
    end

    puzzle_date      { DailyPuzzle.today }
    difficulty_level { "medium" }
    solution         { SudokuBoards::SOLUTION }
    starting_board   { SudokuBoards.starting_board(blank_cells) }
  end
end
