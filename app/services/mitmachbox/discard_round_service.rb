# Discards a round that was never published and has no answers: the platform
# drops the survey, the phase is hidden (as the phase destroy does) and loses
# its survey id. Returns the phase of the previous round, or nil when that
# round has no phase in this projekt. Raises Mitmachbox::Error (e.g. 409
# round_not_discardable) and leaves the phase untouched when the platform
# refuses.
class Mitmachbox::DiscardRoundService < ApplicationService
  # The number of the discarded round (set by #call).
  attr_reader :round_number

  def initialize(phase:, acting_user:)
    @phase = phase
    @acting_user = acting_user
  end

  def call
    survey_id = @phase.mitmachbox_survey_id
    survey = client.surveys.find(survey_id)
    previous_id = survey["previous_round_id"]
    @round_number = survey["round_number"]

    client.surveys.discard_round(survey_id)

    ProjektPhase.transaction do
      @phase.update_columns(mitmachbox_survey_id: nil)
      @phase.hide
    end

    previous_phase(previous_id)
  end

  private

    def previous_phase(previous_id)
      return if previous_id.blank?

      @phase.projekt.projekt_phases
        .find_by(type: "ProjektPhase::MitmachboxPhase", mitmachbox_survey_id: previous_id.to_s)
    end

    def client
      @client ||= Mitmachbox::Client.new(acting_user: @acting_user)
    end
end
