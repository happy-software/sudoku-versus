# sudoku_generator.rb
#
# Given a solved board (flat 81-element array) and a target difficulty symbol,
# returns a new 81-element array with cells replaced by nil to match that difficulty.
#
# Usage:
#   generator = SudokuGenerator.new(solved_board)
#   puzzle    = generator.generate(:hard)
#
# A level is defined by the hardest technique a person needs to solve the
# puzzle (see TECHNIQUE_WEIGHTS and DIFFICULTY_RANGES):
#   :easy      — singles only, with at least one hidden single
#   :medium    — locked candidates, naked or hidden pairs
#   :hard      — naked or hidden triples, X-wing, XY-wing
#   :very_hard — swordfish, XYZ-wing, turbot fish (skyscraper, two-string kite),
#                quads, jellyfish
# No level needs guessing: a puzzle these techniques cannot finish is rejected.
#
# Random removal rarely lands in the middle levels, so `generate` can take a few
# attempts. Callers that need a puzzle quickly should use PuzzleTemplate, which
# serves puzzles made ahead of time.

class SudokuGenerator
  DIFFICULTIES = %i[easy medium hard very_hard].freeze

  # Ordered from easiest to hardest; the solver tries them in this order.
  # A puzzle's score is the weight of the hardest technique it needs (not the
  # sum), so a puzzle that needs an X-wing once outranks one that needs a
  # thousand hidden singles.
  TECHNIQUE_WEIGHTS = {
    naked_single:      1,
    hidden_single:     2,
    locked_candidates: 3,
    naked_pair:        4,
    hidden_pair:       5,
    naked_triple:      6,
    hidden_triple:     7,
    x_wing:            8,
    xy_wing:           9,
    swordfish:         10,
    xyz_wing:          11,
    turbot_fish:       12,
    naked_quad:        13,
    hidden_quad:       14,
    jellyfish:         15
  }.freeze

  DIFFICULTY_RANGES = {
    easy:      (2..2),
    medium:    (3..5),
    hard:      (6..9),
    very_hard: (10..15)
  }.freeze

  # Empty cells per level. Easy gets clues added back until it lands in its
  # range; the other levels keep as many empty cells as digging leaves.
  BLANK_RANGES = {
    easy:      (36..45),
    medium:    (46..),
    hard:      (50..),
    very_hard: (52..)
  }.freeze

  ROWS    = (0..8).map { |r| (0..8).map { |c| r * 9 + c } }.freeze
  COLUMNS = (0..8).map { |c| (0..8).map { |r| r * 9 + c } }.freeze
  BOXES   = (0..8).map do |b|
    top  = (b / 3) * 3
    left = (b % 3) * 3
    (top..top + 2).flat_map { |r| (left..left + 2).map { |c| r * 9 + c } }
  end.freeze
  HOUSES = (ROWS + COLUMNS + BOXES).freeze
  PEERS  = (0..80).map { |i| HOUSES.select { |h| h.include?(i) }.flatten.uniq - [i] }.freeze

  def initialize(solved_board)
    raise ArgumentError, "Board must have 81 elements" unless solved_board.size == 81
    raise ArgumentError, "Board must be fully solved (no nils)" if solved_board.any?(&:nil?)

    @solved_board = solved_board.map(&:to_i)
  end

  # Returns an 81-element array with nils for blank cells. Each attempt digs a
  # fresh puzzle; the first one on target is returned. If none is, the last
  # attempt is returned: it has one solution and is no harder than the level,
  # but may be easier. Check with on_target? when that matters.
  def generate(difficulty, attempts: 1)
    raise ArgumentError, "Unknown difficulty: #{difficulty}" unless DIFFICULTIES.include?(difficulty)

    puzzle = nil
    attempts.times do
      puzzle = add_clues(dig(DIFFICULTY_RANGES[difficulty].max), difficulty)
      return puzzle if on_target?(puzzle, difficulty)
    end
    puzzle
  end

  # True when the puzzle needs the level's techniques and has the level's
  # number of empty cells. Assumes the puzzle has exactly one solution, which
  # every puzzle from `generate` does.
  def on_target?(puzzle, difficulty)
    score = rate(puzzle)
    score && DIFFICULTY_RANGES[difficulty].cover?(score) && BLANK_RANGES[difficulty].cover?(puzzle.count(nil))
  end

  # Returns the weight of the hardest technique needed, or nil when the known
  # techniques cannot finish the puzzle (it would need guessing).
  def rate(puzzle)
    solve_with_techniques(puzzle.dup)
  end

  private

  # Empty cells in random order, keeping each removal that leaves one solution
  # and a score no higher than max_score.
  def dig(max_score)
    puzzle = @solved_board.dup
    (0..80).to_a.shuffle.each do |idx|
      puzzle[idx] = nil
      score = unique_solution?(puzzle) && rate(puzzle)
      puzzle[idx] = @solved_board[idx] unless score && score <= max_score
    end
    puzzle
  end

  # Puts clues back until the level's blank range is reached, skipping any clue
  # that would take the score out of the level. Adding clues keeps the solution
  # unique and never makes the puzzle harder.
  def add_clues(puzzle, difficulty)
    blanks = BLANK_RANGES[difficulty]
    return puzzle unless blanks.end && puzzle.count(nil) > blanks.end

    target = rand(blanks)
    puzzle.each_index.select { |i| puzzle[i].nil? }.shuffle.each do |idx|
      break if puzzle.count(nil) <= target

      puzzle[idx] = @solved_board[idx]
      puzzle[idx] = nil unless DIFFICULTY_RANGES[difficulty].cover?(rate(puzzle))
    end
    puzzle
  end

  # ---------------------------------------------------------------------------
  # Solving engine
  # ---------------------------------------------------------------------------

  def solve_with_techniques(board)
    candidates = build_candidates(board)
    max_weight = 0

    until board.none?(&:nil?)
      # Use the easiest technique that makes progress, then start again from
      # the easiest.
      technique = TECHNIQUE_WEIGHTS.keys.find { |name| send(:"apply_#{name}", board, candidates) }
      return nil unless technique

      max_weight = [max_weight, TECHNIQUE_WEIGHTS[technique]].max
    end

    max_weight
  end

  def build_candidates(board)
    candidates = Array.new(81) { (1..9).to_a }

    board.each_with_index do |val, idx|
      next unless val

      candidates[idx] = []
      PEERS[idx].each { |p| candidates[p].delete(val) }
    end

    candidates
  end

  # ---------------------------------------------------------------------------
  # Singles
  # ---------------------------------------------------------------------------

  # A cell with exactly one candidate.
  def apply_naked_single(board, candidates)
    changed = false

    board.each_index do |idx|
      next if board[idx] || candidates[idx].size != 1

      place(board, candidates, idx, candidates[idx].first)
      changed = true
    end

    changed
  end

  # A digit that fits in only one cell of a house.
  def apply_hidden_single(board, candidates)
    changed = false

    HOUSES.each do |house|
      (1..9).each do |digit|
        positions = house.select { |idx| candidates[idx].include?(digit) }
        next unless positions.size == 1

        place(board, candidates, positions.first, digit)
        changed = true
      end
    end

    changed
  end

  # ---------------------------------------------------------------------------
  # Locked candidates
  # Pointing: a digit's candidates in a box all lie on one row or column, so
  # the digit leaves the rest of that line. Claiming: a digit's candidates in a
  # line all lie in one box, so the digit leaves the rest of that box.
  # ---------------------------------------------------------------------------
  def apply_locked_candidates(_board, candidates)
    changed = false
    lines   = ROWS + COLUMNS

    (1..9).each do |digit|
      BOXES.product(lines).each do |box, line|
        in_box  = box.select { |idx| candidates[idx].include?(digit) }
        in_line = line.select { |idx| candidates[idx].include?(digit) }
        next if in_box.empty? || in_line.empty?

        changed |= eliminate(candidates, digit, line - box) if (in_box - line).empty?
        changed |= eliminate(candidates, digit, box - line) if (in_line - box).empty?
      end
    end

    changed
  end

  # ---------------------------------------------------------------------------
  # Naked subsets
  # N cells in a house whose candidates together are N digits. Those digits
  # leave every other cell of the house.
  # ---------------------------------------------------------------------------
  def apply_naked_pair(board, candidates)   = apply_naked_subset(board, candidates, 2)
  def apply_naked_triple(board, candidates) = apply_naked_subset(board, candidates, 3)
  def apply_naked_quad(board, candidates)   = apply_naked_subset(board, candidates, 4)

  def apply_naked_subset(board, candidates, size)
    changed = false

    HOUSES.each do |house|
      empties = house.reject { |idx| board[idx] }
      empties.combination(size) do |combo|
        digits = combo.flat_map { |idx| candidates[idx] }.uniq
        next unless digits.size == size

        digits.each { |digit| changed |= eliminate(candidates, digit, empties - combo) }
      end
    end

    changed
  end

  # ---------------------------------------------------------------------------
  # Hidden subsets
  # N digits that, within a house, fit only in the same N cells. Every other
  # candidate leaves those cells.
  # ---------------------------------------------------------------------------
  def apply_hidden_pair(board, candidates)   = apply_hidden_subset(board, candidates, 2)
  def apply_hidden_triple(board, candidates) = apply_hidden_subset(board, candidates, 3)
  def apply_hidden_quad(board, candidates)   = apply_hidden_subset(board, candidates, 4)

  def apply_hidden_subset(board, candidates, size)
    changed = false

    HOUSES.each do |house|
      empties = house.reject { |idx| board[idx] }

      digit_positions = {}
      (1..9).each do |digit|
        positions = empties.select { |idx| candidates[idx].include?(digit) }
        digit_positions[digit] = positions if positions.size.between?(2, size)
      end

      digit_positions.keys.combination(size) do |digits|
        positions = digits.flat_map { |d| digit_positions[d] }.uniq
        next unless positions.size == size

        positions.each do |idx|
          before = candidates[idx].size
          candidates[idx] &= digits
          changed = true if candidates[idx].size < before
        end
      end
    end

    changed
  end

  # ---------------------------------------------------------------------------
  # Fish (X-wing, swordfish, jellyfish)
  # A digit that, in N rows, fits only within the same N columns leaves every
  # other cell of those columns (and the same with rows and columns swapped).
  # ---------------------------------------------------------------------------
  def apply_x_wing(_board, candidates)    = apply_fish(candidates, 2)
  def apply_swordfish(_board, candidates) = apply_fish(candidates, 3)
  def apply_jellyfish(_board, candidates) = apply_fish(candidates, 4)

  def apply_fish(candidates, size)
    changed = false

    (1..9).each do |digit|
      [[ROWS, COLUMNS], [COLUMNS, ROWS]].each do |bases, covers|
        # For each base line, the cover lines (by number) where the digit fits.
        spots = bases.map do |line|
          line.each_index.select { |i| candidates[line[i]].include?(digit) }
        end
        eligible = (0..8).select { |b| spots[b].size.between?(2, size) }

        eligible.combination(size) do |base_lines|
          cover_lines = base_lines.flat_map { |b| spots[b] }.uniq
          next unless cover_lines.size == size

          base_cells = base_lines.flat_map { |b| bases[b] }
          cover_lines.each do |c|
            changed |= eliminate(candidates, digit, covers[c] - base_cells)
          end
        end
      end
    end

    changed
  end

  # ---------------------------------------------------------------------------
  # XY-wing
  # A pivot cell {x,y} sees two cells {x,z} and {y,z}. Whichever value the
  # pivot takes, one of them is z, so z leaves every cell that sees both.
  # ---------------------------------------------------------------------------
  def apply_xy_wing(_board, candidates)
    bivalues = (0..80).select { |i| candidates[i].size == 2 }

    bivalues.each do |pivot|
      x, y  = candidates[pivot]
      wings = bivalues.select { |i| PEERS[pivot].include?(i) }

      wings.each do |a|
        next unless candidates[a].include?(x) && !candidates[a].include?(y)

        z = (candidates[a] - [x]).first
        wings.each do |b|
          next unless candidates[b].sort == [y, z].sort

          return true if eliminate(candidates, z, PEERS[a] & PEERS[b])
        end
      end
    end

    false
  end

  # ---------------------------------------------------------------------------
  # XYZ-wing
  # A pivot {x,y,z} sees two cells {x,z} and {y,z}. One of the three is z, so z
  # leaves every cell that sees all three.
  # ---------------------------------------------------------------------------
  def apply_xyz_wing(_board, candidates)

    (0..80).select { |i| candidates[i].size == 3 }.each do |pivot|
      wings = PEERS[pivot].select { |i| candidates[i].size == 2 && (candidates[i] - candidates[pivot]).empty? }

      wings.combination(2) do |a, b|
        next unless (candidates[a] | candidates[b]).sort == candidates[pivot].sort

        z = (candidates[a] & candidates[b]).first
        return true if eliminate(candidates, z, PEERS[pivot] & PEERS[a] & PEERS[b])
      end
    end

    false
  end

  # ---------------------------------------------------------------------------
  # Turbot fish (covers skyscraper and two-string kite)
  # Two strong links on one digit (houses where it fits in exactly two cells),
  # joined because one end of each sees the other. One of the two far ends must
  # hold the digit, so it leaves every cell that sees both far ends.
  # ---------------------------------------------------------------------------
  def apply_turbot_fish(_board, candidates)

    (1..9).each do |digit|
      links = HOUSES.filter_map do |house|
        cells = house.select { |idx| candidates[idx].include?(digit) }
        cells if cells.size == 2
      end.uniq

      links.combination(2) do |first, second|
        next if first.intersect?(second)

        first.each do |near_a|
          second.each do |near_b|
            next unless PEERS[near_a].include?(near_b)

            far_a = (first - [near_a]).first
            far_b = (second - [near_b]).first
            return true if eliminate(candidates, digit, PEERS[far_a] & PEERS[far_b])
          end
        end
      end
    end

    false
  end

  # ---------------------------------------------------------------------------
  # Uniqueness check — ensures exactly one solution exists.
  # ---------------------------------------------------------------------------
  def unique_solution?(puzzle)
    count_solutions(puzzle.dup, build_candidates(puzzle), 0) == 1
  end

  def count_solutions(board, candidates, count)
    return count + 1 if board.none?(&:nil?)
    return count    if count >= 2 # early exit — we only care about 1 vs. many

    # Apply naked singles silently to collapse obvious cells.
    loop do
      changed = false
      board.each_with_index do |val, idx|
        next if val
        if candidates[idx].size == 1
          place(board, candidates, idx, candidates[idx].first)
          changed = true
        elsif candidates[idx].empty?
          return count # contradiction — dead end
        end
      end
      break unless changed
    end

    return count + 1 if board.none?(&:nil?)

    # Pick the unsolved cell with the fewest remaining candidates.
    idx = board.each_index.select { |i| board[i].nil? }.min_by { |i| candidates[i].size }

    candidates[idx].each do |digit|
      b2 = board.dup
      c2 = candidates.map(&:dup)
      place(b2, c2, idx, digit)
      count = count_solutions(b2, c2, count)
      break if count >= 2
    end

    count
  end

  # ---------------------------------------------------------------------------
  # Helpers
  # ---------------------------------------------------------------------------

  # Place a digit and remove it from all peer candidate lists.
  def place(board, candidates, idx, digit)
    board[idx]      = digit
    candidates[idx] = []
    PEERS[idx].each { |p| candidates[p].delete(digit) }
  end

  # Removes a digit from the given cells' candidates; true if any had it.
  def eliminate(candidates, digit, cells)
    cells.count { |idx| candidates[idx].delete(digit) }.positive?
  end
end
