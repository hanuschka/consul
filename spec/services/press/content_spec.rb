require "rails_helper"
require "mitmachbox/error"

# The numbers and texts behind the „Presse & Veröffentlichung“ tab: prefilled
# from the stored project evaluation (never recomputed) and, for Mitmachbox
# phases, from the platform's approved key figures. Saved content wins.
describe Press::Content do
  let(:projekt) { create(:projekt) }
  let(:evaluation_status) { :completed }
  let(:total_participants) { 3 }
  let!(:evaluation) do
    projekt.create_projekt_evaluation!(
      status: evaluation_status, generated_at: Time.current,
      data: { "totals" => { "total_participants" => total_participants } }
    )
  end

  let(:reports_resource) { instance_double(Mitmachbox::Resources::Reports, find: platform_report) }
  let(:client) { instance_double(Mitmachbox::Client, reports: reports_resource) }
  let(:platform_report) { { "insights" => { "status" => "none" } } }
  let(:approved_report) do
    { "insights" => { "status" => "approved",
                      "content" => { "headline" => [{ "value" => "412", "label" => "Teilnahmen" },
                                                    { "value" => "73 %", "label" => "wollen mehr Schatten" }] } } }
  end

  subject(:content) { described_class.new(projekt) }

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
  end

  around { |example| I18n.with_locale(:de) { example.run } }

  def voting_type
    %i[projekt_phase voting_phase]
  end

  def add_phase(factory, order, stats = {}, attributes = {})
    phase = create(*Array(factory), { projekt: projekt, active: true, given_order: order, phase_tab_name: "Phase #{order}",
                              start_date: Date.new(2026, 3, order), end_date: Date.new(2026, 4, order) }.merge(attributes))
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed,
      data: { "phase_id" => phase.id, "phase_type" => phase.type, "phase_title" => phase.title,
              "stats" => stats.stringify_keys }
    )
    phase
  end

  describe "evaluable phases" do
    it "lists active phases of a supported type with a phase evaluation, ordered by given_order" do
      second = add_phase(:proposal_phase, 2, proposals_count: 5)
      first = add_phase(:budget_phase, 1, investments_count: 8)
      add_phase(:proposal_phase, 3, { proposals_count: 1 }, active: false)
      create(:proposal_phase, projekt: projekt, active: true, given_order: 4)
      other_type = add_phase(:point_of_interest_phase, 5, {})

      expect(content.selectable_phases).to eq([first, second])
      expect(content.selectable_phases).not_to include(other_type)
    end

    it "is empty without an evaluation that was ever completed" do
      projekt.projekt_evaluation.update!(status: :processing, generated_at: nil)
      add_phase(:proposal_phase, 1, proposals_count: 5)

      expect(described_class.new(projekt).selectable_phases).to eq([])
      expect(described_class.new(projekt).evaluation_ready?).to be(false)
    end

    # M3: a regeneration resets the evaluation to pending/processing and clears
    # its totals, but keeps the phase rows of the last completed run.
    %i[pending processing failed].each do |status|
      it "keeps the phases of the last completed run while the evaluation is #{status}" do
        phase = add_phase(:proposal_phase, 1, proposals_count: 5, unique_participants: 4)
        projekt.projekt_evaluation.update!(status: status, data: {})

        fresh = described_class.new(projekt)

        expect(fresh.evaluation_ready?).to be(true)
        expect(fresh.selectable_phases).to eq([phase])
        expect(fresh.participants_total).to eq(4)
      end
    end

    it "is empty for a projekt without any evaluation" do
      other = described_class.new(create(:projekt))

      expect(other.selectable_phases).to eq([])
      expect(other.evaluation_ready?).to be(false)
      expect(other.participants_total).to eq(0)
    end
  end

  describe "#evaluation_ready?" do
    it "needs a completed evaluation with an evaluable phase" do
      expect(content.evaluation_ready?).to be(false)

      add_phase(:proposal_phase, 1, proposals_count: 5)

      expect(described_class.new(projekt).evaluation_ready?).to be(true)
    end
  end

  describe "#selected_phases" do
    let!(:first) { add_phase(:proposal_phase, 1, proposals_count: 5) }
    let!(:second) { add_phase(voting_type, 2, participants_count: 9) }

    it "is every evaluable phase while nothing is stored" do
      expect(content.selected_phases.map(&:id)).to eq([first.id, second.id])
    end

    it "follows the stored selection in phase order" do
      ProjektPressSetting.create!(projekt: projekt, phase_ids: [second.id])

      expect(described_class.new(projekt).selected_phases.map(&:id)).to eq([second.id])
    end

    it "drops a phase that was deactivated or deleted since" do
      ProjektPressSetting.create!(projekt: projekt, phase_ids: [first.id, second.id, 0])
      first.update!(active: false)

      expect(described_class.new(projekt).selected_phases.map(&:id)).to eq([second.id])

      second.destroy!

      expect(described_class.new(projekt).selected_phases).to eq([])
    end
  end

  describe "#select_phases!" do
    let!(:first) { add_phase(:proposal_phase, 1, proposals_count: 5) }
    let!(:second) { add_phase(voting_type, 2, participants_count: 9) }

    it "stores the ids in phase order" do
      content.select_phases!([second.id.to_s, first.id])

      expect(ProjektPressSetting.for(projekt).phase_ids).to eq([first.id, second.id])
    end

    it "drops ids outside the selectable phases" do
      foreign = create(:proposal_phase, projekt: create(:projekt), active: true)

      content.select_phases!([second.id, foreign.id, 0])

      expect(ProjektPressSetting.for(projekt).phase_ids).to eq([second.id])
      expect(content.selected_phases.map(&:id)).to eq([second.id])
    end

    it "refuses an empty list" do
      expect { content.select_phases!([]) }.to raise_error(described_class::EmptySelection)
      expect { content.select_phases!(nil) }.to raise_error(described_class::EmptySelection)
    end

    it "refuses a list without a single selectable phase and keeps the old selection" do
      content.select_phases!([first.id])

      expect { content.select_phases!([0]) }.to raise_error(described_class::EmptySelection)
      expect(ProjektPressSetting.for(projekt).phase_ids).to eq([first.id])
    end
  end

  # I1: the selected phases' own participant counts, never the project total
  # (which ignores the selection and counts voting and comment phases as 0).
  describe "#participants_total" do
    let(:total_participants) { 999 }

    it "sums each selected phase's own participant key" do
      add_phase(:proposal_phase, 1, proposals_count: 5, unique_participants: 3)
      add_phase(:budget_phase, 2, investments_count: 2, unique_participants: 4)
      add_phase(voting_type, 3, participants_count: 9)
      add_phase(:projekt_phase, 4, { comments_count: 30, unique_commenters: 7 }, type: "ProjektPhase::CommentPhase")
      add_phase(:mitmachbox_phase, 5, responses_total: 40)

      fresh = described_class.new(projekt)

      expect(fresh.participants_total).to eq(3 + 4 + 9 + 7 + 40)
      expect(fresh.participations?).to be(true)
    end

    it "counts the participants of a poll-only project" do
      add_phase(voting_type, 1, participants_count: 9, polls_count: 1)

      fresh = described_class.new(projekt)

      expect(fresh.participants_total).to eq(9)
      expect(fresh.participations?).to be(false)
    end

    it "follows the phase selection" do
      proposal = add_phase(:proposal_phase, 1, proposals_count: 5, unique_participants: 3)
      add_phase(voting_type, 2, participants_count: 9)
      ProjektPressSetting.create!(projekt: projekt, phase_ids: [proposal.id])

      fresh = described_class.new(projekt)

      expect(fresh.participants_total).to eq(3)
      expect(fresh.participations?).to be(false)
    end

    it "is a count of people while only one selected phase counts anybody" do
      add_phase(:proposal_phase, 1, proposals_count: 5, unique_participants: 3)
      add_phase(voting_type, 2, participants_count: 0)

      expect(described_class.new(projekt).participations?).to be(false)
    end

    it "reads a count stored as digits and ignores anything else" do
      add_phase(:proposal_phase, 1, proposals_count: 5, unique_participants: " 12 ")
      add_phase(voting_type, 2, participants_count: "viele")

      expect(described_class.new(projekt).participants_total).to eq(12)
    end

    it "is 0 without selected phases" do
      expect(content.participants_total).to eq(0)
      expect(content.participations?).to be(false)
    end
  end

  describe "#period" do
    it "spans the selected phases" do
      add_phase(:proposal_phase, 1, proposals_count: 5)
      add_phase(voting_type, 3, participants_count: 9)

      expect(content.period).to eq([Date.new(2026, 3, 1), Date.new(2026, 4, 3)])
    end

    it "is nil without selected phases or without dates" do
      expect(content.period).to be_nil

      add_phase(:proposal_phase, 1, { proposals_count: 5 }, start_date: nil, end_date: nil)

      expect(described_class.new(projekt).period).to be_nil
    end
  end

  describe "#values" do
    context "without a completed evaluation" do
      let(:evaluation_status) { :processing }

      it "is the empty skeleton" do
        evaluation.update!(generated_at: nil)
        add_phase(:proposal_phase, 1, proposals_count: 5)

        expect(described_class.new(projekt).values).to eq(
          "headline" => "", "dank" => "", "kennzahlen" => [], "naechste_schritte" => ""
        )
        expect(described_class.new(projekt).saved?).to be(false)
      end
    end

    context "with a completed evaluation" do
      let(:proposal_participants) { 3 }
      let(:voting_participants) { 9 }

      let!(:proposal) { add_phase(:proposal_phase, 1, proposals_count: 5, unique_participants: proposal_participants) }
      let!(:voting) { add_phase(voting_type, 2, participants_count: voting_participants) }

      it "prefills headline, Dank (participations of several phases), one figure per phase and an empty next-steps text" do
        values = described_class.new(projekt).values

        expect(values).to eq(
          "headline" => "Das haben Sie gesagt",
          "dank" => "Danke für 12 Teilnahmen!",
          "kennzahlen" => [{ "value" => "5", "label" => "Vorschläge" }, { "value" => "9", "label" => "Teilnehmende" }],
          "naechste_schritte" => ""
        )
        expect(described_class.new(projekt).saved?).to be(false)
      end

      it "counts people when one phase is selected" do
        ProjektPressSetting.create!(projekt: projekt, phase_ids: [voting.id])

        expect(described_class.new(projekt).values["dank"]).to eq("Danke! 9 Menschen haben mitgemacht.")
      end

      context "with a single participant" do
        let(:voting_participants) { 0 }
        let(:proposal_participants) { 1 }

        it "uses the singular" do
          expect(described_class.new(projekt).values["dank"]).to eq("Danke! 1 Mensch hat mitgemacht.")
        end
      end

      context "without participants" do
        let(:proposal_participants) { 0 }
        let(:voting_participants) { 0 }

        it "leaves the Dank empty" do
          expect(described_class.new(projekt).values["dank"]).to eq("")
        end
      end

      it "reads only the stored evaluation, never the live statistics" do
        allow(ProjektEvaluations::AggregateStatistics).to receive(:call)
        allow(ProjektEvaluations::AggregateStatistics).to receive(:new)

        described_class.new(projekt).values

        expect(ProjektEvaluations::AggregateStatistics).not_to have_received(:call)
        expect(ProjektEvaluations::AggregateStatistics).not_to have_received(:new)
      end

      it "returns saved content instead of the prefill" do
        described_class.new(projekt).save!(
          "headline" => "Eigene Zeile", "dank" => "", "kennzahlen" => [{ "value" => "1", "label" => "Eins" }],
          "naechste_schritte" => "Im Herbst"
        )

        fresh = described_class.new(projekt)

        expect(fresh.saved?).to be(true)
        expect(fresh.values).to eq(
          "headline" => "Eigene Zeile", "dank" => "", "kennzahlen" => [{ "value" => "1", "label" => "Eins" }],
          "naechste_schritte" => "Im Herbst"
        )
      end

      it "returns saved content even when the evaluation is not ready any more" do
        described_class.new(projekt).save!("headline" => "Eigene Zeile")
        evaluation.update!(status: :processing)

        expect(described_class.new(projekt).values).to include("headline" => "Eigene Zeile", "kennzahlen" => [])
      end
    end

    it "follows the phase selection" do
      add_phase(:proposal_phase, 1, proposals_count: 5)
      voting = add_phase(voting_type, 2, participants_count: 9)
      described_class.new(projekt).select_phases!([voting.id])

      expect(described_class.new(projekt).values["kennzahlen"]).to eq([{ "value" => "9", "label" => "Teilnehmende" }])
    end

    it "keeps at most four figures" do
      add_phase(:proposal_phase, 1, proposals_count: 1)
      add_phase(voting_type, 2, participants_count: 2)
      add_phase(:budget_phase, 3, investments_count: 3)
      add_phase(:projekt_phase, 4, { comments_count: 4 }, type: "ProjektPhase::CommentPhase")
      add_phase(:proposal_phase, 5, proposals_count: 5)

      fresh = described_class.new(projekt)

      expect(fresh.values["kennzahlen"].size).to eq(4)
      expect(fresh.figure_options.size).to eq(6)
    end

    # 105: the phase's own figure follows the count
    it "labels a phase's own figure in the singular for a 1" do
      add_phase(:proposal_phase, 1, proposals_count: 1)
      add_phase(:mitmachbox_phase, 2, responses_total: 1)

      expect(described_class.new(projekt).values["kennzahlen"]).to eq(
        [{ "value" => "1", "label" => "Vorschlag" }, { "value" => "1", "label" => "Antwort" }]
      )
    end

    # 106: several phases of a type add up to one figure over all of them
    context "with several phases of the same type" do
      let!(:first) { add_phase(:mitmachbox_phase, 1, responses_total: 1) }
      let!(:second) { add_phase(:mitmachbox_phase, 2, responses_total: 1) }

      it "offers the sum over the selected phases first and suggests it instead of each phase" do
        fresh = described_class.new(projekt)

        expect(fresh.figure_options.first)
          .to eq("value" => "2", "label" => "Antworten", "phase_title" => "alle Phasen")
        expect(fresh.figure_options.size).to eq(3)
        expect(fresh.values["kennzahlen"]).to eq([{ "value" => "2", "label" => "Antworten" }])
      end

      it "offers no sum once only one of them is selected" do
        described_class.new(projekt).select_phases!([second.id])

        expect(described_class.new(projekt).figure_options).to eq(
          [{ "value" => "1", "label" => "Antwort", "phase_title" => "Phase 2" }]
        )
      end

      it "never adds up the participants of votings, which may be the same people" do
        add_phase(voting_type, 3, participants_count: 4)
        add_phase(voting_type, 4, participants_count: 5)

        options = described_class.new(projekt).figure_options
        labels = options.map { |option| option.values_at("value", "phase_title") }

        expect(labels).to eq(
          [["2", "alle Phasen"], ["1", "Phase 1"], ["1", "Phase 2"], ["4", "Phase 3"], ["5", "Phase 4"]]
        )
      end
    end

    # 107: the saved Dank against what the evaluation counts now
    describe "#dank_update" do
      let!(:first) { add_phase(:mitmachbox_phase, 1, responses_total: 1) }
      let!(:second) { add_phase(:mitmachbox_phase, 2, responses_total: 1) }

      def save_dank(text)
        described_class.new(projekt).save!("headline" => "Ergebnis", "dank" => text)
      end

      it "is the current suggestion when the saved Dank names another number" do
        save_dank("Danke! 1 Mensch hat mitgemacht.")

        expect(described_class.new(projekt).dank_update).to eq("Danke für 2 Teilnahmen!")
      end

      it "is nil when the saved Dank names the current number" do
        save_dank("Danke an alle 2!")

        expect(described_class.new(projekt).dank_update).to be_nil
      end

      it "is nil for a Dank without a number and while nothing is saved" do
        expect(described_class.new(projekt).dank_update).to be_nil

        save_dank("Danke an alle!")

        expect(described_class.new(projekt).dank_update).to be_nil
      end

      it "reads a number with a thousands separator" do
        first_row = evaluation.projekt_phase_evaluations.find_by(projekt_phase: first)
        first_row.update!(data: first_row.data.merge("stats" => { "responses_total" => 1233 }))
        save_dank("Danke für 1.234 Teilnahmen!")

        expect(described_class.new(projekt).dank_update).to be_nil
      end
    end
  end

  describe "Mitmachbox phases" do
    let(:platform_report) { approved_report }
    let!(:proposal) { add_phase(:proposal_phase, 1, proposals_count: 5) }
    let!(:mitmachbox) { add_phase(:mitmachbox_phase, 2, responses_total: 40) }

    it "adds the platform's approved headline figures after the phase's own figure" do
      fresh = described_class.new(projekt)

      expect(fresh.values["kennzahlen"]).to eq(
        [{ "value" => "5", "label" => "Vorschläge" }, { "value" => "40", "label" => "Antworten" },
         { "value" => "412", "label" => "Teilnahmen" }, { "value" => "73 %", "label" => "wollen mehr Schatten" }]
      )
      expect(reports_resource).to have_received(:find).with(mitmachbox.mitmachbox_survey_id)
    end

    it "lists every option with its phase title" do
      options = described_class.new(projekt).figure_options

      expect(options).to include(
        { "value" => "5", "label" => "Vorschläge", "phase_title" => "Phase 1" },
        { "value" => "412", "label" => "Teilnahmen", "phase_title" => "Phase 2" }
      )
      expect(options.size).to eq(4)
    end

    it "reads the platform once per instance" do
      fresh = described_class.new(projekt)

      fresh.values
      fresh.figure_options

      expect(reports_resource).to have_received(:find).once
    end

    context "when the figures are not approved" do
      let(:platform_report) do
        { "insights" => { "status" => "draft", "content" => { "headline" => [{ "value" => "1", "label" => "Entwurf" }] } } }
      end

      it "leaves them out" do
        labels = described_class.new(projekt).figure_options.map { |option| option["label"] }

        expect(labels).to eq(%w[Vorschläge Antworten])
      end
    end

    context "when the platform answers with something unexpected" do
      let(:platform_report) { { "insights" => { "status" => "approved", "content" => { "headline" => ["x", { "value" => nil, "label" => nil }] } } } }

      it "leaves the figures out without raising" do
        expect(described_class.new(projekt).figure_options.size).to eq(2)
      end
    end

    it "cuts platform figures to the limits" do
      long = { "insights" => { "status" => "approved", "content" => { "headline" => [{ "value" => "1" * 12, "label" => "b" * 80 }] } } }
      allow(reports_resource).to receive(:find).and_return(long)

      option = described_class.new(projekt).figure_options.last

      expect(option["value"].size).to eq(10)
      expect(option["label"].size).to eq(70)
    end

    it "keeps the other figures when the platform does not answer" do
      allow(reports_resource).to receive(:find).and_raise(Mitmachbox::Error)

      fresh = described_class.new(projekt)

      expect(fresh.values["kennzahlen"].map { |figure| figure["label"] }).to eq(%w[Vorschläge Antworten])
      expect(fresh.figure_options.size).to eq(2)
    end

    # M6: a 200 with a JSON content type and a broken body
    it "keeps the other figures when the platform's answer is no JSON" do
      allow(reports_resource).to receive(:find).and_raise(JSON::ParserError, "unexpected token")

      fresh = described_class.new(projekt)

      expect(fresh.values["kennzahlen"].map { |figure| figure["label"] }).to eq(%w[Vorschläge Antworten])
    end

    # M4: the job reads facts (phase_figures) after values (figure_options)
    it "asks the platform once per phase, however often its figures are read" do
      fresh = described_class.new(projekt)
      fresh.figure_options
      fresh.phase_figures(mitmachbox)
      fresh.phase_figures(mitmachbox)

      expect(reports_resource).to have_received(:find).once
    end

    it "leaves the platform out of a phase's figures on request" do
      fresh = described_class.new(projekt)

      expect(fresh.phase_figures(mitmachbox, platform: false)).to eq([{ "value" => "40", "label" => "Antworten" }])
      expect(reports_resource).not_to have_received(:find)
    end

    context "with two Mitmachbox phases and an unreachable platform" do
      let!(:second_mitmachbox) { add_phase(:mitmachbox_phase, 3, { responses_total: 8 }, mitmachbox_survey_id: 9) }

      it "asks the platform once and leaves the platform figures out for both" do
        allow(reports_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError)

        fresh = described_class.new(projekt)

        # the sum of both Mitmachbox phases first, then each phase's own figure
        expect(fresh.figure_options.map { |option| option["label"] })
          .to eq(%w[Antworten Vorschläge Antworten Antworten])
        expect(fresh.values["kennzahlen"]).to eq([{ "value" => "48", "label" => "Antworten" },
                                                  { "value" => "5", "label" => "Vorschläge" }])
        expect(reports_resource).to have_received(:find).once
      end

      it "keeps asking for the next phase after another platform error" do
        allow(reports_resource).to receive(:find).and_raise(Mitmachbox::NotFoundError)

        described_class.new(projekt).figure_options

        expect(reports_resource).to have_received(:find).twice
      end

      it "asks again in a new instance" do
        allow(reports_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError)

        described_class.new(projekt).figure_options
        described_class.new(projekt).figure_options

        expect(reports_resource).to have_received(:find).twice
      end
    end

    it "does not call the platform when it is not configured" do
      allow(Mitmachbox).to receive(:configured?).and_return(false)

      described_class.new(projekt).values

      expect(Mitmachbox::Client).not_to have_received(:new)
    end

    it "does not call the platform for a phase without a survey" do
      mitmachbox.update_column(:mitmachbox_survey_id, nil)

      described_class.new(projekt).values

      expect(reports_resource).not_to have_received(:find)
    end

    it "does not call the platform for an unselected Mitmachbox phase" do
      described_class.new(projekt).select_phases!([proposal.id])

      described_class.new(projekt).values

      expect(reports_resource).not_to have_received(:find)
    end

    it "builds the client for the acting user" do
      user = create(:user)

      described_class.new(projekt, acting_user: user).values

      expect(Mitmachbox::Client).to have_received(:new).with(acting_user: user)
    end
  end

  describe "odd stored data" do
    let!(:phase) { add_phase(:proposal_phase, 1, proposals_count: 5) }

    def skeleton
      { "headline" => "", "dank" => "", "kennzahlen" => [], "naechste_schritte" => "" }
    end

    [[], "text", 5, [["a", 1]], { "totals" => [] }, { "totals" => "x" },
     { "totals" => { "total_participants" => [1] } }, { "totals" => { "total_participants" => { "a" => 1 } } },
     { "totals" => { "total_participants" => true } }, { "totals" => { "total_participants" => "viele" } },
     { "totals" => { "total_participants" => nil } }].each do |data|
      it "gives no participants and no error for evaluation data #{data.inspect}" do
        evaluation.update_column(:data, data)

        fresh = described_class.new(projekt)

        # the project total is not read at all (the phase holds no participant key)
        expect(fresh.participants_total).to eq(0)
        expect(fresh.values["dank"]).to eq("")
        expect(fresh.values["kennzahlen"]).to eq([{ "value" => "5", "label" => "Vorschläge" }])
      end
    end

    it "gives no figure for a phase whose stats are not a hash or hold something else than a count" do
      [[], "x", { "proposals_count" => [3] }, { "proposals_count" => "viele" }, { "proposals_count" => nil }].each do |stats|
        phase.projekt_phase_evaluation.update_column(:data, { "phase_type" => phase.type, "stats" => stats })

        fresh = described_class.new(projekt)

        expect(fresh.figure_options).to eq([])
        expect(fresh.values).to include("headline" => "Das haben Sie gesagt", "kennzahlen" => [])
      end
    end

    it "ignores a phase evaluation whose data is not an object" do
      phase.projekt_phase_evaluation.update_column(:data, [])

      expect(described_class.new(projekt).selectable_phases).to eq([])
      expect(described_class.new(projekt).values).to eq(skeleton)
    end

    it "reads a count stored as a string of digits" do
      phase.projekt_phase_evaluation.update_column(:data,
                                                   { "phase_type" => phase.type, "stats" => { "proposals_count" => " 7 " } })

      expect(described_class.new(projekt).figure_options.first).to include("value" => "7", "label" => "Vorschläge")
    end

    it "reads a phase's participants stored as a number or digits" do
      phase.projekt_phase_evaluation.update_column(:data, { "phase_type" => phase.type,
                                                            "stats" => { "unique_participants" => 4.0 } })
      expect(described_class.new(projekt).participants_total).to eq(4)

      phase.projekt_phase_evaluation.update_column(:data, { "phase_type" => phase.type,
                                                            "stats" => { "unique_participants" => "6" } })
      expect(described_class.new(projekt).participants_total).to eq(6)
    end
  end

  describe "a selection that no phase satisfies any more" do
    it "stays empty instead of falling back to every phase, so the tab can ask for a new selection" do
      add_phase(:proposal_phase, 1, proposals_count: 5)
      ProjektPressSetting.create!(projekt: projekt, phase_ids: [0])

      fresh = described_class.new(projekt)

      expect(fresh.evaluation_ready?).to be(true)
      expect(fresh.selected_phases).to eq([])
      expect(fresh.values["kennzahlen"]).to eq([])
      expect(fresh.period).to be_nil
    end
  end

  describe "a failed save!" do
    let!(:phase) { add_phase(:proposal_phase, 1, proposals_count: 5) }
    let(:too_long) { { "headline" => "a" * 41, "kennzahlen" => [{ "value" => "1", "label" => "Eins" }] } }

    before { described_class.new(projekt).save!("headline" => "Gespeichert") }

    it "keeps the persisted state for every read of the same instance" do
      fresh = described_class.new(projekt)

      expect { fresh.save!(too_long) }.to raise_error(ActiveRecord::RecordInvalid)

      expect(fresh.values["headline"]).to eq("Gespeichert")
      expect(fresh.saved?).to be(true)
      expect(fresh.selected_phases.map(&:id)).to eq([phase.id])
    end

    it "keeps what was typed for the form that is rendered again" do
      fresh = described_class.new(projekt)

      expect { fresh.save!(too_long) }.to raise_error(ActiveRecord::RecordInvalid)

      expect(fresh.rejected_content).to eq(too_long)
      expect(fresh.form_values).to eq(
        "headline" => "a" * 41, "dank" => "", "kennzahlen" => [{ "value" => "1", "label" => "Eins" }],
        "naechste_schritte" => ""
      )
    end

    it "lets select_phases! work on the same instance afterwards" do
      fresh = described_class.new(projekt)
      expect { fresh.save!(too_long) }.to raise_error(ActiveRecord::RecordInvalid)

      expect { fresh.select_phases!([phase.id]) }.not_to raise_error

      stored = ProjektPressSetting.for(projekt)
      expect(stored.phase_ids).to eq([phase.id])
      expect(stored.content).to eq("headline" => "Gespeichert")
    end

    it "clears the rejected content after a successful save" do
      fresh = described_class.new(projekt)
      expect { fresh.save!(too_long) }.to raise_error(ActiveRecord::RecordInvalid)

      fresh.save!("headline" => "Neu")

      expect(fresh.rejected_content).to be_nil
      expect(fresh.form_values["headline"]).to eq("Neu")
      expect(fresh.values["headline"]).to eq("Neu")
    end

    it "uses the values for the form when nothing was rejected" do
      expect(described_class.new(projekt).form_values).to eq(described_class.new(projekt).values)
    end
  end

  describe "the content form" do
    let!(:phase) { add_phase(:proposal_phase, 1, proposals_count: 5) }

    describe "when no phase is selected" do
      let(:blank) { { "headline" => "", "dank" => "", "kennzahlen" => [], "naechste_schritte" => "" } }

      before do
        ProjektPressSetting.create!(projekt: projekt, phase_ids: [phase.id])
        phase.update_column(:active, false)
        add_phase(:budget_phase, 2, investments_count: 8)
      end

      it "offers no prefill and shows the blank skeleton" do
        fresh = described_class.new(projekt)

        expect(fresh.evaluation_ready?).to be(true)
        expect(fresh.selected_phases).to eq([])
        expect(fresh.prefilled?).to be(false)
        expect(fresh.form_values).to eq(blank)
      end

      it "keeps saved values" do
        ProjektPressSetting.for(projekt).update!(content: { "headline" => "Mein Titel" })

        fresh = described_class.new(projekt)

        expect(fresh.prefilled?).to be(false)
        expect(fresh.form_values).to eq(blank.merge("headline" => "Mein Titel"))
      end
    end

    describe "#prefilled?" do
      it "is true for an unsaved form with a selected phase" do
        expect(described_class.new(projekt).prefilled?).to be(true)
      end

      it "is false once content is saved" do
        described_class.new(projekt).save!("headline" => "Neu")

        expect(described_class.new(projekt).prefilled?).to be(false)
      end

      it "is false after a refused save, which shows the typed values" do
        fresh = described_class.new(projekt)
        expect { fresh.save!("headline" => "a" * 41) }.to raise_error(ActiveRecord::RecordInvalid)

        expect(fresh.prefilled?).to be(false)
      end
    end
  end

  describe "the first save of two requests at once" do
    let!(:phase) { add_phase(:proposal_phase, 1, proposals_count: 5) }

    # The loser read "no row" before the winner inserted.
    def stale_first_lookup
      calls = 0
      allow(ProjektPressSetting).to receive(:for).and_wrap_original do |original, *args|
        calls += 1
        calls == 1 ? ProjektPressSetting.new(projekt_id: projekt.id) : original.call(*args)
      end
    end

    it "retries on the winner's row when the validation sees it" do
      stale_first_lookup
      ProjektPressSetting.create!(projekt: projekt, content: { "headline" => "Andere" })

      described_class.new(projekt).save!("headline" => "Meine")

      expect(ProjektPressSetting.where(projekt_id: projekt.id).pluck(:content)).to eq([{ "headline" => "Meine" }])
    end

    it "retries once when the unique index refuses the insert" do
      refused = false
      allow_any_instance_of(ProjektPressSetting).to receive(:save!).and_wrap_original do |original, *args|
        unless refused
          refused = true
          ProjektPressSetting.create!(projekt: projekt, content: { "headline" => "Andere" })
          raise ActiveRecord::RecordNotUnique, "duplicate key"
        end
        original.call(*args)
      end

      described_class.new(projekt).save!("headline" => "Meine")

      expect(refused).to be(true)
      expect(ProjektPressSetting.where(projekt_id: projekt.id).pluck(:content)).to eq([{ "headline" => "Meine" }])
    end

    it "does not retry forever" do
      allow_any_instance_of(ProjektPressSetting).to receive(:save!).and_raise(ActiveRecord::RecordNotUnique, "duplicate key")

      expect { described_class.new(projekt).save!("headline" => "Meine") }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "retries the phase selection too" do
      stale_first_lookup
      ProjektPressSetting.create!(projekt: projekt, content: { "headline" => "Andere" })

      described_class.new(projekt).select_phases!([phase.id])

      stored = ProjektPressSetting.find_by!(projekt_id: projekt.id)
      expect(stored.phase_ids).to eq([phase.id])
      expect(stored.content).to eq("headline" => "Andere")
    end
  end

  describe "#save!" do
    before { add_phase(:proposal_phase, 1, proposals_count: 5) }

    it "raises RecordInvalid with a German message for a text over its limit" do
      expect { content.save!("headline" => "a" * 41) }.to raise_error(ActiveRecord::RecordInvalid, /Überschrift/)
    end

    it "raises RecordInvalid for more than four figures" do
      figures = Array.new(5) { |index| { "value" => index.to_s, "label" => "Zahl" } }

      expect { content.save!("kennzahlen" => figures) }.to raise_error(ActiveRecord::RecordInvalid, /Kennzahlen/)
    end

    it "does not store anything when it raises" do
      expect { content.save!("headline" => "a" * 41) }.to raise_error(ActiveRecord::RecordInvalid)

      expect(ProjektPressSetting.count).to eq(0)
      expect(described_class.new(projekt).saved?).to be(false)
    end

    it "keeps a stored phase selection when the content is saved" do
      phase_id = content.selectable_phases.first.id
      content.select_phases!([phase_id])

      described_class.new(projekt).save!("headline" => "Titel")

      expect(ProjektPressSetting.for(projekt).phase_ids).to eq([phase_id])
    end
  end

  describe "#phase_figures" do
    it "gives the figures of one phase, the same ones figure_options lists for it" do
      phase = add_phase(:proposal_phase, 1, proposals_count: 5)
      add_phase(:proposal_phase, 2, proposals_count: 8)

      expect(content.phase_figures(phase)).to eq([{ "value" => "5", "label" => "Vorschläge" }])
      expect(content.figure_options.map { |option| option["value"] }).to eq(%w[13 5 8])
    end
  end

  describe "drafted texts" do
    let(:run_a) { "run-a" }
    let(:result) do
      { "text" => "Fertiger Text", "generated_at" => "2026-11-30T10:00:00+01:00", "model" => "gpt-test",
        "unverified" => ["length"] }
    end

    def stored(kind = "press_release")
      ProjektPressSetting.find_by(projekt_id: projekt.id).texts[kind]
    end

    before { add_phase(:proposal_phase, 1, proposals_count: 5) }

    it "has no entry, no status and no text at first" do
      expect(content.text_entry("press_release")).to be_nil
      expect(content.text_status("press_release")).to be_nil
      expect(content.text("press_release")).to be_nil
    end

    it "marks a kind as running with its run_id, creating the row when there is none" do
      expect(content.start_text!("press_release", run_a)).to be(true)

      expect(stored).to include("status" => "running", "run_id" => run_a)
      expect(content.text_status("press_release")).to eq("running")
    end

    it "stores the result of the stored run in the documented shape" do
      content.start_text!("press_release", run_a)

      expect(content.finish_text!("press_release", run_a, result)).to be(true)

      expect(stored).to eq(
        "status" => "done", "text" => "Fertiger Text", "generated_at" => "2026-11-30T10:00:00+01:00",
        "edited_at" => nil, "model" => "gpt-test", "unverified" => ["length"],
        "phase_ids" => [content.selected_phases.first.id]
      )
      expect(described_class.new(projekt).text("press_release")).to eq("Fertiger Text")
    end

    it "does not write a result of a run that is no longer the stored one" do
      content.start_text!("press_release", run_a)
      content.save_text!("press_release", "Eigener Text", unverified: [])
      content.start_text!("press_release", "run-b")

      expect(content.finish_text!("press_release", run_a, result)).to be(false)
      expect(content.fail_text!("press_release", run_a)).to be(false)

      expect(stored).to include("status" => "running", "run_id" => "run-b", "text" => "Eigener Text")
    end

    it "stores the phase ids and the facts the draft was built from, not the current selection" do
      content.start_text!("press_release", run_a)
      other = add_phase(:proposal_phase, 2, proposals_count: 9)

      content.finish_text!("press_release", run_a, result.merge("phase_ids" => [123], "facts" => { "projekt" => "X" }))

      expect(stored).to include("phase_ids" => [123], "facts" => { "projekt" => "X" })
      expect(stored["phase_ids"]).not_to include(other.id)
    end

    it "starts a run only once while one is going (checked under the lock)" do
      expect(content.start_text!("press_release", run_a)).to be(true)

      expect(described_class.new(projekt).start_text!("press_release", "run-b")).to be(false)
      expect(content.start_text!("press_release", "run-c")).to be(false)

      expect(stored).to include("status" => "running", "run_id" => run_a)
    end

    it "starts again after the run ended (finished, failed, edited) or went stale" do
      content.start_text!("press_release", run_a)
      content.finish_text!("press_release", run_a, result)
      expect(content.start_text!("press_release", "run-b")).to be(true)

      content.fail_text!("press_release", "run-b")
      expect(content.start_text!("press_release", "run-c")).to be(true)

      travel_to((Ai::Settings::JOB_MAX_RUN_TIME + 10.minutes).from_now) do
        expect(described_class.new(projekt).start_text!("press_release", "run-d")).to be(true)
      end
      expect(stored).to include("run_id" => "run-d")
    end

    it "does not write a result over an edit that ended the run" do
      content.start_text!("press_release", run_a)
      content.save_text!("press_release", "Eigener Text", unverified: [])

      expect(content.finish_text!("press_release", run_a, result)).to be(false)

      expect(stored).to include("status" => "done", "text" => "Eigener Text")
      expect(stored).not_to have_key("run_id")
    end

    it "keeps the earlier text when a run fails" do
      content.start_text!("press_release", run_a)
      content.finish_text!("press_release", run_a, result)
      content.start_text!("press_release", "run-b")

      expect(content.fail_text!("press_release", "run-b")).to be(true)

      expect(stored).to include("status" => "failed", "text" => "Fertiger Text")
      expect(stored).not_to have_key("run_id")
      expect(content.text_status("press_release")).to eq("failed")
    end

    it "keeps the other kinds untouched when one kind is written" do
      content.start_text!("press_release", run_a)
      content.start_text!("amtsblatt", "run-x")
      content.finish_text!("press_release", run_a, result)

      expect(stored("amtsblatt")).to include("status" => "running", "run_id" => "run-x")
      expect(stored("press_release")).to include("status" => "done")
    end

    it "stores an edit with edited_at and the recheck's flags" do
      travel_to Time.zone.local(2026, 11, 30, 10) do
        content.save_text!("amtsblatt", "Mein Text", unverified: %w[text length])
      end

      expect(stored("amtsblatt")).to include(
        "status" => "done", "text" => "Mein Text", "unverified" => %w[text length],
        "edited_at" => Time.zone.local(2026, 11, 30, 10).iso8601
      )
    end

    it "treats a run that has run longer than a job may as failed" do
      content.start_text!("press_release", run_a)

      travel_to((Ai::Settings::JOB_MAX_RUN_TIME + 6.minutes).from_now) do
        expect(described_class.new(projekt).text_status("press_release")).to eq("failed")
      end
      travel_to((Ai::Settings::JOB_MAX_RUN_TIME - 1.minute).from_now) do
        expect(described_class.new(projekt).text_status("press_release")).to eq("running")
      end
    end

    it "keeps the saved press content when a text is written" do
      content.save!("headline" => "Titel")

      described_class.new(projekt).start_text!("press_release", run_a)

      expect(described_class.new(projekt).values["headline"]).to eq("Titel")
    end

    it "is not confused by a damaged texts column" do
      ProjektPressSetting.for(projekt).tap { |setting| setting.save! && setting.update_columns(texts: { "press_release" => "kaputt" }) }

      expect(described_class.new(projekt).text_entry("press_release")).to be_nil
      expect(described_class.new(projekt).start_text!("press_release", run_a)).to be(true)
    end
  end
end
