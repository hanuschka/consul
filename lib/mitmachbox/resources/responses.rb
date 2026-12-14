class Mitmachbox::Resources::Responses < Mitmachbox::Resources::Base
  # confirmation ("consul_account"/"consul_verified"), access_code and language
  # are only sent when present.
  def create(survey_id, participant_key:, survey_version_id:, answers:, confirmation: nil, access_code: nil,
             language: nil, client_digest: nil)
    client.post("/surveys/#{segment(survey_id)}/responses",
      body: {
        participant_key: participant_key,
        survey_version_id: survey_version_id,
        answers: answers,
        confirmation: confirmation,
        access_code: access_code,
        language: language,
        client_digest: client_digest
      }.compact)
  end
end
