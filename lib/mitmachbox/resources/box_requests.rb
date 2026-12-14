# Orders and loan extensions the organisation asks the operator for. The
# acting Consul admin is the requester; the platform mails the confirmation to
# the admin's email (422 email_required without one).
class Mitmachbox::Resources::BoxRequests < Mitmachbox::Resources::Base
  def list(page: 1, per_page: nil)
    client.get("/box-requests", query: { page:, per_page: }.compact)
  end

  def create(attributes)
    client.post("/box-requests", body: attributes)
  end
end
