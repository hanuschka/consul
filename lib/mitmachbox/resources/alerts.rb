class Mitmachbox::Resources::Alerts < Mitmachbox::Resources::Base
  # { "data" => [{ "kind", "key", "payload", "detected_at" }], "meta" => { "page", "total_pages" ... } }
  def list(page: 1, per_page: 50)
    client.get("/alerts", query: { page: page, per_page: per_page })
  end
end
