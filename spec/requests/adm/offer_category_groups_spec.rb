require "rails_helper"

describe "Angebote category groups in /adm", type: :request do
  let(:admin) { create(:administrator).user }
  let(:social_area) { Offer::CategoryGroup.find_by!(key: "social_area") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  context "as an administrator" do
    before { login_as(admin) }

    it "lists the groups" do
      get adm_offers_category_groups_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Offer type", "Target group", "Costs", "Accessibility", "Social area")
    end

    it "creates a required group at the end" do
      get new_adm_offers_category_group_path
      expect(response).to have_http_status(:ok)

      post adm_offers_category_groups_path,
           params: { offer_category_group: { name: "Raumart", required: "1" }}

      group = Offer::CategoryGroup.last
      expect(group).to have_attributes(name: "Raumart", required: true, key: nil)
      expect(response).to redirect_to(adm_offers_category_groups_path)
    end

    it "connects the labels of the form to their fields" do
      get new_adm_offers_category_group_path

      page = Capybara.string(response.body)
      expect(page).to have_field(I18n.t("adm.offers.category_groups.form.name_label"), type: "text")
      expect(page).to have_unchecked_field(I18n.t("adm.offers.category_groups.form.required_label"))
    end

    it "shows the form again without a name" do
      post adm_offers_category_groups_path, params: { offer_category_group: { name: "" }}

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "renames a predefined group and changes its required mark" do
      get edit_adm_offers_category_group_path(social_area)
      expect(response).to have_http_status(:ok)

      patch adm_offers_category_group_path(social_area),
            params: { offer_category_group: { name: "Stadtteil", required: "0", key: "costs" }}

      expect(social_area.reload).to have_attributes(name: "Stadtteil", required: false, key: "social_area")
    end

    it "deletes an unused group with its values" do
      group = create(:offer_category_group, name: "Ausstattung")
      value = create(:offer_category, group: group)

      delete adm_offers_category_group_path(group)

      expect(Offer::CategoryGroup.exists?(group.id)).to be false
      expect(Offer::Category.exists?(value.id)).to be false
      expect(flash[:notice]).to eq I18n.t("adm.offers.category_groups.destroy.success")
    end

    it "keeps a group whose values are used and says why" do
      group = create(:offer_category_group, name: "Ausstattung")
      value = create(:offer_category, group: group)
      create(:offer, categories: [value, create(:offer_category, :offer_type),
                                  create(:offer_category, :social_area)])

      delete adm_offers_category_group_path(group)

      expect(Offer::CategoryGroup.exists?(group.id)).to be true
      expect(flash[:alert]).to eq I18n.t("activerecord.errors.models.offer/category_group.in_use")
    end

    it "reorders the groups" do
      groups = Offer::CategoryGroup.all.to_a

      patch order_category_groups_adm_offers_category_groups_path,
            params: { tree: groups.reverse.map { |group| { id: group.id } }}, as: :json

      expect(response).to have_http_status(:ok)
      expect(Offer::CategoryGroup.all.to_a).to eq groups.reverse
    end
  end

  it "lets the offers team manage the groups" do
    login_as(create(:offer_manager).user)

    get adm_offers_category_groups_path

    expect(response).to have_http_status(:ok)
  end

  it "turns any other user away" do
    login_as(create(:user))

    get adm_offers_category_groups_path

    expect(response).to redirect_to(adm_root_path)
  end
end
