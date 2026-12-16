# The survey a create or copy request made on the platform although Consul
# got no answer (Mitmachbox::ConnectionError): the platform may have stored it
# before the timeout. The title Consul sends ends in "(#<phase id>)"
# (Mitmachbox::SurveyAttributes#title), so a draft among the organisation's
# newest with exactly that title that no phase carries yet is the one this
# request made. Returns its Hash, or nil when there is none or the drafts
# cannot be read.
class Mitmachbox::FindCreatedSurveyService < ApplicationService
  def initialize(surveys:, title:)
    @surveys = surveys
    @title = title
  end

  def call
    drafts = @surveys.latest_drafts
    survey = Array(drafts.is_a?(Hash) ? drafts["data"] : nil).find do |entry|
      entry.is_a?(Hash) && entry["id"].present? && entry["title"] == @title
    end
    return if survey.nil?
    return if bound?(survey)

    survey
  rescue Mitmachbox::Error
    nil
  end

  private

    def bound?(survey)
      ProjektPhase.exists?(type: "ProjektPhase::MitmachboxPhase", mitmachbox_survey_id: survey["id"].to_s)
    end
end
