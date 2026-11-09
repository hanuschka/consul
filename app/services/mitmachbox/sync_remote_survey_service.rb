# Pushes the survey attributes Consul derives from a phase (title, project,
# run dates) to the Mitmachbox platform after the phase was edited.
#
# Never raises Mitmachbox::Error: the phase is already saved in Consul, so a
# platform outage must not turn the save into a failure. The error is handed
# back in the result for the caller to say on the page; the next save syncs
# again.
class Mitmachbox::SyncRemoteSurveyService < ApplicationService
  def initialize(projekt_phase:, acting_user:)
    @projekt_phase = projekt_phase
    @acting_user = acting_user
  end

  def call
    return ServiceResult.success unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?

    survey = client.surveys.update(
      @projekt_phase.mitmachbox_survey_id,
      Mitmachbox::SurveyAttributes.new(@projekt_phase).to_h
    )

    ServiceResult.success(survey)
  rescue Mitmachbox::Error => e
    ServiceResult.failure(error: e)
  end

  private

    def client
      Mitmachbox::Client.new(acting_user: @acting_user)
    end
end
