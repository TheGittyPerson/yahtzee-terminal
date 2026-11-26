# frozen_string_literal: true

VALID_FIELDS = %i[aces twos threes fours fives sixes three_of_a_kind
                  four_of_a_kind full_house small_straight large_straight
                  yahtzee chance upper_bonus upper_bonus_progress upper_total
                  lower_total yahtzee_bonus grand_total].freeze
UPPER_FIELDS_WITHOUT_BONUS = %i[aces twos threes fours fives sixes].freeze
UPPER_FIELDS_WITH_BONUS = %i[aces twos threes fours fives sixes
                             upper_bonus].freeze
LOWER_FIELDS = %i[three_of_a_kind four_of_a_kind full_house small_straight
                  large_straight yahtzee chance].freeze
SELECTABLE_FIELDS = UPPER_FIELDS_WITHOUT_BONUS + LOWER_FIELDS

# Check if a field is valid, raise ArgumentError otherwise.
def check_field(field)
  unless VALID_FIELDS.include? field
    raise ArgumentError, "Invalid field: #{field}"
  end
end
