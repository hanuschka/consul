class Mitmachbox::Resources::PreviewLinks < Mitmachbox::Resources::Base
  # => { "url" => "https://…" }
  def find(survey_id)
    client.get("/surveys/#{segment(survey_id)}/preview-link")
  end
end
