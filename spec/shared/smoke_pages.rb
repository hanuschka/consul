module SmokePages
  PHASE_TYPES = %w[
    ArgumentPhase BudgetPhase CommentPhase DebatePhase EventPhase FormularPhase
    IframePhase LegislationPhase LivestreamPhase MilestonePhase MitmachboxPhase
    NewsfeedPhase PointOfInterestPhase ProjektNotificationPhase ProposalPhase
    QuestionPhase VotingPhase
  ].freeze

  PROCESSES = %w[
    debates proposals polls budgets legislation projekts
    deficiency_reports municipal_plans offers ideas
  ].freeze

  def self.routed_get_paths
    Rails.application.routes.routes.filter_map do |route|
      next unless route.verb == "GET"
      next if route.defaults[:controller].blank?

      path = route.path.spec.to_s.sub("(.:format)", "")
      next if path.include?("(") || path.include?("*")

      [path, route.required_parts]
    end.uniq
  end
end

RSpec.shared_context "with every process switched on" do
  before do
    SmokePages::PROCESSES.each { |process| set_setting("process.#{process}", "active") }
    set_setting("extended_feature.general.enable_projekt_events_page", true)
    allow(DtApi::Client).to receive(:new).and_raise(StandardError, "no DT API in test")
    allow(Mitmachbox).to receive(:configured?).and_return(false)
  end
end

RSpec.shared_context "with a projekt of every phase type" do
  let(:projekt) { create(:projekt) }
  let!(:phases) do
    SmokePages::PHASE_TYPES.to_h do |type|
      extra = type == "MitmachboxPhase" ? { mitmachbox_survey_id: 7 } : {}
      phase = "ProjektPhase::#{type}".constantize.create!(
        projekt: projekt, active: true, start_date: 1.week.ago, end_date: 1.week.from_now, **extra
      )

      [type, phase]
    end
  end
end
