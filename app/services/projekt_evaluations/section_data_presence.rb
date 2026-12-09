module ProjektEvaluations::SectionDataPresence
  MITMACHBOX_PHASE_TYPE = "ProjektPhase::MitmachboxPhase".freeze

  def self.has_data?(phase_data, section_key)
    phase_data ||= {}

    if (phase_data["phase_type"] || phase_data[:phase_type]) == MITMACHBOX_PHASE_TYPE
      return mitmachbox_has_data?(phase_data.with_indifferent_access, section_key)
    end

    full = phase_data["full_stats"] || {}
    any_positive = ->(data) { ((data || {})["values"] || []).any? { |value| value.to_i > 0 } }

    case section_key.to_s
    when "timeline"
      (full["timeline"] || {})["total_submissions"].to_i > 0
    when "label_sentiment"
      label_sentiment = full["label_sentiment"] || {}

      any_positive.call(label_sentiment["labels"]) || any_positive.call(label_sentiment["sentiments"])
    when "user_segments"
      segments = full["user_segments"] || {}

      any_positive.call(segments["gender"]) ||
        any_positive.call(segments["age"]) ||
        any_positive.call(segments["geozone"]) ||
        (segments["individual_groups"] || []).any? { |group| any_positive.call(group) }
    when "heatmap"
      ((full["heatmap"] || {})["coordinates"] || []).any?
    when "ranking"
      ((phase_data["stats"] || {})["top_proposals"] || []).any?
    when "key_findings"
      (phase_data["key_findings"] || []).any?
    when "topic_clustering", "semantic_clustering"
      clustering = (phase_data["ai_stats"] || {})[section_key.to_s] || {}
      categories = clustering.is_a?(Array) ? clustering : clustering.values

      categories.any?
    else
      true
    end
  end

  # The stored stats of a Mitmachbox phase (see Mitmachbox::EvaluationStats),
  # read tolerantly: a missing key counts as empty.
  def self.mitmachbox_has_data?(phase_data, section_key)
    stats = phase_data["stats"] || {}
    results = stats["results"] || {}
    report = stats["report"] || {}
    positive = ->(value) { value.to_i > 0 }

    case section_key.to_s
    when "kpis"
      stats["linked"] == true
    when "timeline"
      Mitmachbox::RunDays.call(results)[:counts].any?(&positive)
    when "channels"
      Array(results["channels"]).any? { |channel| positive.call(channel["count"]) }
    when "hours"
      Array((report["hourly"] || {})["channels"]).any? { |channel| Array(channel["counts"]).any?(&positive) }
    when "languages"
      Array(results["languages"]).count { |language| positive.call(language["count"]) } >= 2
    when "questions"
      Array(results["questions"]).any? && positive.call(stats["responses_total"])
    when "crosstabs"
      Array(report["crosstabs"]).any?
    when "rounds"
      comparison = report["comparison"]

      comparison.is_a?(Hash) && Array(comparison["rounds"]).size >= 2
    when "open_responses"
      positive.call(stats["open_text_count"])
    when "key_findings"
      Array(phase_data["key_findings"]).any?
    when "open_answer_themes"
      mitmachbox_open_answer_themes?(phase_data["open_answer_themes"])
    else
      false
    end
  end

  # The stored themes of the free texts: there is something to show (the PDF
  # section) once a tone is stored or a question carries at least one theme.
  # Questions left out for too few texts alone are not worth a section; the
  # KI tab shows them next to a tone or themes.
  def self.mitmachbox_open_answer_themes?(themes)
    return false if !themes.is_a?(Hash)

    themes = themes.with_indifferent_access
    return true if themes[:tone].to_s.strip.present?

    questions = themes[:questions]
    return false if !questions.is_a?(Array)

    questions.any? do |question|
      question.is_a?(Hash) && question.with_indifferent_access[:themes].is_a?(Array) &&
        question.with_indifferent_access[:themes].any? { |theme| theme.is_a?(Hash) }
    end
  end
end
