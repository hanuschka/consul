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

  def give_logo(provider)
    provider.build_image(user: create(:user)).tap do |logo|
      logo.attachment.attach(io: file_fixture("logo_header.png").open, filename: "logo_header.png",
                             content_type: "image/png")
      logo.save!
    end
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

    it "shows only the character count below the short description" do
      offer_type
      social_area

      get new_offer_path

      counter = Nokogiri::HTML(response.body).at_css(".offer-form--short-description .offer-form--counter")
      expect(counter.css("span").map { |span| span[:class] }).to eq ["js-offer-form-count"]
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
      title = form.at_css("input[name='offer[translations_attributes][0][title]']")
      description = form.at_css("textarea[name='offer[translations_attributes][0][short_description]']")
      label_of = ->(field) { form.at_css("label[for='#{field["id"]}']") }

      expect(label_of.call(title).css(".offer-form--required").map(&:text))
        .to eq [I18n.t("custom.offers.form.required")]
      expect(label_of.call(description).css(".offer-form--required").map(&:text))
        .to eq [I18n.t("custom.offers.form.required")]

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
      expect(credits["aria-describedby"]).to include("#{credits["id"]}-help-text")
      expect(image_field.at_css("##{credits["id"]}-help-text").text.squish)
        .to eq I18n.t("custom.offers.form.hints.image_credits")
    end

    it "explains the AI switch in a short visible line below it" do
      get new_offer_path

      image_field = Nokogiri::HTML(response.body).at_css("form.offer-form .banner-editor-image-attachment")
      expect(image_field.at_css("custom-switch[name='offer[image_attributes][ai_generated]']")).to be_present
      expect(image_field.at_css(".ai-generated-image-switch--hint").text.squish)
        .to eq I18n.t("custom.offers.form.hints.ai_generated_image")
    end

    it "splits the form into numbered sections with a title and a short line below" do
      get new_offer_path

      form = Nokogiri::HTML(response.body).at_css("form.offer-form")
      sections = form.css("section.offer-form--section")

      expect(sections.map { |section| section["id"] })
        .to eq %w[offer image categories location details contact].map { |name| "offer-form-#{name}" }
      sections.each.with_index(1) do |section, number|
        heading = section.element_children.find { |child| child["class"] == "offer-form--section-head" }
        expect(heading.at_css(".offer-form--section-number[aria-hidden='true']").text).to eq number.to_s
        expect(heading.at_css(".offer-form--section-subline").text.squish)
          .to eq I18n.t("custom.offers.form.sublines.#{section["id"].delete_prefix("offer-form-")}")
        expect(section["aria-labelledby"]).to eq heading.at_css("h2.offer-form--section-title")["id"]
      end
      expect(form.at_css("h1").text.squish).to eq I18n.t("custom.offers.new.title")
    end

    it "marks the sections without required fields as optional" do
      get new_offer_path

      form = Nokogiri::HTML(response.body).at_css("form.offer-form")
      optional = form.css("section.offer-form--section").select { |section| section.at_css(".offer-form--optional") }

      expect(optional.map { |section| section["id"] })
        .to eq %w[image location details contact].map { |name| "offer-form-#{name}" }
    end

    it "offers the values of a category as checkboxes in a fieldset with its question" do
      offer_type
      social_area
      create(:offer_category, :target_group, name: "Kinder")

      get new_offer_path

      form = Nokogiri::HTML(response.body).at_css("form.offer-form")
      fieldset_of = ->(kind) { form.at_css("fieldset[data-offer-kind='#{kind}']") }

      offer_type_set = fieldset_of.call("offer_type")
      expect(offer_type_set["aria-describedby"]).to eq "offer-form-hint-offer_type"
      expect(offer_type_set.at_css("legend .offer-form--required")).to be_present
      expect(offer_type_set["data-offer-required"]).to eq "categories"
      expect(offer_type_set.at_css("#offer-form-hint-offer_type").text.squish)
        .to eq I18n.t("custom.offers.form.hints.category_kinds.offer_type")
      expect(offer_type_set.css("label.offer-form--chip input[type=checkbox][name='offer[category_ids][]']").size).to eq 1

      target_group_set = fieldset_of.call("target_group")
      expect(target_group_set.at_css("legend .offer-form--required")).to be_nil
      expect(target_group_set["data-offer-required"]).to be_nil
      expect(target_group_set["aria-describedby"]).to be_nil
      expect(target_group_set.at_css(".offer-form--hint")).to be_nil
    end

    it "lists the sections above the form and beside it what is still required and the button" do
      offer_type
      social_area

      get new_offer_path

      form = Nokogiri::HTML(response.body).at_css("form.offer-form")
      steps = form.css("nav.offer-form--nav a.offer-form--step")
      note_of = ->(name) { form.at_css("nav a[href='#offer-form-#{name}'] .js-offer-form-progress-note").text.squish }

      expect(steps.map { |step| step["href"] })
        .to eq %w[offer image categories location details contact].map { |name| "#offer-form-#{name}" }
      expect(steps.select { |step| step["class"].include?("-required") }.map { |step| step["href"] })
        .to eq %w[#offer-form-offer #offer-form-categories]
      expect(steps.select { |step| step["class"].include?("-complete") }).to be_empty
      expect(note_of.call("offer")).to eq I18n.t("custom.offers.form.progress.missing", count: 2)
      expect(note_of.call("categories")).to eq I18n.t("custom.offers.form.progress.missing", count: 2)
      expect(note_of.call("contact")).to eq I18n.t("custom.offers.form.progress.optional")
      expect(JSON.parse(form.at_css(".js-offer-form-progress")["data-texts"]).keys)
        .to eq %w[one other complete filled optional head_one head_other head_complete item_done item_open]

      side = form.at_css("aside.offer-form--side")
      items = side.css("ul.offer-form--required-list li[data-offer-required-item]")
      expect(items.map { |item| item["data-offer-required-item"] })
        .to eq %w[title short_description offer_type social_area]
      items.each do |item|
        expect(item["class"].to_s).not_to include("-done")
        expect(form.at_css(item.at_css("a")["href"])).to be_present
      end
      expect(side.at_css(".js-offer-form-required-head").text.squish)
        .to eq I18n.t("custom.offers.form.progress.head.missing", count: 4)
      expect(side.at_css("input[type=submit]")["value"]).to eq I18n.t("custom.offers.form.submit.new")
      expect(side.at_css(".offer-form--side-note").text.squish).to eq I18n.t("custom.offers.form.submit.note.new")
      expect(form.at_css(".offer-form--mobile-bar input[type=submit]")["value"])
        .to eq I18n.t("custom.offers.form.submit.new")
    end

    it "shows the required entries of an existing offer as complete" do
      offer = create(:offer)

      get edit_offer_path(offer)

      form = Nokogiri::HTML(response.body).at_css("form.offer-form")
      %w[offer categories].each do |name|
        step = form.at_css("nav a[href='#offer-form-#{name}']")
        expect(step.at_css(".js-offer-form-progress-note").text.squish)
          .to eq I18n.t("custom.offers.form.progress.complete")
        expect(step["class"]).to include("-complete")
      end

      side = form.at_css("aside.offer-form--side")
      expect(side.css("li[data-offer-required-item]").map { |item| item["class"] }.uniq).to eq ["-done"]
      expect(side.at_css(".js-offer-form-required-head").text.squish)
        .to eq I18n.t("custom.offers.form.progress.head.complete")
      expect(side.at_css("input[type=submit]")["value"]).to eq I18n.t("custom.offers.form.submit.edit")
      expect(side.at_css(".offer-form--side-note").text.squish).to eq I18n.t("custom.offers.form.submit.note.edit")
    end

    it "ticks the optional sections of an existing offer that hold something" do
      offer = create(:offer, contact_name: "Frau Muster", costs: "kostenlos")

      get edit_offer_path(offer)

      nav = Nokogiri::HTML(response.body).at_css("form.offer-form nav.offer-form--nav")
      step_of = ->(name) { nav.at_css("a[href='#offer-form-#{name}']") }

      %w[details contact].each do |name|
        expect(step_of.call(name)["data-offer-progress-optional"]).to eq name
        expect(step_of.call(name).at_css(".js-offer-form-progress-note").text.squish)
          .to eq I18n.t("custom.offers.form.progress.filled")
        expect(step_of.call(name)["class"]).to include("-complete")
      end

      %w[image location].each do |name|
        expect(step_of.call(name).at_css(".js-offer-form-progress-note").text.squish)
          .to eq I18n.t("custom.offers.form.progress.optional")
        expect(step_of.call(name)["class"]).not_to include("-complete")
      end
    end

    context "while images are switched off" do
      before { Setting["offers.images"] = nil }

      it "has no image field in the form" do
        get new_offer_path

        form = Nokogiri::HTML(response.body).at_css("form.offer-form")
        expect(form.at_css(".banner-editor-image-attachment")).to be_nil
        expect(form.at_css("[name^='offer[image_attributes]']")).to be_nil
        expect(form.at_css("input[name='offer[translations_attributes][0][title]']")).to be_present
        expect(form.at_css("#offer-form-image")).to be_nil
        expect(form.at_css("a[href='#offer-form-image']")).to be_nil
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
      badge = Nokogiri::HTML(response.body).at_css("#offer-form-offer .offer-form--provider")
      expect(badge.at_css("p").text.squish).to eq "#{I18n.t("custom.offers.form.provider_from")} Anbieter X"
      expect(badge.at_css(".offer-form--provider-logo[aria-hidden='true']").text.squish).to eq "AX"

      provider_y.add_email(user.email)
      get new_offer_path
      expect(provider_select.call.css("option").map(&:text)).to include("Anbieter X", "Anbieter Y")
      expect(Nokogiri::HTML(response.body).at_css("#offer-form-offer select[name='offer[provider_id]']")).to be_present
      expect(Nokogiri::HTML(response.body).at_css("#offer-form-offer .offer-form--provider")).to be_nil
    end

    it "shows the logo of the provider in the form and lets the preview follow the selection" do
      give_logo(provider_x)
      user = member_of(provider_x)
      login_as(user)

      get new_offer_path

      page = Nokogiri::HTML(response.body)
      preview = page.at_css(".js-offer-preview-provider")
      expect(page.at_css(".offer-form--provider-logo img[alt='']")["src"])
        .to start_with("/rails/active_storage/")
      expect(preview.at_css("img.js-offer-preview-provider-logo:not([hidden])")["src"])
        .to start_with("/rails/active_storage/")
      expect(preview.at_css("i.js-offer-preview-provider-icon[hidden]")).to be_present

      provider_y.add_email(user.email)
      get new_offer_path

      page = Nokogiri::HTML(response.body)
      logo_of = lambda do |name|
        options = page.css("select[name='offer[provider_id]'] option")

        options.find { |option| option.text == name }["data-logo"]
      end
      expect(logo_of.call("Anbieter X")).to start_with("/rails/active_storage/")
      expect(logo_of.call("Anbieter Y")).to be_nil
      # Nothing is selected yet: the preview keeps the icon until a provider with a logo is chosen.
      expect(page.at_css("img.js-offer-preview-provider-logo[hidden]")).to be_present
      expect(page.at_css("i.js-offer-preview-provider-icon:not([hidden])")).to be_present
    end

    it "names the provider of an offer that is edited instead of offering a choice" do
      user = member_of(provider_x)
      provider_y.add_email(user.email)
      offer = create(:offer, provider: provider_x)
      login_as(user)

      get edit_offer_path(offer)

      form = Nokogiri::HTML(response.body).at_css("form.offer-form")
      expect(form.at_css("select[name='offer[provider_id]']")).to be_nil
      expect(form.at_css(".offer-form--provider p").text.squish)
        .to eq "#{I18n.t("custom.offers.form.provider_from")} Anbieter X"
    end

    it "offers to take over the contact of the last offer of the same provider" do
      user = member_of(provider_x)
      create(:offer, provider: provider_x, contact_name: "Frau Alt", updated_at: 2.days.ago)
      create(:offer, provider: provider_x, contact_name: "Frau Muster", contact_email: "muster@x.example")
      create(:offer, provider: provider_y, contact_name: "Herr Fremd")
      login_as(user)

      get new_offer_path

      button = Nokogiri::HTML(response.body).at_css("#offer-form-contact button.js-offer-form-fill")
      expect(button["hidden"]).to be_nil
      expect(button["type"]).to eq "button"
      contacts = JSON.parse(button["data-contacts"])
      expect(contacts.keys).to eq [provider_x.id.to_s]
      expect(contacts[provider_x.id.to_s]).to include("contact_name" => "Frau Muster",
                                                      "contact_email" => "muster@x.example")
    end

    it "hides the contact takeover while the provider has no offer with a contact" do
      user = member_of(provider_x)
      create(:offer, provider: provider_x, contact_name: nil, contact_phone: nil,
                     contact_email: nil, contact_website: nil)
      login_as(user)

      get new_offer_path

      button = Nokogiri::HTML(response.body).at_css("#offer-form-contact button.js-offer-form-fill")
      expect(button["hidden"]).not_to be_nil
      expect(JSON.parse(button["data-contacts"])).to be_empty
    end

    it "asks where the offer takes place, on site by default" do
      login_as(member_of(provider_x))

      get new_offer_path

      fieldset = Nokogiri::HTML(response.body).at_css("#offer-form-location fieldset.offer-form--location-type")
      radios = fieldset.css("input[type=radio][name='offer[location_type]']")
      expect(radios.map { |radio| radio["value"] }).to eq %w[on_site online hybrid]
      expect(radios.select { |radio| radio["checked"] }.map { |radio| radio["value"] }).to eq ["on_site"]
      expect(fieldset.css("label").map { |label| label.text.squish })
        .to eq %w[on_site online hybrid].map { |type| I18n.t("custom.offers.location_types.#{type}") }
    end

    it "forgets address and map once an offer takes place only online" do
      offer = create(:offer, provider: provider_x, address: "Löbdergraben 12, 07743 Jena")
      offer.create_map_location!(
        latitude: 50.92, longitude: 11.58, zoom: 15, skip_masterportal_geocoding: true,
        features: { type: "FeatureCollection",
                    features: [{ type: "Feature", geometry: { type: "Point", coordinates: [11.58, 50.92] },
                                 properties: {} }] }
      )
      login_as(member_of(provider_x))

      patch offer_path(offer), params: { offer: { location_type: "online" } }

      offer.reload
      expect(offer).to be_location_online
      expect(offer.address).to be_nil
      expect(offer.map_location.features["features"]).to be_empty
    end

    it "keeps the location type of an offer for an unknown value" do
      offer = create(:offer, provider: provider_x, location_type: "hybrid")
      login_as(member_of(provider_x))

      patch offer_path(offer), params: { offer: { location_type: "moon" } }

      expect(offer.reload).to be_location_hybrid
    end

    it "lets administrators assign the provider beside the form" do
      provider_x
      login_as(admin)

      get new_offer_path

      form = Nokogiri::HTML(response.body).at_css("form.offer-form")
      expect(form.at_css("#offer-form-offer select[name='offer[provider_id]']")).to be_nil
      expect(form.at_css("#offer-form-offer .offer-form--provider")).to be_nil
      select = form.at_css("aside.offer-form--side select[name='offer[provider_id]']")
      expect(select.css("option").map(&:text)).to eq [I18n.t("custom.offers.form.provider_blank"), "Anbieter X"]
      expect(select["data-offer-required"]).to be_nil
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

      it "renders the intro as an editable content block and the card Information only with a text of the editors" do
        get offers_path

        expect(response.body).to include(I18n.t("custom.offers.index.intro_text"))
        expect(SiteCustomization::ContentBlock.where(key: "offers_index_welcome").count).to eq 1
        expect(Nokogiri::HTML(response.body).at_css("#offers-sidebar .sidebar-card:not(.filter-box)")).to be_nil

        SiteCustomization::ContentBlock.custom_block_for("offers_index_sidebar")
                                       .update!(body: "<p>Neue Angebote meldet die Freiwilligenagentur.</p>")
        get offers_path

        expect(Nokogiri::HTML(response.body).at_css("#offers-sidebar .sidebar-card").text)
          .to include("Neue Angebote meldet die Freiwilligenagentur.")
      end

      it "says when no offer matches the filters" do
        create(:offer, title: "Lesecafé")

        get offers_path, params: { search: "schwimmen" }

        expect(response.body).to include(I18n.t("custom.empty_states.no_matches_text"))
        expect(response.body).not_to include(I18n.t("custom.empty_states.kinds.offers.text"))

        empty_state = Nokogiri::HTML(response.body).at_css(".js-list-empty")
        expect(empty_state.at_css(".list-empty--title").text)
          .to eq I18n.t("custom.empty_states.kinds.offers.no_matches_title")
        expect(empty_state.at_css("a.js-list-empty-reset")["href"]).to eq offers_path
      end

      it "says when there are no offers at all, without a reset button" do
        get offers_path

        empty_state = Nokogiri::HTML(response.body).at_css(".js-list-empty")
        expect(empty_state.at_css(".list-empty--title").text).to eq I18n.t("custom.empty_states.kinds.offers.title")
        expect(empty_state.text).to include(I18n.t("custom.empty_states.kinds.offers.text"))
        expect(empty_state.at_css("a.js-list-empty-reset")).to be_nil
      end

      it "shows no empty state while offers are listed" do
        create(:offer, title: "Lesecafé")

        get offers_path

        expect(Nokogiri::HTML(response.body).at_css(".js-list-empty")).to be_nil
      end

      describe "list view" do
        let(:document) { Nokogiri::HTML(response.body) }

        def table_titles
          document.css(".resources-table tbody th a.resources-table--title").map { |link| link.text.strip }
        end

        def card_titles
          document.css(".resources-list--inner .resource-item--title").map { |title| title.text.strip }
        end

        def switch_buttons
          document.css(".list-head .js-resource-list-switch-view .js-resource-list-view-option")
        end

        def pressed_view
          switch_buttons.find { |button| button["aria-pressed"] == "true" }["data-view-mode"]
        end

        def list
          document.at_css(".resources-list.js-resources-list")
        end

        def list_classes
          list[:class].split
        end

        it "opens the tiles on the first visit and renders only them" do
          create(:offer, title: "Lesecafé", categories: [offer_type, social_area])

          get offers_path

          expect(document.at_css(".list-head.js-list-head")["data-view-cookie"]).to eq "offers_view"
          expect(list_classes).to include("-view-tiles")
          expect(list_classes).not_to include("-wide")
          expect(pressed_view).to eq "tiles"
          expect(card_titles).to eq ["Lesecafé"]
          expect(document.at_css(".resources-table")).to be_nil
        end

        it "offers the switch between tiles, rows and the table" do
          create(:offer, categories: [offer_type, social_area])

          get offers_path

          group = document.at_css(".list-head .resources-list--switch-view-button[role='group']")
          expect(group["aria-label"]).to eq I18n.t("custom.list_views.switch")
          expect(switch_buttons.map { |button| button["data-view-mode"] }).to eq %w[tiles rows table]
          expect(switch_buttons.map { |button| button["data-view-markup"] }).to eq %w[items items table]
          expect(list["data-views"]).to eq "tiles rows table"
          expect(list["data-view-cookie"]).to eq "offers_view"
          expect(document.at_css(".list-head")["data-views"]).to eq "tiles rows table"
        end

        it "shows the switch on a phone too" do
          create(:offer, categories: [offer_type, social_area])

          get offers_path

          expect(document.at_css(".list-head")[:class].split).not_to include("-view-switch-wide-only")
        end

        it "renders only the table where the visitor chose it" do
          cookies["offers_view"] = "table"
          create(:offer, title: "Lesecafé", categories: [offer_type, social_area])

          get offers_path

          expect(list_classes).to include("-view-table")
          expect(list_classes).not_to include("-wide")
          expect(pressed_view).to eq "table"
          expect(table_titles).to eq ["Lesecafé"]
          expect(document.at_css(".resources-list .resources-list--body .resources-table")).to be_present
          expect(document.at_css(".resources-list--inner")).to be_nil
        end

        it "renders only the rows, the tiles with the class wide, where the visitor chose them" do
          cookies["offers_view"] = "rows"
          create(:offer, title: "Lesecafé", categories: [offer_type, social_area])

          get offers_path

          expect(list_classes).to include("-view-rows", "-wide")
          expect(document.at_css(".list-head")[:class].split).to include("-view-rows", "-wide")
          expect(pressed_view).to eq "rows"
          expect(card_titles).to eq ["Lesecafé"]
          expect(document.at_css(".resources-table")).to be_nil
        end

        it "keeps the view chosen by the visitor while filtering and sorting" do
          cookies["offers_view"] = "table"
          create(:offer, title: "Schwimmen", categories: [offer_type, social_area])

          get offers_path, params: { search: "schwimmen", social_area: [social_area.id], order: "title_desc" }

          expect(list_classes).to include("-view-table")
          expect(pressed_view).to eq "table"
          expect(table_titles).to eq ["Schwimmen"]
        end

        it "ignores the cookies of the old two views and of the other lists" do
          cookies["offers_wide"] = "true"
          cookies["wide_resources"] = "true"
          cookies["resources_view"] = "table"
          create(:offer, categories: [offer_type, social_area])

          get offers_path

          expect(list_classes).to include("-view-tiles")
          expect(list_classes).not_to include("-wide")
          expect(document.at_css(".resources-table")).to be_nil
        end

        it "sorts the table by its title and marks the sorted head" do
          cookies["offers_view"] = "table"
          create(:offer, title: "Schwimmen", categories: [offer_type, social_area])

          get offers_path, params: { order: "title_desc" }

          head = document.at_css(".resources-table thead th.-title")
          expect(head["aria-sort"]).to eq "descending"
          expect(head.at_css("a.resources-table--sort i.fa-sort-down")).to be_present
          expect(head.at_css("a.resources-table--sort")["href"]).to include("order=title")
        end

        it "opens the table on the first visit while the setting says table" do
          Setting["offers.default_view"] = "table"
          create(:offer, title: "Lesecafé", categories: [offer_type, social_area])

          get offers_path

          expect(list_classes).to include("-view-table")
          expect(pressed_view).to eq "table"
          expect(table_titles).to eq ["Lesecafé"]
        end

        it "reads a setting saved as list as the table" do
          Setting["offers.default_view"] = "list"
          create(:offer, title: "Lesecafé", categories: [offer_type, social_area])

          get offers_path

          expect(list_classes).to include("-view-table")
          expect(pressed_view).to eq "table"
          expect(table_titles).to eq ["Lesecafé"]
        end

        it "opens the rows on the first visit while the setting says rows" do
          Setting["offers.default_view"] = "rows"
          create(:offer, title: "Lesecafé", categories: [offer_type, social_area])

          get offers_path

          expect(list_classes).to include("-view-rows", "-wide")
          expect(card_titles).to eq ["Lesecafé"]
        end

        it "keeps the tiles for a visitor who chose them, although the setting says table" do
          Setting["offers.default_view"] = "table"
          cookies["offers_view"] = "tiles"
          create(:offer, categories: [offer_type, social_area])

          get offers_path

          expect(list_classes).to include("-view-tiles")
          expect(document.at_css(".resources-table")).to be_nil
        end

        it "keeps the table for a visitor who chose it, although the setting says tiles" do
          Setting["offers.default_view"] = "tiles"
          cookies["offers_view"] = "table"
          create(:offer, categories: [offer_type, social_area])

          get offers_path

          expect(list_classes).to include("-view-table")
          expect(document.at_css(".resources-list--inner")).to be_nil
        end

        it "shows the same offers in table and tiles for a search and a filter, in the chosen order" do
          north = create(:offer_category, :social_area, name: "Nord")
          south = create(:offer_category, :social_area, name: "Süd")
          create(:offer, title: "Schwimmen A", categories: [offer_type, north])
          create(:offer, title: "Schwimmen B", categories: [offer_type, north])
          create(:offer, title: "Schwimmen im Süden", categories: [offer_type, south])
          create(:offer, title: "Lesecafé", categories: [offer_type, north])
          params = { search: "schwimmen", social_area: [north.id], order: "title_desc" }

          cookies["offers_view"] = "table"
          get offers_path, params: params
          shown_in_table = table_titles

          cookies["offers_view"] = "tiles"
          get offers_path, params: params

          tiles = Nokogiri::HTML(response.body).css(".resources-list--inner .resource-item--title")

          expect(shown_in_table).to eq ["Schwimmen B", "Schwimmen A"]
          expect(tiles.map { |title| title.text.strip }).to eq shown_in_table
        end

        it "shows the no-results message and no table when nothing matches" do
          cookies["offers_view"] = "table"
          create(:offer, title: "Lesecafé", categories: [offer_type, social_area])

          get offers_path, params: { search: "schwimmen" }

          expect(document.at_css(".resources-table")).to be_nil
          expect(document.at_css(".js-list-empty .list-empty--title").text)
            .to eq I18n.t("custom.empty_states.kinds.offers.no_matches_title")
        end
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

        expect(response.body).to include(I18n.t("custom.empty_states.no_matches_text"))
        container = Nokogiri::HTML(response.body).at_css(".js-offers-map-container")
        expect(container).to be_present
        expect(JSON.parse(container["data-markers"])["features"]).to be_empty
      end

      it "shows no map while no offer has a pin" do
        create(:offer, title: "Online-Kurs")

        get offers_path

        expect(Nokogiri::HTML(response.body).at_css(".js-offers-map-container")).to be_nil
      end

      describe "collapsible map" do
        let(:document) { Nokogiri::HTML(response.body) }
        let(:button) { document.at_css(".list-head .js-list-map-switch") }
        let(:panel) { document.at_css(".js-offers-map .js-list-map-panel") }

        before do
          pinned = create(:offer, title: "Lesecafé")
          pinned.create_map_location!(
            latitude: 1.0, longitude: 1.0, zoom: 10, skip_masterportal_geocoding: true,
            features: { type: "FeatureCollection",
                        features: [{ type: "Feature", geometry: { type: "Point", coordinates: [11.6, 50.9] },
                                     properties: {} }] }
          )
        end

        def expect_expanded
          expect(button["aria-pressed"]).to eq "true"
          expect(panel["hidden"]).to be_nil
        end

        def expect_collapsed
          expect(button["aria-pressed"]).to eq "false"
          expect(panel).to have_attribute("hidden")
        end

        it "shows the map with the switch in the bar of the list on the first visit" do
          get offers_path

          expect_expanded
          expect(button.text.strip).to eq I18n.t("custom.list_toolbar.map")
          expect(button["aria-controls"]).to eq panel["id"]
          expect(button["data-cookie"]).to eq "offers_map_collapsed"
          expect(panel.at_css(".js-offers-map-container")).to be_present
        end

        it "starts collapsed while the setting says so and the visitor has not chosen" do
          Setting["offers.map_collapsed"] = "active"

          get offers_path

          expect_collapsed
          markers = JSON.parse(panel.at_css(".js-offers-map-container")["data-markers"])
          expect(markers["features"].size).to eq 1
        end

        it "keeps the map collapsed for a visitor who hid it, also while filtering" do
          cookies["offers_map_collapsed"] = "true"

          get offers_path, params: { search: "lese", order: "title_desc" }

          expect_collapsed
        end

        it "keeps the map open for a visitor who opened it, although the setting says collapsed" do
          Setting["offers.map_collapsed"] = "active"
          cookies["offers_map_collapsed"] = "false"

          get offers_path

          expect_expanded
        end

        it "ignores an unknown cookie value" do
          cookies["offers_map_collapsed"] = "maybe"

          get offers_path

          expect_expanded
        end
      end

      it "offers to reset the filters only while a filter is chosen and keeps order and search term" do
        create(:offer, title: "Lesecafé", categories: [offer_type, social_area])
        reset_link = -> { Nokogiri::HTML(response.body).at_css("a.filter-box--reset") }

        get offers_path

        expect(reset_link.call).to be_nil

        get offers_path, params: { search: "lese", order: "title_desc" }

        expect(reset_link.call).to be_nil

        get offers_path, params: { social_area: [social_area.id], search: "lese", order: "title_desc" }

        expect(reset_link.call.text.squish).to eq I18n.t("custom.sidebar_filter.box.reset")
        expect(reset_link.call["href"]).to eq offers_path(order: "title_desc", search: "lese")

        get offers_path, params: { social_area: [social_area.id] }

        expect(reset_link.call["href"]).to eq offers_path
      end

      describe "Meine Angebote" do
        let(:provider) { create(:offer_provider, name: "Jugendzentrum Nord") }
        let(:member) { create(:user).tap { |user| provider.add_email(user.email) } }
        let(:titles) do
          lambda do
            Nokogiri::HTML(response.body).css(".resources-list--inner .resource-item--title")
                    .map { |title| title.text.squish }.sort
          end
        end
        let(:group) do
          lambda do
            Nokogiri::HTML(response.body).css(".filter-box details").find do |details|
              details.at_css("fieldset[data-identifier='my_posts_filter']")
            end
          end
        end

        before do
          create(:offer, title: "Lesecafé", provider: provider, categories: [offer_type])
          create(:offer, title: "Ruhendes Angebot", provider: provider).deactivate!
          create(:offer, title: "Malkurs", provider: create(:offer_provider), categories: [offer_type])
        end

        it "offers the group to an account with offers of its own, under the name of the module" do
          login_as(member)

          get offers_path

          expect(group.call.at_css("summary").text).to include(I18n.t("custom.offers.index.own_offers"))
          expect(group.call.at_css("legend").text.squish).to eq I18n.t("custom.offers.index.own_offers")
          expect(group.call.css("input[type='radio'][name='my_posts_filter']").map { |radio| radio["value"] })
            .to eq %w[false true]
          expect(titles.call).to eq ["Lesecafé", "Malkurs", "Ruhendes Angebot"]
        end

        it "reduces list and map to the own offers, the unpublished ones included" do
          login_as(member)

          get offers_path, params: { my_posts_filter: "true" }

          expect(titles.call).to eq ["Lesecafé", "Ruhendes Angebot"]
          expect(group.call.at_css("input[name='my_posts_filter'][value='true'][checked]")).to be_present
          expect(Nokogiri::HTML(response.body).at_css("a.filter-box--reset")["href"]).to eq offers_path

          get offers_path, params: { my_posts_filter: "true", offer_type: [offer_type.id] }

          expect(titles.call).to eq ["Lesecafé"]
        end

        it "counts an offer the account created itself as its own" do
          author = create(:user)
          create(:offer, title: "Selbst angelegt", author: author)
          login_as(author)

          get offers_path, params: { my_posts_filter: "true" }

          expect(titles.call).to eq ["Selbst angelegt"]
        end

        it "hides the group from visitors and accounts without own offers and ignores the address" do
          get offers_path, params: { my_posts_filter: "true" }

          expect(group.call).to be_nil
          expect(titles.call).to eq ["Lesecafé", "Malkurs"]
          expect(Nokogiri::HTML(response.body).at_css("a.filter-box--reset")).to be_nil

          login_as(create(:user))
          get offers_path, params: { my_posts_filter: "true" }

          expect(group.call).to be_nil
          expect(titles.call).to eq ["Lesecafé", "Malkurs"]
        end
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

      it "shows the logo of the provider in place of the icon, on the card and in the contact card" do
        provider = create(:offer_provider, name: "Jugendzentrum Nord")
        give_logo(provider)
        offer = create(:offer, title: "Lesecafé", provider: provider, contact_name: "Anna Muster")
        create(:offer, title: "Malkurs", provider: create(:offer_provider, name: "Volkshochschule"))

        get offers_path

        lines = Nokogiri::HTML(response.body).css(".resource-item .offer-provider").to_h do |line|
          [line.text.squish.split(": ").last, line]
        end
        with_logo = lines.fetch("Jugendzentrum Nord")
        expect(with_logo.at_css("img.offer-provider--logo[alt='']")["src"])
          .to start_with("/rails/active_storage/")
        expect(with_logo.at_css("i.fa-building")).to be_nil
        expect(lines.fetch("Volkshochschule").at_css("img")).to be_nil
        expect(lines.fetch("Volkshochschule").at_css("i.fa-building[aria-hidden='true']")).to be_present

        get offer_path(offer)

        who = Nokogiri::HTML(response.body).at_css("aside .sidebar-contact-person--who")
        expect(who.at_css(".sidebar-contact-person--logo[aria-hidden='true'] img[alt='']")["src"])
          .to start_with("/rails/active_storage/")
        expect(who.at_css(".sidebar-contact-person--name").text.squish).to eq "Anna Muster"
        expect(who.at_css(".sidebar-contact-person--role").text.squish).to eq "Jugendzentrum Nord"
      end

      it "names the list in the way back from the page of an offer" do
        offer = create(:offer, title: "Lesecafé")

        get offer_path(offer)

        back = Nokogiri::HTML(response.body).at_css("a.back.dt-back-link")
        expect(back["href"]).to eq offers_path
        expect(back.text.squish).to eq I18n.t("custom.user_resources.sheet.back_to_list",
                                             name: I18n.t("custom.offers.index.title"))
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

          image = marker_properties["Lesecafé"]["card"]["image"]

          expect(image["url"]).to start_with("/rails/active_storage/")
          expect(image["credit_html"]).to include("Foto: Stadt Jena")
          expect(image).not_to have_key("ai_label_html")
          expect(marker_properties["Malkurs"]["card"]).not_to have_key("image")
          expect(marker_properties["Malkurs"]["card"]).not_to have_key("image_area")
        end

        it "carries the logo of the provider into the map popup in place of the icon" do
          provider = create(:offer_provider, name: "Jugendzentrum Nord")
          give_logo(provider)
          offer.update!(provider: provider)
          pin(offer)
          pin(create(:offer, title: "Malkurs", provider: create(:offer_provider, name: "Volkshochschule")))

          get offers_path

          provider_row = lambda do |title|
            marker_properties[title]["card"]["rows"].find { |row| row["icon"] == "building" }
          end

          expect(provider_row.call("Lesecafé")["image"]).to start_with("/rails/active_storage/")
          expect(provider_row.call("Lesecafé")["text"]).to eq "Jugendzentrum Nord"
          expect(provider_row.call("Malkurs")).not_to have_key("image")
        end

        it "keeps the image out of the map popup while images are switched off" do
          Setting["offers.images"] = nil
          pin(offer)

          get offers_path

          expect(marker_properties["Lesecafé"]["card"]).to include("title" => "Lesecafé", "image_area" => "none")
          expect(marker_properties["Lesecafé"]["card"]).not_to have_key("image")
        end

        it "shows the image or a placeholder area while images are switched on" do
          offer
          create(:offer, title: "Malkurs")

          get offers_path

          cards = Nokogiri::HTML(response.body).css(".resource-item")
          expect(cards.size).to eq 2
          expect(cards.map { |card| card.at_css(".resource-item--image-container") }).to all(be_present)

          get offer_path(offer)

          sheet = Nokogiri::HTML(response.body).at_css("main .dt-detail-sheet")
          expect(sheet.at_css(".dt-detail-hero a.glightbox img")).to be_present
          expect(sheet.at_css(".dt-detail-hero + .dt-detail-body h1").text).to eq offer.title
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

        expect(Nokogiri::HTML(response.body).at_css(".list-toolbar--count").text.squish)
          .to eq I18n.t("custom.list_toolbar.count.offers", count: 2)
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

      it "shows the description of an offer and its facts beside it" do
        target_group = create(:offer_category, :target_group, name: "Kinder")
        offer = create(:offer, short_description: "<p>Im Hallenbad</p>", times: "dienstags 15–17 Uhr",
                               registration: "ohne Anmeldung", categories: [offer_type, target_group])

        get offer_path(offer)

        page = Nokogiri::HTML(response.body)
        text = page.at_css("main .dt-detail-sheet .dt-detail-text")
        expect(text.text).to include("Im Hallenbad")
        # The heading of the text is there for who does not see that it is the summary.
        expect(text.at_css("h2.dt-sr").text.strip).to eq I18n.t("custom.offers.show.intro.title")
        expect(page.at_css(".dt-detail-chips .dt-sr").text.squish)
          .to eq "#{Offer::CategoryGroup.find_by!(key: "offer_type").name}:"
        expect(page.css(".dt-detail-chips .dt-detail-chip").map { |chip| chip.text.squish })
          .to eq [offer_type.name]
        expect(page.at_css(".dt-detail-meta .offer-hero--fact.-target-group").text.squish)
          .to eq "#{Offer::CategoryGroup.find_by!(key: "target_group").name}: Kinder"
        expect(page.css("aside .offer-details dt").map { |label| label.text.squish }).to eq [
          "#{Offer.human_attribute_name(:times)}:",
          "#{Offer.human_attribute_name(:registration)}:"
        ]
        expect(page.css("aside .offer-details dd").map { |value| value.text.squish })
          .to eq ["dienstags 15–17 Uhr", "ohne Anmeldung"]
      end

      it "puts the contact before the facts and offers the e-mail address as a row" do
        provider = create(:offer_provider, name: "Volkshochschule")
        offer = create(:offer, provider: provider, contact_email: "kurse@vhs.example", times: "dienstags")

        get offer_path(offer)

        page = Nokogiri::HTML(response.body)
        cards = page.css("aside > section").map { |card| card["class"] }
        expect(cards.index { |names| names.include?("sidebar-contact-person") })
          .to be < cards.index { |names| names.include?("offer-details") }
        expect(page.at_css("aside .offer-details h2.dt-detail-card--title").text.squish)
          .to eq I18n.t("custom.offers.show.details.title")

        contact = page.at_css("aside .sidebar-contact-person")
        expect(contact.at_css(".sidebar-contact-person--initials i.fa-building")).to be_present
        expect(contact.at_css(".sidebar-contact-person--name").text.squish).to eq "Volkshochschule"
        expect(contact.at_css(".sidebar-contact-person--role").text.squish).to eq Offer.human_attribute_name(:provider)
        expect(contact.at_css("a.dt-detail-row[href='mailto:kurse@vhs.example']")).to be_present
        # The provider stands above the title, as the project does above a proposal.
        expect(page.at_css(".dt-detail-kicker .offer-provider")).to be_present
      end

      it "names a contact person by initials with the provider below" do
        provider = create(:offer_provider, name: "Volkshochschule")
        offer = create(:offer, provider: provider, contact_name: "Maria Muster", contact_email: "maria@vhs.example")

        get offer_path(offer)

        contact = Nokogiri::HTML(response.body).at_css("aside .sidebar-contact-person")
        expect(contact.at_css(".sidebar-contact-person--initials").text.squish).to eq "MM"
        expect(contact.at_css(".sidebar-contact-person--role").text.squish).to eq "Volkshochschule"
      end

      it "names the address above the map" do
        offer = create(:offer, address: "Paradiespark, 07743 Jena")
        offer.create_map_location!(
          latitude: 50.92, longitude: 11.58, zoom: 15, skip_masterportal_geocoding: true,
          features: { type: "FeatureCollection",
                      features: [{ type: "Feature", geometry: { type: "Point", coordinates: [11.58, 50.92] },
                                   properties: {} }] }
        )

        get offer_path(offer)

        place = Nokogiri::HTML(response.body).at_css(".dt-detail-sheet > .dt-detail-place")
        blocks = place.css("> div").map { |block| block["class"].split.first }
        expect(blocks).to eq %w[dt-detail-place-head dt-detail-place-map]
        expect(place.at_css(".dt-detail-place-head--title").text.squish).to eq Offer.human_attribute_name(:address)
        expect(place.at_css(".dt-detail-place-head--address").text.squish).to eq "Paradiespark, 07743 Jena"
        expect(place.at_css(".dt-detail-place-map .map_location")).to be_present
      end

      it "names offers that take place online on the card and among the facts" do
        create(:offer, title: "Sprechstunde", location_type: "online")
        create(:offer, title: "Lesecafé", address: "Paradiespark, 07743 Jena")

        get offers_path

        page = Nokogiri::HTML(response.body)
        card_of = ->(title) { page.css(".resource-item").find { |card| card.text.include?(title) } }
        expect(card_of.call("Sprechstunde").at_css(".offer-location-type").text.squish)
          .to eq I18n.t("custom.offers.location_types.online")
        expect(card_of.call("Lesecafé").at_css(".offer-location-type")).to be_nil

        offer = Offer.find_by!(location_type: "online")
        offer.create_map_location!(
          latitude: 50.92, longitude: 11.58, zoom: 15, skip_masterportal_geocoding: true,
          features: { type: "FeatureCollection", features: [] }
        )
        get offer_path(offer)

        page = Nokogiri::HTML(response.body)
        expect(page.css("aside .offer-details dd").map { |value| value.text.squish })
          .to include I18n.t("custom.offers.location_types.online")
        expect(page.at_css(".dt-detail-place")).to be_nil
      end

      it "shows no facts for an offer without any" do
        offer = create(:offer, times: nil, costs: nil, registration: nil)

        get offer_path(offer)

        page = Nokogiri::HTML(response.body)
        expect(page.at_css(".dt-detail-sheet .dt-detail-text")).to be_present
        expect(page.at_css(".offer-details")).to be_nil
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
      own = Nokogiri::HTML(response.body).at_css("aside .dt-detail-own")
      expect(own.at_css("h2").text.squish).to eq I18n.t("custom.offers.show.own_title")
      activate = own.at_css("a.dt-detail-row[href='#{activate_offer_path(offer)}'][data-method='patch']")
      expect(activate.at_css(".dt-detail-row--text").text.squish)
        .to eq "#{I18n.t("custom.offers.show.activate")}: #{I18n.t("custom.offers.show.own_title")}"
      expect(activate["aria-describedby"]).to eq "offer-activation-hint"
      expect(own.at_css(".dt-detail-card--note #offer-activation-hint").text.squish)
        .to eq I18n.t("custom.offers.show.activate_hint")
      expect(own.at_css("a[href='#{edit_offer_path(offer)}']")).to be_present
      expect(response.body).not_to include(deactivate_offer_path(offer))
    end

    it "does not let other accounts take an offer offline" do
      offer = create(:offer, provider: provider)
      login_as(create(:user))

      patch deactivate_offer_path(offer)

      expect(offer.reload).not_to be_deactivated
    end
  end
end
