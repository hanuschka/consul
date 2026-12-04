require "rails_helper"

describe Adm::LandingPages::LandingPagePolicy do
  let(:page) { SiteCustomization::Page.create!(title: "Mobilität", slug: "mobil", status: "draft", landing: true) }
  let(:other_page) { SiteCustomization::Page.create!(title: "Klima", slug: "klima", status: "draft", landing: true) }

  def landing_page_manager(*pages, manage_all: false)
    user = create(:user)
    manager = LandingPageManager.create!(user: user, manage_all_landing_pages: manage_all)
    pages.each { |assigned| LandingPageManagerAssignment.create!(page: assigned, landing_page_manager: manager) }
    user
  end

  def permissions(user, record = page)
    policy = described_class.new(user, record)
    %i[index? create? edit? update? destroy?].index_with { |action| policy.public_send(action) }
  end

  it "allows everything to an administrator" do
    expect(permissions(create(:administrator).user).values).to all(be true)
  end

  it "allows everything to a manager of all landing pages" do
    expect(permissions(landing_page_manager(manage_all: true)).values).to all(be true)
  end

  it "lets a manager edit the assigned page, but not create or delete pages" do
    expect(permissions(landing_page_manager(page))).to eq(
      index?: true, create?: false, edit?: true, update?: true, destroy?: false
    )
  end

  it "lets a manager open the section, but not edit a page assigned to someone else" do
    expect(permissions(landing_page_manager(other_page))).to eq(
      index?: true, create?: false, edit?: false, update?: false, destroy?: false
    )
  end

  it "allows nothing to a super projekt manager or a citizen" do
    [create(:projekt_manager, :manage_all).user, create(:user)].each do |user|
      expect(permissions(user).values).to all(be_falsey)
    end
  end

  it "lets a manager of all landing pages edit pages that are not landing pages" do
    footer_page = SiteCustomization::Page.footer_pages.find_by!(footer_key: "impressum")
    projekt_page = create(:projekt).page
    user = landing_page_manager(manage_all: true)

    expect(described_class.new(user, footer_page).update?).to be true
    expect(described_class.new(user, projekt_page).update?).to be true
  end

  describe "Scope" do
    def resolve(user)
      described_class::Scope.new(user, SiteCustomization::Page).resolve
    end

    before do
      page
      other_page
    end

    it "contains all landing pages and no other pages for administrators and managers of all pages" do
      [create(:administrator).user, landing_page_manager(manage_all: true)].each do |user|
        expect(resolve(user)).to match_array [page, other_page]
      end
    end

    it "contains only the assigned pages for a manager" do
      expect(resolve(landing_page_manager(page))).to eq [page]
    end

    it "is empty for everyone else" do
      expect(resolve(create(:projekt_manager, :manage_all).user)).to be_empty
      expect(resolve(create(:user))).to be_empty
    end
  end
end
