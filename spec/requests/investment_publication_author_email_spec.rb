require "rails_helper"

# Publishing a proposal of a participatory budget goes through the same publishing service as an
# ordinary proposal; the author gets the investment confirmation, never proposal_created.
describe "Author email when a citizen publishes an investment proposal", type: :request do
  include ActiveJob::TestHelper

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

  def submit
    post budget_investments_path(budget), params: {
      budget_investment: {
        resource_terms: "1",
        translations_attributes: {
          "0" => { locale: I18n.default_locale, title: "A bench by the river",
                   description: "There is nowhere to sit along the path." }
        }
      }
    }
  end

  it "does not send proposal_created, only the investment confirmation" do
    expect { submit }
      .to have_enqueued_mail(Mailer, :budget_investment_created)
      .and(not_have_enqueued_mail(Mailer, :proposal_created))

    expect(Budget::Investment.unscope(where: :draft).find_by!(author: author)).not_to be_draft
  end

  def not_have_enqueued_mail(*)
    have_enqueued_mail(*).exactly(0).times
  end
end
