require "rails_helper"

describe "Angebote list in /adm", type: :request do
  let(:admin) { create(:administrator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def listed_titles
    Nokogiri::HTML(response.body).css("tbody [data-field='title']")
            .map { |cell| cell.text.strip }.reject(&:empty?)
  end

  context "as an administrator" do
    before { login_as(admin) }

    it "lists every offer with its offer type and Sozialraum" do
      offer_type = create(:offer_category, :offer_type, name: "Sportkurs")
      area = create(:offer_category, :social_area, name: "Nord")
      create(:offer, title: "Schwimmen für Kinder", categories: [offer_type, area])

      get adm_offers_offers_list_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Schwimmen für Kinder", "Sportkurs", "Nord")
    end

    it "links to the CSV download" do
      get adm_offers_offers_list_path

      expect(Nokogiri::HTML(response.body).css("a[href='#{adm_offers_offers_list_path(format: :csv)}']")).to be_present
    end

    it "shows the provider of an offer in a column that the column chooser offers by default" do
      create(:offer, title: "Lesecafé", provider: create(:offer_provider, name: "Stadtteilzentrum Nord"))

      get adm_offers_offers_list_path

      page = Nokogiri::HTML(response.body)
      expect(page.at_css("thead th[data-field='provider']").text)
        .to include(I18n.t("adm.offers.offers.index.table.provider"))
      expect(page.at_css("tbody td[data-field='provider']").text.strip).to eq "Stadtteilzentrum Nord"

      defaults = page.at_css("[data-adm-column-selector-defaults-value]")["data-adm-column-selector-defaults-value"]
      expect(defaults.split(",")).to eq %w[title provider offer_type review_status visibility]
    end

    it "leaves the provider cell empty for an offer without provider" do
      create(:offer, title: "Lesecafé", provider: nil)

      get adm_offers_offers_list_path

      expect(Nokogiri::HTML(response.body).at_css("tbody td[data-field='provider']").text.strip).to eq ""
    end

    it "lets long texts wrap, so the status columns and the actions stay in view" do
      create(:offer, title: "Lesecafé", provider: create(:offer_provider))

      get adm_offers_offers_list_path

      row = Nokogiri::HTML(response.body).at_css("tbody tr")
      %w[title provider offer_type social_area].each do |field|
        expect(row.at_css("[data-field='#{field}']")["class"]).to include("adm-table-cell--wrap")
      end
    end

    describe "link to the public site" do
      def frontend_link
        Nokogiri::HTML(response.body).at_css("a.adm-frontend-link")
      end

      def label_for(name)
        I18n.t("components.adm.header_component.frontend_labels.view_feature", feature: name)
      end

      it "opens the public overview and carries the default name of the module" do
        get adm_offers_offers_list_path

        expect(frontend_link["href"]).to eq offers_path
        expect(frontend_link.text).to include(label_for(I18n.t("custom.offers.index.title")))
      end

      it "carries the configured name of the module on every page of the section" do
        Setting["offers.feature_name"] = "Angebotslandkarte"

        [adm_offers_root_path, adm_offers_providers_path, adm_offers_settings_path].each do |path|
          get path

          expect(frontend_link["href"]).to eq offers_path
          expect(frontend_link.text).to include(label_for("Angebotslandkarte"))
        end
      end
    end

    it "finds offers by title" do
      create(:offer, title: "Schwimmen für Kinder")
      create(:offer, title: "Lesecafé")

      get adm_offers_offers_list_path, params: { title__search: "schwimm" }

      expect(listed_titles).to eq ["Schwimmen für Kinder"]
    end

    it "shows the newest change first and sorts by title on request" do
      create(:offer, title: "Bewegung").update_column(:updated_at, 2.days.ago)
      create(:offer, title: "Atelier").update_column(:updated_at, 1.day.ago)
      create(:offer, title: "Chor").update_column(:updated_at, 3.days.ago)

      get adm_offers_offers_list_path
      expect(listed_titles).to eq %w[Atelier Bewegung Chor]

      get adm_offers_offers_list_path, params: { sort_by: "title", sort_direction: "desc" }
      expect(listed_titles).to eq %w[Chor Bewegung Atelier]
    end

    it "filters by check status and visibility" do
      create(:offer, title: "Atelier", review_status: :added)
      create(:offer, title: "Bewegung", review_status: :changed).suspend!
      create(:offer, title: "Chor")

      get adm_offers_offers_list_path, params: { review_status: %w[added changed], sort_by: "title" }
      expect(listed_titles).to eq %w[Atelier Bewegung]

      get adm_offers_offers_list_path, params: { visibility: ["suspended"] }
      expect(listed_titles).to eq ["Bewegung"]

      get adm_offers_offers_list_path, params: { visibility: ["visible"], sort_by: "title" }
      expect(listed_titles).to eq %w[Atelier Chor]
    end

    it "downloads the filtered list as CSV" do
      create(:offer, title: "Schwimmen für Kinder")
      create(:offer, title: "Lesecafé")

      get adm_offers_offers_list_path(format: :csv, title__search: "schwimmen")

      expect(response.media_type).to eq "text/csv"
      expect(response.headers["Content-Disposition"]).to include(I18n.t("adm.offers.offers.index.export_filename"))
      expect(response.body).to include("Schwimmen für Kinder")
      expect(response.body).not_to include("Lesecafé")
    end

    it "filters deactivated and expired offers" do
      create(:offer, title: "Atelier").deactivate!
      create(:offer, title: "Bewegung", expires_on: Date.current - 1)
      create(:offer, title: "Chor", expires_on: Date.current)

      get adm_offers_offers_list_path, params: { visibility: ["deactivated"] }
      expect(listed_titles).to eq ["Atelier"]

      get adm_offers_offers_list_path, params: { visibility: %w[deactivated expired], sort_by: "title" }
      expect(listed_titles).to eq %w[Atelier Bewegung]

      get adm_offers_offers_list_path, params: { visibility: ["visible"] }
      expect(listed_titles).to eq ["Chor"]
    end

    describe "editing" do
      let(:sport) { create(:offer_category, :offer_type, name: "Sportkurs") }
      let(:north) { create(:offer_category, :social_area, name: "Nord") }
      let(:south) { create(:offer_category, :social_area, name: "Süd") }
      let(:offer) { create(:offer, title: "Schwimmen", categories: [sport, north]) }

      it "shows the form with the current values" do
        get edit_adm_offers_offer_path(offer)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Schwimmen", "Sportkurs", "Nord")
      end

      it "saves fields, categories and the map position" do
        patch adm_offers_offer_path(offer), params: { offer: {
          title: "Schwimmen für Kinder",
          short_description: "<p>Neu</p>",
          times: "dienstags 15–17 Uhr",
          costs: "5 €",
          address: "Marktplatz 1, Musterstadt",
          contact_email: "info@example.org",
          category_ids: ["", sport.id, south.id],
          map_location_attributes: { latitude: 50.92, longitude: 11.58, zoom: 14 }
        } }

        expect(response).to redirect_to(adm_offers_root_path)
        offer.reload
        expect(offer.title).to eq "Schwimmen für Kinder"
        expect(offer.times).to eq "dienstags 15–17 Uhr"
        expect(offer.costs).to eq "5 €"
        expect(offer.categories).to match_array [sport, south]
        expect(offer.map_location.latitude).to eq 50.92
      end

      it "shows where the offer takes place, with address and map only for a place" do
        offer.update!(location_type: "hybrid")

        get edit_adm_offers_offer_path(offer)

        page = Nokogiri::HTML(response.body)
        expect(page.css("input[type=radio][name='offer[location_type]']").map { |radio| radio["value"] })
          .to eq Offer::LOCATION_TYPES
        expect(page.at_css("input[name='offer[location_type]'][checked]")["value"]).to eq "hybrid"
        section = page.at_css("[data-shared--visibility-toggle-show-for-value='on_site hybrid']")
        expect(section.at_css("[data-shared--visibility-toggle-target='shown'] input[name='offer[address]']"))
          .to be_present
      end

      it "makes an offer online and drops its address" do
        offer.update!(address: "Marktplatz 1, Musterstadt")

        patch adm_offers_offer_path(offer), params: { offer: { location_type: "online" } }

        expect(response).to redirect_to(adm_offers_root_path)
        expect(offer.reload).to be_location_online
        expect(offer.address).to be_nil
      end

      it "keeps the categories when the save fails" do
        patch adm_offers_offer_path(offer), params: { offer: {
          title: "", category_ids: ["", sport.id, south.id]
        } }

        expect(response).to have_http_status(:unprocessable_entity)
        expect(offer.reload.categories).to match_array [sport, north]
      end

      it "refuses to save without a Sozialraum" do
        patch adm_offers_offer_path(offer), params: { offer: { category_ids: ["", sport.id] } }

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.body).to include(
          I18n.t("activerecord.errors.models.offer.category_required",
                 category: I18n.t("activerecord.attributes.offer/category.kinds.social_area"))
        )
        expect(offer.reload.categories).to match_array [sport, north]
      end

      it "offers the image field" do
        get edit_adm_offers_offer_path(offer)

        expect(Nokogiri::HTML(response.body).css("[name^='offer[image_attributes]']")).to be_present
      end

      context "while images are switched off" do
        before { Setting["offers.images"] = nil }

        it "has no image field" do
          get edit_adm_offers_offer_path(offer)

          expect(response).to have_http_status(:ok)
          expect(Nokogiri::HTML(response.body).css("[name^='offer[image_attributes]']")).to be_empty
          expect(response.body).not_to include(I18n.t("adm.offers.offers.form.hints.image"))
        end

        it "keeps a stored image when a crafted request tries to remove it" do
          image = offer.build_image(user: offer.author, title: "Schwimmen")
          image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
          image.save!(validate: false)

          patch adm_offers_offer_path(offer), params: { offer: {
            title: "Schwimmen für Kinder", image_attributes: { id: image.id, _destroy: "1" }
          } }

          expect(response).to redirect_to(adm_offers_root_path)
          expect(offer.reload.title).to eq "Schwimmen für Kinder"
          expect(offer.image).to eq image
        end
      end

      it "assigns and removes the provider" do
        provider = create(:offer_provider, name: "Anbieter X")

        get edit_adm_offers_offer_path(offer)
        expect(response.body).to include("Anbieter X")

        patch adm_offers_offer_path(offer), params: { offer: { provider_id: provider.id } }
        expect(offer.reload.provider).to eq provider

        patch adm_offers_offer_path(offer), params: { offer: { provider_id: "" } }
        expect(offer.reload.provider).to be_nil
      end
    end

    it "deletes an offer" do
      offer = create(:offer)

      delete adm_offers_offer_path(offer)

      expect(Offer.exists?(offer.id)).to be false
      expect(response).to redirect_to(adm_offers_root_path)
    end

    it "marks an offer as checked" do
      offer = create(:offer, review_status: :changed)

      patch mark_checked_adm_offers_offer_path(offer)

      expect(offer.reload).to be_review_checked
      expect(response).to redirect_to(adm_offers_root_path)
    end

    it "hides an offer and shows it again" do
      offer = create(:offer)

      patch suspend_adm_offers_offer_path(offer)
      expect(offer.reload).to be_suspended

      patch unsuspend_adm_offers_offer_path(offer)
      expect(offer.reload).not_to be_suspended
    end
  end

  context "as another user" do
    before { login_as(create(:user)) }

    it "is turned away from the list" do
      get adm_offers_offers_list_path

      expect(response).to redirect_to(adm_root_path)
    end

    it "cannot download the list as CSV" do
      create(:offer, title: "Schwimmen")

      get adm_offers_offers_list_path(format: :csv)

      expect(response.body).not_to include("Schwimmen")
    end

    it "cannot edit an offer" do
      offer = create(:offer, title: "Schwimmen")

      patch adm_offers_offer_path(offer), params: { offer: { title: "Gekapert" } }

      expect(offer.reload.title).to eq "Schwimmen"
    end

    it "cannot delete an offer" do
      offer = create(:offer)

      delete adm_offers_offer_path(offer)

      expect(Offer.exists?(offer.id)).to be true
    end

    it "cannot hide or check an offer" do
      offer = create(:offer, review_status: :added)

      patch suspend_adm_offers_offer_path(offer)
      patch mark_checked_adm_offers_offer_path(offer)

      expect(offer.reload).not_to be_suspended
      expect(offer).to be_review_added
    end
  end
end
