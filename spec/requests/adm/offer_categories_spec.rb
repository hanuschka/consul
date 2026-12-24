require "rails_helper"

describe "Angebote categories in /adm", type: :request do
  let(:admin) { create(:administrator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  context "as an administrator" do
    before { login_as(admin) }

    let(:social_area) { Offer::CategoryGroup.find_by!(key: "social_area") }
    let(:rooms) { create(:offer_category_group, name: "Raumart") }

    it "lists only the values of the chosen group" do
      create(:offer_category, :social_area, name: "Nord")
      create(:offer_category, :target_group, name: "Senioren")

      get adm_offers_categories_path(group_id: social_area.id)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Nord")
      expect(response.body).not_to include("Senioren")
    end

    it "opens on the first group when none is given" do
      create(:offer_category, :offer_type, name: "Sportkurs")

      get adm_offers_categories_path

      expect(response.body).to include("Sportkurs")
    end

    it "answers an unknown group with not found" do
      expect { get adm_offers_categories_path(group_id: 0) }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "creates a value in the group of the tab it came from" do
      get new_adm_offers_category_path(group_id: rooms.id)
      expect(response).to have_http_status(:ok)

      post adm_offers_categories_path(group_id: rooms.id), params: { offer_category: { name: "Saal" }}

      category = Offer::Category.unscoped.last
      expect(category.name).to eq "Saal"
      expect(category.group).to eq rooms
      expect(response).to redirect_to(adm_offers_categories_path(group_id: rooms.id))
    end

    it "shows the form again without a name" do
      post adm_offers_categories_path(group_id: rooms.id), params: { offer_category: { name: "" }}

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "does not let an edit change the group" do
      category = create(:offer_category, :costs, name: "kostenfrei")

      patch adm_offers_category_path(category),
            params: { offer_category: { name: "gratis", offer_category_group_id: social_area.id }}

      expect(category.reload.name).to eq "gratis"
      expect(category.group.key).to eq "costs"
    end

    it "saves search keywords that find the offers of the value right away" do
      allow(SearchDictionarySelector).to receive(:call).and_return("german")
      category = create(:offer_category, :accessibility, name: "Barrierefrei")
      create(:offer, title: "Saal am Markt", categories: [category])

      get edit_adm_offers_category_path(category)
      expect(response.body).to include(I18n.t("adm.offers.categories.form.keywords_label"))

      patch adm_offers_category_path(category),
            params: { offer_category: { name: "Barrierefrei", keywords: "rollstuhlgerecht, stufenlos" }}

      expect(category.reload.keywords).to eq "rollstuhlgerecht, stufenlos"
      expect(Offer.search("stufenlos").map(&:title)).to eq ["Saal am Markt"]
    end

    it "deletes an unused value" do
      category = create(:offer_category, :target_group)

      delete adm_offers_category_path(category)

      expect(Offer::Category.exists?(category.id)).to be false
    end

    it "keeps a value an offer uses" do
      category = create(:offer_category, :social_area)
      create(:offer, categories: [create(:offer_category, :offer_type), category])

      delete adm_offers_category_path(category)

      expect(Offer::Category.exists?(category.id)).to be true
      expect(flash[:alert]).to eq I18n.t("adm.offers.categories.destroy.cannot_destroy")
    end

    it "reorders the values of one group" do
      first = create(:offer_category, group: rooms)
      second = create(:offer_category, group: rooms)

      patch order_categories_adm_offers_categories_path(group_id: rooms.id),
            params: { tree: [{ id: second.id }, { id: first.id }] }, as: :json

      expect(response).to have_http_status(:ok)
      expect(rooms.categories.reload).to eq [second, first]
    end

    it "refuses to reorder a value of another group" do
      other = create(:offer_category, :social_area)

      expect do
        patch order_categories_adm_offers_categories_path(group_id: rooms.id),
              params: { tree: [{ id: other.id }] }, as: :json
      end.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  it "turns any other user away" do
    login_as(create(:user))

    get adm_offers_categories_path

    expect(response).to redirect_to(adm_root_path)
  end
end
