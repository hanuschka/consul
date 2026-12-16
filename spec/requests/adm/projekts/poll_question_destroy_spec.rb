require "rails_helper"

describe "Deleting a poll question in /adm", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:projekt_phase, :voting_phase) }
  let(:poll) { create(:poll, projekt_phase: projekt_phase) }
  let!(:source) do
    create(:poll_question, poll: poll, title: "Welche Orte nutzen Sie?",
                           votation_type: VotationType.new(vote_type: :multiple, max_votes: 2))
  end
  let!(:dependent) do
    create(:poll_question, poll: poll, title: "Wie bewerten Sie diesen Ort?",
                           contextualize_by_poll_question_id: source.id)
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    create_list(:poll_question_answer, 2, question: source)
    create(:poll_question_answer, question: dependent)
    dependent.regenerate_contexted_clones
    login_as(admin)
  end

  def delete_question(question)
    delete adm_projekts_phase_poll_question_path(projekt_phase, question)
  end

  def remaining_question_ids
    poll.questions.reload.ids
  end

  it "refuses to delete a question whose answers serve as context and names the question using them" do
    delete_question(source)

    expect(response).to redirect_to(poll_questions_adm_projekts_phase_path(projekt_phase))
    expect(flash[:error]).to include("„Wie bewerten Sie diesen Ort?“")
    expect(remaining_question_ids).to include(source.id)
    expect(source.question_answers.reload.size).to eq 2
  end

  it "deletes the question once the question using it was deleted" do
    delete_question(dependent)
    delete_question(source)

    expect(flash[:notice]).to eq I18n.t("adm.projekts.poll_questions.destroy.success")
    expect(remaining_question_ids).to be_empty
  end

  it "deletes the question once the other question no longer uses it as context, keeping votes" do
    clone = dependent.contexted_clones.reload.first
    Poll::Answer.create!(question: clone, author: create(:user), answer: clone.question_answers.first.title)
    patch adm_projekts_phase_poll_question_path(projekt_phase, dependent),
          params: { poll_question: { contextualize_by_poll_question_id: "" }}

    delete_question(source)

    expect(flash[:notice]).to eq I18n.t("adm.projekts.poll_questions.destroy.success")
    expect(remaining_question_ids).to eq [dependent.id]
    expect(Poll::Answer.where(question_id: clone.id)).to exist
  end

  it "refuses to delete a bundle whose sub-question serves as context" do
    bundle = create(:poll_question, :bundle, poll: poll)
    source.update!(parent_question: bundle)

    delete_question(bundle)

    expect(flash[:error]).to include("„Wie bewerten Sie diesen Ort?“")
    expect(remaining_question_ids).to include(bundle.id, source.id)
  end
end
