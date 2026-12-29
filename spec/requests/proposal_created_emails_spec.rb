require "rails_helper"

# The confirmation (proposal_created) a citizen gets once their proposal is published.
describe "Email to the author of a new proposal", type: :request do
  include ActiveJob::TestHelper
  include ApiClientHelper

  let(:author) { create(:user) }
  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.projekt.update!(activated: true)
    end
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    InvisibleCaptcha.timestamp_enabled = false
    login_as(author)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  def submit(title: "More benches in the park", format: nil, **extra)
    post proposals_path(format: format), params: extra.merge(proposal: {
      projekt_phase_id: projekt_phase.id,
      resource_terms: "1",
      translations_attributes: {
        "0" => { locale: I18n.default_locale, title: title,
                 description: "So that people can rest on their way." }
      }
    })
  end

  def submitted_proposal
    Proposal.unscope(where: :draft).find_by!(author: author)
  end

  describe "the citizen submits the form" do
    it "mails the author the confirmation for the published proposal" do
      expect { submit }.to have_enqueued_mail(Mailer, :proposal_created).with(
        having_attributes(author_id: author.id, title: "More benches in the park")
      )

      expect(submitted_proposal).to be_published
      expect(response).to redirect_to(proposal_path(submitted_proposal))
    end

    it "delivers the confirmation to the author's address" do
      perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { submit }

      expect(ActionMailer::Base.deliveries.map(&:to)).to include [author.email]
    end

    it "sends nothing when the form is invalid" do
      expect { submit(title: "") }.not_to have_enqueued_mail(Mailer, :proposal_created)

      expect(Proposal.unscope(where: :draft).where(author: author)).to be_empty
      expect(response).to have_http_status(:ok)
    end
  end

  describe "the citizen saves the proposal as a draft" do
    it "sends nothing" do
      expect { submit(save_draft: "1") }.not_to have_enqueued_mail(Mailer, :proposal_created)

      expect(submitted_proposal).not_to be_published
      expect(response).to redirect_to(proposal_path(submitted_proposal))
    end

    # pins today's behaviour: the publish button on a saved draft publishes it without the confirmation
    it "sends no confirmation when the author later publishes the draft with the publish button" do
      submit(save_draft: "1")

      expect { patch publish_proposal_path(submitted_proposal) }
        .not_to have_enqueued_mail(Mailer, :proposal_created)

      expect(submitted_proposal.reload).to be_published
    end
  end

  describe "the phase checks for similar contributions first" do
    before do
      allow(SimilarContributions::Scopes).to receive(:enabled_for?).and_return(true)
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
    end

    it "sends nothing while the check is running" do
      expect { submit(format: :json) }.not_to have_enqueued_mail(Mailer, :proposal_created)

      expect(response.parsed_body["status"]).to eq "processing"
      expect(submitted_proposal).not_to be_published
    end

    it "mails the author once the citizen publishes after the check" do
      submit(format: :json)
      proposal = submitted_proposal

      expect { patch publish_draft_proposal_path(proposal, format: :json) }
        .to have_enqueued_mail(Mailer, :proposal_created).with(proposal)

      expect(proposal.reload).to be_published
    end

    # pins today's behaviour: the publish step does not check that the proposal is still a draft,
    # so sending it again for a published proposal mails the confirmation a second time
    it "mails the author again when the publish step is sent for a published proposal" do
      submit(format: :json)
      proposal = submitted_proposal
      patch publish_draft_proposal_path(proposal, format: :json)

      expect { patch publish_draft_proposal_path(proposal, format: :json) }
        .to have_enqueued_mail(Mailer, :proposal_created).with(proposal)
    end
  end

  describe "the citizen publishes a proposal written with the assistant" do
    let!(:draft) do
      create(:proposal, author: author, projekt_phase: projekt_phase, draft: true, published_at: nil)
    end

    it "mails the author the confirmation" do
      translation = draft.translations.first
      params = { proposal: { resource_terms: "1",
                             translations_attributes: { "0" => { id: translation.id, locale: translation.locale,
                                                                 title: translation.title,
                                                                 description: translation.description } } } }

      expect { patch generate_proposal_update_draft_path(draft), params: params }
        .to have_enqueued_mail(Mailer, :proposal_created).with(draft)

      expect(response).to redirect_to(generate_proposal_success_path(draft))
      expect(draft.reload).to be_published
    end

    it "sends nothing when the proposal was already published" do
      draft.update_columns(draft: false, published_at: 1.hour.ago)

      expect { patch generate_proposal_publish_path(draft) }
        .not_to have_enqueued_mail(Mailer, :proposal_created)

      expect(response).to redirect_to(generate_proposal_new_path(projekt_phase_id: projekt_phase.id))
    end
  end

  describe "an API client creates a proposal" do
    let(:api_client) { create_api_client }

    # pins today's behaviour: proposals published through the API never send the confirmation
    it "sends no confirmation" do
      expect do
        post "/api/projekt_phases/#{projekt_phase.id}/proposals",
             params: { proposal: { title: "More benches in the park",
                                   description: "So that people can rest on their way." }}.to_json,
             headers: { "Authorization" => "Bearer #{api_client.access_token}",
                        "Content-Type" => "application/json" }
      end.not_to have_enqueued_mail(Mailer, :proposal_created)

      expect(response).to have_http_status(:created)
      expect(projekt_phase.resources.last).to be_published
    end
  end
end
