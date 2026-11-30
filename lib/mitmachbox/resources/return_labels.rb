class Mitmachbox::Resources::ReturnLabels < Mitmachbox::Resources::Base
  # Nil while the assignment has no label yet (404 no_return_label). Any other
  # error, including a 404 for an unknown assignment, is raised.
  def find(assignment_id)
    client.get(base_path(assignment_id))
  rescue Mitmachbox::NotFoundError => e
    raise unless e.api_code == "no_return_label"

    nil
  end

  def create(assignment_id, shipper:)
    client.post(base_path(assignment_id), body: { shipper: shipper })
  end

  # Raw bytes. The platform renders the PDF and the QR code on request.
  def label_pdf(assignment_id) = download(assignment_id, "label.pdf")

  def qr_png(assignment_id) = download(assignment_id, "qr.png")

  private

    def base_path(assignment_id)
      "/assignments/#{segment(assignment_id)}/return-label"
    end

    def download(assignment_id, file)
      client.get_raw("#{base_path(assignment_id)}/#{file}", read_timeout: Mitmachbox::Client::DOWNLOAD_READ_TIMEOUT)
    end
end
