# Turns a puzzle into an equivalent one that looks different. It relabels the
# digits, reorders the bands and the rows within each band, does the same for
# columns, and may flip the grid across its diagonal. None of this changes
# which techniques the puzzle needs or how many solutions it has.
# 9! digit labels x 6^8 row and column orders x 2 flips is about 1.2 trillion
# versions of each puzzle.
module PuzzleShuffler
  # Returns { starting_board:, solution: } as flat 81-cell arrays.
  def self.shuffle(starting_board, solution, random: Random.new)
    digits    = (1..9).to_a.shuffle(random: random).unshift(nil) # digits[old] is the new digit
    rows      = line_order(random)
    columns   = line_order(random)
    transpose = random.rand(2).zero?

    # source[i] is the cell of the original board that cell i comes from.
    source = (0..80).map do |i|
      row, column = i.divmod(9)
      row, column = column, row if transpose
      rows[row] * 9 + columns[column]
    end

    relabel = ->(board) { source.map { |s| board[s] && digits[board[s].to_i] } }
    { starting_board: relabel.call(starting_board), solution: relabel.call(solution) }
  end

  # Bands in random order, and the three lines within each band in random order.
  def self.line_order(random)
    [0, 1, 2].shuffle(random: random).flat_map do |band|
      [0, 1, 2].shuffle(random: random).map { |line| band * 3 + line }
    end
  end
  private_class_method :line_order
end
