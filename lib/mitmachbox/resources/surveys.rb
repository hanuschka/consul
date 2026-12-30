class Mitmachbox::Resources::Surveys < Mitmachbox::Resources::Base
  BASE_PATH = "/surveys".freeze

  def create(title:, description: nil, project: nil, starts_on: nil, ends_on: nil)
    client.post(BASE_PATH, body: { title:, description:, project:, starts_on:, ends_on: }.compact)
  end

  def find(survey_id)
    client.get("#{BASE_PATH}/#{segment(survey_id)}")
  end

  # The organisation's newest drafts, one page ({ "data" => [...], "meta" => ... }).
  # Mitmachbox::FindCreatedSurveyService looks there for a survey whose
  # creation timed out.
  def latest_drafts
    client.get(BASE_PATH, query: { state: "draft", per_page: 50 })
  end

  # A platform copy of the survey with its questions, filed under the given
  # project. Refused with 403 foreign_project unless the source belongs to this
  # integration.
  def copy(survey_id, project:, title: nil)
    client.post("#{BASE_PATH}/#{segment(survey_id)}/copy", body: { project:, title: }.compact)
  end

  # The next round of a survey series: a new platform draft in the same project
  # with the questions of the published version, authored by the acting user.
  # Refused with 409 round_exists (details.latest_round_id) when a later round
  # exists, 409 conflict without a published version, 422 consul_survey for a
  # survey that was not created from Consul, 403 foreign_project.
  # The plain 409 conflict carries no code of its own: the platform's
  # Survey#start_round! raises Api::Errors::Conflict "No published version to
  # continue" with the default code, so callers tell it from the other 409s by
  # the call they made (mitmachbox-consul api/app/models/survey.rb).
  def start_round(survey_id, title:)
    client.post("#{BASE_PATH}/#{segment(survey_id)}/rounds", body: { title: })
  end

  # Drops a round that was never published and has no answers. Refused with 409
  # round_not_discardable otherwise.
  def discard_round(survey_id)
    client.delete("#{BASE_PATH}/#{segment(survey_id)}/round")
  end

  def update(survey_id, attributes)
    client.patch("#{BASE_PATH}/#{segment(survey_id)}", body: attributes)
  end

  # Duplicate protection lives on the survey's project; only the given values
  # are sent. Refused with 422 duplicate_protection_locked while the survey runs.
  def update_protection(survey_id, duplicate_protection: nil, count_unconfirmed: nil)
    client.put("#{BASE_PATH}/#{segment(survey_id)}/protection",
               body: { duplicate_protection:, count_unconfirmed: }.compact)
  end

  def update_state(survey_id, state)
    client.put("#{BASE_PATH}/#{segment(survey_id)}/state", body: { state: })
  end
end
