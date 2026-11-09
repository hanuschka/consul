# Gives a copied Mitmachbox phase a platform copy of its source phase's survey,
# questions included, filed under the copied projekt, then the copied phase's
# run dates, as a newly created survey gets them. Raises Mitmachbox::Error
# when the platform refuses the copy; the caller decides what to fall back
# to. A failure to set the dates is only logged: the copy stands.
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
    apply_schedule(attributes)

    survey
  end

  private

    def apply_schedule(attributes)
      client.surveys.update(@copy_phase.mitmachbox_survey_id, attributes.schedule)
    rescue Mitmachbox::Error => e
      Rails.logger.warn("[Mitmachbox] run dates not set on copied survey for phase #{@copy_phase.id}: #{e.message}")
    end

    def client
      @client ||= Mitmachbox::Client.new(acting_user: @acting_user)
    end
end
