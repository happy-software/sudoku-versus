# A rated puzzle made ahead of time, mostly by GeneratePuzzleTemplatesJob.
# Games never get a template as it is: puzzle_for shuffles it into one of over
# a trillion equivalent puzzles with the same difficulty (see PuzzleShuffler).
class PuzzleTemplate < ApplicationRecord
  DIFFICULTIES = SudokuGenerator::DIFFICULTIES

  # Attempts the live generator gets when a level has no templates yet.
  FALLBACK_ATTEMPTS = 3

  validates :difficulty_level, inclusion: { in: DIFFICULTIES.map(&:to_s) }

  scope :for_level, ->(difficulty) { where(difficulty_level: difficulty.to_s) }

  # A new puzzle for the level, as flat 81-cell arrays:
  # { starting_board: [...], solution: [...] }.
  # Before the level has any templates, digs one during the call, which is
  # slower and may miss the level.
  def self.puzzle_for(difficulty)
    template = for_level(difficulty).order(Arel.sql("RANDOM()")).first
    template ||= generate(difficulty, attempts: FALLBACK_ATTEMPTS)
    template.shuffled
  end

  # Digs a puzzle for the level and saves it if it is on target. Returns the
  # template either way; it is unsaved when every attempt missed the level.
  def self.generate(difficulty, attempts: 1)
    difficulty = difficulty.to_sym
    solution   = SudokuBuilder.create.to_a.flatten
    generator  = SudokuGenerator.new(solution)
    puzzle     = generator.generate(difficulty, attempts: attempts)
    template   = new(difficulty_level: difficulty.to_s, starting_board: puzzle, solution: solution, score: generator.rate(puzzle))
    template.save! if generator.on_target?(puzzle, difficulty)
    template
  end

  def shuffled
    PuzzleShuffler.shuffle(starting_board, solution)
  end
end
