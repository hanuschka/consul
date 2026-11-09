class Mitmachbox::CreateRemoteSurveyService < ApplicationService
  TITLE_MAX_LENGTH = Mitmachbox::SurveyAttributes::TITLE_MAX_LENGTH

  def initialize(projekt_phase:, acting_user:)
    @projekt_phase = projekt_phase
    @acting_user = acting_user
  end

  def call
    survey = client.surveys.create(**Mitmachbox::SurveyAttributes.new(@projekt_phase).to_h)

    @projekt_phase.update_columns(mitmachbox_survey_id: survey["id"].to_s)

    survey
  end

  private

    def client
      @client ||= Mitmachbox::Client.new(acting_user: @acting_user)
    end
end
