class ProjektEvaluations::AggregateStatistics < ApplicationService
  PHASE_COLLECTORS = {
    "ProjektPhase::ProposalPhase" => :collect_proposal_stats,
    "ProjektPhase::BudgetPhase" => :collect_budget_stats,
    "ProjektPhase::VotingPhase" => :collect_voting_stats,
    "ProjektPhase::CommentPhase" => :collect_comment_stats,
    "ProjektPhase::MitmachboxPhase" => :collect_mitmachbox_stats
  }.freeze

  # The one figure each phase type shows as its headline number: the key in the
  # stored phase stats and the label's locale key. Read by the evaluation view
  # (Adm::Projekts::EvaluationHelper#evaluation_phase_kpi_config) and by the
  # press content (Press::Content).
  PHASE_KPI_CONFIG = {
    "ProjektPhase::ProposalPhase" => {
      kpi_key: "proposals_count",
      kpi_label_key: "adm.projekts.projekts.evaluation.proposals",
      subtitle_key: "adm.projekts.projekts.evaluation.proposal_phase"
    },
    "ProjektPhase::VotingPhase" => {
      kpi_key: "participants_count",
      kpi_label_key: "adm.projekts.projekts.evaluation.participants",
      subtitle_key: "adm.projekts.projekts.evaluation.voting_phase"
    },
    "ProjektPhase::BudgetPhase" => {
      kpi_key: "investments_count",
      kpi_label_key: "adm.projekts.projekts.evaluation.investments",
      subtitle_key: "adm.projekts.projekts.evaluation.budget_phase"
    },
    "ProjektPhase::CommentPhase" => {
      kpi_key: "comments_count",
      kpi_label_key: "adm.projekts.projekts.evaluation.comments",
      subtitle_key: "adm.projekts.projekts.evaluation.comment_phase"
    },
    "ProjektPhase::MitmachboxPhase" => {
      kpi_key: "responses_total",
      kpi_label_key: "adm.projekts.projekts.evaluation.mitmachbox_responses",
      subtitle_key: "adm.projekts.projekts.evaluation.mitmachbox_phase"
    }
  }.each_value(&:freeze).freeze

  BUDGET_SEGMENTS = [
    { key: "accepting",
      metrics: %w[visible_proposals_count proposal_authors_count comments_count reported_proposals_count],
      demographics: true },
    { key: "reviewing",
      metrics: %w[pending_proposals_count approved_proposals_count rejected_proposals_count],
      demographics: false },
    { key: "selecting",
      metrics: %w[unique_supporters_count total_votes_count online_votes_count offline_votes_count],
      demographics: true },
    { key: "publishing_prices",
      metrics: %w[selected_proposals_count not_selected_proposals_count],
      demographics: false },
    { key: "balloting",
      metrics: %w[unique_voters_count total_votes_count weighted_votes_total weighted_votes_online weighted_votes_offline],
      demographics: true },
    { key: "finished",
      metrics: %w[winners_count],
      demographics: true }
  ].freeze

  def initialize(projekt)
    @projekt = projekt
  end

  # The totals of already collected phase entries, e.g. of a filtered list.
  # The plural forms of the PHASE_KPI_CONFIG labels, by the label key's last part.
  KPI_COUNT_SCOPE = "adm.projekts.projekts.evaluation.kpi_counts".freeze

  # The label of a phase type's headline figure for a count, in the singular for a 1.
  def self.kpi_label(phase_type, count)
    key = PHASE_KPI_CONFIG.fetch(phase_type)[:kpi_label_key]
    I18n.t("#{KPI_COUNT_SCOPE}.#{key.split('.').last}", count: count.to_i, default: I18n.t(key))
  end

  def self.totals_for(phases_data)
    new(nil).aggregate_totals(phases_data)
  end

  # The project level reads Mitmachbox phases from their stored row (written
  # by the phase generation just before), so a platform outage cannot fail the
  # whole project evaluation. call_for_phase reads the platform live.
  def call
    phases_data = collect_all_phases
    totals = aggregate_totals(phases_data)

    {
      totals: totals,
      phases: phases_data
    }
  end

  def call_for_phase(phase)
    collect_phase_data(phase)
  end

  def aggregate_totals(phases_data)
    total_participants = 0
    total_contributions = 0
    total_supports = 0

    phases_data.each do |phase|
      stats = phase[:stats] || {}
      total_participants += stats[:unique_participants].to_i + stats[:responses_total].to_i
      total_contributions += stats[:proposals_count].to_i +
                             stats[:investments_count].to_i +
                             stats[:comments_count].to_i +
                             stats[:open_text_count].to_i
      total_supports += stats[:supports_count].to_i
    end

    {
      total_participants: total_participants,
      total_contributions: total_contributions,
      total_supports: total_supports,
      phases_count: phases_data.size
    }
  end

  private

  def collect_all_phases
    @projekt
      .projekt_phases
      .active
      .includes(:projekt)
      .map { |phase| collect_phase_data(phase, stored_mitmachbox: true) }
      .compact
  end

  def collect_phase_data(phase, stored_mitmachbox: false)
    collector_method = PHASE_COLLECTORS[phase.type]
    return nil if collector_method.blank?

    base_data = {
      phase_id: phase.id,
      phase_type: phase.type,
      phase_title: phase.title,
      start_date: phase.start_date&.iso8601,
      end_date: phase.end_date&.iso8601,
      user_status: phase.user_status
    }

    stats =
      if stored_mitmachbox && phase.is_a?(ProjektPhase::MitmachboxPhase)
        stored_mitmachbox_stats(phase)
      else
        send(collector_method, phase)
      end

    base_data.merge(stats: stats)
  end

  def collect_proposal_stats(phase)
    proposals = phase.resources.base_selection
    supports = ActsAsVotable::Vote.where(
      votable_type: "Proposal",
      votable_id: proposals.select(:id),
      voter_type: "User",
      conditional: false
    )
    comments = Comment.where(
      commentable_type: "Proposal",
      commentable_id: proposals.select(:id),
      hidden_at: nil
    )

    online_votes = supports.count
    offline_votes = proposals.sum(:officing_bulk_votes)
    total_votes = online_votes + offline_votes

    top_proposals = proposals
      .order(cached_votes_up: :desc)
      .limit(20)
      .map do |p|
        {
          id: p.id,
          title: p.title,
          description: p.description.to_s.truncate(300),
          supports: p.cached_votes_up + p.officing_bulk_votes
        }
      end

    top_proposals = assign_ranks(top_proposals)

    proposals_count = proposals.count

    {
      proposals_count: proposals_count,
      proposal_authors_count: proposals.select(:author_id).distinct.count,
      supports_count: total_votes,
      online_votes_count: online_votes,
      offline_votes_count: offline_votes,
      unique_supporters_count: supports.select(:voter_id).distinct.count,
      comments_count: comments.count,
      unique_participants: count_proposal_participants(proposals, supports, comments),
      avg_supports_per_proposal: safe_average(total_votes, proposals_count),
      top_proposals: top_proposals
    }
  end

  def collect_budget_stats(phase)
    return {} if phase.budget.blank?

    investments = phase.budget.investments
    supports = ActsAsVotable::Vote.where(
      votable_type: "Budget::Investment",
      votable_id: investments.select(:id),
      voter_type: "User",
      conditional: false
    )

    top_investments = investments
      .order(cached_votes_up: :desc)
      .limit(20)
      .map do |investment|
        {
          id: investment.id,
          title: investment.title,
          description: investment.description.to_s.truncate(300),
          supports: investment.cached_votes_up.to_i + investment.physical_votes.to_i,
          winner: investment.winner?,
          selected: investment.selected?
        }
      end

    {
      investments_count: investments.count,
      supports_count: supports.count,
      unique_participants: supports.select(:voter_id).distinct.count,
      heading_price: phase.budget.heading&.price,
      currency_symbol: phase.budget.currency_symbol,
      top_investments: top_investments,
      budget_segments: collect_budget_segments(phase)
    }
  end

  def collect_budget_segments(phase)
    BUDGET_SEGMENTS.map do |segment|
      metrics = segment[:metrics].map do |metric_key|
        { key: metric_key, value: phase.stats["#{segment[:key]}_#{metric_key}"].to_i }
      end

      next nil if metrics.all? { |metric| metric[:value].zero? }

      data = { key: segment[:key], metrics: metrics }

      if segment[:demographics]
        data[:user_segments] =
          ProjektPhaseStats::UserSegmentsQuery.call(phase.segment_stats(segment[:key]))
      end

      data
    end.compact
  end

  def collect_voting_stats(phase)
    polls = phase.polls
    return {} if polls.empty?

    polls_data = polls.map { |poll| collect_single_poll(poll) }

    {
      polls_count: polls_data.size,
      participants_count: polls_data.sum { |p| p[:voters_count] },
      questions_count: polls_data.sum { |p| p[:questions_count] },
      open_text_count: polls_data.sum { |p| p[:open_text_count] },
      polls: polls_data
    }
  end

  def collect_single_poll(poll)
    voters_count = poll.voters.count
    visible_comments = poll.comments.where(hidden_at: nil)

    root_questions = poll.questions
      .root_questions
      .includes(
        :translations, :votation_type, :question_answers,
        rows: :translations,
        nested_questions: [:translations, :votation_type, :question_answers]
      )
      .order(:given_order)
      .to_a

    question_ids = root_questions.flat_map do |question|
      [question.id] + question.nested_questions.map(&:id)
    end

    vote_totals = build_answer_vote_totals(question_ids)
    open_answer_texts = build_open_answer_texts(question_ids, poll.show_open_answer_author_name?)

    questions_data = root_questions.map do |question|
      build_question_data(question, voters_count, vote_totals, open_answer_texts)
    end

    comment_entries = visible_comments
      .order(created_at: :asc)
      .pluck(:id, :body, :created_at)
      .map { |id, body, _created_at| { id: id, body: body.to_s } }

    {
      id: poll.id,
      name: poll.name,
      voters_count: voters_count,
      questions_count: questions_data.sum do |q|
        q[:nested_questions].present? && q[:vote_type] != "matrix" ? q[:nested_questions].size : 1
      end,
      open_text_count: comment_entries.size,
      open_text_entries: comment_entries,
      questions: questions_data
    }
  end

  def build_question_data(question, voters_count, vote_totals, open_answer_texts)
    return build_matrix_data(question, voters_count, vote_totals) if question.matrix_question?

    answers_data = question.question_answers.map do |answer|
      answer_count = answer_total_votes(answer, vote_totals)

      data = {
        id: answer.id,
        title: answer.title,
        count: answer_count,
        percentage: safe_percentage(answer_count, voters_count)
      }

      if answer.open_answer?
        data[:open_texts] = open_answer_texts[[question.id, answer.id]] || []
      end

      data
    end

    total_mentions = answers_data.sum { |a| a[:count] }
    vote_type = question.votation_type&.vote_type

    data = {
      id: question.id,
      title: question.title,
      vote_type: vote_type,
      max_votes: question.votation_type&.max_votes,
      answers: answers_data,
      total_responses: voters_count,
      total_mentions: total_mentions,
      average: rating_average(vote_type, answers_data),
      chart_type: detect_chart_type(vote_type, answers_data),
      verdict: detect_verdict(vote_type, answers_data)
    }

    if question.nested_questions.any?
      data[:nested_questions] = question.nested_questions.map do |nested_question|
        build_question_data(nested_question, voters_count, vote_totals, open_answer_texts)
      end
    end

    data
  end

  def build_matrix_data(question, voters_count, vote_totals)
    {
      id: question.id,
      title: question.title,
      vote_type: "matrix",
      max_votes: question.votation_type&.max_votes,
      answers: [],
      total_responses: voters_count,
      total_mentions: 0,
      average: nil,
      chart_type: nil,
      verdict: nil,
      nested_questions: question.rows.map { |row| build_matrix_row_data(question, row, voters_count, vote_totals) }
    }
  end

  def build_matrix_row_data(question, row, voters_count, vote_totals)
    vote_type = question.max_votes > 1 ? "multiple" : "unique"
    answers_data = question.question_answers.sort_by(&:given_order).map do |answer|
      count = vote_totals.votes_for(answer, row: row)

      { id: answer.id, row_id: row.id, title: answer.title, count: count,
        percentage: safe_percentage(count, voters_count) }
    end

    {
      id: "row-#{row.id}",
      row_id: row.id,
      title: row.title,
      vote_type: vote_type,
      max_votes: question.votation_type&.max_votes,
      answers: answers_data,
      total_responses: voters_count,
      total_mentions: answers_data.sum { |answer| answer[:count] },
      average: nil,
      chart_type: detect_chart_type(vote_type, answers_data),
      verdict: detect_verdict(vote_type, answers_data)
    }
  end

  def build_open_answer_texts(question_ids, show_author_name)
    return {} if question_ids.empty?

    scope = Poll::Answer
      .where(question_id: question_ids)
      .where.not(open_answer_text: [nil, ""])
      .order(created_at: :asc)

    if show_author_name
      scope = scope.includes(:author)
    end

    scope.group_by { |answer| [answer.question_id, answer.question_answer_id] }
      .transform_values do |records|
        records
          .reject { |record| record.open_answer_text.to_s.strip.blank? }
          .map do |record|
            {
              text: record.open_answer_text,
              author_name: show_author_name ? record.author&.username : nil,
              created_at: record.created_at&.iso8601
            }
          end
      end
  end

  def build_answer_vote_totals(question_ids)
    ::Polls::AnswerVoteTotals.call(question_ids)
  end

  def answer_total_votes(answer, vote_totals)
    vote_totals.votes_for(answer)
  end

  def rating_average(vote_type, answers)
    return nil if vote_type != "rating_scale"

    total = answers.sum { |a| a[:count].to_i }
    return nil if total.zero?

    weighted_sum = answers.each_with_index.sum do |answer, idx|
      (idx + 1) * answer[:count].to_i
    end

    (weighted_sum.to_f / total).round(2)
  end

  def detect_chart_type(vote_type, answers)
    return "scale" if vote_type == "rating_scale"
    return "multi" if vote_type == "multiple"
    return "bars" if answers.size < 2
    return "stacked" if answers.size == 2

    titles = answers.map { |a| a[:title].to_s.downcase }

    if answers.size == 3 && abstain_option?(titles)
      return "measure"
    end

    if answers.size == 3 && sentiment_like?(titles)
      return "donut"
    end

    "preference"
  end

  def abstain_option?(titles)
    titles.any? { |t| t.match?(/keine\s+angabe|k\.a\.|weiß\s+nicht|enthaltung|no\s+opinion/i) }
  end

  def sentiment_like?(titles)
    positive = titles.any? { |t| t.match?(/\bpositiv|\bpositive\b/i) }
    negative = titles.any? { |t| t.match?(/\bnegativ|\bnegative\b/i) }
    neutral = titles.any? { |t| t.match?(/\bneutral\b/i) }

    positive && negative && neutral
  end

  def detect_verdict(vote_type, answers)
    return nil if vote_type != "unique"
    return nil if answers.size < 2 || answers.size > 3

    ja = answers.find { |a| a[:title].to_s.match?(/\b(ja|yes|dafür|gut)\b/i) }
    nein = answers.find { |a| a[:title].to_s.match?(/\b(nein|no|dagegen|nicht)/i) }
    return nil if ja.nil? || nein.nil?

    ja_pct = ja[:percentage].to_f
    nein_pct = nein[:percentage].to_f

    if ja_pct >= 70
      { key: "clear_yes", color: "positive" }
    elsif ja_pct >= 55
      { key: "majority_yes", color: "positive" }
    elsif ja_pct >= 45
      { key: "slight_no", color: "neutral" }
    elsif nein_pct >= 70
      { key: "clear_no", color: "negative" }
    else
      { key: "majority_no", color: "negative" }
    end
  end

  def collect_comment_stats(phase)
    comments = phase.comments.where(hidden_at: nil)

    top_comments = comments
      .order(:created_at)
      .limit(30)
      .includes(:translations)
      .map { |comment| { id: comment.id, body: comment.body.to_s.truncate(400) } }

    {
      comments_count: comments.count,
      unique_commenters: comments.select(:user_id).distinct.count,
      top_comments: top_comments
    }
  end

  def collect_mitmachbox_stats(phase)
    Mitmachbox::EvaluationStats.call(phase)
  end

  def stored_mitmachbox_stats(phase)
    stored = phase.projekt_phase_evaluation&.data&.dig("stats")

    stored.is_a?(Hash) ? stored.deep_symbolize_keys : { linked: false, responses_total: 0 }
  end

  def assign_ranks(items)
    sorted = items.sort_by { |item| -item[:supports].to_i }

    prev_supports = nil
    current_rank = 0

    sorted.each_with_index do |item, idx|
      supports = item[:supports].to_i

      if supports != prev_supports
        current_rank = idx + 1
        prev_supports = supports
      end

      item[:rank] = current_rank
    end

    sorted
  end

  def count_proposal_participants(proposals, supports, comments)
    author_ids = proposals.select(:author_id).distinct.pluck(:author_id)
    voter_ids = supports.select(:voter_id).distinct.pluck(:voter_id)
    commenter_ids = comments.select(:user_id).distinct.pluck(:user_id)

    (author_ids + voter_ids + commenter_ids).uniq.compact.size
  end

  def safe_average(sum, count)
    return 0.0 if count.zero?

    (sum.to_f / count).round(1)
  end

  def safe_percentage(value, total)
    return 0.0 if total.zero?

    (value.to_f / total * 100).round(1)
  end
end
