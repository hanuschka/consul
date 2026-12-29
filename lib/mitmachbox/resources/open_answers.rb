class Mitmachbox::Resources::OpenAnswers < Mitmachbox::Resources::Base
  # One page of free texts (citizen input, never to be cached or logged by the
  # caller). location "" means boxes without a place; nil keys are left out.
  def list(survey_id, question_id: nil, page: nil, source: nil, location: nil, language: nil, include_hidden: nil)
    client.get(
      base_path(survey_id),
      query: { question_id:, page:, source:, location:, language:, include_hidden: }.compact
    )
  end

  # Returns the changed item.
  def update(survey_id, id, hidden:)
    client.patch(member_path(survey_id, id), body: { hidden: })
  end

  def delete(survey_id, id)
    client.delete(member_path(survey_id, id))
  end

  def export_csv(survey_id, include_hidden: nil)
    client.get_raw(
      "#{base_path(survey_id)}/export",
      query: { include_hidden: }.compact,
      read_timeout: Mitmachbox::Client::DOWNLOAD_READ_TIMEOUT
    )
  end

  private

    def base_path(survey_id)
      "/surveys/#{segment(survey_id)}/open-answers"
    end

    def member_path(survey_id, id)
      "#{base_path(survey_id)}/#{segment(id)}"
    end
end
