class Mitmachbox::Resources::PrintOrders < Mitmachbox::Resources::Base
  # { "data" => [orders], "options" => { prices, labels ... } }. Prices and
  # labels come from the platform, never from Consul.
  def list(project_id)
    client.get(base_path(project_id))
  end

  def create(project_id, attributes)
    client.post(base_path(project_id), body: attributes)
  end

  private

    def base_path(project_id)
      "/projects/#{segment(project_id)}/print-orders"
    end
end
