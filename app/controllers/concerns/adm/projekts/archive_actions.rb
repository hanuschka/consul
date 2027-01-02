# The archive PDF of a project: its public page as one document to file. Included by
# ProjektsController, which sets @projekt (find_projekt). Whoever may manage the project may
# download it.
module Adm::Projekts::ArchiveActions
  extend ActiveSupport::Concern

  def archive_pdf
    authorize [:adm, :projekts, @projekt], :show?

    archive = PdfServices::ProjektArchive.new(
      @projekt,
      page_url: @projekt.page ? page_url(@projekt.page.slug) : projekt_url(@projekt),
      base_url: request.base_url
    )

    send_data PdfServices::ProjektArchivePdf.new(archive, archive_html(archive)).call,
              filename: archive.filename, type: "application/pdf", disposition: "attachment"
  rescue *PdfServices::ProjektArchive::RENDERER_ERRORS => e
    Sentry.capture_exception(e, extra: { projekt_id: @projekt.id, stage: "archive_pdf" }) if defined?(Sentry)

    render json: { error: "renderer_unavailable" }, status: :service_unavailable
  end

  private

    def archive_html(archive)
      render_to_string(template: "adm/projekts/projekts/archive/pdf", layout: "pdf_archive",
                       locals: { archive: archive })
    end
end
