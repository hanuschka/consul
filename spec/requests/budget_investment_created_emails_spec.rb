require "rails_helper"

# The confirmation a citizen gets for a budget proposal they submitted through the form.
describe "Email to the author of a new budget proposal", type: :request do
  include ActiveJob::TestHelper
  include ApiClientHelper

  let(:author) { create(:user) }
  let(:budget) do
    create(:budget, :with_heading, :accepting_now).tap do |record|
      ProjektPhaseSetting.create!(projekt_phase: record.projekt_phase,
                                  key: "feature.resource.users_can_create_investment_proposals",
                                  value: "active")
    end
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    InvisibleCaptcha.timestamp_enabled = false
    login_as(author)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  def submit(title: "A bench by the river", format: nil)
    post budget_investments_path(budget, format: format), params: {
      budget_investment: {
        resource_terms: "1",
        translations_attributes: {
          "0" => { locale: I18n.default_locale, title: title,
                   description: "There is nowhere to sit along the path." }
        }
      }
    }
  end

  def submitted_investment
    Budget::Investment.unscope(where: :draft).find_by!(author: author)
  end

  describe "the citizen submits the form" do
    it "mails the author the confirmation for the published budget proposal" do
      expect { submit }
        .to have_enqueued_mail(Mailer, :budget_investment_created)
        .with(having_attributes(author_id: author.id, title: "A bench by the river"))

      expect(submitted_investment).not_to be_draft
      expect(submitted_investment.published_at).to be_present
      expect(response).to redirect_to(budget_investment_path(budget, submitted_investment))
    end

    it "sends nothing when the form is invalid" do
      expect { submit(title: "") }.not_to have_enqueued_mail(Mailer, :budget_investment_created)

      expect(Budget::Investment.unscope(where: :draft).where(author: author)).to be_empty
      expect(response).to have_http_status(:ok)
    end
  end

  describe "the phase checks for similar contributions first" do
    before do
      allow(SimilarContributions::Scopes).to receive(:enabled_for?).and_return(true)
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
    end

    it "sends nothing while the check is running" do
      expect { submit(format: :json) }.not_to have_enqueued_mail(Mailer, :budget_investment_created)

      expect(response.parsed_body["status"]).to eq "processing"
      expect(submitted_investment).to be_draft
    end

    it "mails the author once the citizen publishes after the check" do
      submit(format: :json)
      investment = submitted_investment

      expect { patch publish_draft_budget_investment_path(budget, investment, format: :json) }
        .to have_enqueued_mail(Mailer, :budget_investment_created).with(investment)

      expect(investment.reload).not_to be_draft
    end

    # pins today's behaviour: the publish step does not check that the proposal is still a draft,
    # so sending it again for a published proposal mails the confirmation a second time
    it "mails the author again when the publish step is sent for a published proposal" do
      submit(format: :json)
      investment = submitted_investment
      patch publish_draft_budget_investment_path(budget, investment, format: :json)

      expect { patch publish_draft_budget_investment_path(budget, investment, format: :json) }
        .to have_enqueued_mail(Mailer, :budget_investment_created).with(investment)
    end
  end

  describe "an API client creates a budget proposal" do
    let(:api_client) { create_api_client }

    it "sends no confirmation" do
      expect do
        post "/api/budgets/#{budget.id}/investments",
             params: { budget_investment: {
               heading_id: budget.heading.id, title: "A bench by the river",
               description: "There is nowhere to sit along the path.", resource_terms: true
             }}.to_json,
             headers: { "Authorization" => "Bearer #{api_client.access_token}",
                        "Content-Type" => "application/json" }
      end.not_to have_enqueued_mail(Mailer, :budget_investment_created)

      expect(response).to have_http_status(:created)
      expect(budget.investments.count).to eq 1
    end
  end
end
