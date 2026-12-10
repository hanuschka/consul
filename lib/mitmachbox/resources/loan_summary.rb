class Mitmachbox::Resources::LoanSummary < Mitmachbox::Resources::Base
  # { "year", "responses_count", "next_return", "return_labels_available", "costs" }
  def find(year:)
    client.get("/loan-summary", query: { year: year })
  end
end
