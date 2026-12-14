# frozen_string_literal: true

# The head of every step of the AI flow ("KI-Entwurf erstellen"): the way back to the
# project, one slim line with the steps, the heading that names the step and what the step
# is for (the block). On a phone the line shrinks to "Schritt 2 von 4" above a bar.
#
# step: :idea, :draft, :evaluation or :submitted. A phase without criteria has no
#   evaluation, its flow has three steps.
class AiProposalFlow::HeadComponent < ApplicationComponent
  STEPS = %i[idea draft evaluation submitted].freeze

  attr_reader :projekt_phase

  delegate :back_link_to, to: :helpers

  def initialize(projekt_phase:, step:)
    @projekt_phase = projekt_phase
    @step = STEPS.include?(step) ? step : STEPS.first
  end

  def title
    t("custom.ai_flow.#{@step}.title")
  end

  def steps
    keys = step_keys

    keys.each_with_index.map do |key, index|
      { number: index + 1, name: t("custom.ai_flow.steps.#{key}"), state: state_of(index, keys.index(@step)) }
    end
  end

  def current
    steps.find { |step| step[:state] == :current }
  end

  def short_text
    t("custom.ai_flow.steps.short", number: current[:number], total: steps.size, name: current[:name])
  end

  def back_url
    page_path(projekt.page.slug, projekt_phase_id: projekt_phase.id, anchor: "projekt-footer")
  end

  def back_text
    t("custom.user_resources.sheet.back_to_projekt", name: projekt.title)
  end

  private

    def projekt
      projekt_phase.projekt
    end

    def step_keys
      projekt_phase.user_resource_criteria.exists? ? STEPS : STEPS - [:evaluation]
    end

    def state_of(index, current_index)
      if index < current_index then :done
      elsif index == current_index then :current
      else :open
      end
    end
end
