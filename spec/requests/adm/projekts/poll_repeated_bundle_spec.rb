require "rails_helper"

describe "Sub-questions of a repeated bundle in /adm", type: :request do
  let(:projekt_phase) { create(:projekt_phase, :voting_phase) }
  let(:live) { false }
  let(:poll) { create(:poll, projekt_phase: projekt_phase, live: live) }
  let(:source) do
    create(:poll_question, poll: poll, title: "Which children?",
                           votation_type: VotationType.new(vote_type: :multiple, max_votes: 2))
  end
  let(:bundle) do
    create(:poll_question, :bundle, poll: poll, title: "About this child",
                                    contextualize_by_poll_question_id: source.id)
  end
  let!(:matrix) do
    create(:poll_question, :matrix, poll: poll, parent_question: bundle, title: "How is it?", given_order: 3)
  end
  let(:single) do
    create(:poll_question, poll: poll, parent_question: bundle, title: "Anything else?", given_order: 4)
  end
  let(:skipped_hint) { I18n.t("adm.projekts.poll_questions.contexted_clones.skipped") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    create_list(:poll_question_answer, 2, question: source)
    Polls::MatrixBuilder.new(matrix, rows: "Way there\nPlayground", answers: "good\npoor",
                                     vote_type: "unique").call
    bundle.reload.regenerate_contexted_clones
    login_as(create(:administrator).user)
  end

  # What each copy of the bundle asks, one entry per copy.
  def repeated
    Poll::Question.find(bundle.id).contexted_clones.map { |clone| yield clone.nested_questions.to_a }
  end

  def repeated_titles
    repeated { |questions| questions.map(&:title) }
  end

  def question_path(question)
    adm_projekts_phase_poll_question_path(projekt_phase, question)
  end

  it "adds a new sub-question to every copy" do
    post adm_projekts_phase_poll_questions_path(projekt_phase),
         params: { poll_question: { title: "Anything else?", parent_question_id: bundle.id,
                                    votation_type_attributes: { vote_type: "unique" }}}

    expect(repeated_titles).to eq [["How is it?", "Anything else?"]] * 2
  end

  it "changes title, rows and answers of a matrix in every copy" do
    patch question_path(matrix),
          params: { poll_question: { title: "How is it today?" },
                    matrix_setup: { rows: "Way there\nLunch", answers: "good\nfair\npoor",
                                    vote_type: "unique" }}

    expect(repeated_titles).to eq [["How is it today?"]] * 2
    expect(repeated { |questions| questions.sole.rows.map(&:title) }).to eq [["Way there", "Lunch"]] * 2
    expect(repeated { |questions| questions.sole.question_answers.map(&:title) })
      .to eq [%w[good fair poor]] * 2
  end

  it "removes a deleted sub-question from every copy" do
    delete question_path(matrix)

    expect(repeated_titles).to eq [[], []]
  end

  it "adds, changes and removes an answer of a sub-question in every copy" do
    answers_path = adm_projekts_phase_poll_question_poll_question_answers_path(projekt_phase, single)
    in_copies = -> { repeated { |questions| questions.last.question_answers.map(&:title) } }

    post answers_path, params: { poll_question_answer: { title: "yes" }}
    expect(in_copies.call).to eq [["yes"]] * 2

    patch "#{answers_path}/#{single.question_answers.reload.sole.id}",
          params: { poll_question_answer: { title: "maybe" }}
    expect(in_copies.call).to eq [["maybe"]] * 2

    delete "#{answers_path}/#{single.question_answers.reload.sole.id}"
    expect(in_copies.call).to eq [[], []]
  end

  it "takes over a new order of the sub-questions and of their answers" do
    yes = create(:poll_question_answer, question: single, title: "yes", given_order: 1)
    no = create(:poll_question_answer, question: single, title: "no", given_order: 2)

    patch order_questions_adm_projekts_phase_poll_questions_path(projekt_phase),
          params: { tree: [{ id: single.id }, { id: matrix.id }] }, as: :json
    patch order_answers_adm_projekts_phase_poll_question_poll_question_answers_path(projekt_phase, single),
          params: { tree: [{ id: no.id }, { id: yes.id }] }, as: :json

    expect(repeated_titles).to eq [["Anything else?", "How is it?"]] * 2
    expect(repeated { |questions| questions.first.question_answers.map(&:title) }).to eq [%w[no yes]] * 2
  end

  it "leaves the copies alone when questions outside a repeated bundle are reordered" do
    copies = bundle.contexted_clones.reload.ids

    patch order_questions_adm_projekts_phase_poll_questions_path(projekt_phase),
          params: { tree: [{ id: bundle.id }, { id: source.id }] }, as: :json

    expect(bundle.contexted_clones.reload.ids).to match_array copies
  end

  context "when the poll is live and has votes" do
    let(:live) { true }

    it "keeps the copies with their votes and shows the hint" do
      copy = bundle.contexted_clones.reload.first.nested_questions.sole
      good = copy.question_answers.first
      vote = copy.find_or_initialize_user_answer(create(:user), good, row: copy.rows.first)
      vote.save_and_record_voter_participation

      patch question_path(matrix), params: { poll_question: { title: "How is it today?" }}

      expect(flash[:alert]).to eq skipped_hint
      expect(repeated_titles).to eq [["How is it?"]] * 2
      expect(Poll::Answer.exists?(vote.id)).to be true
    end
  end
end
