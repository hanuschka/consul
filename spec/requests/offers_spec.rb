require "rails_helper"

describe "Angebote provider form", type: :request do
  let(:admin) { create(:administrator).user }
  let(:offer_type) { create(:offer_category, :offer_type, name: "Sportkurs") }
  let(:social_area) { create(:offer_category, :social_area, name: "Nord") }

  def offer_attributes(**overrides)
    {
      translations_attributes: { "0" => { locale: "de", title: "Schwimmen für Kinder",
                                          short_description: "<p>Im Hallenbad</p>" } },
      category_ids: ["", offer_type.id, social_area.id],
      contact_email: "angebote@example.org"
    }.merge(overrides)
  end

  before do
    allow(Setting).to receive(:[]).and_call_original
    allow(Setting).to receive(:[]).with("process.offers").and_return(false)
  end

  context "as an administrator" do
    before do
      login_as(admin)
      allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
      allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    end

    it "opens the empty form while the module is switched off" do
      offer_type
      social_area

      get new_offer_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Sportkurs", "Nord")
    end

    it "opens the form of an existing offer" do
      offer = create(:offer, title: "Lesecafé", categories: [offer_type, social_area])

      get edit_offer_path(offer)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Lesecafé")
    end

    it "creates an offer while the module is switched off and shows it" do
      expect do
        post offers_path, params: { offer: offer_attributes }
      end.to change(Offer, :count).by(1)

      offer = Offer.last
      expect(response).to redirect_to(offer_path(offer))
      expect(offer.author).to eq admin
      expect(offer.title).to eq "Schwimmen für Kinder"
      expect(offer.categories).to contain_exactly(offer_type, social_area)
    end

    it "does not create an offer without the required categories" do
      expect do
        post offers_path, params: { offer: offer_attributes(category_ids: [""]) }
      end.not_to change(Offer, :count)

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "updates an offer and its categories" do
      offer = create(:offer, categories: [offer_type, social_area])
      other_area = create(:offer_category, :social_area, name: "Süd")

      patch offer_path(offer), params: { offer: { category_ids: ["", offer_type.id, other_area.id] } }

      expect(response).to redirect_to(offer_path(offer))
      expect(offer.reload.categories).to contain_exactly(offer_type, other_area)
    end

    it "keeps the categories when the update is invalid" do
      offer = create(:offer, categories: [offer_type, social_area])

      patch offer_path(offer), params: { offer: { category_ids: ["", offer_type.id] } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(offer.reload.categories).to contain_exactly(offer_type, social_area)
    end

    it "labels title and short description visibly and marks them as required" do
      get new_offer_path

      form = Nokogiri::HTML(response.body).at_css("form.offer-form")
      title = form.at_css("textarea[name='offer[translations_attributes][0][title]']")
      description = form.at_css("textarea[name='offer[translations_attributes][0][short_description]']")
      label_of = ->(field) { form.at_css("label[for='#{field["id"]}']") }

      expect(label_of.call(title).text.squish)
        .to eq "#{Offer.human_attribute_name(:title)} #{I18n.t("custom.offers.form.required")}"
      expect(label_of.call(title)["class"].to_s).not_to include("show-for-sr")
      expect(title["required"]).to be_present
      expect(title["aria-required"]).to eq "true"
      expect(title["placeholder"]).to eq I18n.t("custom.offers.form.placeholders.title")

      expect(label_of.call(description).text.squish)
        .to eq "#{Offer.human_attribute_name(:short_description)} #{I18n.t("custom.offers.form.required")}"
      expect(label_of.call(description)["class"].to_s).not_to include("show-for-sr")
      expect(description["aria-required"]).to eq "true"
      expect(description["placeholder"]).to eq I18n.t("custom.offers.form.placeholders.short_description")
    end

    it "explains the image in one line and labels the credits field" do
      set_setting("uploads.images.max_size", 10)
      set_setting("uploads.images.content_types", "image/jpeg image/png image/gif")

      get new_offer_path

      image_field = Nokogiri::HTML(response.body).at_css("form.offer-form .banner-editor-image-attachment")
      hints = image_field.css(".user-resource-image-upload--label .user-resource-image-upload--hint")
      formats = "jpg, png #{I18n.t("custom.user_resources.image_upload.formats_connector")} gif"
      expect(hints.map { |hint| hint.text.squish })
        .to eq [I18n.t("custom.offers.form.image_upload.hint", size: 10, formats: formats)]

      credits = image_field.at_css("input[name='offer[image_attributes][credits]']")
      label = image_field.at_css("label[for='#{credits["id"]}']")
      expect(label.text.squish).to eq I18n.t("custom.offers.form.image_upload.credits_label")
      expect(label["class"].to_s).not_to include("show-for-sr")
      expect(credits["placeholder"]).to be_blank
    end

    context "while images are switched off" do
      before { Setting["offers.images"] = nil }

      it "has no image field in the form" do
        get new_offer_path

        form = Nokogiri::HTML(response.body).at_css("form.offer-form")
        expect(form.at_css(".banner-editor-image-attachment")).to be_nil
        expect(form.at_css("[name^='offer[image_attributes]']")).to be_nil
        expect(form.at_css("textarea[name='offer[translations_attributes][0][title]']")).to be_present
      end

      it "leaves a stored image alone, also when a request tries to remove it" do
        offer = create(:offer, categories: [offer_type, social_area])
        image = offer.build_image(user: offer.author, title: "Lesecafé")
        image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
        image.save!(validate: false)

        patch offer_path(offer), params: { offer: { contact_name: "Maria Muster",
                                                    image_attributes: { id: image.id, _destroy: "1" } } }

        expect(response).to redirect_to(offer_path(offer))
        expect(offer.reload.contact_name).to eq "Maria Muster"
        expect(offer.image).to eq image
      end
    end
  end

  context "as a regular user" do
    before { login_as(create(:user)) }

    it "is not allowed to open the form" do
      get new_offer_path

      expect(response).to redirect_to(root_path)
    end

    it "cannot create an offer" do
      expect do
        post offers_path, params: { offer: offer_attributes }
      end.not_to change(Offer, :count)

      expect(response).to redirect_to(root_path)
    end

    it "cannot update an offer" do
      offer = create(:offer, title: "Lesecafé")

      patch offer_path(offer), params: { offer: { contact_email: "fremd@example.org" } }

      expect(response).to redirect_to(root_path)
      expect(offer.reload.contact_email).to be_nil
    end
  end

  context "as a guest" do
    it "is sent to the sign-in page" do
      get new_offer_path

      expect(response).to redirect_to(new_user_session_path)
    end
  end

  describe "authorized providers" do
    let(:provider_x) { create(:offer_provider, name: "Anbieter X") }
    let(:provider_y) { create(:offer_provider, name: "Anbieter Y") }

    before do
      allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
      allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    end

    def member_of(provider, email: nil)
      create(:user, **{ email: email }.compact).tap { |user| provider.add_email(user.email) }
    end

    it "lets a user registered with a listed address in once the account is confirmed" do
      provider_x.add_email("anna@traeger.example")
      user = create(:user, :unconfirmed, email: "anna@traeger.example")
      login_as(user)

      get new_offer_path
      expect(response).to redirect_to(new_user_session_path)

      user.confirm
      login_as(user)
      get new_offer_path
      expect(response).to have_http_status(:ok)
    end

    it "refuses users with any other address, also when they post directly" do
      provider_x.add_email("anna@traeger.example")
      login_as(create(:user, email: "fremd@example.org"))

      get new_offer_path
      expect(response).to redirect_to(root_path)

      expect do
        post offers_path, params: { offer: offer_attributes }
      end.not_to change(Offer, :count)
    end

    it "assigns the offer to the provider of the account" do
      login_as(member_of(provider_x))

      post offers_path, params: { offer: offer_attributes }

      expect(Offer.last.provider).to eq provider_x
    end

    it "asks accounts of several providers to choose one" do
      user = member_of(provider_x)
      provider_y.add_email(user.email)
      login_as(user)

      expect do
        post offers_path, params: { offer: offer_attributes }
      end.not_to change(Offer, :count)
      expect(response).to have_http_status(:unprocessable_entity)
      post offers_path, params: { offer: offer_attributes(provider_id: provider_y.id) }
      expect(Offer.last.provider).to eq provider_y
    end

    it "does not let an account create offers for a provider it does not belong to" do
      login_as(member_of(provider_x))
      provider_y

      post offers_path, params: { offer: offer_attributes(provider_id: provider_y.id) }

      expect(Offer.last.provider).to eq provider_x
    end

    it "lets every account of a provider edit the provider's offers" do
      account_a = member_of(provider_x)
      account_b = member_of(provider_x)
      offer = create(:offer, provider: provider_x, author: account_a)
      login_as(account_b)

      get edit_offer_path(offer)
      expect(response).to have_http_status(:ok)

      patch offer_path(offer), params: { offer: { contact_email: "b@traeger.example" } }
      expect(offer.reload.contact_email).to eq "b@traeger.example"
    end

    it "keeps accounts of other providers away from an offer" do
      offer = create(:offer, provider: provider_x)
      login_as(member_of(provider_y))

      get edit_offer_path(offer)
      expect(response).to redirect_to(root_path)

      patch offer_path(offer), params: { offer: { contact_email: "y@traeger.example" } }
      expect(response).to redirect_to(root_path)
      expect(offer.reload.contact_email).to be_nil
    end

    it "does not let providers move an offer to another provider" do
      user = member_of(provider_x)
      provider_y.add_email(user.email)
      offer = create(:offer, provider: provider_x)
      login_as(user)

      patch offer_path(offer), params: { offer: { provider_id: provider_y.id } }

      expect(offer.reload.provider).to eq provider_x
    end

    it "offers the add button only to accounts that may create offers" do
      allow(Setting).to receive(:[]).with("process.offers").and_return(true)
      add_links = -> { Nokogiri::HTML(response.body).css("a[href='#{new_offer_path}']") }

      get offers_path
      expect(add_links.call).to be_empty

      login_as(create(:user))
      get offers_path
      expect(add_links.call).to be_empty

      login_as(member_of(provider_x))
      get offers_path
      expect(add_links.call).to be_present
    end

    it "shows the provider select only to accounts of several providers" do
      user = member_of(provider_x)
      login_as(user)
      provider_select = -> { Nokogiri::HTML(response.body).css("select[name='offer[provider_id]']") }

      get new_offer_path
      expect(provider_select.call).to be_empty

      provider_y.add_email(user.email)
      get new_offer_path
      expect(provider_select.call.css("option").map(&:text)).to include("Anbieter X", "Anbieter Y")
    end

    it "lets administrators create offers with or without a provider" do
      login_as(admin)

      post offers_path, params: { offer: offer_attributes }
      expect(Offer.last.provider).to be_nil

      post offers_path, params: { offer: offer_attributes(provider_id: provider_y.id) }
      expect(Offer.last.provider).to eq provider_y
    end
  end

  describe "public pages" do
    before do
      allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
      allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    end

    def enable_module
      allow(Setting).to receive(:[]).with("process.offers").and_return(true)
    end

    context "while the module is switched off" do
      it "hides the list" do
        expect { get offers_path }.to raise_error(FeatureFlags::FeatureDisabled)
      end

      it "hides an offer from visitors" do
        offer = create(:offer)

        expect { get offer_path(offer) }.to raise_error(FeatureFlags::FeatureDisabled)
      end

      it "hides an offer from regular users" do
        offer = create(:offer)
        login_as(create(:user))

        expect { get offer_path(offer) }.to raise_error(FeatureFlags::FeatureDisabled)
      end

      it "lets editors preview an offer" do
        offer = create(:offer, title: "Lesecafé")
        login_as(admin)

        get offer_path(offer)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Lesecafé")
      end
    end

    context "while the module is switched on" do
      before { enable_module }

      it "renders the intro and the sidebar information as editable content blocks" do
        get offers_path

        expect(response.body).to include(I18n.t("custom.offers.index.intro_text"))
        expect(Nokogiri::HTML(response.body).at_css("#offers-sidebar").text)
          .to include(I18n.t("custom.offers.index.sidebar_information"))
        expect(SiteCustomization::ContentBlock.where(key: %w[offers_index_welcome
                                                           offers_index_sidebar]).count).to eq 2
      end

      it "says when no offer matches the filters" do
        create(:offer, title: "Lesecafé")

        get offers_path, params: { search: "schwimmen" }

        expect(response.body).to include(I18n.t("custom.offers.index.no_matches_text"))
        expect(response.body).not_to include(I18n.t("custom.offers.index.empty_list_text"))

        empty_state = Nokogiri::HTML(response.body).at_css(".js-offers-empty-state")
        expect(empty_state.at_css("h2").text).to eq I18n.t("custom.offers.index.no_matches_title")
        expect(empty_state.at_css("a.js-offers-empty-state-reset")["href"]).to eq offers_path
      end

      it "says when there are no offers at all, without a reset button" do
        get offers_path

        empty_state = Nokogiri::HTML(response.body).at_css(".js-offers-empty-state")
        expect(empty_state.at_css("h2").text).to eq I18n.t("custom.offers.index.empty_list_title")
        expect(empty_state.text).to include(I18n.t("custom.offers.index.empty_list_text"))
        expect(empty_state.at_css("a.js-offers-empty-state-reset")).to be_nil
      end

      it "shows no empty state while offers are listed" do
        create(:offer, title: "Lesecafé")

        get offers_path

        expect(Nokogiri::HTML(response.body).at_css(".js-offers-empty-state")).to be_nil
      end

      it "filters the list by keyword and category" do
        north = create(:offer_category, :social_area, name: "Nord")
        south = create(:offer_category, :social_area, name: "Süd")
        create(:offer, title: "Schwimmen im Norden", categories: [offer_type, north])
        create(:offer, title: "Schwimmen im Süden", categories: [offer_type, south])
        create(:offer, title: "Lesecafé", categories: [offer_type, north])

        get offers_path, params: { search: "schwimmen", social_area: [north.id] }

        expect(response.body).to include("Schwimmen im Norden")
        expect(response.body).not_to include("Schwimmen im Süden", "Lesecafé")
      end

      it "renders a filter checkbox per category and keeps the selected ones checked" do
        north = create(:offer_category, :social_area, name: "Nord")
        south = create(:offer_category, :social_area, name: "Süd")
        create(:offer, categories: [offer_type, north])

        get offers_path, params: { search: "schwimmen", social_area: [north.id] }

        page = Nokogiri::HTML(response.body)
        expect(page.at_css("input[type='text'][name='search']")["value"]).to eq "schwimmen"

        sidebar = page.at_css("#offers-sidebar")
        offer_type_box = sidebar.at_css("input[type='checkbox'][name='offer_type[]'][value='#{offer_type.id}']")
        expect(offer_type_box["checked"]).to be_nil
        expect(sidebar.at_css("input[type='checkbox'][name='social_area[]'][value='#{north.id}']")["checked"]).to be_present
        expect(sidebar.at_css("input[type='checkbox'][name='social_area[]'][value='#{south.id}']")["checked"]).to be_nil
      end

      it "shows the map with the pinned offers of the filtered result only" do
        pinned = create(:offer, title: "Lesecafé")
        pinned.create_map_location!(
          latitude: 1.0, longitude: 1.0, zoom: 10, skip_masterportal_geocoding: true,
          features: { type: "FeatureCollection",
                      features: [{ type: "Feature", geometry: { type: "Point", coordinates: [11.6, 50.9] },
                                   properties: {} }] }
        )
        create(:offer, title: "Online-Kurs")

        get offers_path

        container = Nokogiri::HTML(response.body).at_css(".js-offers-map-container")
        markers = JSON.parse(container["data-markers"])
        expect(markers["features"].map { |feature| feature["properties"]["title"] }).to eq ["Lesecafé"]
        expect(markers["features"].first["geometry"]["coordinates"]).to eq [11.6, 50.9]

        get offers_path, params: { search: "online" }

        container = Nokogiri::HTML(response.body).at_css(".js-offers-map-container")
        expect(JSON.parse(container["data-markers"])["features"]).to be_empty
      end

      it "keeps the map when a filter or search matches no offer" do
        pinned = create(:offer, title: "Lesecafé")
        pinned.create_map_location!(
          latitude: 1.0, longitude: 1.0, zoom: 10, skip_masterportal_geocoding: true,
          features: { type: "FeatureCollection",
                      features: [{ type: "Feature", geometry: { type: "Point", coordinates: [11.6, 50.9] },
                                   properties: {} }] }
        )

        get offers_path, params: { search: "schwimmen" }

        expect(response.body).to include(I18n.t("custom.offers.index.no_matches_text"))
        container = Nokogiri::HTML(response.body).at_css(".js-offers-map-container")
        expect(container).to be_present
        expect(JSON.parse(container["data-markers"])["features"]).to be_empty
      end

      it "shows no map while no offer has a pin" do
        create(:offer, title: "Online-Kurs")

        get offers_path

        expect(Nokogiri::HTML(response.body).at_css(".js-offers-map-container")).to be_nil
      end

      it "offers to reset the filters only while a filter or a search term is active" do
        create(:offer, title: "Lesecafé", categories: [offer_type, social_area])
        reset_link = -> { Nokogiri::HTML(response.body).at_css("a.js-offers-reset-filters") }

        get offers_path

        expect(reset_link.call).to be_nil

        get offers_path, params: { search: "lesen", order: "title_desc" }

        expect(reset_link.call.text.squish).to eq I18n.t("custom.offers.index.reset_filters")
        expect(reset_link.call["href"]).to eq offers_path(order: "title_desc")

        get offers_path, params: { social_area: [social_area.id] }

        expect(reset_link.call["href"]).to eq offers_path
      end

      it "shows the provider on the card and on the detail page" do
        provider = create(:offer_provider, name: "Jugendzentrum Nord")
        offer = create(:offer, title: "Lesecafé", provider: provider)

        get offers_path

        card = Nokogiri::HTML(response.body).at_css(".resource-item")
        expect(card.at_css(".offer-provider").text.squish)
          .to eq "#{Offer.human_attribute_name(:provider)}: Jugendzentrum Nord"

        get offer_path(offer)

        expect(Nokogiri::HTML(response.body).at_css(".offer-provider").text.squish)
          .to eq "#{Offer.human_attribute_name(:provider)}: Jugendzentrum Nord"
      end

      it "shows no provider label for an offer without a provider" do
        offer = create(:offer, title: "Lesecafé")

        get offers_path

        expect(Nokogiri::HTML(response.body).at_css(".offer-provider")).to be_nil

        get offer_path(offer)

        expect(Nokogiri::HTML(response.body).at_css(".offer-provider")).to be_nil
      end

      it "names the overview after the module name and falls back to the default" do
        create(:offer)
        heading = -> { Nokogiri::HTML(response.body).at_css("main h1").text.squish }

        get offers_path

        expect(heading.call).to eq I18n.t("custom.offers.index.title")

        Setting["offers.feature_name"] = "Angebotslandkarte"

        get offers_path

        expect(heading.call).to eq "Angebotslandkarte"
        expect(Nokogiri::HTML(response.body).at_css("title").text).to include("Angebotslandkarte")
      end

      context "with images" do
        let(:offer) do
          create(:offer, title: "Lesecafé").tap do |offer|
            image = offer.build_image(user: offer.author, title: "Lesecafé", credits: "Foto: Stadt Jena")
            image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
            image.save!(validate: false)
          end
        end

        def pin(offer)
          offer.create_map_location!(
            latitude: 1.0, longitude: 1.0, zoom: 10, skip_masterportal_geocoding: true,
            features: { type: "FeatureCollection",
                        features: [{ type: "Feature", geometry: { type: "Point", coordinates: [11.6, 50.9] },
                                     properties: {} }] }
          )
        end

        def marker_properties
          container = Nokogiri::HTML(response.body).at_css(".js-offers-map-container")

          JSON.parse(container["data-markers"])["features"].to_h do |feature|
            [feature["properties"]["title"], feature["properties"]]
          end
        end

        it "carries the image and its credit into the map popup of the offer" do
          pin(offer)
          pin(create(:offer, title: "Malkurs"))

          get offers_path

          expect(marker_properties["Lesecafé"]["image_url"]).to start_with("/rails/active_storage/")
          expect(marker_properties["Lesecafé"]["image_credit_html"]).to include("Foto: Stadt Jena")
          expect(marker_properties["Lesecafé"]).not_to have_key("image_ai_label_html")
          expect(marker_properties["Malkurs"]).not_to have_key("image_url")
        end

        it "keeps the image out of the map popup while images are switched off" do
          Setting["offers.images"] = nil
          pin(offer)

          get offers_path

          expect(marker_properties["Lesecafé"]).not_to have_key("image_url")
          expect(marker_properties["Lesecafé"]).not_to have_key("image_credit_html")
        end

        it "shows the image or a placeholder area while images are switched on" do
          offer
          create(:offer, title: "Malkurs")

          get offers_path

          cards = Nokogiri::HTML(response.body).css(".resource-item")
          expect(cards.size).to eq 2
          expect(cards.map { |card| card.at_css(".resource-item--image-container") }).to all(be_present)

          get offer_path(offer)

          expect(Nokogiri::HTML(response.body).at_css("main img")).to be_present
        end

        it "shows neither image nor placeholder area while images are switched off" do
          Setting["offers.images"] = nil
          offer
          create(:offer, title: "Malkurs")

          get offers_path

          page = Nokogiri::HTML(response.body)
          expect(page.css(".resource-item").size).to eq 2
          expect(page.at_css(".resource-item--image-container")).to be_nil

          get offer_path(offer)

          expect(Nokogiri::HTML(response.body).at_css("main img")).to be_nil
          expect(offer.reload.image).to be_present
        end
      end

      it "keeps the filter params in the pagination links" do
        allow(Offer).to receive(:default_per_page).and_return(1)
        create(:offer, title: "Schwimmen für Kinder", categories: [offer_type, social_area])
        create(:offer, title: "Schwimmen für Erwachsene", categories: [offer_type, social_area])

        get offers_path, params: { search: "schwimmen", social_area: [social_area.id] }

        expect(Nokogiri::HTML(response.body).at_css(".resources--info-count").text.squish)
          .to eq "#{I18n.t("custom.offers.index.count")} 2"
        link = Nokogiri::HTML(response.body).css(".pagination a").find { |a| a["href"].include?("page=2") }
        query = Rack::Utils.parse_nested_query(URI.parse(link["href"]).query)
        expect(query).to include("search" => "schwimmen", "social_area" => [social_area.id.to_s], "page" => "2")
      end

      it "lists the offers sorted by title" do
        create(:offer, title: "Schwimmen für Kinder")
        create(:offer, title: "Lesecafé")

        get offers_path

        expect(response).to have_http_status(:ok)
        expect(response.body.index("Lesecafé")).to be < response.body.index("Schwimmen für Kinder")
      end

      it "sorts the list by the chosen order" do
        create(:offer, title: "Lesecafé").update_columns(created_at: 3.days.ago, updated_at: 1.day.ago)
        create(:offer, title: "Schwimmen für Kinder").update_columns(created_at: 1.day.ago, updated_at: 2.days.ago)
        create(:offer, title: "Malkurs").update_columns(created_at: 2.days.ago, updated_at: 3.days.ago)

        listed = lambda do |order|
          get offers_path, params: { order: order }
          ["Lesecafé", "Malkurs", "Schwimmen für Kinder"].sort_by { |title| response.body.index(title) }
        end

        expect(listed.call("title_desc")).to eq ["Schwimmen für Kinder", "Malkurs", "Lesecafé"]
        expect(listed.call("created_at")).to eq ["Schwimmen für Kinder", "Malkurs", "Lesecafé"]
        expect(listed.call("updated_at")).to eq ["Lesecafé", "Schwimmen für Kinder", "Malkurs"]
        expect(listed.call("unknown")).to eq ["Lesecafé", "Malkurs", "Schwimmen für Kinder"]
      end

      it "shows the update date in the card header and the state instead for unpublished offers" do
        create(:offer, title: "Lesecafé").update_columns(updated_at: Time.zone.local(2026, 3, 5, 12))
        create(:offer, title: "Malkurs").suspend!
        login_as(admin)

        get offers_path

        header_of = lambda do |title|
          Nokogiri::HTML(response.body).css(".resource-item")
                  .find { |card| card.text.include?(title) }
                  .at_css(".resource-item--header").text.squish
        end

        expect(header_of.call("Lesecafé")).to eq I18n.t("custom.offers.index.updated_on", date: "05.03.2026")
        expect(header_of.call("Malkurs")).to eq I18n.t("custom.offers.index.suspended_label")
      end

      it "shows an offer to visitors" do
        offer_type
        offer = create(:offer, title: "Lesecafé", times: "dienstags 15–17 Uhr",
                               categories: [offer_type, social_area])

        get offer_path(offer)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Lesecafé", "dienstags 15–17 Uhr", "Sportkurs", "Nord")
      end

      it "strips unsafe markup from the short description" do
        offer = create(:offer, short_description: "<p>Im Hallenbad</p><script>alert('x')</script>")

        get offer_path(offer)

        expect(response.body).to include("Im Hallenbad")
        expect(response.body).not_to include("alert('x')")
      end
    end
  end

  describe "city check and hiding" do
    let(:provider) { create(:offer_provider, name: "Anbieter X") }
    let(:member) { create(:user).tap { |user| provider.add_email(user.email) } }

    before do
      allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
      allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
      allow(Setting).to receive(:[]).with("process.offers").and_return(true)
    end

    it "publishes a provider's new offer right away and marks it for the city" do
      login_as(member)
      post offers_path, params: { offer: offer_attributes }
      expect(Offer.last).to be_review_added

      logout
      get offers_path
      expect(response.body).to include("Schwimmen für Kinder")
    end

    it "marks a provider's change to a checked offer as changed" do
      offer = create(:offer, provider: provider)
      offer.mark_checked!
      login_as(member)

      patch offer_path(offer), params: { offer: { contact_email: "neu@traeger.example" } }

      expect(offer.reload).to be_review_changed
    end

    it "leaves the check status alone when the city edits an offer" do
      offer = create(:offer, provider: provider)
      offer.mark_checked!
      login_as(admin)

      patch offer_path(offer), params: { offer: { contact_email: "stadt@example.org" } }

      expect(offer.reload).to be_review_checked
    end

    it "takes a hidden offer off the list and its detail page" do
      offer = create(:offer, title: "Lesecafé", provider: provider)
      offer.suspend!
      login_as(create(:user))

      get offers_path
      expect(response.body).not_to include("Lesecafé")

      expect { get offer_path(offer) }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "keeps showing a hidden offer to its own provider only" do
      own = create(:offer, title: "Lesecafé", provider: provider)
      foreign = create(:offer, title: "Chor", provider: create(:offer_provider))
      [own, foreign].each(&:suspend!)
      login_as(member)

      get offers_path
      expect(response.body).to include("Lesecafé")
      expect(response.body).not_to include("Chor")

      get offer_path(own)
      expect(response).to have_http_status(:ok)
    end

    it "tells a provider that its offer is hidden" do
      suspended = create(:offer, title: "Lesecafé", provider: provider)
      suspended.suspend!
      login_as(member)

      get offers_path
      expect(response.body).to include(I18n.t("custom.offers.index.suspended_label"))

      get offer_path(suspended)
      expect(response.body).to include(I18n.t("custom.offers.show.suspended_notice"))

      suspended.unsuspend!

      get offers_path
      expect(response.body).to include("Lesecafé")
      expect(Nokogiri::HTML(response.body).at_css(".resource-item--header").text)
        .not_to include(I18n.t("custom.offers.index.suspended_label"))
    end

    it "filters the list of a provider account, including its own suspended offers" do
      swimming = create(:offer, title: "Schwimmen", provider: provider)
      swimming.suspend!
      create(:offer, title: "Lesecafé", provider: provider).suspend!
      create(:offer, title: "Schwimmen im Freibad")
      create(:offer, title: "Schwimmen privat", provider: create(:offer_provider)).suspend!
      login_as(member)

      get offers_path, params: { search: "schwimmen" }

      expect(response.body).to include("Schwimmen", "Schwimmen im Freibad")
      expect(response.body).not_to include("Lesecafé", "Schwimmen privat")
    end

    it "keeps an offer hidden when its provider edits it" do
      offer = create(:offer, provider: provider)
      offer.suspend!
      login_as(member)

      patch offer_path(offer), params: { offer: { contact_email: "neu@traeger.example" } }

      expect(offer.reload).to be_suspended
    end
  end

  describe "expiry and deactivation" do
    let(:provider) { create(:offer_provider, name: "Anbieter X") }
    let(:member) { create(:user).tap { |user| provider.add_email(user.email) } }

    before do
      allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
      allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
      allow(Setting).to receive(:[]).with("process.offers").and_return(true)
    end

    it "takes an offer off the public site after its expiry date but keeps it for its provider" do
      current = create(:offer, title: "Lesecafé", provider: provider, expires_on: Date.current)
      expired = create(:offer, title: "Chor", provider: provider, expires_on: Date.current - 1)

      get offers_path
      expect(response.body).to include("Lesecafé")
      expect(response.body).not_to include("Chor")
      expect { get offer_path(expired) }.to raise_error(ActiveRecord::RecordNotFound)

      login_as(member)
      get offers_path
      expect(response.body).to include("Lesecafé", "Chor")
      get offer_path(expired)
      expect(response).to have_http_status(:ok)
      get offer_path(current)
      expect(response).to have_http_status(:ok)
    end

    it "lets a provider set the expiry date" do
      offer = create(:offer, provider: provider)
      login_as(member)

      patch offer_path(offer), params: { offer: { expires_on: "2027-06-30" } }

      expect(offer.reload.expires_on).to eq Date.new(2027, 6, 30)
    end

    it "lets a provider take an offer offline and back online without a new check" do
      offer = create(:offer, title: "Lesecafé", provider: provider)
      login_as(member)

      patch deactivate_offer_path(offer)
      expect(offer.reload).to be_deactivated
      logout
      get offers_path
      expect(response.body).not_to include("Lesecafé")

      login_as(member)
      patch activate_offer_path(offer)
      expect(offer.reload).not_to be_deactivated
      expect(offer).to be_review_checked
      logout
      get offers_path
      expect(response.body).to include("Lesecafé")
    end

    it "keeps an offer suspended by the administration suspended when its provider reactivates it" do
      offer = create(:offer, provider: provider)
      offer.suspend!
      offer.deactivate!
      login_as(member)

      patch activate_offer_path(offer)

      expect(offer.reload).not_to be_deactivated
      expect(offer).not_to be_published
    end

    it "shows a provider the deactivated state and the activate button" do
      offer = create(:offer, title: "Lesecafé", provider: provider)
      offer.deactivate!
      login_as(member)

      get offers_path
      expect(response.body).to include(I18n.t("custom.offers.index.deactivated_label"))

      get offer_path(offer)
      expect(response.body).to include(I18n.t("custom.offers.show.deactivated_notice"))
      expect(response.body).to include(%(action="#{activate_offer_path(offer)}"))
      expect(response.body).to include(I18n.t("custom.offers.show.activate"))
      expect(response.body).not_to include(%(action="#{deactivate_offer_path(offer)}"))
    end

    it "does not let other accounts take an offer offline" do
      offer = create(:offer, provider: provider)
      login_as(create(:user))

      patch deactivate_offer_path(offer)

      expect(offer.reload).not_to be_deactivated
    end
  end
end
