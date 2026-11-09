# Gives a copied Mitmachbox phase a platform copy of its source phase's survey,
# questions included, filed under the copied projekt. Raises Mitmachbox::Error
# when the platform refuses; the caller decides what to fall back to.
class Mitmachbox::CopyRemoteSurveyService < ApplicationService
  def initialize(source_phase:, copy_phase:, acting_user:)
    @source_phase = source_phase
    @copy_phase = copy_phase
    @acting_user = acting_user
  end

  def call
    attributes = Mitmachbox::SurveyAttributes.new(@copy_phase)

    survey = client.surveys.copy(
      @source_phase.mitmachbox_survey_id,
      project: attributes.project,
      title: attributes.title
    )

    @copy_phase.update_columns(mitmachbox_survey_id: survey["id"].to_s)

    survey
  end

  private

    def client
      @client ||= Mitmachbox::Client.new(acting_user: @acting_user)
    end
end
