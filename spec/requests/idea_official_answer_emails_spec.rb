require "rails_helper"

# The email (IdeaMailer#notify_author_about_official_answer) the author of an
# idea gets when it receives its first official answer. The rules live in
# spec/services/ideas/official_answer_notifier_spec.rb, /adm is covered in
# spec/requests/adm/ideas/ideas_spec.rb.
describe "Email to the author about the official answer to their idea", type: :request do
  include ActiveJob::TestHelper
  include ApiClientHelper

  let!(:idea) { create(:idea) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  it "mails the author when idea management saves the first answer" do
    login_as(create(:administrator).user)
    translation = idea.translations.first
    params = { idea: { translations_attributes: [
      { id: translation.id, locale: translation.locale, official_answer: "<p>We will build it</p>" }
    ]}}

    expect { patch idea_management_idea_path(idea), params: params }
      .to have_enqueued_mail(IdeaMailer, :notify_author_about_official_answer).with(idea)

    expect(response).to redirect_to(idea_management_ideas_path)
  end

  it "mails the author when an API client saves the first answer" do
    api_client = create_api_client

    expect do
      patch(
        api_idea_path(idea),
        params: { idea: { official_answer: "<p>We will build it</p>" }}.to_json,
        headers: { "Authorization" => "Bearer #{api_client.access_token}", "Content-Type" => "application/json" }
      )
    end.to have_enqueued_mail(IdeaMailer, :notify_author_about_official_answer).with(idea)

    expect(response).to have_http_status(:ok)
  end
end
