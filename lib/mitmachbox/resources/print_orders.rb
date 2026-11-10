class Mitmachbox::Resources::PrintOrders < Mitmachbox::Resources::Base
  # The platform renders the print PDF (Chrome up to 45 seconds, then
  # Ghostscript) before it stores the order and answers; its proxy waits 150.
  CREATE_READ_TIMEOUT = 150

  # { "data" => [orders], "options" => { prices, labels ... } }. Prices and
  # labels come from the platform, never from Consul.
  def list(project_id)
    client.get(base_path(project_id))
  end

  def create(project_id, attributes)
    client.post(base_path(project_id), body: attributes, read_timeout: CREATE_READ_TIMEOUT)
  end

  private

    def base_path(project_id)
      "/projects/#{segment(project_id)}/print-orders"
    end
end
