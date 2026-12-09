class Mitmachbox::Resources::Reports < Mitmachbox::Resources::Base
  # The report of a survey: the stored summary the platform computes, with
  # the pinned cross tabs. It carries no free texts: that is the platform's
  # contract for the integration channel, which this client does not enforce.
  def find(survey_id)
    client.get("/surveys/#{segment(survey_id)}/report")
  end

  # by is a lineage key of a question or "channel" (the place of the box).
  def crosstab(survey_id, question:, by:)
    client.get(
      "/surveys/#{segment(survey_id)}/report/crosstab",
      query: { question:, by: }
    )
  end

  # pairs: [{ question:, by: }]. Replaces the pinned list and returns the report.
  def pin_crosstabs(survey_id, pairs)
    client.put(
      "/surveys/#{segment(survey_id)}/report/pinned-crosstabs",
      body: { pinned_crosstabs: pairs }
    )
  end

  # Saves the key figures of a survey (up to four value/label pairs). approve
  # releases them for the result board; false keeps or returns them to draft.
  # Returns the report.
  def update_insights(survey_id, headline:, approve:)
    figures = Array(headline).map do |figure|
      figure = figure.to_h.with_indifferent_access
      { "value" => figure[:value], "label" => figure[:label] }
    end

    client.put(
      "/surveys/#{segment(survey_id)}/report/insights",
      body: { content: { headline: figures }, approve: approve ? true : false }
    )
  end
end
