require "rails_helper"

# Guards the fixed board the other specs rely on.
RSpec.describe SudokuBoards do
  it "is a valid solved sudoku" do
    rows  = SudokuBoards::SOLUTION.each_slice(9).to_a
    cols  = rows.transpose
    boxes = (0..8).map { |b| (0..8).map { |i| rows[(b / 3) * 3 + i / 3][(b % 3) * 3 + i % 3] } }

    (rows + cols + boxes).each { |group| expect(group.sort).to eq((1..9).to_a) }
  end
end
