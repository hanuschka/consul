require "rails_helper"

describe "Pagination in /adm", type: :request do
  let(:admin) { create(:administrator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(admin)
  end

  it "sends a page past the end to the last page and keeps the other parameters" do
    11.times { |i| Tag.create!(name: "Schlagwort #{i}", kind: "category") }

    get adm_tags_path, params: { page: 99, search: "Schlagwort" }

    expect(response).to redirect_to("#{adm_tags_path}?page=2&search=Schlagwort")
  end

  it "shows a page within the range" do
    11.times { |i| Tag.create!(name: "Schlagwort #{i}", kind: "category") }

    get adm_tags_path, params: { page: 2 }

    expect(response).to have_http_status(:ok)
  end

  it "sends an activity page past the end to the last one and leaves the page of the table alone" do
    11.times { SectionActivity.create!(section: "moderation", action: "created") }

    get adm_moderation_root_path, params: { activity_page: 99, page: 1 }

    expect(response).to redirect_to("#{adm_moderation_root_path}?activity_page=2&page=1")
  end
end
