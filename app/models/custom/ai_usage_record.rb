class AiUsageRecord < ApplicationRecord
  UNKNOWN_FEATURE = "unknown".freeze

  FEATURES = %w[
    ai_analytics.poll_evaluation
    ai_analytics.poll_report
    ai_analytics.phase_stat_question
    ai_analytics.phase_summary
    ai_analytics.semantic_clustering
    ai_analytics.topic_clustering
    content_blocks.edit
    content_blocks.generate
    content_blocks.generate_with_prompt
    deficiency_reports.categorization
    deficiency_reports.management_report
    evaluation_statements.assign
    evaluation_statements.extract
    evaluation_statements.summary
    evaluation_statements.themes
    mitmachbox.easy_language
    mitmachbox.open_answer_themes
    mitmachbox.open_answer_tone
    mitmachbox.phase_key_findings
    mitmachbox.phase_short_summary
    mitmachbox.phase_stat_question
    mitmachbox.tafel_draft
    mitmachbox.translate
    press.amtsblatt
    press.press_release
    press.social_post
    projekt_evaluations.ai_project_summary
    projekt_evaluations.phase_key_findings
    projekt_evaluations.phase_short_summary
    projekt_evaluations.project_content_summary
    projekt_evaluations.proposal_phase_summary
    projekt_evaluations.voting_phase_summary
    projekt_imports.chat_response
    projekt_imports.process
    projekt_imports.resolve_content_block_html
    poll_question_imports.generate
    projekts.banner_image_prompt
    proposal_ai_draft.content_safety
    proposal_ai_draft.evaluate_criteria
    proposal_ai_draft.evaluate_two_tier
    proposal_ai_draft.generate_draft
    whatsapp.assistant
    whatsapp.bot_copy
    whatsapp.reply_language
    whatsapp.voice_transcription
    similar_contributions.embed
    similar_contributions.find_for_additional_projekts
    similar_contributions.find_for_phase
    similar_contributions.find_for_projekt
  ].push(UNKNOWN_FEATURE).freeze

  COST_COMPONENT_COLUMNS = RubyLLM::Cost::COMPONENTS.to_h do |component|
    [component, :"cost_#{component}"]
  end.freeze

  COUNTER_COLUMNS = (
    %i[
      request_count unpriced_request_count failed_request_count
      input_tokens output_tokens cache_read_tokens cache_write_tokens
      thinking_tokens audio_seconds cost_total
    ] + COST_COMPONENT_COLUMNS.values
  ).freeze

  validates :period_month, presence: true
  validates :feature, presence: true
  validates :provider, presence: true
  validates :model, presence: true

  scope :for_period, ->(month) { where(period_month: month) }
  scope :since, ->(month) { where(period_month: month..) }

  def self.known_feature(label)
    FEATURES.include?(label.to_s) ? label.to_s : UNKNOWN_FEATURE
  end

  def self.period_month_for(time)
    time.to_date.beginning_of_month
  end

  def self.current_period_month
    period_month_for(Time.current)
  end

  def self.cost_counters(cost)
    amounts = cost.to_h

    return {} if !amounts.key?(:total)

    component_costs = COST_COMPONENT_COLUMNS.to_h do |component, column|
      [column, amounts.fetch(component, 0)]
    end

    { cost_total: amounts[:total], **component_costs }
  end
end
