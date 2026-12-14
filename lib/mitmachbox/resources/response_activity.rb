class Mitmachbox::Resources::ResponseActivity < Mitmachbox::Resources::Base
  DEFAULT_DAYS = 14

  # { "time_zone", "from", "to", "surveys" => [{ "survey_id", "counts" }], "devices" => [...], "total" }
  def find(days: DEFAULT_DAYS)
    client.get("/response-activity", query: { days: days })
  end
end
