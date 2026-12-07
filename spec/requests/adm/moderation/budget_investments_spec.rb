require "rails_helper"

describe "Adm moderation of budget investments", type: :request do
  include ActiveJob::TestHelper

  let!(:investment) { create(:budget_investment) }
  let(:moderator) { create(:moderator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def turbo_put(path)
    put path, headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  it "lets a moderator restore a hidden investment without any mail" do
    investment.hide
    login_as(moderator)

    expect { turbo_put unhide_adm_moderation_budget_investment_path(investment) }.not_to have_enqueued_mail

    expect(response).to have_http_status(:ok)
    expect(investment.reload).not_to be_hidden
    expect(Activity.on(investment).pluck(:action, :user_id)).to eq([["restore", moderator.id]])
  end

  it "lets a moderator ignore the flags of an investment" do
    login_as(moderator)

    turbo_put ignore_flag_adm_moderation_budget_investment_path(investment)

    expect(response).to have_http_status(:ok)
    expect(investment.reload.ignored_flag_at).to be_present
  end

  it "refuses a plain user" do
    investment.hide
    login_as(create(:user))

    turbo_put unhide_adm_moderation_budget_investment_path(investment)

    expect(response).to redirect_to(root_path)
    expect(investment.reload).to be_hidden
  end
end
