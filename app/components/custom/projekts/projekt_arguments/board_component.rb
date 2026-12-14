# frozen_string_literal: true

# The voices of an argument phase in the new design (Tobias, 08.12.2026,
# galerie/stimmen-meinungen): Pro and Contra as two columns over the full width, each with
# its sign, its word and the number of its voices. On the phone a switch shows one side at a
# time (custom/dt_voices.js). With one side only, its voices stand in two columns. Without
# any voice the card of an empty list stands here.
#
#   render Projekts::ProjektArguments::BoardComponent.new(pro: arguments.pro, cons: arguments.cons)
class Projekts::ProjektArguments::BoardComponent < ApplicationComponent
  Side = Struct.new(:key, :title, :icon, :voices, keyword_init: true)

  def initialize(pro:, cons:)
    @pro = pro.to_a
    @cons = cons.to_a
  end

  private

    # The sides that have a voice, Pro first.
    def sides
      @sides ||= [
        Side.new(key: "pro", title: t("custom.projekts.projekt_arguments.pro"), icon: "thumbs-up", voices: @pro),
        Side.new(key: "con", title: t("custom.projekts.projekt_arguments.cons"), icon: "thumbs-down", voices: @cons)
      ].select { |side| side.voices.any? }
    end

    def both?
      sides.size == 2
    end

    def count_text(side)
      t("custom.projekts.projekt_arguments.voices", count: side.voices.size)
    end
end
