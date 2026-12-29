require "rails_helper"

describe "Adm officing booth votes", type: :request do
  let(:voting_phase) { create(:projekt_phase, :voting_phase) }
  let(:poll) { create(:poll, projekt_phase: voting_phase) }
  let(:question) { create(:poll_question, poll: poll, given_order: 1) }
  let(:officer) { create(:administrator).user }
  let(:offline_user) { create(:user) }
  let(:target_locale) { (I18n.available_locales - [I18n.default_locale]).first }

  let!(:answer) do
    Globalize.with_locale(I18n.default_locale) do
      create(:poll_question_answer, question: question, title: "Source title", given_order: 1)
    end
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)

    allow_any_instance_of(ProjektPhase::VotingPhase).to receive(:permission_problem).and_return(nil)

    Globalize.with_locale(target_locale) { answer.update!(title: "Translated title") }

    officing_manager = OfficingManager.create!(user: officer)
    OfficingManagerAssignment.create!(officing_manager: officing_manager, projekt_phase: voting_phase)

    login_as(officer)
  end

  def record_vote(title)
    post adm_officing_voting_phase_poll_answers_path(voting_phase,
                                                     offline_user_id: offline_user.id,
                                                     question_id: question.id,
                                                     question_answer_id: answer.id,
                                                     answer: title)
  end

  it "links a booth vote to the answer it was recorded against" do
    record_vote("Source title")

    vote = question.answers.find_by(author: offline_user)
    expect(vote.question_answer).to eq answer
    expect(answer.total_votes).to eq 1
  end

  it "links a booth vote recorded under a translated title to the same answer" do
    record_vote("Translated title")

    vote = question.answers.find_by(author: offline_user)
    expect(vote.question_answer).to eq answer
    expect(answer.total_votes).to eq 1
  end

  it "counts a booth vote once, whatever weight is sent with it" do
    [1000, -1000].each do |weight|
      post adm_officing_voting_phase_poll_answers_path(voting_phase,
                                                       offline_user_id: offline_user.id,
                                                       question_id: question.id,
                                                       question_answer_id: answer.id,
                                                       answer: "Source title",
                                                       answer_weight: weight)

      expect(answer.total_votes).to eq 1
    end
  end

  it "shows the vote as recorded on the officing desk" do
    record_vote("Source title")

    get officing_desk_adm_officing_voting_phase_path(voting_phase,
                                                     offline_user_id: offline_user.id,
                                                     question_id: question.id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(I18n.t("adm.officing.voting_phases.poll_question.revoke"))
  end

  describe "a matrix question" do
    let(:max_votes) { 1 }
    let(:matrix) do
      votation_type = VotationType.new(vote_type: :matrix, max_votes: max_votes)
      create(:poll_question, :matrix, poll: poll, given_order: 2, votation_type: votation_type)
    end
    let(:first_row) { matrix.rows.first }
    let(:second_row) { matrix.rows.second }

    before do
      Polls::MatrixBuilder.new(matrix, rows: "Lebensmittel\nKleidung",
                                       answers: "wichtig\negal\nunwichtig",
                                       vote_type: max_votes > 1 ? "multiple" : "unique",
                                       max_votes: max_votes).call
    end

    def option(title)
      matrix.question_answers.find { |question_answer| question_answer.title == title }
    end

    def record(row, title)
      post adm_officing_voting_phase_poll_answers_path(voting_phase, offline_user_id: offline_user.id,
                                                                     question_id: matrix.id,
                                                                     question_answer_id: option(title).id,
                                                                     answer: title),
           params: { row_id: row.id }
    end

    def votes_in(row)
      matrix.answers.where(author: offline_user, row: row).map(&:answer)
    end

    def block_of(html, row)
      html.at_css("##{ActionView::RecordIdentifier.dom_id(row)}")
    end

    def desk
      get officing_desk_adm_officing_voting_phase_path(voting_phase, offline_user_id: offline_user.id,
                                                                     question_id: matrix.id)
      Nokogiri::HTML(response.body)
    end

    it "records the answer in its row" do
      record(first_row, "wichtig")

      expect(votes_in(first_row)).to eq ["wichtig"]
      expect(votes_in(second_row)).to be_empty
    end

    it "replaces the answer of a row that takes one answer" do
      record(first_row, "wichtig")
      record(first_row, "egal")

      expect(votes_in(first_row)).to eq ["egal"]
    end

    it "shows what is recorded in each row" do
      record(first_row, "wichtig")

      html = desk
      first_block = block_of(html, first_row)
      second_block = block_of(html, second_row)
      revoke = I18n.t("adm.officing.voting_phases.poll_question.revoke")

      expect(first_block.text).to include("Lebensmittel")
      expect(first_block.css("button").count { |button| button.text.include?(revoke) }).to eq 1
      expect(second_block.css("button").count { |button| button.text.include?(revoke) }).to eq 0
      expect(second_block.css("input[type=hidden][name=row_id]").map { |input| input["value"] })
        .to eq [second_row.id.to_s] * 3
    end

    context "with two answers per row" do
      let(:max_votes) { 2 }

      it "offers no third answer in a full row and keeps the other row open" do
        record(first_row, "wichtig")
        record(first_row, "egal")
        record(first_row, "unwichtig")

        expect(votes_in(first_row)).to contain_exactly("wichtig", "egal")

        html = desk
        no_votes_left = I18n.t("adm.officing.voting_phases.poll_question.no_votes_left")
        expect(block_of(html, first_row).text).to include(no_votes_left)
        expect(block_of(html, second_row).text).not_to include(no_votes_left)
      end
    end

    context "inside a bundle" do
      let(:bundle) { create(:poll_question, :bundle, poll: poll, given_order: 2, title: "Ihr erstes Kind") }
      let(:matrix) do
        votation_type = VotationType.new(vote_type: :matrix, max_votes: max_votes)
        create(:poll_question, :matrix, poll: poll, parent_question: bundle, votation_type: votation_type)
      end

      def bundle_desk
        get officing_desk_adm_officing_voting_phase_path(voting_phase, offline_user_id: offline_user.id,
                                                                       question_id: bundle.id)
        Nokogiri::HTML(response.body)
      end

      it "offers every row of the matrix in the bundle and records the answer in its row" do
        record(first_row, "wichtig")

        expect(votes_in(first_row)).to eq ["wichtig"]

        html = bundle_desk
        revoke = I18n.t("adm.officing.voting_phases.poll_question.revoke")

        first_block = block_of(html, first_row)
        row_inputs = block_of(html, second_row).css("input[type=hidden][name=row_id]")
        second_row_ids = row_inputs.map { |input| input["value"] }

        expect(first_block.text).to include("Lebensmittel")
        expect(first_block.css("button").count { |button| button.text.include?(revoke) }).to eq 1
        expect(second_row_ids).to eq [second_row.id.to_s] * 3
      end
    end
  end
end
