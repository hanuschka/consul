# Pushes the survey attributes Consul derives from a phase (title, project and,
# with include_schedule, the run dates) to the Mitmachbox platform after the
# phase was edited. Only the Laufzeit save sends the dates: a rename must not
# open or close a survey through dates nobody touched.
#
# A survey whose platform project belongs elsewhere (403 foreign_project) is
# not retried: the platform refuses every write to a survey outside this
# instance's projects, so nothing arrives. The result is a success with note
# :foreign_project and no data; the phase stays saved in Consul.
#
# Never raises Mitmachbox::Error: the phase is already saved in Consul, so a
# platform outage must not turn the save into a failure. The error is handed
# back in the result for the caller to say on the page; the next save syncs
# again.
class Mitmachbox::SyncRemoteSurveyService < ApplicationService
  def initialize(projekt_phase:, acting_user:, include_schedule: true)
    @projekt_phase = projekt_phase
    @acting_user = acting_user
    @include_schedule = include_schedule
  end

  def call
    return ServiceResult.success unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?

    attributes = Mitmachbox::SurveyAttributes.new(@projekt_phase).to_h(include_schedule: @include_schedule)

    begin
      ServiceResult.success(update(attributes))
    rescue Mitmachbox::ForbiddenError => e
      raise unless e.api_code == "foreign_project"

      ServiceResult.new(success: true, note: :foreign_project)
    end
  rescue Mitmachbox::Error => e
    ServiceResult.failure(error: e)
  end

  private

    def update(attributes)
      client.surveys.update(@projekt_phase.mitmachbox_survey_id, attributes)
    end

    def client
      @client ||= Mitmachbox::Client.new(acting_user: @acting_user)
    end
end
