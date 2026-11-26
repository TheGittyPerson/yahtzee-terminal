# frozen_string_literal: true

require 'io/console'
require "rainbow/refinement"

require_relative "dice_set"
require_relative "score_sheet"

using Rainbow

# @todo Help game instructions open link in web browser https://www.hasbro.com/common/instruct/yahtzee.pdf

# Main class for the Yahtzee game.
class Yahtzee
  attr_accessor :dice_set, :sheet
  attr_writer :started

  def initialize
    @dice_set = DiceSet.new(self)
    @sheet = ScoreSheet.new(self)
    @messages = []
  end

  def run
    new_game
    loop do
      char = $stdin.getch

      if char == "\e"
        next_chars = begin
          $stdin.read_nonblock(3)
        rescue StandardError
          ""
        end
        
        puts next_chars

        next unless @dice_set.turn_started?

        case next_chars
        when "[A"
          @sheet.move_selection :up
        when "[B"
          @sheet.move_selection :down
        when "[C"
          @sheet.move_selection :right
        when "[D"
          @sheet.move_selection :left
        end

      else
        case char&.downcase
        when " "
          next if @dice_set.roles_left.zero?
          clear_messages
          @dice_set.roll

          if @dice_set.tally_dice.size == 1 && @sheet.filled?(:yahtzee)
            @sheet.prompt_yahtzee_bonus

            if @sheet.game_over?
              finish_game
            else
              @sheet.next_player
            end
          end

        when "1", "2", "3", "4", "5"
          @dice_set.dice[char.to_i - 1].toggle_keep
        when "\r"
          next unless @dice_set.turn_started?
          clear_messages

          @sheet.enter_combo

          if @sheet.game_over?
            finish_game
          else
            @sheet.next_player
          end
        when "r"
          add_message "\nAre you sure you want to restart the game?"
          add_message "Press Y to confirm.".bold
          redraw_screen

          new_game if $stdin.getch&.downcase == "y"
        when "q"
          add_message "\nAre you sure you want to quit?"
          add_message "Press Y to confirm.".bold
          redraw_screen

          quit if $stdin.getch&.downcase == "y"
        end
      end

      redraw_screen
    end
  end


  def header
    out = <<~HEADER # Keep the extra spaces before the title line.

             \e[1m* —— TERMINAL YAHTZEE —— *\e[0m

      SPACE to roll dice, NUMBERS 1-5 to select/deselect dice,
      ARROWS to navigate scoresheet, ENTER to confirm combo,
      R to restart, Q to quit.

    HEADER
    out.win_center
  end

  def turn_started?
    @dice_set.turn_started?
  end

  # @param message [Object] Argument is converted to string.
  def add_message(message)
    @messages << message.to_s
  end

  # Basically draws a "frame".
  def redraw_screen
    $stdout.clear_screen
    puts header
    puts @sheet
    puts @dice_set
    puts
    puts @messages.join("\n")
  end

  # Clear messages from list.
  def clear_messages
    @messages.clear
  end

  # Resets sheet and dice, and adds a message for the current player.
  def new_game
    @sheet.reset
    @dice_set.reset

    clear_messages
    @sheet.next_player
    redraw_screen
  end

  # Display final scores and winner, then ask if the players want to play again.
  def finish_game
    add_message "\nGame over! [Press any key to continue]"
    redraw_screen

    $stdin.getch

    clear_messages

    add_message(
      "FINAL SCORES: #{@sheet.grand_total(1).to_s.bold.red} " \
      "- #{@sheet.grand_total(2).to_s.bold.blue}\n"
    )
    winner = @sheet.winner
    if winner.nil?
      add_message "It's a tie! 🤝"
    else
      add_message "Player #{winner} wins! 👑".bold
                                            .color(winner == 1 ? :red : :blue)
    end

    add_message "\nPlay again?"
    add_message "Press any key to confirm, Q to exit.".bold
    redraw_screen

    if $stdin.getch&.downcase == "q"
      quit
    else
      new_game
    end
  end

  def quit
    puts "\nBye!"
    exit
  end
end

class String
  def win_center
    lines.map { |line| line.chomp.center($stdout.winsize.last) }.join "\n"
  end
end

if __FILE__ == $PROGRAM_NAME
  yahtzee = Yahtzee.new
  yahtzee.run
end
