require "rails_helper"

describe "Adm sentiments", type: :request do
  let(:phase) { create(:proposal_phase) }
  let(:projekt) { phase.projekt }
  let(:actor) { create(:administrator).user }
  let(:sentiments_path) { sentiments_adm_projekts_phase_path(phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(actor)
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  describe "creating a sentiment" do
    it "adds the sentiment to the phase" do
      expect {
        post adm_projekts_phase_sentiments_path(phase), params: { sentiment: { name: "Positive", color: "#00aa00" } }
      }.to change { phase.sentiments.count }.by(1)

      expect(response).to redirect_to sentiments_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.sentiments.create.success")
      expect(phase.sentiments.last).to have_attributes(name: "Positive", color: "#00aa00")
    end
  end

  describe "updating a sentiment" do
    let!(:sentiment) { Sentiment.create!(projekt_phase: phase, name: "Positive", color: "#00aa00") }

    it "saves the new name and color" do
      patch adm_projekts_phase_sentiment_path(phase, sentiment),
            params: { sentiment: { name: "Negative", color: "#aa0000" } }

      expect(response).to redirect_to sentiments_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.sentiments.update.success")
      expect(sentiment.reload).to have_attributes(name: "Negative", color: "#aa0000")
    end
  end

  describe "deleting a sentiment" do
    let!(:sentiment) { Sentiment.create!(projekt_phase: phase, name: "Positive", color: "#00aa00") }

    it "removes the sentiment" do
      expect { delete adm_projekts_phase_sentiment_path(phase, sentiment) }.to change(Sentiment, :count).by(-1)

      expect(response).to redirect_to sentiments_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.sentiments.destroy.success")
    end

    it "keeps the proposals and debates that used it, without a sentiment" do
      proposal = create(:proposal, projekt_phase: phase)
      debate = create(:notification_debate)
      proposal.update_column(:sentiment_id, sentiment.id)
      debate.update_column(:sentiment_id, sentiment.id)

      delete adm_projekts_phase_sentiment_path(phase, sentiment)

      expect(proposal.reload.sentiment_id).to be_nil
      expect(debate.reload.sentiment_id).to be_nil
    end
  end

  describe "access" do
    let!(:sentiment) { Sentiment.create!(projekt_phase: phase, name: "Positive", color: "#00aa00") }

    context "as a projekt manager with manage on the projekt" do
      let(:actor) { manager_user(:manage) }

      it "may delete a sentiment" do
        expect { delete adm_projekts_phase_sentiment_path(phase, sentiment) }.to change(Sentiment, :count).by(-1)
      end
    end

    context "as a projekt manager with another permission only" do
      let(:actor) { manager_user(:moderate) }

      it "is redirected" do
        expect { delete adm_projekts_phase_sentiment_path(phase, sentiment) }.not_to change(Sentiment, :count)

        expect(response).to redirect_to root_path
      end
    end

    context "as a plain user" do
      let(:actor) { create(:user) }

      it "is redirected" do
        expect {
          post adm_projekts_phase_sentiments_path(phase), params: { sentiment: { name: "Positive" } }
        }.not_to change(Sentiment, :count)

        expect(response).to redirect_to root_path
      end
    end
  end
end
