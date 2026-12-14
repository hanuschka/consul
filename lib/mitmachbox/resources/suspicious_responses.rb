class Mitmachbox::Resources::SuspiciousResponses < Mitmachbox::Resources::Base
  # Clusters of identical responses: online (same day, connection and
  # browser) and on boxes (same answers in quick succession).
  def find(survey_id)
    client.get(base_path(survey_id))
  end

  # Deletes all but the first response of each cluster. Answers with
  # { "removed" => n }.
  def remove(survey_id)
    client.delete(base_path(survey_id))
  end

  private

    def base_path(survey_id)
      "/surveys/#{segment(survey_id)}/suspicious-responses"
    end
end
