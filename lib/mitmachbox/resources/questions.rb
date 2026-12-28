class Mitmachbox::Resources::Questions < Mitmachbox::Resources::Base
  def create(survey_id, version_id, prompt:, question_type:, required:,
             position: nil, condition_option_ids: nil, random_position: nil, random_options: nil)
    client.post(
      base_path(survey_id, version_id),
      body: { prompt:, question_type:, required:, position:, condition_option_ids:,
              random_position:, random_options: }.compact
    )
  end

  # Adds one of the platform's ready-made demographic questions with its
  # answer options (building_block: age, gender or occupation; address: sie or du).
  def insert_block(survey_id, version_id, building_block:, address:)
    client.post(base_path(survey_id, version_id), body: { building_block:, address: })
  end

  def update(survey_id, version_id, question_id, attributes)
    client.patch("#{base_path(survey_id, version_id)}/#{segment(question_id)}", body: attributes)
  end

  def delete(survey_id, version_id, question_id)
    client.delete("#{base_path(survey_id, version_id)}/#{segment(question_id)}")
  end

  def reorder(survey_id, version_id, question_ids:)
    client.put("#{base_path(survey_id, version_id)}/reorder", body: { question_ids: })
  end

  private

    def base_path(survey_id, version_id)
      "/surveys/#{segment(survey_id)}/versions/#{segment(version_id)}/questions"
    end
end
