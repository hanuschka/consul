require "rails_helper"

# The email (proposal_official_answer) the author of a proposal gets when staff save an official answer.
describe "Email to the author about an official answer to their proposal", type: :request do
  include ActiveJob::TestHelper
  include ApiClientHelper

  let(:projekt_phase) { create(:proposal_phase) }
  let(:author) { create(:user) }
  let!(:proposal) { create(:proposal, projekt_phase: projekt_phase, author: author) }
  let(:answer_path) { update_official_answer_adm_projekts_phase_proposal_path(projekt_phase, proposal) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["proposals.email_on_official_answer"] = true
    login_as(create(:administrator).user)
  end

  def save_official_answer(text)
    patch answer_path, params: { proposal: { official_answer: text }}, as: :turbo_stream
  end

  it "delivers the answer to the author's address" do
    perform_enqueued_jobs { save_official_answer("<p>We will build it</p>") }

    expect(ActionMailer::Base.deliveries.map(&:to)).to eq [[author.email]]
    expect(ActionMailer::Base.deliveries.last.subject)
      .to eq I18n.t("mailers.proposal_official_answer.subject")
  end

  it "sends nothing while the email is switched off" do
    Setting["proposals.email_on_official_answer"] = nil

    expect { save_official_answer("<p>We will build it</p>") }
      .not_to have_enqueued_mail(Mailer, :proposal_official_answer)

    expect(proposal.reload.official_answer).to eq "<p>We will build it</p>"
  end

  it "sends nothing when the same answer is saved again" do
    proposal.update!(official_answer: "<p>We will build it</p>")

    expect { save_official_answer("<p>We will build it</p>") }
      .not_to have_enqueued_mail(Mailer, :proposal_official_answer)

    expect(response).to have_http_status(:ok)
  end

  it "sends nothing when the answer is cleared" do
    proposal.update!(official_answer: "<p>We will build it</p>")

    expect { save_official_answer("") }.not_to have_enqueued_mail(Mailer, :proposal_official_answer)

    expect(proposal.reload.official_answer).to be_blank
  end

  # pins today's behaviour: every change of the text mails the author again
  it "mails the author again each time the answer is changed" do
    save_official_answer("<p>We will build it</p>")

    expect { save_official_answer("<p>We will build it next year</p>") }
      .to have_enqueued_mail(Mailer, :proposal_official_answer).with(proposal)
  end

  # pins today's behaviour: the mail hangs on the proposal itself, so an API client
  # that writes the answer mails the author as well
  it "mails the author when an API client saves the answer" do
    api_client = create_api_client

    expect do
      patch "/api/proposals/#{proposal.id}",
            params: { proposal: { official_answer: "<p>We will build it</p>" }}.to_json,
            headers: { "Authorization" => "Bearer #{api_client.access_token}",
                       "Content-Type" => "application/json" }
    end.to have_enqueued_mail(Mailer, :proposal_official_answer).with(proposal)

    expect(response).to have_http_status(:ok)
  end
end
