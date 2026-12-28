require "rails_helper"

describe "The \"Neu diese Woche\" count on the /adm dashboards", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:created_at, 1.month.ago) } }
  let(:monday_morning) { Time.zone.local(2026, 12, 21, 8, 0) }
  let(:sunday_evening) { Time.zone.local(2026, 12, 20, 20, 0) }

  def created_at(record, time)
    record.tap { |item| item.update_column(:created_at, time) }
  end

  def stat(label_key)
    controller.instance_variable_get(:@stats).find { |entry| entry[:label] == I18n.t(label_key) }[:value]
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    travel_to Time.zone.local(2026, 12, 23, 12, 0)
    login_as(admin)
  end

  it "counts Mängelmelder reports since Monday, not the last seven days" do
    created_at(create(:deficiency_report), monday_morning)
    created_at(create(:deficiency_report), sunday_evening)

    get adm_deficiency_reports_root_path

    expect(stat("adm.deficiency_reports.home.stats.new_this_week")).to eq(1)
  end

  it "counts ideas since Monday" do
    created_at(create(:idea), monday_morning)
    created_at(create(:idea), sunday_evening)

    get adm_ideas_root_path

    expect(stat("adm.ideas.home.stats.new_this_week")).to eq(1)
  end

  it "counts municipal plans since Monday" do
    created_at(create(:municipal_plan), monday_morning)
    created_at(create(:municipal_plan), sunday_evening)

    get adm_municipal_plans_root_path

    expect(stat("adm.municipal_plans.home.stats.new_this_week")).to eq(1)
  end

  it "counts offers since Monday" do
    created_at(create(:offer), monday_morning)
    created_at(create(:offer), sunday_evening)

    get adm_offers_root_path

    expect(stat("adm.offers.home.stats.new_this_week")).to eq(1)
  end

  it "counts new users on the /adm start page since Monday" do
    created_at(create(:user), monday_morning)
    created_at(create(:user), sunday_evening)

    get adm_root_path

    expect(controller.instance_variable_get(:@users_new_week)).to eq(1)
  end
end
