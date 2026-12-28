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

  # Raw PDF bytes of one batch. The slips name online_url as where to type
  # the code online, or no address without one: never the platform's own
  # survey page, which is not a Consul client's channel.
  def pdf(survey_id, batch, online_url: nil)
    query = online_url.present? ? { online_url: } : { online: false }
    client.get_raw("#{base_path(survey_id)}/#{segment(batch)}/codes.pdf", query:)
  end

  private

    def base_path(survey_id)
      "/surveys/#{segment(survey_id)}/access-codes"
    end
end
