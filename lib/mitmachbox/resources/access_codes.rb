class Mitmachbox::Resources::AccessCodes < Mitmachbox::Resources::Base
  # Summary: { "max", "total", "used", "used_device", "used_web", "batches" => [...] }
  def list(survey_id)
    client.get(base_path(survey_id))
  end

  def create(survey_id, count:)
    client.post(base_path(survey_id), body: { count: })
  end

  def destroy(survey_id, batch)
    client.delete("#{base_path(survey_id)}/#{segment(batch)}")
  end

  # Raw PDF bytes of one batch.
  def pdf(survey_id, batch)
    client.get_raw("#{base_path(survey_id)}/#{segment(batch)}/codes.pdf")
  end

  private

    def base_path(survey_id)
      "/surveys/#{segment(survey_id)}/access-codes"
    end
end
