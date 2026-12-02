class Mitmachbox::Resources::PrintOrders < Mitmachbox::Resources::Base
  # The platform renders the print PDF (Chrome up to 45 seconds, then
  # Ghostscript) before it stores the order and answers; its proxy waits 150.
  CREATE_READ_TIMEOUT = 150

  # { "data" => [orders], "options" => { prices, labels ... } }. Prices and
  # labels come from the platform, never from Consul.
  def list(project_id)
    client.get(base_path(project_id))
  end

  # The orders of the whole organisation, newest first, PER_PAGE at a time,
  # { "data", "meta" }; the meta carries a summary of all of them (open, this
  # year, net sum), each order the survey ids of its project. The platform
  # shows the integration only the orders of its own projects. `status`
  # narrows the page, never the summary.
  PER_PAGE = 25

  def list_all(page: 1, status: nil)
    query = { page: page, per_page: PER_PAGE }
    query[:status] = status if status
    client.get("/print-orders", query: query)
  end

  def create(project_id, attributes)
    client.post(base_path(project_id), body: attributes, read_timeout: CREATE_READ_TIMEOUT)
  end

  private

    def base_path(project_id)
      "/projects/#{segment(project_id)}/print-orders"
    end
end
