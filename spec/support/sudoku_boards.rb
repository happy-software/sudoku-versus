# A fixed, valid solved board so specs never wait on the puzzle generator.
module SudokuBoards
  SOLUTION = %w[
    534678912 672195348 198342567
    859761423 426853791 713924856
    961537284 287419635 345286179
  ].join.chars.map(&:to_i).freeze

  # The solution with the given cells blanked out.
  def self.starting_board(blank_cells)
    SOLUTION.each_with_index.map { |value, index| blank_cells.include?(index) ? nil : value }
  end
end
