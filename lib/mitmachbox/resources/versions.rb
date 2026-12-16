class Mitmachbox::Resources::Versions < Mitmachbox::Resources::Base
  def create(survey_id)
    client.post("/surveys/#{segment(survey_id)}/versions", body: {})
  end

  def publish(survey_id, version_id)
    client.post("/surveys/#{segment(survey_id)}/versions/#{segment(version_id)}/publish", body: {})
  end

  def find(survey_id, version_id)
    client.get("/surveys/#{segment(survey_id)}/versions/#{segment(version_id)}")
  end

  def update_languages(survey_id, version_id, languages)
    client.patch("/surveys/#{segment(survey_id)}/versions/#{segment(version_id)}", body: { languages: languages })
  end

  def review_easy_language(survey_id, version_id)
    client.post("/surveys/#{segment(survey_id)}/versions/#{segment(version_id)}/easy-language-review", body: {})
  end

  def withdraw_easy_language_review(survey_id, version_id)
    client.delete("/surveys/#{segment(survey_id)}/versions/#{segment(version_id)}/easy-language-review")
  end
end
