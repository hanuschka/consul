class Mitmachbox::Resources::Results < Mitmachbox::Resources::Base
  # The platform's filters: source is "web" or "device"; location only goes
  # with source "device" and an empty string means boxes without a place;
  # basis is "all" or "confirmed". nil keys are left out, "" is sent.
  def find(survey_id, source: nil, location: nil, language: nil, basis: nil)
    client.get(
      "/surveys/#{segment(survey_id)}/results",
      query: { source:, location:, language:, basis: }.compact
    )
  end

  def export_csv(survey_id)
    client.get_raw(
      "/surveys/#{segment(survey_id)}/results/export",
      read_timeout: Mitmachbox::Client::DOWNLOAD_READ_TIMEOUT
    )
  end
end
