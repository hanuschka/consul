require "rails_helper"

describe "Adm landing page menu items", type: :request do
  let(:page) { create_landing_page("mobil") }
  let(:other_page) { create_landing_page("klima") }
  let(:user) { landing_page_manager(page) }

  def create_landing_page(slug)
    SiteCustomization::Page.create!(title: "Mobilität", slug: slug, status: "published", landing: true)
  end

  def landing_page_manager(*pages)
    user = create(:user)
    manager = LandingPageManager.create!(user: user)
    pages.each { |assigned| LandingPageManagerAssignment.create!(page: assigned, landing_page_manager: manager) }
    user
  end

  def create_item(landing_page)
    NavbarItem.create!(kind: "external", external_url: "https://example.org", custom_title: "Link",
                       landing_page: landing_page)
  end

  def item_params(landing_page_id)
    { navbar_item: { kind: "external", external_url: "https://example.org", custom_title: "Link",
                     landing_page_id: landing_page_id } }
  end

  before { login_as(user) }

  it "lets a manager add an item to the menu of its page" do
    post adm_landing_pages_landing_page_navbar_items_path(page), params: item_params(page.id)

    expect(NavbarItem.for_landing_page(page.id).count).to eq 1
    expect(response).to redirect_to(edit_adm_landing_pages_landing_page_path(page, anchor: "navbar"))
  end

  it "refuses a manager an item in the menu of another page or in the main menu" do
    post adm_landing_pages_landing_page_navbar_items_path(other_page), params: item_params(other_page.id)
    expect(response).to redirect_to(root_path)

    post adm_navbar_items_path, params: item_params(nil)
    expect(response).to redirect_to(root_path)

    expect(NavbarItem.count).to eq 0
  end

  it "refuses a manager to change or delete an item of another page" do
    item = create_item(other_page)

    patch adm_landing_pages_landing_page_navbar_item_path(other_page, item),
          params: { navbar_item: { custom_title: "Geändert" } }
    delete adm_landing_pages_landing_page_navbar_item_path(other_page, item)

    expect(item.reload.custom_title).to eq "Link"
    expect(response).to redirect_to(root_path)
  end

  it "refuses a manager to move an item of its page into the menu of another page or the main menu" do
    item = create_item(page)

    patch adm_landing_pages_landing_page_navbar_item_path(page, item), params: item_params(other_page.id)
    expect(response).to redirect_to(root_path)

    patch adm_landing_pages_landing_page_navbar_item_path(page, item), params: item_params(nil)
    expect(response).to redirect_to(root_path)

    expect(item.reload.landing_page_id).to eq page.id
  end

  it "lets a manager of both pages move an item between their menus" do
    login_as(landing_page_manager(page, other_page))
    item = create_item(page)

    patch adm_landing_pages_landing_page_navbar_item_path(page, item), params: item_params(other_page.id)

    expect(item.reload.landing_page_id).to eq other_page.id
  end

  it "lets a manager sort the menu of its page" do
    first = create_item(page)
    second = create_item(page)

    patch reorder_adm_landing_pages_landing_page_navbar_items_path(page),
          params: { tree: [{ id: second.id, children: [{ id: first.id }] }] }, as: :json

    expect(response).to have_http_status(:ok)
    expect(second.reload).to have_attributes(parent_id: nil, position: 1)
    expect(first.reload).to have_attributes(parent_id: second.id, position: 1)
  end

  it "refuses a manager to sort the menu of another page or the main menu" do
    item = create_item(other_page)

    patch reorder_adm_landing_pages_landing_page_navbar_items_path(other_page),
          params: { tree: [{ id: item.id }] }, as: :json
    expect(response).to redirect_to(root_path)

    patch reorder_adm_navbar_items_path, params: { tree: [{ id: item.id }] }, as: :json
    expect(response).to redirect_to(root_path)
  end

  it "does not let a manager pull an item of another menu into the menu of its page while sorting" do
    own = create_item(page)
    foreign = create_item(other_page)

    expect do
      patch reorder_adm_landing_pages_landing_page_navbar_items_path(page),
            params: { tree: [{ id: own.id, children: [{ id: foreign.id }] }] }, as: :json
    end.to raise_error(ActiveRecord::RecordNotFound)

    expect(foreign.reload.parent_id).to be_nil
  end

  it "lets an administrator sort the menu" do
    login_as(create(:administrator).user)
    first = create_item(page)
    second = create_item(page)

    patch reorder_adm_landing_pages_landing_page_navbar_items_path(page),
          params: { tree: [{ id: second.id, children: [{ id: first.id }] }] }, as: :json

    expect(response).to have_http_status(:ok)
    expect(second.reload).to have_attributes(parent_id: nil, position: 1)
    expect(first.reload).to have_attributes(parent_id: second.id, position: 1)
  end
end
