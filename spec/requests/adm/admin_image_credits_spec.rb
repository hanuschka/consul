require "rails_helper"

describe "Image credit of admin images", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt) }
  let(:image) { create(:admin_image, projekt: projekt, width: 1200, height: 800) }
  let(:image_tag) { "<img src=\"#{image.content_block_thumb_url}\" alt=\"Rathaus\">" }

  def projekt_manager_with(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  def update_credits(value)
    patch "/ckeditor/pictures/#{image.id}",
          params: { picture: { credits: value }},
          headers: { "Accept" => "application/json" }
  end

  def html
    Nokogiri::HTML(response.body)
  end

  describe "editing" do
    it "saves a credit, returns it and clears it again" do
      login_as(admin)

      update_credits("  ©Stadt Jena ")

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["credits"]).to eq "©Stadt Jena"
      expect(image.reload.credits).to eq "©Stadt Jena"

      update_credits("")

      expect(image.reload.credits).to eq ""
    end

    it "works for a projekt manager who manages the projekt of the image" do
      login_as(projekt_manager_with(:manage))

      update_credits("©Foto: Muster")

      expect(image.reload.credits).to eq "©Foto: Muster"
    end

    it "is refused to a projekt manager of another projekt" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :manage, projekt: create(:projekt), projekt_manager: manager)
      login_as(manager.user)

      update_credits("©Foto: Muster")

      expect(image.reload.credits).to be_blank
    end
  end

  describe "Dateien, Admin-Bilder" do
    before do
      login_as(admin)
      image.update!(credits: "©Stadt Jena")
    end

    it "shows the credit in the list and offers the field in the edit dialog" do
      plain = create(:admin_image, title: "Ohne Nachweis")

      get adm_files_images_path

      expect(response).to have_http_status(:ok)

      card = html.at_css(".files-asset-card[data-id='#{image.id}']")
      plain_card = html.at_css(".files-asset-card[data-id='#{plain.id}']")

      expect(card["data-credits"]).to eq "©Stadt Jena"
      expect(card.at_css(".js-files-credits-row").key?("hidden")).to be false
      expect(card.at_css(".js-files-credits-value").text).to eq "©Stadt Jena"
      expect(plain_card["data-credits"]).to eq ""
      expect(plain_card.at_css(".js-files-credits-row").key?("hidden")).to be true
      expect(html.at_css("input#files-edit-modal-credits[maxlength='255']")).to be_present
      expect(html.at_css("label[for='files-edit-modal-credits']").text)
        .to eq I18n.t("files.edit_modal.credits")
    end

    it "shows the credit on the detail page" do
      get adm_files_image_path(image)

      expect(response).to have_http_status(:ok)
      facts = html.css(".files-detail--fact").map { |fact| fact.text.squish }

      expect(facts).to include("#{I18n.t("files.card.credits")} ©Stadt Jena")
    end

    it "leaves the detail page of an image without a credit as it was" do
      image.update!(credits: "")

      get adm_files_image_path(image)

      expect(response.body).not_to include(I18n.t("files.card.credits"))
    end
  end

  describe "image picker of the content block editor" do
    before do
      login_as(admin)
      image.update!(credits: "©Stadt Jena")
    end

    it "shows the credit under the image and in its info panel" do
      get file_manager_images_path, params: { type: "picture" }

      item = html.at_css(".file-upload-manager-dialog--item[data-id='#{image.id}']")

      expect(item.at_css(".file-upload-manager-dialog--item-credits").text.squish)
        .to eq "#{I18n.t("files.info_modal.credits")}: ©Stadt Jena"

      get file_manager_image_path(image)

      expect(response.body).to include("©Stadt Jena")
    end
  end

  describe "content block on a projekt page" do
    let!(:block) do
      create(:site_customization_content_block,
             projekt: projekt,
             body: "<p>#{image_tag}</p><p>Text below</p>")
    end

    let(:prefix) { I18n.t("components.shared.image_credit_component.prefix") }

    def labels
      get page_path(projekt.page.slug)

      expect(response).to have_http_status(:ok)
      html.css(".custom-content-block .content-block-image-credit .image-credit-label")
    end

    it "shows the credit on the image, follows a change and drops it when the credit is removed" do
      image.update!(credits: "©Stadt Jena")

      expect(labels.map { |label| label.text.squish }).to eq ["#{prefix} ©Stadt Jena"]

      image.update!(credits: "©Foto: Muster")

      expect(labels.map { |label| label.text.squish }).to eq ["#{prefix} ©Foto: Muster"]

      image.update!(credits: "")

      expect(labels).to be_empty
      expect(response.body).not_to include("content-block-image-credit")
      expect(block.reload.body).not_to include("image-credit")
    end

    it "shows the same label to an administrator in the studio" do
      image.update!(credits: "©Stadt Jena")
      login_as(admin)

      expect(labels.size).to eq 1
    end
  end
end
