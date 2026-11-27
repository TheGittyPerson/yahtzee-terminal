# frozen_string_literal: true

require "rainbow/refinement"
require "io/console"

require_relative "valid_fields"

using Rainbow

# Controls all the score logic and calculations, and does most of the directing
# for the game.
class ScoreSheet
  PLACEHOLDER_MAPPING = { # For filling in fields
    aces: "1", twos: "2", threes: "3", fours: "4", fives: "5", sixes: "6",
    three_of_a_kind: "k", four_of_a_kind: "K", full_house: "h",
    small_straight: "s", large_straight: "S", yahtzee: "y", chance: "c",
    upper_bonus: "b", upper_bonus_progress: "p", upper_total: "t",
    lower_total: "T", yahtzee_bonus: "B-", grand_total: "g-"
  }.freeze
  GRID_ARRANGEMENT = [ # For navigating the sheet
    %i[aces three_of_a_kind],
    %i[twos four_of_a_kind],
    %i[threes full_house],
    %i[fours small_straight],
    %i[fives large_straight],
    %i[sixes yahtzee],
    [nil, :chance]
  ].freeze
  
  upper_sect_width = 18
  lower_sect_width = 12
  LABEL_MAPPING = { # For highlighting selected sections
    aces: "ACES".ljust(upper_sect_width),
    twos: "TWOS".ljust(upper_sect_width),
    threes: "THREES".ljust(upper_sect_width),
    fours: "FOURS".ljust(upper_sect_width),
    fives: "FIVES".ljust(upper_sect_width),
    sixes: "SIXES".ljust(upper_sect_width),
    three_of_a_kind: "3 OF A KIND".ljust(lower_sect_width),
    four_of_a_kind: "4 OF A KIND".ljust(lower_sect_width),
    full_house: "FULL HOUSE".ljust(lower_sect_width),
    small_straight: "SMALL STR8".ljust(lower_sect_width),
    large_straight: "LARGE STR8".ljust(lower_sect_width),
    yahtzee: "YAHTZEE".ljust(lower_sect_width),
    chance: "CHANCE".ljust(lower_sect_width)
  }.freeze

  STARTING_SCORES = { # For initializing scores
    1 => {
      aces: nil, twos: nil, threes: nil, fours: nil, fives: nil, sixes: nil,
      three_of_a_kind: nil, four_of_a_kind: nil, full_house: nil,
      small_straight: nil, large_straight: nil, yahtzee: nil, chance: nil,
      upper_bonus: nil, yahtzee_bonus: nil,
      upper_total: nil, lower_total: nil, grand_total: nil
    },
    2 => {
      aces: nil, twos: nil, threes: nil, fours: nil, fives: nil, sixes: nil,
      three_of_a_kind: nil, four_of_a_kind: nil, full_house: nil,
      small_straight: nil, large_straight: nil, yahtzee: nil, chance: nil,
      upper_bonus: nil, yahtzee_bonus: nil,
      upper_total: nil, lower_total: nil, grand_total: nil
    }
  }.freeze

  attr_reader :current_player, :starting_player

  # @param yahtzee [Yahtzee]
  def initialize(yahtzee)
    @yahtzee = yahtzee
    @dice_set = yahtzee.dice_set # @type [DiceSet]

    @scores = Marshal.load(Marshal.dump(STARTING_SCORES)) # Deep copy
    @starting_player = 1
    @current_player = 1

    @selected_section_pos = [0, 0]
  end

  def sheet_template
    <<~SHEET
                           ╭─────┬─────╮                ╭─────┬─────╮
      UPPER SECTION        │ P.1 │ P.2 │ LOWER SECTION  │ P.1 │ P.2 │
      ╭────────────────────┼─────┼─────┤ ╭──────────────┼─────┼─────┤
      │ ACES               │ %11 │ %21 │ │ 3 OF A KIND  │ %1k │ %2k │
      ├────────────────────┼─────┼─────┤ ├──────────────┼─────┼─────┤
      │ TWOS               │ %12 │ %22 │ │ 4 OF A KIND  │ %1K │ %2K │
      ├────────────────────┼─────┼─────┤ ├──────────────┼─────┼─────┤
      │ THREES             │ %13 │ %23 │ │ FULL HOUSE   │ %1h │ %2h │
      ├────────────────────┼─────┼─────┤ ├──────────────┼─────┼─────┤
      │ FOURS              │ %14 │ %24 │ │ SMALL STR8   │ %1s │ %2s │
      ├────────────────────┼─────┼─────┤ ├──────────────┼─────┼─────┤
      │ FIVES              │ %15 │ %25 │ │ LARGE STR8   │ %1S │ %2S │
      ├────────────────────┼─────┼─────┤ ├──────────────┼─────┼─────┤
      │ SIXES              │ %16 │ %26 │ │ YAHTZEE      │ %1y │ %2y │
      ├────────────────────┼─────┼─────┤ ├──────────────┼─────┼─────┤
      │ BONUS (%1p|%2p)/63 │ %1b │ %2b │ │ CHANCE       │ %1c │ %2c │
      ├────────────────────┼─────┼─────┤ ├──────────────┼─────┼─────┤
      │ TOTAL              │ %1t │ %2t │ │ TOTAL        │ %1T │ %2T │
      ╰────────────────────┴─────┴─────╯ ╰──────────────┴─────┴─────╯
      ╭───────────────────────────────────────────────┬──────┬──────╮
      │ YAHTZEE BONUSES (+100 EACH)                   │ %1B- │ %2B- │
      ├───────────────────────────────────────────────┼──────┼──────┤
      │ GRAND TOTAL                                   │ %1g- │ %2g- │
      ╰───────────────────────────────────────────────┴──────┴──────╯
    SHEET
  end

  # Should be called when the user presses Enter.
  # Rejects combos already filled and adds a message to the +Yahtzee.messages+
  # array saying so (this shouldn't happen though, since the navigation system
  # should skip filled fields, but just in case).
  def enter_combo
    score_earned = @dice_set.score_for selected_field
    @yahtzee.add_message(
      "Player #{@current_player} ".color(player_color) +
      "played #{selected_field.to_s.gsub('_', ' ').upcase.bold} " \
      "for #{score_earned.to_s.bold} points."
    )
    update_score(selected_field, score_earned)

    check_and_update_upper_bonus
    check_and_update_totals_and_yahtzee_bonus
  end

  # For the current player.
  def check_and_update_upper_bonus
    upper_bonus_was_unfilled = (get_score(:upper_bonus) || 0).zero?
    update_score :upper_bonus, calculate_upper_bonus
    if upper_bonus_was_unfilled && get_score(:upper_bonus) == 35
      @yahtzee.add_message "You got a bonus of 35 points!"
    end
  end

  # For the current player.
  def check_and_update_totals_and_yahtzee_bonus
    if upper_section_filled? && lower_section_filled? &&
       unfilled?(:yahtzee_bonus)
      update_score :yahtzee_bonus, 0
    end
    update_score :upper_total, upper_total_with_bonus if upper_section_filled?
    update_score :lower_total, lower_total if lower_section_filled?
    update_score :grand_total, grand_total if all_fields_filled?
  end

  def next_player
    @current_player = @current_player == 1 ? 2 : 1
    @dice_set.reset

    @yahtzee.add_message unless @yahtzee.messages.empty?
    @yahtzee.add_message(
      "Player #{@current_player}'s ".bold.color(player_color) +
      "turn!"
    )
    select_closest_unfilled_field unless unfilled? selected_field
  end

  # +:up+ and +:down+ will check fields above or below and wraps if no unfilled
  # fields in that direction.
  # +:left+ and +:right+ will traverse the grid like how text wraps on a
  # screen, left/right, then up/down.
  def move_selection(direction)
    candidates = case direction
                 when :down
                   (1..rows).map { |i| [selected_x, (selected_y + i) % rows] }
                 when :up
                   (1..rows).map { |i| [selected_x, (selected_y - i) % rows] }
                 when :right
                   reading_order = (0...rows).to_a.product((0...cols).to_a)
                                   .map { |y, x| [x, y] }
                   current_idx = reading_order.index([selected_x, selected_y])
                   reading_order.rotate(current_idx + 1)
                 when :left
                   reading_order = (0...rows).to_a.product((0...cols).to_a)
                                   .map { |y, x| [x, y] }
                   current_idx = reading_order.index([selected_x, selected_y])
                   reading_order.rotate(current_idx || 0).reverse
                 else #         For the type checker ⬆
                   raise ArgumentError,
                         "Invalid direction: #{direction.inspect}"
                 end

    dest_x, dest_y = candidates.find { |x, y| field_avail_at_pos?(x, y) }
    return unless dest_x && dest_y

    self.selected_x = dest_x
    self.selected_y = dest_y
    p dest_x, dest_y
  end

  # For the current player
  def select_closest_unfilled_field
    neighbors = [
      [(selected_y + 1) % rows, selected_x],
      [(selected_y - 1) % rows, selected_x],
      [selected_y, (selected_x + 1) % cols]
    ]

    all_coords = (0...rows).to_a.product((0...cols).to_a)

    found = (neighbors + all_coords).find do |y, x|
      combo = GRID_ARRANGEMENT[y][x]
      combo && unfilled?(combo)
    end

    self.selected_y, self.selected_x = found if found
  end

  # Update a field in +@scores+ with a value for the current player.
  # @param field [Symbol]
  # @param value [Integer]
  def update_score(field, value)
    unless VALID_FIELDS.include? field
      raise ArgumentError, "Invalid field: #{field.inspect}"
    end

    set_player_score(field, value)
  end

  # Fill a field in the +sheet_template+ with a value and return the resulting
  # string. Fills as actual, confirmed value.
  # @param player_num [Integer]
  # @param field [Symbol]
  # @param value [Integer]
  # @return [String]
  def fill_field(sheet_template, player_num, field, value)
    unless VALID_FIELDS.include? field
      raise ArgumentError, "Invalid field: #{field.inspect}"
    end

    sym = PLACEHOLDER_MAPPING[field]
    placeholder = "%#{player_num}#{sym}"
    if value.nil? || field == :upper_bonus_progress
      sheet_template.gsub(placeholder,
                          value.to_s.rjust(sym[-1] == "-" ? 4 : 3)
                               .bold.color(player_num == 1 ? :red : :blue))
    else
      sheet_template.gsub(placeholder,
                          value.to_s.rjust(sym[-1] == "-" ? 4 : 3)
                               .bold.white.bg(player_num == 1 ? :red : :blue))
    end
  end

  # Same as +fill_field+, but uses dim text. Use to preview a possible score.
  # @param sheet_template [String] sheet template.
  # @param player_num [Integer]
  # @param field [Symbol]
  # @param value [Integer]
  # @return [String]
  def fill_possible(sheet_template, player_num, field, value)
    unless VALID_FIELDS.include? field
      raise ArgumentError, "Invalid field: #{field.inspect}"
    end

    sym = PLACEHOLDER_MAPPING[field]
    placeholder = "%#{player_num}#{sym}"

    if selected_field == field
      sheet_template.gsub(
        placeholder, value.to_s.rjust(sym[-1] == "-" ? 4 : 3)
                          .bold.black.bg(player_num == 1 ? :pink : :lightblue)
      )
    else
      sheet_template.gsub(
        placeholder, value.to_s.rjust(sym[-1] == "-" ? 4 : 3).faint
      )
    end
  end

  # A string of the scoresheet with all possible scores filled in for the
  # current player.
  # @return [String]
  def fill_possible_scores(temp_sheet)
    if @yahtzee.turn_started?
      bonuses = { upper_bonus: calculate_upper_bonus,
                  yahtzee_bonus: calculate_yahtzee_bonus }
      @dice_set.combos.merge(bonuses).each_pair do |key, value|
        temp_sheet = fill_possible(temp_sheet, @current_player, key, value)
      end
    end
    temp_sheet
  end

  # Should only be called in +fill_possible+, since the user should only be
  # able to select unfilled fields.
  # Highlights the currently selected field in the scoresheet.
  # @return [String]
  def highlight_selection(sheet)
    return sheet unless selected_field

    label = LABEL_MAPPING[selected_field]

    sheet.sub(label, label.bold.white.bg(player_color))
  end

  # Sheet as a string, but no possible scores filled in.
  # That is done in +possible_scores+.
  # Set +remove_remaining_placeholders+ to false when using in #possible_scores
  # @return [String]
  def to_s
    sheet = sheet_template

    @scores.each_pair do |player, scores|
      scores.each_pair do |key, value|
        # Filling of bonus scores are to be handles in +fill_bonus_fields+
        next if value.nil? || %i[upper_bonus yahtzee_bonus].include?(key)
        sheet = fill_field(sheet, player, key, value)
      end
    end

    sheet = fill_upper_bonus_progress(sheet)
    sheet = fill_bonus_fields(sheet)

    sheet = if @yahtzee.turn_started?
              fill_possible_scores(sheet)
            else
              sheet.gsub(/%[1-2][a-zA-Z0-9]-/, "    ")
                   .gsub(/%[1-2][a-zA-Z0-9]/, "   ")
            end
    sheet = highlight_selection(sheet) if @yahtzee.turn_started?
    sheet.gsub("P.1", "\e[1m\e[31mP.1\e[0m")
         .gsub("P.2", "\e[1m\e[34mP.2\e[0m")
         .gsub(/%[1-2][a-zA-Z0-9]-/, "    ")
         .gsub(/%[1-2][a-zA-Z0-9]/, "   ")
  end

  # Fills for both players.
  # @param sheet [String]
  # @return [String]
  def fill_upper_bonus_progress(sheet)
    2.times do |i|
      sheet = fill_field(
        sheet, i + 1, :upper_bonus_progress, upper_total_without_bonus(i + 1)
      )
    end
    sheet
  end

  # Fills for both players.
  # @param sheet [String]
  # @return [String]
  def fill_bonus_fields(sheet)
    2.times do |i|
      if (val = get_score(:upper_bonus, i + 1)) != 0 || upper_section_filled?
        sheet = fill_field(sheet, i + 1, :upper_bonus, val)
      end
      if (val = get_score(:yahtzee_bonus, i + 1)) != 0 || lower_section_filled?
        sheet = fill_field(sheet, i + 1, :yahtzee_bonus, val)
      end
    end
    sheet
  end

  # =========================================================================
  # ========================== JOKER FUNCTIONALITY ==========================
  # =========================================================================

  # Returns whether user chose to do the bonus yahtzee
  # @return [Boolean]
  def prompt_yahtzee_bonus
    raise "Yahtzee hasn't been rolled" unless @dice_set.tally_dice.size == 1

    @yahtzee.add_message "You rolled a bonus Yahtzee!".bold
    
    unless calculate_yahtzee_bonus.zero?
      update_score :yahtzee_bonus, calculate_yahtzee_bonus
      @yahtzee.add_message(
        "Player #{@current_player} ".bold.color(player_color) +
        "got a bonus " + "100 ".bold + "points."
      )
    end

    start_and_process_joker

    check_and_update_upper_bonus
    check_and_update_totals_and_yahtzee_bonus
  end

  def start_and_process_joker
    chosen = prompt_joker_selection
    self.selected_field = chosen
    @yahtzee.clear_messages
    raise "For type checker. Will not be raised" if chosen.nil?
    update_joker_score(chosen)
  end

  # @return [Symbol]
  def prompt_joker_selection
    @yahtzee.add_message "\nJOKER: Press a number to select from the " \
                         "following available options"

    valid_combos = valid_joker_combos
    raise "This shouldn't be empty" if valid_combos.empty?

    msg = ""
    valid_combos.each_with_index do |combo, i|
      msg += "#{i + 1}) ".bold.color(player_color) +
             "#{combo.to_s.gsub('_', ' ').upcase} "
      msg += "\n" if i == 2
    end
    @yahtzee.add_message msg

    @yahtzee.redraw_screen

    chosen = nil
    loop do
      char = $stdin.getch&.downcase
      if ("1"..valid_combos.length.to_s).include? char
        chosen = valid_combos[char.to_i - 1]
        break
      end
    end

    raise "There's a mistake in the IF condition above" if chosen.nil?
    chosen
  end

  # Updates a score for the current player
  # @param field_chosen [Symbol]
  def update_joker_score(field_chosen)
    unless SELECTABLE_FIELDS.include? field_chosen
      raise ArgumentError, "Invalid field: #{field_chosen}"
    end
    score_earned = case field_chosen
                   when :full_house then 25
                   when :small_straight then 30
                   when :large_straight then 40
                   else @dice_set.score_for field_chosen
                   end
    update_score field_chosen, score_earned

    msg = (
      "Player #{@current_player} ".color(player_color) +
      "played #{selected_field.to_s.gsub('_', ' ').upcase.bold} " \
      "as a JOKER for #{score_earned.to_s.bold} points"
    )
    unless calculate_yahtzee_bonus.zero?
      msg += " (plus the additional " + "100 ".bold + "points)"
    end

    @yahtzee.add_message msg
  end

  # Returns an array of valid joker plays for the current player.
  # @return [Array<Symbol>]
  def valid_joker_combos
    number = @dice_set.dice.first.num
    num_sym = case number
              when 1 then :aces
              when 2 then :twos
              when 3 then :threes
              when 4 then :fours
              when 5 then :fives
              when 6 then :sixes
              end
    
    return [num_sym] if unfilled? num_sym

    out = LOWER_FIELDS.filter { |c| unfilled? c }
    return out unless out.empty?

    UPPER_FIELDS_WITHOUT_BONUS.filter { |c| unfilled? c }
  end

  # =========================================================================
  # =========================================================================
  # =========================================================================

  # Get score for specified player, defaults to current player.
  # @param field [Symbol]
  # @param player_num [Integer]
  # @return [Integer] or nil, if unfilled. But don't add that to the type
  # hint. The type checker is going to be annoying.
  def get_score(field, player_num = @current_player)
    unless VALID_FIELDS.include? field
      raise ArgumentError, "Invalid field: #{field.inspect}"
    end
    @scores[player_num][field]
  end

  # Whether the field at the given coordinates are unfilled for the given
  # player and available to select. Returns false for out-of-range coords.
  # @param x [Integer]
  # @param y [Integer]
  # @param player_num [Integer]
  def field_avail_at_pos?(x = selected_x, y = selected_y,
                          player_num = @current_player)
    unless (1..2).include?(player_num)
      raise ArgumentError, "Invalid player number: #{player_num.inspect}"
    end

    field_name = GRID_ARRANGEMENT[y][x]
    field_name && unfilled?(field_name, player_num)
  end

  # Set a score for the specified player, defaults to current player.
  # @param field [Symbol]
  # @param player_num [Integer]
  # @param value [Integer]
  def set_player_score(field, value, player_num = @current_player)
    unless VALID_FIELDS.include? field
      raise ArgumentError, "Invalid field: #{field.inspect}"
    end
    unless value.is_a? Integer
      raise ArgumentError, "Expected Integer for value, got #{value.class}"
    end
    @scores[player_num][field] = value
  end

  # Number of rows (= max y pos + 1).
  # @return [Integer]
  def rows
    GRID_ARRANGEMENT.size
  end

  # Number of columns (= max x pos + 1).
  # @return [Integer]
  def cols
    GRID_ARRANGEMENT.first.size
  end

  # @return [Symbol]
  def selected_field
    GRID_ARRANGEMENT[selected_y][selected_x]
  end

  # Changes the selected field by field name.
  # @param field [Symbol]
  def selected_field=(field)
    unless SELECTABLE_FIELDS.include? field
      raise ArgumentError, "Field unselectable: #{field.inspect}"
    end

    self.selected_y = GRID_ARRANGEMENT.index { |row| row.include? field }
    self.selected_x = GRID_ARRANGEMENT[selected_y].index(field)
  end

  # @return [Integer]
  def selected_x
    @selected_section_pos.first
  end

  # @return [Integer]
  def selected_y
    @selected_section_pos.last
  end

  # @param val [Integer]
  def selected_x=(val)
    unless (0..1).cover? val
      raise ArgumentError, "Selected x cannot be #{val.inspect}"
    end
    @selected_section_pos[0] = val
  end

  # @param val [Integer]
  def selected_y=(val)
    unless (0..6).cover? val
      raise ArgumentError, "Selected y cannot be #{val.inspect}"
    end
    @selected_section_pos[1] = val
  end

  # Calculates upper bonus.
  # @param player_num [Integer]
  # @return [Integer]
  def calculate_upper_bonus(player_num = @current_player)
    if upper_total_without_bonus(player_num) >= 63
      35
    else
      0
    end
  end

  # Redetermines and returns the new Yahtzee bonus.
  # Returns 100 more than the Yahtzee bonus score unless the player has
  # not scored a Yahtzee yet, or if the current dice haven't rolled Yahtzee, in
  # which case it returns 0. Player defaults to current player.
  # @param player_num [Integer]
  # @return [Integer]
  def calculate_yahtzee_bonus(player_num = @current_player)
    if (get_score(:yahtzee, player_num) || 0) == 50 &&
       @dice_set.score_for(:yahtzee) == 50
      (get_score(:yahtzee_bonus, player_num) || 0) + 100
    else
      0
    end
  end

  # Returns the winner of the game, or nil if it's a tie.
  # @return [Integer, nil]
  def winner
    if grand_total(1) > grand_total(2)
      1
    elsif grand_total(2) > grand_total(1)
      2
    end
  end

  # Returns the upper total for the specified player, or the current player
  # if no argument is given.
  # @param player_num [Integer]
  # @return [Integer]
  def upper_total_with_bonus(player_num = @current_player)
    @scores[player_num].values_at(*UPPER_FIELDS_WITH_BONUS).compact.sum
  end

  # Same as #upper_total_with_bonus, but without adding the bonus. Use to
  # calculate bonus progress.
  # @param player_num [Integer]
  # @return [Integer]
  def upper_total_without_bonus(player_num = @current_player)
    @scores[player_num].values_at(*UPPER_FIELDS_WITHOUT_BONUS).compact.sum
  end

  # Returns the lower total for the specified player, or the current player
  # if no argument is given.
  # @param player_num [Integer]
  # @return [Integer]
  def lower_total(player_num = @current_player)
    @scores[player_num].values_at(*LOWER_FIELDS).compact.sum
  end
  
  # Returns the grand total for the specified player, or the current player
  # if no argument is given.
  # @param player_num [Integer]
  # @return [Integer]
  def grand_total(player_num = @current_player)
    if unfilled?(:upper_total, player_num)
      raise "Upper total not calculated yet for player #{player_num}"
    end
    if unfilled?(:lower_total, player_num)
      raise "Lower total not calculated yet for player #{player_num}"
    end
    if unfilled?(:yahtzee_bonus, player_num)
      raise "Yahtzee bonus not calculated yet for player #{player_num}"
    end

    get_score(:upper_total, player_num) +
      get_score(:lower_total, player_num) +
      get_score(:yahtzee_bonus, player_num)
  end

  # Checks that none of the upper fields (excluding the upper bonus) are +nil+.
  # Player num defaults to current player.
  # @param player_num [Integer]
  # @return [Boolean]
  def upper_section_filled?(player_num = @current_player)
    !@scores[player_num].values_at(*UPPER_FIELDS_WITHOUT_BONUS).include?(nil)
  end

  # Checks that none of the upper fields are +nil+. Yahtzee bonus field is
  # not considered part of the lower section.
  # Player num defaults to current player.
  # @param player_num [Integer]
  # @return [Boolean]
  def lower_section_filled?(player_num = @current_player)
    !@scores[player_num].values_at(*LOWER_FIELDS).include?(nil)
  end

  # Player num defaults to current player.
  # @param player_num [Integer]
  # @return [Boolean]
  def all_fields_filled?(player_num = @current_player)
    upper_section_filled?(player_num) && lower_section_filled?(player_num)
  end

  # Color of current player, +:red+ or +:blue+.
  # @return [Symbol]
  def player_color
    @current_player == 1 ? :red : :blue
  end

  # Player num defaults to current player.
  # @param player_num [Integer]
  # @return [Boolean]
  def unfilled?(field, player_num = @current_player)
    unless VALID_FIELDS.include? field
      raise ArgumentError, "Invalid field: #{field.inspect}"
    end
    get_score(field, player_num).nil?
  end

  # Player num defaults to current player.
  # @param player_num [Integer]
  # @return [Boolean]
  def filled?(field, player_num = @current_player)
    unless VALID_FIELDS.include? field
      raise ArgumentError, "Invalid field: #{field.inspect}"
    end
    !get_score(field, player_num).nil?
  end

  # Checks if all fields are filled for both players.
  # @return [Boolean]
  def game_over?
    all_fields_filled?(1) && all_fields_filled?(2)
  end

  # Restores sheet to initial state (except for the starting player, who
  # must be different from the last starting player).
  def reset
    @scores = Marshal.load(Marshal.dump(STARTING_SCORES)) # Deep copy
    @starting_player = @starting_player == 1 ? 2 : 1
    @current_player = @starting_player

    @selected_section_pos = [0, 0]
  end
end
