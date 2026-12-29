class Mitmachbox::Resources::ProjectResults < Mitmachbox::Resources::Base
  # The results of a project: the surveys they draw on, the result board
  # (Ergebnis-Tafel or -Folie) built from the approved key figures, and the
  # pictures made from it.
  def find(project_id)
    client.get(results_path(project_id))
  end

  # survey_ids: the surveys of the project whose key figures feed the board.
  def update_sources(project_id, survey_ids)
    client.put("#{results_path(project_id)}/sources", body: { survey_ids: })
  end

  def result_tafel(project_id)
    client.get("#{results_path(project_id)}/result-tafel")
  end

  def update_result_tafel(project_id, content:)
    client.put("#{results_path(project_id)}/result-tafel", body: { content: })
  end

  def social_graphics(project_id)
    client.get("#{results_path(project_id)}/social-graphics")
  end

  # Raw PDF / PNG bytes. The platform renders them on request, so they wait
  # longer for the answer than the other calls.
  def result_tafel_pdf(project_id) = download(project_id, "result-tafel.pdf")

  def result_foil_pdf(project_id) = download(project_id, "ergebnis-folie.pdf")

  def result_tafel_png(project_id) = download(project_id, "result-tafel.png")

  # variant: the key of one entry of #social_graphics. backdrop picks the
  # street scene behind the board; left out, the platform chooses.
  def social_graphic_png(project_id, variant, backdrop: nil)
    query = backdrop.present? ? { backdrop: } : nil

    download(project_id, "social-graphics/#{segment(variant)}.png", query:)
  end

  private

    def results_path(project_id)
      "/projects/#{segment(project_id)}/results"
    end

    def download(project_id, file, query: nil)
      options = { read_timeout: Mitmachbox::Client::DOWNLOAD_READ_TIMEOUT }
      options[:query] = query if query

      client.get_raw("#{results_path(project_id)}/#{file}", **options)
    end
end
