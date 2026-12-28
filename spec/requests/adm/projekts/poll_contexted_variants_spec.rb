require "rails_helper"

describe "Polls with contextualised questions in /adm", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:projekt_phase, :voting_phase) }
  let(:live) { false }
  let(:poll) { create(:poll, projekt_phase: projekt_phase, live: live) }
  let!(:source) do
    create(:poll_question, poll: poll, title: "Welche Orte nutzen Sie?",
                           votation_type: VotationType.new(vote_type: :multiple, max_votes: 2))
  end
  let!(:dependent) do
    create(:poll_question, poll: poll, title: "Wie bewerten Sie diesen Ort?",
                           contextualize_by_poll_question_id: source.id)
  end
  let!(:source_answers) { create_list(:poll_question_answer, 2, question: source) }
  let(:discarded_hint) { I18n.t("adm.projekts.poll_questions.contexted_clones.test_votes_discarded") }
  let(:skipped_hint) { I18n.t("adm.projekts.poll_questions.contexted_clones.skipped") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    create(:poll_question_answer, question: dependent)
    dependent.regenerate_contexted_clones
    login_as(admin)
  end

  # The vote sits on the last variant, so a rebuild that stops at it has
  # already removed the variants before it.
  def cast_a_vote_on_a_variant
    variant = dependent.contexted_clones.reload.max_by(&:id)
    Poll::Answer.create!(question: variant, author: create(:user),
                         answer: variant.question_answers.first.title)
    Poll::Voter.create!(poll: poll, user: create(:user), origin: "web")
    variant
  end

  def variant_contexts
    dependent.contexted_clones.reload.map(&:context_id)
  end

  def change_description_of(answer)
    patch adm_projekts_phase_poll_question_poll_question_answer_path(projekt_phase, source, answer),
          params: { poll_question_answer: { description: "Neue Beschreibung" }}
  end

  context "when the poll is in test mode and a test vote sits on a variant" do
    let!(:voted_variant) { cast_a_vote_on_a_variant }

    it "changes an answer of the source question and rebuilds every variant" do
      change_description_of(source_answers.first)

      expect(response).to redirect_to(adm_projekts_phase_poll_question_path(projekt_phase, source))
      expect(source_answers.first.reload.description).to eq "Neue Beschreibung"
      expect(variant_contexts).to match_array source_answers.map(&:id)
      expect(Poll::Answer.where(question_id: voted_variant.id)).not_to exist
      expect(flash[:alert]).to eq discarded_hint
    end

    it "deletes an answer of the source question and keeps one variant per remaining answer" do
      delete adm_projekts_phase_poll_question_poll_question_answer_path(projekt_phase, source,
                                                                        source_answers.first)

      expect(response).to redirect_to(adm_projekts_phase_poll_question_path(projekt_phase, source))
      expect(source.question_answers.reload.ids).to eq [source_answers.last.id]
      expect(variant_contexts).to eq [source_answers.last.id]
      expect(flash[:alert]).to eq discarded_hint
    end

    it "saves the contextualised question again and rebuilds every variant" do
      patch adm_projekts_phase_poll_question_path(projekt_phase, dependent),
            params: { poll_question: { title: "Wie bewerten Sie diesen Ort heute?" }}

      expect(response).to redirect_to(poll_questions_adm_projekts_phase_path(projekt_phase))
      expect(variant_contexts).to match_array source_answers.map(&:id)
      expect(dependent.contexted_clones.reload.map(&:title).uniq).to eq ["Wie bewerten Sie diesen Ort heute?"]
      expect(flash[:alert]).to eq discarded_hint
    end
  end

  context "when the poll is in test mode and nobody has voted" do
    it "rebuilds the variants without mentioning discarded votes" do
      change_description_of(source_answers.first)

      expect(variant_contexts).to match_array source_answers.map(&:id)
      expect(flash[:alert]).to be_nil
    end
  end

  context "when the poll is live and has a voter" do
    let(:live) { true }

    it "leaves variants and votes untouched and shows the hint" do
      voted_variant = cast_a_vote_on_a_variant
      variants_before = dependent.contexted_clones.reload.ids

      change_description_of(source_answers.first)

      expect(dependent.contexted_clones.reload.ids).to match_array variants_before
      expect(Poll::Answer.where(question_id: voted_variant.id)).to exist
      expect(flash[:alert]).to eq skipped_hint
    end

    it "never deletes a vote, even when the variants are discarded directly" do
      voted_variant = cast_a_vote_on_a_variant

      expect do
        ActiveRecord::Base.transaction(requires_new: true) { dependent.discard_contexted_clones! }
      end.to raise_error(ActiveRecord::InvalidForeignKey)

      expect(Poll::Answer.where(question_id: voted_variant.id)).to exist
    end
  end

  describe "deleting the project" do
    let(:live) { true }
    let(:projekt) { projekt_phase.projekt }

    it "removes the project" do
      delete adm_projekts_projekt_path(projekt)

      expect(response).to redirect_to(adm_projekts_root_path)
      expect(Projekt.find_by(id: projekt.id)).to be_nil
    end

    it "removes the project and keeps the votes cast on a variant" do
      voted_variant = cast_a_vote_on_a_variant

      delete adm_projekts_projekt_path(projekt)

      expect(response).to redirect_to(adm_projekts_root_path)
      expect(Projekt.find_by(id: projekt.id)).to be_nil
      expect(Poll::Answer.where(question_id: voted_variant.id)).to exist
    end
  end
end
