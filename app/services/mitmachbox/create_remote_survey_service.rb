class Mitmachbox::CreateRemoteSurveyService < ApplicationService
  TITLE_MAX_LENGTH = Mitmachbox::SurveyAttributes::TITLE_MAX_LENGTH

  def initialize(projekt_phase:, acting_user:)
    @projekt_phase = projekt_phase
    @acting_user = acting_user
  end

  def call
    survey = create(Mitmachbox::SurveyAttributes.new(@projekt_phase).to_h)

    @projekt_phase.update_columns(mitmachbox_survey_id: survey["id"].to_s)

    survey
  end

  private

    # Without an answer the survey may exist anyway: then it is bound, so a
    # second attempt does not leave an orphan on the platform.
    def create(attributes)
      client.surveys.create(**attributes)
    rescue Mitmachbox::ConnectionError => e
      found = Mitmachbox::FindCreatedSurveyService.call(surveys: client.surveys, title: attributes[:title])
      found || raise(e)
    end

    def client
      @client ||= Mitmachbox::Client.new(acting_user: @acting_user)
    end
end
