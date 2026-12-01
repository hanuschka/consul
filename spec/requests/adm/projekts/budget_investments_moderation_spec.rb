require "rails_helper"

describe "Adm projekt budget investment moderation", type: :request do
  include ActiveJob::TestHelper

  let!(:investment) { create(:budget_investment) }
  let(:projekt_phase) { investment.budget.projekt_phase }
  let(:admin) { create(:administrator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(admin)
  end

  def turbo_put(path)
    put path, headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  def attach_image(imageable)
    image = imageable.build_image(user: admin)
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)
    image
  end

  it "restores a hidden investment without any mail" do
    investment.hide

    expect { turbo_put unhide_adm_projekts_phase_budget_investment_path(projekt_phase, investment) }
      .not_to have_enqueued_mail

    expect(response).to have_http_status(:ok)
    expect(investment.reload).not_to be_hidden
    expect(Activity.on(investment).pluck(:action, :user_id)).to eq([["restore", admin.id]])
  end

  it "ignores the flags of an investment" do
    turbo_put ignore_flag_adm_projekts_phase_budget_investment_path(projekt_phase, investment)

    expect(response).to have_http_status(:ok)
    expect(investment.reload.ignored_flag_at).to be_present
  end

  it "conceals and shows the image of an investment" do
    image = attach_image(investment)
    path = toggle_image_concealed_adm_projekts_phase_budget_investment_path(projekt_phase, investment)

    patch path

    expect(response).to redirect_to(adm_projekts_phase_budget_investment_path(projekt_phase, investment))
    expect(image.reload.concealed).to be true

    patch path

    expect(image.reload.concealed).to be false
  end
end
